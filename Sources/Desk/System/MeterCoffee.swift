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
    var ink: Color { .rgb(dark ? 0xf7f9fc : 0x151920) }
    var detail: Color { .rgb(dark ? 0xbbc2cf : 0x505969) }
    var accent: Color { .rgb(dark ? 0x91f5d2 : 0x096b58) }
    var selected: Color { dark ? .rgb(0x0d211c) : .white }
    var plate: Color { .rgb(dark ? 0x21252c : 0xe3e7ed) }
    var error: Color { .rgb(dark ? 0xffac9a : 0xa52524) }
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
        let colors = SleepControlColors(scheme)
        let title = active ? orbitText("Durdur","Stop") :
                     retry ? orbitText("Tekrar dene","Retry") : orbitText("Başlat","Start")
        let label = HStack(spacing: 7) {
            Image(systemName:active ? "stop.fill" : "play.fill")
                .font(.system(size:10,weight:.bold)).accessibilityHidden(true)
                .foregroundStyle(active ? colors.accent : colors.selected)
            Text(title).font(.system(size:13,weight:.semibold)).lineLimit(1)
                .foregroundStyle(active ? colors.ink : colors.selected)
        }
        .frame(maxWidth:.infinity).frame(height:32)
        .background(active ? colors.plate : colors.accent,in:Capsule())
        .overlay(Capsule().strokeBorder(ring ? colors.ink : .clear,lineWidth:2))
        .contentShape(Capsule())
        .brightness(hover ? (colors.dark ? 0.07 : -0.05) : 0)
        .animation(reduced ? nil : .easeOut(duration:0.13),value:hover)
        if enabled {
            Button(action: action) { label }
                .buttonStyle(ClockPressure()).focused($focused).focusEffectDisabled().onHover { hover = $0 }
                .onChange(of:focused) { _,now in ring = now && NSApp?.currentEvent?.type == .keyDown }
                .accessibilityLabel(title).help(title)
        } else {
            label
        }
    }
}

struct MeterCoffee: View {
    @ObservedObject var tile: Tile
    var live: Bool
    @ObservedObject private var wake: MeterWake
    @Environment(\.colorScheme) private var scheme
    @State private var client = UUID()
    @State private var visible = false
    @State private var duration = false
    @State private var offer = false
    @State private var confirm = false
    @State private var entry = ""
    @State private var proposedMinutes = 30
    private var minutes: Int { MeterWake.minutes(tile.options["coffeeMinutes"]) ?? 30 }
    private var active: Bool { wake.end != nil }
    private var colors: SleepControlColors { SleepControlColors(scheme) }
    static let cup = NSImage(data:Data(#"""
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
"""#.utf8))

    init(tile:Tile,live:Bool) {
        self.tile = tile
        self.live = live
        wake = tile.wakeSession
    }

    var body: some View {
        Group {
            if offer, let end=wake.end, wake.extraMinutes > 0 {
                extensionMenu(end,amount:wake.extraMinutes)
            } else {
                standard
            }
        }
        .frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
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
        .onChange(of:wake.end) { _, _ in duration=false; confirm=false; offer=false }
        .onDisappear { wake.detach(client) }
    }

    private var standard: some View {
        HStack(spacing:6) {
            ZStack {
                if active {
                    GaugeRing(value:wake.fraction,color:colors.accent,width:2.5,track:colors.ink.opacity(0.10))
                        .frame(width:91,height:91)
                        .readingChange(wake.fraction)
                }
                if let image=Self.cup {
                    Image(nsImage:image).resizable().frame(width:72,height:72)
                } else {
                    Image(systemName:"cup.and.saucer.fill").font(.system(size:38)).foregroundStyle(colors.accent)
                }
            }.frame(width:94,height:94).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:4) {
                timing.popover(isPresented:$duration) { editor }
                SleepControlAction(active: active) {
                    guard !tile.isPreview else { return }
                    if active { wake.stop() }
                    else if live { proposedMinutes = minutes; confirm = true }
                    else { wake.begin(minutes: minutes, live: false) }
                }.padding(.top,3)
            }.frame(width:129)
        }
        .padding(.leading,8).padding(.trailing,15)
    }

    private func minuteText(_ count: Int) -> String { OrbitFormat.current.minutes(count) }
    private var chevron: some View {
        Image(systemName:"chevron.down").font(.system(size:10,weight:.bold))
            .foregroundStyle(colors.detail).accessibilityHidden(true)
    }
    @ViewBuilder private var timing: some View {
        if let end=wake.end {
            if wake.extraMinutes > 0 {
                Button { offer=true } label: {
                    HStack(spacing:5) {
                        remaining
                        chevron
                    }.frame(height:25).contentShape(Rectangle())
                }.buttonStyle(.plain)
                .accessibilityLabel(orbitText("\(wake.remaining) kaldı","\(wake.remaining) left"))
                .accessibilityHint(extendText(wake.extraMinutes))
                .help(extendText(wake.extraMinutes))
            } else {
                remaining.frame(height:25)
            }
            Text(until(end)).font(.system(size:14,weight:.medium)).foregroundStyle(colors.detail)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.85).frame(height:24)
        } else {
            Text(PanelID.caffeine.name).font(.system(size:16,weight:.semibold))
                .foregroundStyle(colors.ink).lineLimit(1).minimumScaleFactor(0.85).frame(height:21)
            Button {
                guard !tile.isPreview else { return }
                entry = String(minutes)
                duration = true
            } label: {
                HStack(spacing:6) {
                    Text(minuteText(minutes)).font(.system(size:14,weight:.semibold)).monospacedDigit()
                        .readingChange(minutes, numbers: true)
                        .foregroundStyle(colors.ink)
                    chevron
                }.padding(.horizontal,9).frame(height:24)
                    .background(colors.plate,in:RoundedRectangle(cornerRadius:9,style:.continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(orbitText("Oturum süresi","Session duration"))
            .accessibilityValue(minuteText(minutes))
            .help(orbitText("Oturum süresi","Session duration"))
        }
    }

    private func extendText(_ value:Int) -> String { orbitText("\(value) dk uzat","Add \(value) min") }

    private func until(_ end: Date) -> String {
        let stamp = OrbitFormat.current.time(end)
        return orbitText("Bitiş \(stamp)","Ends \(stamp)")
    }

    private var remaining: some View {
        HStack(alignment:.firstTextBaseline,spacing:5) {
            Text(wake.remaining).font(.system(size:wake.remaining.count > 5 ? 17 : 21,weight:.semibold))
                .monospacedDigit().tracking(-0.35).layoutPriority(1)
            Text(orbitText("kaldı","left")).font(.system(size:13,weight:.medium))
        }.lineLimit(1).minimumScaleFactor(0.80).foregroundStyle(colors.ink)
    }

    private func extensionMenu(_ end:Date,amount:Int) -> some View {
        VStack(alignment:.leading,spacing:7) {
            Text(PanelID.caffeine.name).font(.system(size:16,weight:.semibold)).foregroundStyle(colors.ink)
            Button { offer=false } label: {
                HStack(spacing:5) {
                    remaining
                    Spacer(minLength:0)
                    Text(until(end)).monospacedDigit().font(.system(size:13,weight:.medium))
                        .lineLimit(1).minimumScaleFactor(0.83).foregroundStyle(colors.detail)
                }.frame(height:25).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint(orbitText("Karta dön","Back to card"))
            HStack(spacing:5) {
                Button {
                    offer=false
                    guard wake.end == end else { return }
                    wake.extend(by:amount)
                } label: {
                    Text(extendText(amount)).font(.system(size:13,weight:.semibold))
                        .lineLimit(1).minimumScaleFactor(0.9).foregroundStyle(colors.selected)
                        .frame(maxWidth:.infinity).frame(height:32)
                        .background(colors.accent,in:Capsule()).contentShape(Capsule())
                }.buttonStyle(.plain)
                SleepControlAction(active:true) { wake.stop() }.frame(width:100)
            }
        }.frame(width:222)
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
                Text(orbitText("1–720 dakika gir.","Enter 1–720 minutes.")).foregroundStyle(colors.error)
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
