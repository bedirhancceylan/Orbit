import AudioToolbox
import CoreMediaIO
import SwiftUI

enum DeskAudio {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static let global = kAudioObjectPropertyScopeGlobal

    static func address(_ key: UInt32, _ scope: UInt32 = global) -> AudioObjectPropertyAddress {
        .init(mSelector: key, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    static func ids(_ id: UInt32, _ key: UInt32, _ scope: UInt32 = global) -> [UInt32]? {
        var prop = address(key, scope), bytes: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &prop, 0, nil, &bytes) == noErr,
              bytes % 4 == 0 else { return nil }
        if bytes == 0 { return [] }
        var ids = [UInt32](repeating: 0, count: Int(bytes) / 4)
        guard AudioObjectGetPropertyData(id, &prop, 0, nil, &bytes, &ids) == noErr else { return nil }
        return Array(ids.prefix(Int(bytes) / 4))
    }
    static func string(_ id: UInt32, _ key: UInt32) -> String? {
        var prop = address(key)
        var result: Unmanaged<CFString>?
        var bytes = UInt32(MemoryLayout.size(ofValue: result))
        guard AudioObjectGetPropertyData(id, &prop, 0, nil, &bytes, &result) == noErr else { return nil }
        return result?.takeRetainedValue() as String?
    }

    /// The switches that silence a device. Most have one for all channels, some have one for each, others have none.
    static func muteSwitches(_ id: UInt32, _ scope: UInt32) -> [AudioObjectPropertyAddress] {
        func found(_ element: UInt32) -> AudioObjectPropertyAddress? {
            var prop = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: scope, mElement: element)
            return AudioObjectHasProperty(id, &prop) ? prop : nil
        }
        if let main = found(kAudioObjectPropertyElementMain) { return [main] }
        return Set(ids(id, kAudioDevicePropertyPreferredChannelsForStereo, scope) ?? [1, 2]).sorted().compactMap { found($0) }
    }
    static func position(_ id: UInt32, _ key: AudioObjectPropertyAddress) -> UInt32? {
        var prop = key, value: UInt32 = 0, bytes: UInt32 = 4
        guard AudioObjectGetPropertyData(id, &prop, 0, nil, &bytes, &value) == noErr, bytes == 4 else { return nil }
        return value
    }
    /// One channel that is still heard is enough. Without a switch that answers nothing is said.
    static func muted(_ positions: [UInt32?]) -> Bool? {
        let known = positions.compactMap { $0 }
        return known.isEmpty ? nil : known.allSatisfy { $0 != 0 }
    }

    struct Endpoint: Identifiable {
        var id: UInt32
        var name: String
        var identity: String?
    }
    struct Channel {
        var input: Bool
        var devices: [Endpoint] = []
        var id: UInt32 = 0
        var volume: Float?
        var volumeKey: UInt32 = 0
        var fixed = false
        var unavailable = false
        /// Nil where the device has no switch for it.
        var muted: Bool?
        var scope: UInt32 { input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput }
        var selectionKey: UInt32 {
            input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
        }
        enum Availability: Equatable { case ready, noDevices, unavailable, disconnected }
        var selection: Endpoint? { devices.first { $0.id == id } }
        var availability: Availability {
            if unavailable { return .unavailable }
            if selection != nil { return .ready }
            if devices.isEmpty { return .noDevices }
            return .disconnected
        }
        static func read(input: Bool) -> Channel {
            var c = Channel(input: input)
            guard let all = DeskAudio.ids(system, kAudioHardwarePropertyDevices) else { c.unavailable = true; return c }
            var incomplete = false
            for id in all {
                guard let streams = DeskAudio.ids(id, kAudioDevicePropertyStreams, c.scope) else {
                    incomplete = true
                    continue
                }
                guard !streams.isEmpty else { continue }
                c.devices.append(Endpoint(id: id, name: string(id, kAudioObjectPropertyName) ?? "—",
                                          identity: string(id, kAudioDevicePropertyDeviceUID)))
            }
            guard let selected = DeskAudio.ids(system, c.selectionKey)?.first else { c.unavailable = true; return c }
            guard selected != 0, c.devices.contains(where: { $0.id == selected }) else {
                c.unavailable = incomplete
                return c
            }
            c.id = selected
            c.muted = DeskAudio.muted(muteSwitches(selected, c.scope).map { position(selected, $0) })
            for key in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyVolumeScalar] {
                var prop = address(key, c.scope)
                var settable = DarwinBoolean(false)
                var level: Float = 0, bytes: UInt32 = 4
                guard AudioObjectIsPropertySettable(selected, &prop, &settable) == noErr else { continue }
                guard settable.boolValue else { c.fixed = true; continue }
                if AudioObjectGetPropertyData(selected, &prop, 0, nil, &bytes, &level) == noErr,
                   bytes == 4, (0...1).contains(level) {
                    c.volumeKey = key
                    c.volume = level
                    c.fixed = false
                    break
                }
            }
            return c
        }
        func title(_ endpoint: Endpoint) -> String {
            let same = devices.filter { $0.name == endpoint.name }
            guard same.count > 1, let index = same.firstIndex(where: { $0.id == endpoint.id }) else {
                return endpoint.name
            }
            return endpoint.name + " · " + String(index + 1)
        }
        func verified(_ device: UInt32) -> Bool {
            guard let expected = devices.first(where: { $0.id == device })?.identity, !expected.isEmpty else { return false }
            return string(device, kAudioDevicePropertyDeviceUID) == expected
        }
        func select(_ device: UInt32) -> Bool {
            guard verified(device) else { return false }
            var prop = address(selectionKey), value = device
            return AudioObjectSetPropertyData(system, &prop, 0, nil, 4, &value) == noErr
        }
        func changeVolume(_ newVolume: Float) -> Bool {
            guard AudioEdit.Target(self) != nil, (0...1).contains(newVolume),
                  DeskAudio.ids(system, selectionKey)?.first == id, verified(id) else { return false }
            var prop = address(volumeKey, scope), value = newVolume
            guard AudioObjectSetPropertyData(id, &prop, 0, nil, 4, &value) == noErr else { return false }
            if unmutes(newVolume) { unmute() }
            return true
        }
        /// Who turns the sound up wants to hear it, as with the keys of the Mac. A microphone that was
        /// switched off stays off until the person switches it on.
        func unmutes(_ newVolume: Float) -> Bool { !input && newVolume > 0 }
        private func unmute() {
            for key in muteSwitches(id, scope) where position(id, key) == 1 {
                var prop = key, settable = DarwinBoolean(false), off: UInt32 = 0
                guard AudioObjectIsPropertySettable(id, &prop, &settable) == noErr, settable.boolValue else { continue }
                _ = AudioObjectSetPropertyData(id, &prop, 0, nil, 4, &off)
            }
        }
    }

    // Query running flags only. No AV capture session, device opening, or audio tap.
    static func microphoneRunning() -> Bool? {
        guard let all = ids(system, kAudioHardwarePropertyProcessObjectList), !all.isEmpty else { return nil }
        var unreadable = false
        for pid in all {
            guard let state = ids(pid, kAudioProcessPropertyIsRunningInput)?.first else {
                unreadable = true
                continue
            }
            if state == 1 { return true }
            if state > 1 { unreadable = true }
        }
        return unreadable ? nil : false
    }
    static func cameraRunning() -> Bool? {
        let id = CMIOObjectID(kCMIOObjectSystemObject)
        var prop = CMIOObjectPropertyAddress(mSelector: UInt32(kCMIOHardwarePropertyDevices),
            mScope: UInt32(kCMIOObjectPropertyScopeGlobal), mElement: UInt32(kCMIOObjectPropertyElementMain))
        var bytes: UInt32 = 0, actual: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(id, &prop, 0, nil, &bytes) == noErr, bytes % 4 == 0 else { return nil }
        if bytes == 0 { return inUse([]) }
        var cameras = [UInt32](repeating: 0, count: Int(bytes) / 4)
        guard CMIOObjectGetPropertyData(id, &prop, 0, nil, bytes, &actual, &cameras) == noErr else { return nil }
        prop.mSelector = UInt32(kCMIODevicePropertyDeviceIsRunningSomewhere)
        let count = Int(actual) / 4
        var states: [UInt32?] = []
        for camera in cameras.prefix(count) {
            var running: UInt32 = 0
            states.append(CMIOObjectGetPropertyData(camera, &prop, 0, nil, 4, &actual, &running) == noErr ? running : nil)
        }
        return inUse(states)
    }
    /// One camera in use is enough. A Mac without any, like a Mac mini, uses none, and that is no unknown state.
    static func inUse(_ states: [UInt32?]) -> Bool? {
        if states.contains(1) { return true }
        return states.allSatisfy { $0 == 0 } ? false : nil
    }
}

/// Bind a drag to the original endpoint, never to a replacement selected
/// by the OS while the pointer is down. Keyboard steps are not drag state.
struct AudioEdit {
    struct Target: Hashable {
        let id: UInt32
        let identity: String
        let input: Bool
        init?(_ channel: DeskAudio.Channel) {
            guard channel.id != 0, channel.volumeKey != 0, let level = channel.volume,
                  (0...1).contains(level), let selected = channel.selection, let identity = selected.identity,
                  !identity.isEmpty, !channel.fixed, !channel.unavailable else { return nil }
            id = selected.id
            self.identity = identity
            input = channel.input
        }
    }

    private(set) var owner: Target?
    private(set) var temporary: Float?
    /// Keep a completed change until the next reading, but only for its own endpoint.
    private var kept: (target: Target, level: Float)?

    func displayedLevel(_ measured: Float, for target: Target?) -> Float {
        if owner == target, let temporary { return temporary }
        guard let kept, kept.target == target else { return measured }
        return kept.level
    }
    /// The person has set the level of this endpoint after the last reading.
    func leads(_ target: Target) -> Bool { owner == target && temporary != nil || kept?.target == target }

    mutating func receivedReading() { if owner == nil { kept = nil } }
    mutating func begin(_ target: Target) { owner = target; temporary = nil }
    mutating func end() {
        if let owner, let temporary { kept = (owner, temporary) }
        owner = nil
        temporary = nil
    }
    mutating func write(_ level: Float, for target: Target, using apply: (Float) -> Bool) -> Bool {
        guard (0...1).contains(level), owner == nil || owner == target,
              apply(level) else { temporary = nil; kept = nil; return false }
        if owner == nil { kept = (target, level) }
        else { temporary = level }
        return true
    }
}

struct SystemAudioReading {
    var output: DeskAudio.Channel
    var input: DeskAudio.Channel
}

struct SensorAudioPreview: View {
    var body: some View {
        SensorAudioPair(output: .init(input: false, devices: [.init(id: 1, name: orbitText("Kulaklık", "Headphones"))], id: 1, volume: 0.72),
                        input: .init(input: true, devices: [.init(id: 2, name: orbitText("Dahili mikrofon", "Internal microphone"))], id: 2, volume: 0.45))
    }
}

struct SystemAudio: View {
    @StateObject private var session = MeterSession()
    @State private var client = UUID()
    @State private var visible = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            Color.clear
            Arriving(ready: session.snapshot?.audio != nil) { run in
                if let audio = session.snapshot?.audio {
                    SensorAudioPair(output: audio.output, input: audio.input, stamp: session.snapshot?.measuredAt, run: run, refresh: session.refreshDevices)
                } else { Text(SystemText.wait).cardText(.title, SystemPalette(scheme).text) }
            }
        }.background(MeterVisibility(visible: $visible))
            .onChange(of: visible, initial: true) { _, on in session.observe(client, query: .audio, enabled: on) }
            .onDisappear { session.observe(client, query: .audio, enabled: false) }
    }
}

/// What is heard and what is recorded, one above the other.
struct SensorAudioPair: View {
    let output: DeskAudio.Channel
    let input: DeskAudio.Channel
    /// When both were read.
    var stamp: Date?
    var run = 1.0
    var refresh: (() -> Void)?
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(spacing: 0) {
            SensorAudioChannel(value: output, stamp: stamp, run: run, refresh: refresh)
            Spacer(minLength: 0)
            Rectangle().fill(SystemPalette(scheme).plate).frame(height: 1)
            Spacer(minLength: 0)
            SensorAudioChannel(value: input, stamp: stamp, run: run, refresh: refresh)
        // The card already leaves 16 points around its content, and the first line begins five points below its box.
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.bottom, CardLook.inset - WidgetSize.inset)
    }
}

/// Where the knob of a volume bar stands and how it gets there.
enum VolumeWay {
    static let knob: CGFloat = 14

    private static func share(_ percent: Double) -> CGFloat { percent.isFinite ? CGFloat(min(1, max(0, percent / 100))) : 0 }
    /// The middle of the knob. It never leaves the bar, also when a spring shoots over its goal.
    static func place(_ percent: Double, in width: CGFloat) -> CGFloat { knob / 2 + max(0, width - knob) * share(percent) }
    /// A bar without a knob ends at its value.
    static func end(_ percent: Double, in width: CGFloat) -> CGFloat { width * share(percent) }
    static func percent(at x: CGFloat, in width: CGFloat) -> Double { min(100, max(0, Double((x - knob / 2) / max(1, width - knob)) * 100)) }
    /// A key answers at once and under the hand the knob stays with the pointer. Everything else lets it travel.
    static func pace(after event: NSEvent.EventType?, reduced: Bool) -> Animation? {
        switch event {
        case .some(.keyDown), .some(.leftMouseDragged), .some(.scrollWheel): return nil
        default: return CardLook.travel(reduced: reduced)
        }
    }
}

/// The volume of a device. The bar travels to a level that was set somewhere else, and the pointer can catch it on its way.
struct VolumeBar: View {
    /// In percent.
    @Binding var level: Double
    /// False for an example. Nothing lies over its bar that could take a click.
    var live = true
    /// A bar that nobody may move is neutral and has no knob.
    var enabled = true
    /// A level that is not heard is neutral too, but it can still be moved.
    var muted = false
    var label = ""
    /// Whose level it is. A drag ends when another device takes its place.
    var owner = AnyHashable(0)
    /// Where the arrival of the card stands.
    var run = 1.0
    /// The wheel moves it while it has the keys.
    var wheel = false
    var editing: (Bool) -> Void = { _ in }
    @State private var over = false
    @State private var held = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let p = SystemPalette(scheme), large = enabled && (over || held)
        VolumeTrack(percent: level, run: run, tint: enabled && !muted ? p.mint : p.lilac, plate: p.plate, knob: enabled ? p.text : nil, large: large)
            .animation(VolumeWay.pace(after: NSApp?.currentEvent?.type, reduced: reduced), value: level)
            .animation(CardLook.motion(.press, reduced: reduced), value: large)
            .frame(height: VolumeWay.knob)
            .overlay {
                if live {
                    VolumeGrip(level: $level, enabled: enabled, label: label, wheel: wheel) { on in
                        held = on
                        editing(on)
                    }.id(owner).padding(.vertical, -5)
                }
            }
            .onHover { over = $0 }
            .onChange(of: owner) { held = false }
    }
}

/// The painted bar. The level and the arrival share one motion, so a new level on the way is only a new goal.
private struct VolumeTrack: View, Animatable {
    var percent: Double
    var run: Double
    let tint: Color
    let plate: Color
    let knob: Color?
    let large: Bool
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(percent, run) }
        set { (percent, run) = (newValue.first, newValue.second) }
    }
    var body: some View {
        GeometryReader { room in
            let shown = percent * CardArrival.share(run), width = room.size.width
            let end = knob == nil ? VolumeWay.end(shown, in: width) : VolumeWay.place(shown, in: width)
            ZStack(alignment: .leading) {
                Capsule().fill(plate).frame(height: 6)
                Capsule().fill(tint).frame(width: end, height: 6)
                if let knob {
                    Circle().fill(knob).frame(width: VolumeWay.knob, height: VolumeWay.knob)
                        .scaleEffect(large ? 1 : 0.86).offset(x: end - VolumeWay.knob / 2)
                }
            }.frame(height: room.size.height)
        }.accessibilityHidden(true)
    }
}

/// Takes the pointer, the keys and VoiceOver for the bar that is painted below it. Only a person can write through the
/// binding. A new reading moves the slider without its action.
private struct VolumeGrip: NSViewRepresentable {
    @Binding var level: Double
    let enabled: Bool
    let label: String
    let wheel: Bool
    let editing: (Bool) -> Void

    func makeNSView(context: Context) -> VolumeKnob {
        let view = VolumeKnob(frame: .init(x: 0, y: 0, width: 96, height: 24))
        view.minValue = 0
        view.maxValue = 100
        view.target = view
        view.action = #selector(VolumeKnob.changed)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }
    func updateNSView(_ view: VolumeKnob, context: Context) {
        view.isEnabled = enabled
        view.binding = enabled ? $level : nil
        view.editing = editing
        view.wheel = wheel
        view.setAccessibilityLabel(label)
        if !view.held { view.doubleValue = level }
    }
    static func dismantleNSView(_ view: VolumeKnob, coordinator: ()) {
        view.binding = nil
        view.editing = nil
    }
}

final class VolumeKnob: DeskSlider {
    var binding: Binding<Double>?
    var editing: ((Bool) -> Void)?
    var wheel = false
    private(set) var held = false
    private var offset: CGFloat = 0
    override var acceptsFirstResponder: Bool { isEnabled }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    /// The card paints the bar.
    override func draw(_ dirtyRect: NSRect) {}
    override var focusRingMaskBounds: NSRect { bounds.insetBy(dx: 0, dy: max(0, (bounds.height - VolumeWay.knob) / 2)) }
    override func drawFocusRingMask() {
        let bar = focusRingMaskBounds
        NSBezierPath(roundedRect: bar, xRadius: bar.height / 2, yRadius: bar.height / 2).fill()
    }
    @objc func changed() {
        guard isEnabled else { return }
        binding?.wrappedValue = doubleValue
    }
    func move(_ value: Double) {
        guard isEnabled, value.isFinite else { return }
        doubleValue = min(100, max(0, value.rounded()))
        changed()
    }
    private func follow(_ event: NSEvent) {
        guard held else { return }
        move(VolumeWay.percent(at: convert(event.locationInWindow, from: nil).x - offset, in: bounds.width))
    }
    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        window?.makeFirstResponder(self)
        // A press on the knob holds it where it was taken. Beside it the knob comes to the pointer.
        let away = convert(event.locationInWindow, from: nil).x - VolumeWay.place(doubleValue, in: bounds.width)
        offset = abs(away) <= VolumeWay.knob / 2 ? away : 0
        held = true
        editing?(true)
        follow(event)
    }
    override func mouseDragged(with event: NSEvent) { follow(event) }
    override func mouseUp(with event: NSEvent) {
        follow(event)
        guard held else { return }
        held = false
        editing?(false)
    }
    override func scrollWheel(with event: NSEvent) {
        guard wheel, window?.firstResponder === self, event.momentumPhase.isEmpty else { nextResponder?.scrollWheel(with: event); return }
        let delta = event.scrollingDeltaY != 0 ? event.scrollingDeltaY : event.scrollingDeltaX
        if delta != 0 { move(doubleValue + (delta > 0 ? 1 : -1) * max(1, min(6, abs(delta)))) }
    }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123, 125: move(doubleValue - 1)
        case 124, 126: move(doubleValue + 1)
        case 115: move(0)
        case 119: move(100)
        default: super.keyDown(with: event)
        }
    }
}

struct SensorAudioChannel: View {
    let value: DeskAudio.Channel
    var stamp: Date?
    var run = 1.0
    let refresh: (() -> Void)?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var edit = AudioEdit()
    @State private var lastDevice: UInt32?
    @State private var issue = false
    @State private var way = CardNumber.Way()
    private var p: SystemPalette { .init(scheme) }
    private var label: String { value.input ? orbitText("Mikrofon", "Microphone") : orbitText("Ses çıkışı", "Audio output") }
    private var title: String {
        let gone = orbitText("Aygıt bağlantısı kesildi", "Device disconnected")
        switch value.availability {
        case .ready: return value.selection.map(value.title) ?? "—"
        case .noDevices: return lastDevice == nil ? orbitText("Aygıt bulunamadı", "No devices found") : gone
        case .unavailable: return orbitText("Aygıtlar okunamadı", "Devices unavailable")
        case .disconnected: return gone
        }
    }
    /// A level set here is heard at once, before the next reading says so. A microphone stays off.
    private var silent: Bool {
        guard value.muted == true else { return false }
        return value.input || AudioEdit.Target(value).map { !edit.leads($0) } ?? true
    }
    /// The sign tells how loud it is, in four steps.
    static func symbol(input: Bool, percent: Double?, muted: Bool = false) -> String {
        if muted { return input ? "mic.slash" : "speaker.slash" }
        guard let percent else { return input ? "mic" : "speaker.wave.2" }
        if input { return percent < 0.5 ? "mic.slash" : "mic" }
        return percent < 0.5 ? "speaker.slash" : percent < 34 ? "speaker.wave.1" : percent < 67 ? "speaker.wave.2" : "speaker.wave.3"
    }

    var body: some View {
        let target = AudioEdit.Target(value), selected = value.selection != nil
        let level = selected && (refresh == nil || target != nil) ? value.volume : nil
        let percent = level.map { Double(edit.displayedLevel($0, for: target)) * 100 }
        let silent = selected && self.silent, name = silent ? label + " · " + orbitText("Sessiz", "Muted") : label
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                Image(systemName: Self.symbol(input: value.input, percent: percent, muted: silent)).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(p.sub).frame(width: 24, alignment: .leading).accessibilityHidden(true)
                Text(issue ? orbitText("Değiştirilemedi", "Change failed") : name).cardText(.label, issue ? p.warm : p.sub)
                    .fixedSize().layoutPriority(1)
                Spacer(minLength: 12)
                device
            }.frame(height: 20)
            Group {
                if let percent { bar(percent, target, name, silent).id(target) }
                else if selected {
                    Text(value.fixed ? orbitText("Düzey ayarlanamıyor", "Volume fixed") : SystemText.unavailable).cardText(.note, p.faint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }.frame(height: VolumeWay.knob)
        }
        .frame(height: 44)
        .onChange(of: value.selection?.id, initial: true) { _, id in
            if let id { lastDevice = id }
        }
        .onChange(of: stamp) { edit.receivedReading() }
        .onChange(of: target) { _, _ in
            edit = AudioEdit()
            issue = false
        }
    }

    @ViewBuilder private var device: some View {
        if refresh != nil, !value.devices.isEmpty {
            Menu {
                ForEach(value.devices) { endpoint in
                    Button {
                        guard value.select(endpoint.id) else { issue = true; refresh?(); return }
                        issue = false
                        edit.end()
                        refresh?()
                    } label: {
                        if endpoint.id == value.id { Label(value.title(endpoint), systemImage: "checkmark") }
                        else { Text(value.title(endpoint)) }
                    }.disabled(endpoint.identity?.isEmpty != false)
                }
            } label: {
                Text(title).cardText(.label, p.text).truncationMode(.middle)
            }.menuStyle(.borderlessButton).fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(label).accessibilityValue(title)
        } else {
            Text(title).cardText(.label, p.text).truncationMode(.middle)
        }
    }

    private func bar(_ percent: Double, _ target: AudioEdit.Target?, _ name: String, _ silent: Bool) -> some View {
        let text = SystemText.percent(percent / 100), quick = edit.owner != nil || NSApp?.currentEvent?.type == .keyDown
        return HStack(spacing: 12) {
            VolumeBar(level: Binding(get: { percent }, set: { write($0, for: target) }), live: refresh != nil, muted: silent,
                      label: name, owner: AnyHashable(target), run: run) { editing in
                guard let target else { return }
                if editing { edit.begin(target) } else { edit.end(); refresh?() }
            }
            RollingDigits(text: text, height: 18, down: way.falls(percent.rounded()), still: reduced || quick)
                .cardText(.title, p.text).fixedSize().frame(width: 44, alignment: .trailing)
        }
    }

    private func write(_ percent: Double, for target: AudioEdit.Target?) {
        guard let target else { return }
        let level = Float(percent / 100)
        issue = !edit.write(level, for: target, using: value.changeVolume)
        if issue || edit.owner == nil { refresh?() }
    }
}
