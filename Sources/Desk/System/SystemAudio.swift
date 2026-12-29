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
            return AudioObjectSetPropertyData(id, &prop, 0, nil, 4, &value) == noErr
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
        guard CMIOObjectGetPropertyDataSize(id, &prop, 0, nil, &bytes) == noErr,
              bytes > 0, bytes % 4 == 0 else { return nil }
        var cameras = [UInt32](repeating: 0, count: Int(bytes) / 4)
        guard CMIOObjectGetPropertyData(id, &prop, 0, nil, bytes, &actual, &cameras) == noErr else { return nil }
        prop.mSelector = UInt32(kCMIODevicePropertyDeviceIsRunningSomewhere)
        var known = false, unreadable = false
        for camera in cameras.prefix(Int(actual) / 4) {
            var running: UInt32 = 0
            if CMIOObjectGetPropertyData(camera, &prop, 0, nil, 4, &actual, &running) == noErr {
                known = true
                if running == 1 { return true }
                if running > 1 { unreadable = true }
            } else { unreadable = true }
        }
        return known && !unreadable ? false : nil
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
    mutating func begin(_ target: Target) { owner = target; temporary = nil }
    mutating func end() { owner = nil; temporary = nil }
    mutating func write(_ level: Float, for target: Target, using apply: (Float) -> Bool) -> Bool {
        guard (0...1).contains(level), owner == nil || owner == target,
              apply(level) else { temporary = nil; return false }
        temporary = owner == nil ? nil : level
        return true
    }
}

struct SystemAudioReading {
    var output: DeskAudio.Channel
    var input: DeskAudio.Channel
}

struct SensorAudioPreview: View {
    var body: some View {
        VStack(spacing: 9) {
            SensorAudioChannel(value: .init(input: false, devices: [.init(id: 1, name: orbitText("Kulaklık", "Headphones"))],
                                            id: 1, volume: 0.72), refresh: nil)
            Divider()
            SensorAudioChannel(value: .init(input: true, devices: [.init(id: 2, name: orbitText("Dahili mikrofon", "Internal microphone"))],
                                            id: 2, volume: 0.45), refresh: nil)
        }.padding(.horizontal, 3)
    }
}

struct SystemAudio: View {
    @StateObject private var session = MeterSession()
    @State private var client = UUID()
    @State private var visible = false
    var body: some View {
        ZStack {
            Color.clear
            if let audio = session.snapshot?.audio {
                VStack(spacing: 9) {
                    SensorAudioChannel(value: audio.output, refresh: session.refreshDevices)
                    Divider()
                    SensorAudioChannel(value: audio.input, refresh: session.refreshDevices)
                }.padding(.horizontal, 3)
            } else { Text(SystemText.wait) }
        }.background(MeterVisibility(visible: $visible))
            .onChange(of: visible, initial: true) { _, on in session.observe(client, query: .audio, enabled: on) }
            .onDisappear { session.observe(client, query: .audio, enabled: false) }
    }
}

struct SensorAudioChannel: View {
    let value: DeskAudio.Channel
    let refresh: (() -> Void)?
    @Environment(\.colorScheme) private var scheme
    @State private var edit = AudioEdit()
    @State private var lastDevice: UInt32?
    @State private var issue = false

    var body: some View {
        let p = SystemPalette(scheme)
        let label = value.input ? orbitText("Mikrofon", "Microphone") : orbitText("Ses çıkışı", "Audio output")
        let tint = value.input ? p.mint : p.aqua
        let disconnected = orbitText("Aygıt bağlantısı kesildi", "Device disconnected")
        let selection = value.selection
        let title: String
        switch value.availability {
        case .ready: title = selection.map(value.title) ?? "—"
        case .noDevices: title = lastDevice == nil ? orbitText("Aygıt bulunamadı", "No devices found") : disconnected
        case .unavailable: title = orbitText("Aygıtlar okunamadı", "Devices unavailable")
        case .disconnected: title = disconnected
        }
        let target = AudioEdit.Target(value)
        return HStack(spacing: 12) {
            Image(systemName: value.input ? "mic" : "speaker.wave.2").font(.system(size: 21, weight: .medium))
                .foregroundStyle(tint).frame(width: 38, height: 38)
                .background(p.plate, in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(label).font(.system(size: 13, weight: .semibold)).layoutPriority(1)
                    Spacer(minLength: 2)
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
                            Text(title).truncationMode(.middle).foregroundStyle(p.sub)
                        }.menuStyle(.borderlessButton).fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel(label).accessibilityValue(title)
                    } else {
                        Text(title).font(.system(size: 12)).foregroundStyle(p.sub).truncationMode(.middle)
                    }
                }
                if let level = value.volume, selection != nil, refresh == nil || target != nil {
                    let current = edit.owner == target ? edit.temporary ?? level : level
                    HStack(spacing: 10) {
                        if refresh == nil { SystemBar(value: Double(level), color: tint) }
                        else if let target {
                            WidgetSlider(value: Binding(get: { Double(current) }, set: { volume in
                                issue = !edit.write(Float(volume), for: target, using: value.changeVolume)
                                if issue || edit.owner == nil { refresh?() }
                            }), in: 0...1, onEditingChanged: { editing in
                                if editing { edit.begin(target) }
                                else { edit.end(); refresh?() }
                            }).id(target).accessibilityLabel(label)
                        }
                        Text(SystemText.percent(Double(current))).monospacedDigit()
                            .font(.system(size: 12, weight: .semibold)).frame(width: 45, alignment: .trailing)
                    }
                } else if selection != nil {
                    Text(value.fixed ? orbitText("Düzey ayarlanamıyor", "Volume fixed") : SystemText.unavailable)
                        .font(.system(size: 12)).foregroundStyle(p.sub)
                }
                if issue {
                    Text(SystemText.unavailable).font(.system(size: 11)).foregroundStyle(p.warm)
                }
            }
        }
        .foregroundStyle(p.text).lineLimit(1).minimumScaleFactor(0.76).frame(height: 60)
        .onChange(of: selection?.id, initial: true) { _, id in
            if let id { lastDevice = id }
        }
        .onChange(of: target) { _, _ in
            edit.end()
            issue = false
        }
    }
}
