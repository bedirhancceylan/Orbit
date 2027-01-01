import SwiftUI
import IOKit.pwr_mgt

/// Each card owns its own assertion. The driver and sleep notifications can be
/// replaced independently in tests, without changing system energy settings.
struct IdleSleepDriver {
    var acquire: (_ seconds: TimeInterval, _ display: Bool) -> IOPMAssertionID?
    var release: (IOPMAssertionID) -> Void

    static let system = IdleSleepDriver(acquire: { seconds, display in
        let kind = (display ? kIOPMAssertionTypeNoDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep) as CFString
        var token = IOPMAssertionID(0)
        let name = "Orbit" as CFString
        let result: IOReturn
        if seconds > 0 {
            // The OS still expires the request if the UI thread is delayed.
            result = IOPMAssertionCreateWithDescription(kind, name, nil, nil, nil, seconds,
                                                       kIOPMAssertionTimeoutActionTurnOff as CFString, &token)
        } else {
            result = IOPMAssertionCreateWithName(kind, IOPMAssertionLevel(kIOPMAssertionLevelOn), name, &token)
        }
        return result == kIOReturnSuccess ? token : nil
    }, release: { IOPMAssertionRelease($0) })
}

/// No timer, power token, or running flag is written to a widget's record.
final class IdleSleepLease: NSObject {
    private let driver: IdleSleepDriver
    private let center: NotificationCenter
    private var token: IOPMAssertionID?
    private var timeout: Timer?
    private var didEnd: (() -> Void)?

    init(driver: IdleSleepDriver = .system, center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.driver = driver
        self.center = center
    }

    func request(seconds: TimeInterval, display: Bool, replacing: Bool = false, didEnd: @escaping () -> Void) -> Bool {
        guard (token != nil) == replacing, seconds.isFinite, seconds >= 0,
              let granted = driver.acquire(seconds,display) else { return false }
        // Acquire first. Neither the original deadline nor its token changes
        // when macOS refuses an extension.
        if replacing { stop() }
        token = granted
        self.didEnd = didEnd
        center.addObserver(self, selector: #selector(interrupted(_:)), name: NSWorkspace.willSleepNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted(_:)),
                                               name: NSApplication.willTerminateNotification, object: nil)
        if seconds > 0 {
            let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in self?.interrupt() }
            RunLoop.main.add(timer, forMode: .common)
            timeout = timer
        }
        return true
    }

    @objc private func interrupted(_ notification: Notification) { interrupt() }

    private func interrupt() {
        let notify = didEnd
        stop()
        notify?()
    }

    func stop() {
        guard let granted = token else { return }
        token = nil
        timeout?.invalidate()
        timeout = nil
        didEnd = nil
        center.removeObserver(self, name: NSWorkspace.willSleepNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: NSApplication.willTerminateNotification, object: nil)
        driver.release(granted)
    }

    deinit { stop() }
}

final class MeterWake: ObservableObject {
    @Published private(set) var end: Date?
    @Published private(set) var instant = Date()
    @Published var failure = false
    private(set) var total: TimeInterval = 0

    private let lease: IdleSleepLease
    private let now: () -> Date
    private var clients = Set<UUID>()
    private var visible = Set<UUID>()
    private var mode: Bool?
    private var pulse: Timer?

    init(lease: IdleSleepLease = IdleSleepLease(), now: @escaping () -> Date = Date.init) {
        self.lease = lease
        self.now = now
    }

    static func minutes(_ text: String?) -> Int? {
        guard let text, let value = Int(text.trimmingCharacters(in:.whitespacesAndNewlines)),
              (1...720).contains(value) else { return nil }
        return value
    }

    var remaining: String {
        let seconds = Int(ceil(min(720*60,max(0,end?.timeIntervalSince(instant) ?? 0))))
        let minutes = seconds / 60
        if minutes >= 60 {
            return String(format:"%d:%02d:%02d",minutes/60,minutes%60,seconds%60)
        }
        return String(format:"%02d:%02d",minutes,seconds%60)
    }

    var fraction: Double {
        guard let end, total > 0 else { return 0 }
        return min(1,max(0,end.timeIntervalSince(instant)/total))
    }

    func attach(_ id: UUID, live: Bool, example: Bool, preview: Bool) {
        guard !preview else { return }
        clients.insert(id)
        if mode != live {
            stop()
            mode = live
            if !live && example { begin(minutes: MeterExamples.focusMinutes, live: false, sample: true) }
        }
    }

    func setVisible(_ id: UUID, _ showing: Bool) {
        guard clients.contains(id) else { return }
        if showing { visible.insert(id) } else { visible.remove(id) }
        schedule()
    }

    func detach(_ id: UUID) {
        setVisible(id,false)
        clients.remove(id)
        if clients.isEmpty { stop(); mode = nil }
    }

    func begin(minutes: Int, live: Bool, sample: Bool = false) {
        guard !clients.isEmpty, mode == live, end == nil, (1...720).contains(minutes) else { return }
        failure = false
        let duration = TimeInterval(60 * minutes)
        if live {
            guard lease.request(seconds: duration, display: false, didEnd: { [weak self] in self?.stop() })
            else { failure = true; return }
        }
        total = sample ? 3600 : duration
        instant = now()
        end = instant.addingTimeInterval(duration)
        schedule()
    }

    var extraMinutes: Int {
        guard end != nil, mode == true else { return 0 }
        return min(15,max(0,720-Int(total/60)))
    }

    func extend(by minutes: Int) {
        guard minutes > 0, minutes == extraMinutes, let oldEnd = end else { return }
        let current = now()
        guard oldEnd > current else { stop(); return }
        let extra = TimeInterval(minutes * 60)
        let nextEnd = oldEnd.addingTimeInterval(extra)
        guard lease.request(seconds: nextEnd.timeIntervalSince(current), display: false, replacing: true,
                            didEnd: { [weak self] in self?.stop() })
        else { failure = true; return }
        failure = false
        total += extra
        instant = current
        end = nextEnd
    }

    private func schedule() {
        guard end != nil, !visible.isEmpty else {
            pulse?.invalidate()
            pulse = nil
            return
        }
        guard self.pulse == nil else { return }
        refresh()
        guard end != nil else { return }
        let pulse = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
        pulse.tolerance = 0.1
        RunLoop.main.add(pulse, forMode: .common)
        self.pulse = pulse
    }

    func refresh() {
        guard let end else { return }
        let current = now()
        if current >= end { stop() } else { instant = current }
    }

    func stop() {
        pulse?.invalidate()
        pulse = nil
        lease.stop()
        total = 0
        end = nil
    }

    deinit { pulse?.invalidate(); lease.stop() }
}

/// Shared controls keep the two independent power requests visually related.
struct SleepControlColors {
    let dark: Bool
    init(_ scheme: ColorScheme) { dark = scheme == .dark }
    var ink: Color { .rgb(dark ? CardLook.text : 0x151920) }
    var detail: Color { .rgb(dark ? CardLook.quiet : 0x505969) }
    var accent: Color { .rgb(dark ? CardLook.accent : 0x096b58) }
    var selected: Color { dark ? .rgb(CardLook.onAccent) : .white }
    var plate: Color { .rgb(dark ? CardLook.raised : 0xe3e7ed) }
    /// A plate under the pointer.
    var raised: Color { .rgb(dark ? CardLook.active : 0xd6dce5) }
    var track: Color { .rgb(dark ? CardLook.track : 0xe3e7ed) }
    var error: Color { .rgb(dark ? CardLook.critical : 0xa52524) }
}

struct SleepControlAction: View {
    let active: Bool
    var retry = false
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    @State private var hover = false
    @FocusState private var focused: Bool
    /// The mark for the keyboard. A click takes the focus too, but needs no mark.
    @State private var ring = false

    var body: some View {
        let colors = SleepControlColors(scheme), shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let title = active ? orbitText("Durdur","Stop") :
                     retry ? orbitText("Tekrar dene","Retry") : orbitText("Başlat","Start")
        let label = Text(title).cardText(.label, active ? colors.ink : colors.selected)
            .frame(maxWidth: .infinity).frame(height: 36)
            .background(active ? (hover ? colors.raised : colors.plate) : colors.accent, in: shape)
            .overlay(shape.strokeBorder(ring ? colors.ink : .clear, lineWidth: 2))
            .contentShape(shape)
            .brightness(hover && !active ? (colors.dark ? 0.05 : -0.05) : 0)
            .animation(CardLook.motion(.press, reduced: reduced), value: hover)
            .animation(CardLook.motion(.change, reduced: reduced), value: active)
        if enabled {
            Button(action: action) { label }
                .buttonStyle(CardPress()).focused($focused).focusEffectDisabled().onHover { hover = $0 }
                .keyboardMark($ring, focused: focused)
                .accessibilityLabel(title).help(title)
        } else {
            label
        }
    }
}

/// Three wisps over the cup. They rise only while this Mac is really kept awake, and Core Animation moves them alone.
struct CupSteam: NSViewRepresentable {
    /// Seconds from the coffee to the end of its way.
    static let period = 4.2
    func makeNSView(context: Context) -> CupSteamStage { CupSteamStage(frame: .zero) }
    func updateNSView(_ view: CupSteamStage, context: Context) {}
}

@MainActor final class CupSteamStage: LayerStage {
    private var room = CGSize.zero
    override func layout() {
        super.layout()
        if room != bounds.size { rebuild() }
    }
    override func compose() {
        guard let stage = layer, bounds.width > 0, bounds.height > 0 else { return }
        room = bounds.size
        stage.sublayers = nil
        let size = CGSize(width: room.width * 0.14, height: room.height * 0.72), wisp = Self.picture(size, fineness, Self.bend(size))
        for place in 0..<3 {
            let layer = CALayer(), began = -CupSteam.period * Double(place) / 3
            let x = room.width * [0.24, 0.45, 0.63][place], low = room.height - size.height * 0.45, rise = room.height * 0.26
            layer.contents = wisp
            layer.bounds = CGRect(origin: .zero, size: size)
            layer.position = CGPoint(x: x, y: low)
            EndlessMotion.play(layer, "position.y", every: CupSteam.period, began: began, frames: Cadence.sky, steps: 1) { low - rise * CGFloat($0) }
            EndlessMotion.play(layer, "position.x", every: CupSteam.period, began: began, frames: Cadence.sky, steps: 12) { x + 1.4 * CGFloat(sin(2 * Double.pi * $0)) }
            EndlessMotion.play(layer, "opacity", every: CupSteam.period, began: began, frames: Cadence.sky, steps: 12) { Float(0.9 * sin(Double.pi * $0)) }
            stage.addSublayer(layer)
        }
    }
    /// One bend that is clear at both ends.
    private static func bend(_ size: CGSize) -> (CGContext) -> Void {
        { context in
            let middle = size.width / 2, path = CGMutablePath()
            path.move(to: CGPoint(x: middle, y: size.height))
            path.addCurve(to: CGPoint(x: middle, y: 0), control1: CGPoint(x: size.width * 1.1, y: size.height * 0.66),
                          control2: CGPoint(x: -size.width * 0.1, y: size.height * 0.34))
            context.addPath(path)
            context.setLineWidth(size.width * 0.24)
            context.setLineCap(.round)
            context.replacePathWithStrokedPath()
            context.clip()
            let white = [0, 0.75, 0.6, 0].map { CGColor(srgbRed: 1, green: 0.96, blue: 0.9, alpha: $0) }
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let fade = CGGradient(colorsSpace: space, colors: white as CFArray, locations: [0, 0.35, 0.65, 1]) else { return }
            context.drawLinearGradient(fade, start: CGPoint(x: 0, y: size.height), end: .zero, options: [])
        }
    }
}

struct MeterCoffee: View {
    @ObservedObject var tile: Tile
    var live: Bool
    @ObservedObject private var wake: MeterWake
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var client = UUID()
    @State private var visible = false
    @State private var duration = false
    @State private var over = false
    @State private var confirm = false
    @State private var entry = ""
    @State private var proposedMinutes = 30
    private var minutes: Int { MeterWake.minutes(tile.options["coffeeMinutes"]) ?? 30 }
    private var active: Bool { wake.end != nil }
    private var colors: SleepControlColors { SleepControlColors(scheme) }
    /// The steam belongs to the cup only while the Mac is kept awake.
    static let steaming = picture(steam: true)
    static let cup = picture(steam: false)
    private static func picture(steam: Bool) -> NSImage? {
        let lines = drawing.split(separator: "\n").filter { steam || !$0.contains("stroke=\"url(#spark)\"") }
        return NSImage(data: Data(lines.joined(separator: "\n").utf8))
    }
    private static let drawing = #"""
<svg xmlns="http://www.w3.org/2000/svg" width="72" height="72" viewBox="0 0 144 144" fill="none" role="img" aria-label="Latte">
 <defs>
  <linearGradient id="china" x1="21" y1="75" x2="106" y2="64" gradientUnits="userSpaceOnUse">
   <stop stop-color="#0D5166"/><stop offset=".18" stop-color="#28AABE"/><stop offset=".41" stop-color="#A6FAE9"/><stop offset=".61" stop-color="#54D7D5"/><stop offset=".84" stop-color="#147794"/><stop offset="1" stop-color="#073752"/>
  </linearGradient>
  <linearGradient id="saucer" x1="7" y1="109" x2="128" y2="115" gradientUnits="userSpaceOnUse">
   <stop stop-color="#22425B"/><stop offset=".26" stop-color="#6CEAE6"/><stop offset=".6" stop-color="#0C768F"/><stop offset="1" stop-color="#092640"/>
  </linearGradient>
  <linearGradient id="lip" x1="33" y1="51" x2="97" y2="81" gradientUnits="userSpaceOnUse">
   <stop stop-color="#BEFEFE"/><stop offset=".43" stop-color="#FBFFFD"/><stop offset=".9" stop-color="#8AF4F5"/>
  </linearGradient>
  <linearGradient id="handle" x1="110" y1="56" x2="118" y2="91" gradientUnits="userSpaceOnUse">
   <stop stop-color="#B9FFED"/><stop offset=".38" stop-color="#45CADF"/><stop offset=".83" stop-color="#0B5874"/><stop offset="1" stop-color="#68D1C8"/>
  </linearGradient>
  <radialGradient id="coffee" cx=".5" cy=".5" r=".5">
   <stop stop-color="#EBB075"/><stop offset=".68" stop-color="#DE8541"/><stop offset=".93" stop-color="#97471D"/><stop offset="1" stop-color="#622A14"/>
  </radialGradient>
  <radialGradient id="pool" cx=".46" cy=".46" r=".62">
   <stop offset=".44" stop-color="#04384D"/><stop offset=".65" stop-color="#127B93"/><stop offset=".9" stop-color="#53CED5"/><stop offset="1" stop-color="#9FEFE8"/>
  </radialGradient>
  <radialGradient id="shadow">
   <stop stop-color="#001323" stop-opacity=".8"/><stop offset="1" stop-color="#001323" stop-opacity="0"/>
  </radialGradient>
  <linearGradient id="spark" x1="0" y1="46" x2="0" y2="0" gradientUnits="userSpaceOnUse">
   <stop stop-color="#FFF6DC" stop-opacity="0"/><stop offset=".32" stop-color="#FCEAC6"/><stop offset=".77" stop-color="#D5F6FE" stop-opacity=".75"/><stop offset="1" stop-color="#A9E2EF" stop-opacity="0"/>
  </linearGradient>
  <linearGradient id="glaze" x1="67" y1="65" x2="67" y2="121" gradientUnits="userSpaceOnUse">
   <stop stop-color="#F0FFFF" stop-opacity=".33"/><stop offset=".36" stop-color="#14A6CD" stop-opacity=".05"/><stop offset="1" stop-color="#021D39" stop-opacity=".68"/>
  </linearGradient>
 </defs>
 <ellipse cx="69" cy="117" rx="68" ry="22" fill="url(#shadow)"/>
 <path d="M5 102c2 40 117 40 124 0Z" fill="url(#saucer)"/>
 <ellipse cx="67" cy="102" rx="62" ry="22" fill="url(#pool)" stroke="#8CEAEA" stroke-width="1.3"/>
 <ellipse cx="66" cy="104" rx="49" ry="15" fill="url(#shadow)"/>
 <path d="M11 98c8-10 34-12 52-13M22 115c7 3 21 6 34 6" stroke="#D2FFFF" stroke-linecap="round" stroke-width="1.3"/>
 <path d="M104 66c35-21 42 17 5 26l-12 3" stroke="#062639" stroke-width="12"/>
 <path d="M104 64c35-21 42 17 5 26l-12 3" stroke="url(#handle)" stroke-width="10"/>
 <path d="M111 59c14-7 25-4 24 9" stroke="#E3FFFF" stroke-linecap="round" stroke-width="1.6"/>
 <path id="bowl" d="M17 56c1 30 9 43 28 53 8 5 35 6 46-1 17-11 22-29 23-52Z" fill="url(#china)"/>
 <path d="M17 56c1 30 9 43 28 53 8 5 35 6 46-1 17-11 22-29 23-52Z" fill="url(#glaze)"/>
 <path d="M31 71c2 13 6 20 15 27-5-9-7-16-7-25Z" fill="#F4FFFF" opacity=".45"/>
 <path d="M23 68c4 20 10 26 14 29" stroke="#87E8F2" stroke-width="1.2" stroke-linecap="round" opacity=".68"/>
 <ellipse cx="65.5" cy="56" rx="49" ry="18" fill="url(#lip)"/>
 <ellipse cx="65.5" cy="56.5" rx="44.7" ry="15.3" fill="#8A4828"/>
 <ellipse cx="65.5" cy="57.5" rx="43.5" ry="13.9" fill="url(#coffee)"/>
 <path d="M26 55c7-10 38-13 66-7M31 63c14 7 54 7 67-1" stroke="#FFD796" stroke-width="1.7" stroke-linecap="round" opacity=".86"/>
 <path d="M65 66C55 62 36 60 38 54c1-2 11-5 15-4-17 4-6 8 9 11-10-4-15-9-4-10 5-.7 7 2 7 2s4-4 12-2c7 2 1 6-9 10 13-3 22-7 10-11 24 4 10 10-13 16Z" fill="#FFF2C6"/>
 <path d="M39 41c9-11-12-13 1-28M64 45C81 26 43 25 71 3M87 38c12-13-7-13 3-24" stroke="url(#spark)" stroke-width="4" stroke-linecap="round"/>
</svg>
"""#

    init(tile:Tile,live:Bool) {
        self.tile = tile
        self.live = live
        wake = tile.wakeSession
    }

    var body: some View {
        Arriving(ready: true) { run in
            HStack(spacing: 16) {
                cup
                VStack(alignment: .leading, spacing: 0) {
                    Text(wake.end.map { until($0) } ?? PanelID.caffeine.name).cardText(.label, colors.detail)
                        .contentTransition(.opacity).animation(CardLook.motion(.change, reduced: reduced), value: active)
                    timing(run).padding(.top, 6).popover(isPresented: $duration) { editor }
                    Spacer(minLength: 0)
                    actions
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.cardInset()
        }
        .inCardPoints(.wide)
        .allowsHitTesting(!tile.isPreview)
        .alert(orbitText("Mac uyanık tutulsun mu?","Keep your Mac awake?"),isPresented:$confirm) {
            Button(orbitText("Başlat","Start")) {
                guard live, !tile.isPreview else { return }
                wake.begin(minutes: proposedMinutes, live: true)
            }
            Button(orbitText("Vazgeç","Cancel"),role:.cancel) {}
        } message: {
            Text(orbitText("Mac \(proposedMinutes) dakika uyanık kalacak. Ekran yine uyuyabilir.",
                           "Your Mac will stay awake for \(proposedMinutes) \(proposedMinutes == 1 ? "minute" : "minutes"). The display may still sleep."))
        }
        .alert(active ? orbitText("Süre uzatılamadı","Couldn’t extend") :
                        orbitText("Başlatılamadı","Couldn’t start"),isPresented:$wake.failure) {
            if active {
                Button(orbitText("Tamam","OK"),role:.cancel) {}
            } else {
                Button(orbitText("Tekrar dene","Retry")) {
                    guard live, !tile.isPreview else { return }
                    proposedMinutes = minutes
                    confirm = true
                }
                Button(orbitText("Vazgeç","Cancel"),role:.cancel) {}
            }
        }
        .background { if !tile.isPreview { MeterVisibility(visible:$visible) } }
        .onChange(of:live,initial:true) { _, live in
            wake.attach(client,live:live,example:tile.options["coffeeMinutes"] == nil,preview:tile.isPreview)
            wake.setVisible(client,visible)
        }
        .onChange(of:visible) { _, value in wake.setVisible(client,value) }
        .onChange(of:wake.end) { _, _ in duration=false; confirm=false }
        .onChange(of:active,initial:true) { _, active in if !tile.isPreview { tile.motionAvailable = active } }
        .onDisappear { wake.detach(client) }
    }

    /// The ring shows what is left of the time and moves in steps that can be seen, not every second.
    nonisolated static func ring(_ fraction: Double) -> Double { (min(1, max(0, fraction)) * 120).rounded(.up) / 120 }

    private var cup: some View {
        let left = Self.ring(wake.fraction), still = reduced || tile.motionPaused, rises = active && visible && !still && !tile.isPreview
        return ZStack {
            GaugeRing(value: left, color: colors.accent, width: 3, track: colors.track)
                .animation(CardLook.travel(reduced: reduced), value: left)
            // With less motion, or with the motion of this card paused, the steam is painted, so the state is still to be seen.
            if let image = active && still ? Self.steaming : Self.cup {
                Image(nsImage: image).resizable().frame(width: 84, height: 84)
                    .overlay(alignment: .top) {
                        if rises { CupSteam().frame(width: 84, height: 30).transition(.opacity) }
                    }.animation(CardLook.motion(.change, reduced: reduced), value: rises)
            } else {
                Image(systemName: "cup.and.saucer.fill").font(.system(size: 44)).foregroundStyle(colors.detail)
            }
        }.frame(width: 120, height: 120).animation(CardLook.motion(.change, reduced: reduced), value: active).accessibilityHidden(true)
    }

    /// Minutes are enough until the last one. Then the seconds count.
    nonisolated static func parts(_ seconds: TimeInterval) -> (hours: Int, minutes: Int, seconds: Int?) {
        let whole = Int(min(720 * 60, max(0, seconds)).rounded(.up))
        if whole < 60 { return (0, 0, whole) }
        let minutes = Int((Double(whole) / 60).rounded(.up))
        return (minutes / 60, minutes % 60, nil)
    }

    private func clock(_ seconds: TimeInterval, _ run: Double) -> some View {
        let time = Self.parts(seconds), english = OrbitFormat.current.english, role: CardLook.Role = time.hours > 9 && time.minutes > 0 ? .figure : .hero
        func number(_ value: Int, _ unit: String) -> CardNumber {
            CardNumber(run: run, value: Double(value), unit: unit, role: role, color: colors.ink, quiet: colors.detail) { OrbitFormat.current.number($0) }
        }
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let seconds = time.seconds { number(seconds, english ? "s" : "sn") }
            else {
                if time.hours > 0 { number(time.hours, english ? "h" : "sa") }
                if time.hours == 0 || time.minutes > 0 { number(time.minutes, english ? "min" : "dk") }
            }
        }.frame(height: 44, alignment: .leading)
    }

    @ViewBuilder private func timing(_ run: Double) -> some View {
        if let end = wake.end {
            clock(end.timeIntervalSince(wake.instant), run)
                .accessibilityElement(children: .ignore).accessibilityLabel(orbitText("\(wake.remaining) kaldı", "\(wake.remaining) left"))
        } else {
            Button {
                guard !tile.isPreview else { return }
                entry = String(minutes)
                duration = true
            } label: {
                HStack(spacing: 8) {
                    clock(TimeInterval(minutes * 60), run)
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(over ? colors.ink : colors.detail).accessibilityHidden(true)
                }.contentShape(Rectangle())
            }
            .buttonStyle(CardPress()).onHover { over = $0 }.animation(CardLook.motion(.press, reduced: reduced), value: over)
            .accessibilityLabel(orbitText("Oturum süresi", "Session duration")).accessibilityValue(OrbitFormat.current.minutes(minutes))
            .help(orbitText("Oturum süresi", "Session duration"))
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if let end = wake.end, wake.extraMinutes > 0 {
                let amount = wake.extraMinutes, words = orbitText("\(amount) dk uzat", "Add \(amount) min")
                Button {
                    guard wake.end == end else { return }
                    wake.extend(by: amount)
                } label: {
                    Text("+" + OrbitFormat.current.minutes(amount)).cardText(.label, colors.ink).frame(maxWidth: .infinity).frame(height: 36)
                        .background(colors.plate, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                }.buttonStyle(CardPress()).accessibilityLabel(words).help(words).transition(.scale(scale: 0.96).combined(with: .opacity))
            }
            SleepControlAction(active: active) {
                guard !tile.isPreview else { return }
                if active { wake.stop() }
                else if live { proposedMinutes = minutes; confirm = true }
                else { wake.begin(minutes: minutes, live: false) }
            }
        }.animation(CardLook.motion(.change, reduced: reduced), value: active)
    }

    private func until(_ end: Date) -> String {
        let stamp = OrbitFormat.current.time(end)
        return orbitText("Bitiş \(stamp)", "Ends \(stamp)")
    }

    private var editor: some View {
        let valid=MeterWake.minutes(entry) != nil
        return VStack(alignment:.leading,spacing:12) {
            Text(orbitText("Oturum süresi","Session duration")).font(.headline)
            HStack {
                TextField("1–720",text:$entry).frame(width:72).onSubmit { save() }
                    .accessibilityLabel(orbitText("Dakika","Minutes"))
                Text(orbitText("dakika","minutes"))
            }
            if !valid {
                Text(orbitText("1–720 dakika gir","Enter 1–720 minutes")).foregroundStyle(colors.error)
            }
            HStack {
                ForEach([15,30,60,120],id:\.self) { m in Button("\(m)") { entry=String(m) } }
            }
            Button(orbitText("Kaydet","Save")) { save() }
                .buttonStyle(.borderedProminent).disabled(!valid)
        }.padding(16).buttonStyle(.bordered)
    }

    private func save() {
        guard !tile.isPreview, !active, let count=MeterWake.minutes(entry) else { return }
        tile.options["coffeeMinutes"] = String(count)
        duration = false
    }
}
