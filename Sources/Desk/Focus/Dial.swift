import SwiftUI
import Engine

/// One render signal per installed timer, driven by Desktop's existing tick.
/// It never owns a timer, and rendering does not publish layout changes on Tile.
final class TimerRenderClock: ObservableObject {
    @Published private(set) var date = Date.now
    private var runID:UUID?
    private var lastSecond:Double?
    private var phase:Countdown.Phase?
    func sample(_ timer:Countdown,at now:Date) {
        if case .ringing(let since) = timer.phase {
            if date >= since+0.85 && now >= since+0.85 { return }
        } else if !timer.running { return }
        let remaining = timer.remaining(at:now)
        let second = ceil(remaining)
        let delta = now.timeIntervalSince(date)
        // A counter that goes on after a pause has a new end. The old date would show too much time.
        if runID == timer.runID, phase == timer.phase, second == lastSecond, delta >= 0, delta < Self.rest(timer, remaining) { return }
        runID = timer.runID
        phase = timer.phase
        lastSecond = second
        date = now
    }
    /// How long nothing of a card with a counter changes that could be seen. In a long run the
    /// end of a ring moves less than a quarter of a point in a second, so the digits alone count.
    static func rest(_ timer:Countdown,_ remaining:Double) -> Double {
        if timer.running && timer.activeDuration >= 750 { return 1 }
        return remaining > 10 ? 0.4 : 0.12
    }
}

struct TimerFrames<Content:View>:View {
    let tile:Tile
    @ObservedObject private var clock:TimerRenderClock
    @Environment(\.accessibilityReduceMotion) private var reduce
    let content:(Date) -> Content
    init(tile:Tile,@ViewBuilder content:@escaping (Date) -> Content) {
        self.tile = tile
        self.clock = tile.timerFrame
        self.content = content
    }
    var body:some View {
        if tile.isPreview {
            content(clock.date)
        } else if tile.desktop == nil {
            TimelineView(.animation(minimumInterval:reduce ? 0.25 : 1/15,paused:!tile.timer.running && !tile.timer.ringing)) {
                content($0.date)
            }
        } else {
            content(clock.date)
        }
    }
}

struct Dial: View {
    @ObservedObject var tile: Tile

    var body: some View {
        // The display clock only supplies time. Focus, editing and hover must
        // belong to the mounted readout, even when the clock is replaced.
        TimerFrames(tile: tile) { now in
            DialReadout(tile: tile, now: now)
        }
    }
}

/// Coordinates on the sheet of a wide card, which the card shows larger by `WidgetSize.sheetZoom`. Everything ends
/// `inset` away from its edge. The targets keep a gap even at 75%, the smallest user zoom.
enum DialLayout {
    /// Points of the card in points of the sheet.
    static func sheet(_ points: CGFloat) -> CGFloat { points / WidgetSize.sheetZoom }
    static let inset = sheet(CardLook.inset), ring: CGFloat = 66
    static let control = sheet(36), corner = sheet(12)
    static let transport = CGRect(x: inset + 7, y: inset + 7, width: 52, height: 52)
    static let duration = CGRect(x: 94, y: 20, width: 108, height: 38)
    static let subtitle = CGRect(x: 94, y: 59, width: 108, height: 16)
    static let reset = CGRect(x: WidgetSize.sheetWidth - inset - control / 2 - 19, y: inset + ring / 2 - 19, width: 38, height: 38)
    static func preset(_ index: Int) -> CGRect {
        let gap = sheet(8), width = (WidgetSize.sheetWidth - 2 * inset - 4 * gap) / 5, height: CGFloat = 32
        let middle = WidgetSize.wide.sheet.height - inset - control / 2
        return CGRect(x: inset + CGFloat(index) * (width + gap), y: middle - height / 2, width: width, height: height)
    }
    /// What a key did is there at once. Only a click lets things travel.
    @MainActor static func glide(still: Bool) -> Animation? {
        let event = NSApp?.currentEvent?.type
        return event == .keyDown || event == .keyUp ? nil : CardLook.travel(reduced: still)
    }
}

private struct DialReadout: View {
    @ObservedObject var tile: Tile
    let now: Date
    @Environment(\.accessibilityReduceMotion) private var reduce
    @FocusState private var focused: Control?
    @State private var editing = false
    @State private var request: UUID?
    @State private var returnedByKeyboard = false
    @State private var over = false
    @Namespace private var plates
    private enum Control: Hashable { case duration, reset }
    private var timer: Countdown { tile.timer }
    private var accent: Color {
        if timer.ringing { return InkColor.hex(CardLook.caution) }
        if tile.accent == .blue { return InkColor.hex(CardLook.accent) }
        return tile.tint.mix(with: .white, by: 0.24)
    }
    private var quiet: Color { InkColor.hex(CardLook.quiet) }
    private var glide: Animation? { DialLayout.glide(still: reduce || tile.isPreview) }

    private func edit() {
        guard !tile.isPreview else { return }
        if timer.ringing { tile.acknowledge(); return }
        guard !editing else { return }
        returnedByKeyboard = focused == .duration
        request = UUID()
        editing = true
    }

    private func timeButton(_ run: Double) -> some View {
        let area = DialLayout.duration
        let label = tile.durationAction
        return Button(action: edit) {
            HStack(spacing: 5) {
                CounterFigure(run: run, seconds: timer.remaining(at: now), running: timer.running, still: reduce || tile.isPreview, zoom: WidgetSize.sheetZoom)
                ZStack {
                    Image(systemName: "pencil").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(over || focused == .duration ? InkColor.hex(CardLook.text) : quiet)
                        .opacity(timer.ringing ? 0 : 1)
                    // The place of the pencil is free as long as the alarm rings.
                    if timer.ringing { DoneCheck(tint: accent, still: reduce || tile.isPreview).frame(width: 11, height: 9) }
                }.frame(width: 11).accessibilityHidden(true)
            }
            .frame(width: area.width, height: area.height, alignment: .leading)
            .contentShape(Rectangle())
        }
        .onHover { over = $0 }
        .accessibilityLabel(label)
        .accessibilityValue(tile.durationValue(at: now))
        .accessibilityHint(tile.durationHintText)
        .help(tile.timer.ringing ? label : tile.durationHelp)
        .focused($focused, equals: .duration)
        .onKeyPress(.return) { edit(); return .handled }
        .popover(isPresented: $editing) {
            TimeSettingsPanel { TimerEditor(tile: tile) }
                .environment(\.requestedDuration, request)
                .onExitCommand { editing = false }
        }
        .onChange(of: editing) { _, open in
            if !open {
                request = nil
                if returnedByKeyboard { focused = .duration }
                returnedByKeyboard = false
            }
        }
        .position(x: area.midX, y: area.midY)
    }

    private var play: some View {
        DialPlay(running: timer.running, ringing: timer.ringing, tint: accent, still: reduce || tile.isPreview) { tile.toggleInstalledTimer() }
            .accessibilityLabel(tile.timerActionLabel).help(tile.timerActionLabel)
            .position(x: DialLayout.transport.midX, y: DialLayout.transport.midY)
    }

    private var reset: some View {
        DialReset(marked: focused == .reset) { if !tile.isPreview { tile.reset() } }
            .focused($focused, equals: .reset)
            .help(tile.resetDestination).accessibilityLabel(tile.resetDestination)
            // Off at once, it would drop the keyboard that has just pressed it.
            .disabled(timer.phase == .ready && focused != .reset)
            .opacity(timer.phase == .ready ? 0.42 : 1)
            .animation(CardLook.motion(.change, reduced: reduce), value: timer.phase == .ready)
            .position(x: DialLayout.reset.midX, y: DialLayout.reset.midY)
    }

    private var presets: some View {
        ForEach(Array(Countdown.presets.enumerated()), id: \.offset) { index, value in
            let area = DialLayout.preset(index)
            DialChip(title: String(value), selected: value * 60 == timer.activeDuration, width: area.width, plates: plates) {
                tile.choosePreset(value)
            }
            .accessibilityLabel(orbitText("\(value) dakika","\(value) minutes"))
            .help(orbitText("\(value) dakika seç","Choose \(value) minutes"))
            .disabled(tile.timerPresetsLocked)
            .position(x: area.midX, y: area.midY)
        }
    }

    var body: some View {
        Arriving(ready: true) { run in
            ZStack(alignment: .topLeading) {
                Group {
                    if tile.isPreview {
                        DialTrace(progress: timer.ringing ? 1 : timer.fraction(at: now), tint: accent)
                    } else {
                        DialRun(run: run, timer: timer, now: now, tint: accent, reduced: reduce)
                    }
                }
                .frame(width: DialLayout.ring, height: DialLayout.ring)
                .position(x: DialLayout.transport.midX, y: DialLayout.transport.midY)
                .allowsHitTesting(false).accessibilityHidden(true)
                timeButton(run)
                play
                Text(tile.timerSubtitle)
                    .font(.system(size: DialLayout.sheet(13), weight: .medium)).foregroundStyle(quiet)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(width: DialLayout.subtitle.width, height: DialLayout.subtitle.height, alignment: .leading)
                    .help(tile.timerSubtitle)
                    .position(x: DialLayout.subtitle.midX, y: DialLayout.subtitle.midY)
                reset
                // The plate of the chosen one travels to the next, and a key puts it there at once.
                ZStack(alignment: .topLeading) { presets }.animation(glide, value: timer.activeDuration)
            }
        }
        .frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
        .onChange(of: timer.ringing) { _, ringing in if ringing { editing = false } }
        .buttonStyle(CardPress()).animation(CardLook.motion(.press, reduced: reduce), value: over)
        .allowsHitTesting(!tile.isPreview).accessibilityHidden(tile.isPreview)
    }
}

/// The time of the counter. It counts up while the card arrives, later only the digits that differ roll on, and each of
/// the last ten seconds beats once.
struct CounterFigure: View, Animatable {
    /// Where the arrival of the card stands.
    var run: Double
    let seconds: Double
    let running: Bool
    let still: Bool
    /// How much larger the card shows its sheet.
    var zoom: CGFloat = 1
    var color = InkColor.hex(CardLook.text)
    @State private var way = CardNumber.Way()
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    private static func text(_ seconds: Double) -> String {
        let total = Int(ceil(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
    /// In points of the card. From a hundred minutes on a time has more digits than room for the large size.
    nonisolated static func size(_ text: String) -> CGFloat { text.count > 6 ? 29 : text.count > 5 ? 35 : 44 }

    var body: some View {
        let text = Self.text(seconds), size = Self.size(text) / zoom, beat = running ? SecondBeat.count(ceil(seconds)) : 0
        HStack(spacing: 0) {
            if run < 1 {
                Text(Self.text(seconds * CardArrival.share(run))).transition(.identity)
            } else {
                RollingDigits(text: text, height: size, down: way.falls(seconds), still: still).transition(.identity)
            }
        }
        .font(.system(size: size, weight: .medium)).tracking(size * CardLook.Role.hero.tracking / 44).monospacedDigit().lineLimit(1).fixedSize()
        .foregroundStyle(color)
        .modifier(SecondBeat(count: beat)).animation(beat > 0 ? CardLook.motion(.arrive, reduced: still) : nil, value: beat)
    }
}

/// The ring draws itself while the card arrives. Then its layers take over, until the time is up and it closes once.
struct DialRun: View, Animatable {
    var run: Double
    let timer: Countdown
    let now: Date
    let tint: Color
    let reduced: Bool
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    var body: some View {
        if timer.ringing {
            DialClose(tint: tint, still: reduced)
        } else if run < 1 {
            DialTrace(progress: timer.fraction(at: now), tint: tint, run: run)
        } else {
            DialLayers(timer: timer, now: now, tint: tint, reduced: reduced)
        }
    }
}
private struct DialClose: View {
    let tint: Color
    let still: Bool
    @State private var run = 0.0
    var body: some View {
        DialTrace(progress: 1, tint: tint, run: still ? 1 : run)
            .onAppear { withAnimation(.linear(duration: CardArrival.length)) { run = 1 } }
    }
}
/// A check that draws itself once, for a counter that came to its end.
struct DoneCheck: View {
    let tint: Color
    let still: Bool
    @State private var drawn = 0.0
    var body: some View {
        CheckMark().trim(from: 0, to: still ? 1 : drawn).stroke(tint, style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .onAppear { withAnimation(CardLook.motion(.arrive, reduced: false)?.delay(0.2)) { drawn = 1 } }
    }
}

/// The ring at one moment, for an example that stands still and for the moments in which its ticks grow.
struct DialTrace: View, Animatable {
    let progress: Double
    let tint: Color
    /// Where the arrival stands. The ticks come one after the other.
    var run = 1.0
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    var body: some View {
        Canvas { context, size in
            let radius = DialRing.radius(size.width), way = DialRing.way(size.width)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let fraction = min(1, max(0, progress))
            for i in 0..<DialRing.count {
                let share = CardArrival.share(run, i, of: DialRing.count)
                guard share > 0 else { continue }
                let angle = 2 * Double.pi * Double(i) / Double(DialRing.count) - Double.pi / 2
                func point(_ length: CGFloat) -> CGPoint {
                    CGPoint(x: center.x + cos(angle) * length, y: center.y + sin(angle) * length)
                }
                var tick = Path()
                tick.move(to: point(radius - DialRing.length(i) * CGFloat(share)))
                tick.addLine(to: point(radius))
                context.stroke(tick, with: .color(tint.opacity(DialRing.light(i, at: fraction))),
                               style: .init(lineWidth: DialRing.width(i), lineCap: .round))
            }
            if run >= 1 && fraction > 0 && fraction < 1 {
                let angle = 2 * Double.pi * fraction - Double.pi / 2
                let tip = CGPoint(x: center.x + cos(angle) * way, y: center.y + sin(angle) * way), side = DialRing.tip
                context.fill(Path(ellipseIn: CGRect(x: tip.x - side / 2, y: tip.y - side / 2, width: side, height: side)), with: .color(.white))
            }
        }
    }
}

/// The round button inside the ring. Play and pause are one shape that opens and closes.
struct DialPlay: View {
    let running: Bool
    let ringing: Bool
    let tint: Color
    let still: Bool
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: action) {
            ZStack {
                if ringing {
                    Image(systemName: "stop.fill").font(.system(size: 17, weight: .medium)).transition(.opacity)
                } else {
                    // The triangle stands a little to the right of its middle.
                    PlayMark(bars: running ? 1 : 0).frame(width: 15, height: 17).offset(x: running ? 0 : 1).transition(.opacity)
                }
            }
            .animation(DialLayout.glide(still: still), value: running).animation(CardLook.motion(.change, reduced: still), value: ringing)
            .foregroundStyle(tint)
            .frame(width: DialLayout.transport.width, height: DialLayout.transport.height)
            .background(InkColor.hex(over ? CardLook.active : CardLook.raised), in: Circle().inset(by: 4))
            .contentShape(Circle())
        }
        .buttonStyle(CardPress()).onHover { over = $0 }.animation(CardLook.motion(.press, reduced: still), value: over)
    }
}

struct DialReset: View {
    /// The keyboard is on it.
    let marked: Bool
    let action: () -> Void
    @State private var over = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(InkColor.hex(CardLook.text))
                .frame(width: DialLayout.control, height: DialLayout.control)
                .background(InkColor.hex(over || marked ? CardLook.active : CardLook.raised),
                            in: RoundedRectangle(cornerRadius: DialLayout.corner, style: .continuous))
                .frame(width: DialLayout.reset.width, height: DialLayout.reset.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(CardPress()).onHover { over = $0 }.animation(CardLook.motion(.press, reduced: reduce), value: over)
    }
}

/// One choice in the row at the bottom of the card. There is one plate, and it slides from the old choice to the new one.
struct DialChip: View {
    let title: String
    let selected: Bool
    let width: CGFloat
    let plates: Namespace.ID
    let action: () -> Void
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.isEnabled) private var enabled
    @FocusState private var focus: Bool
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: DialLayout.corner, style: .continuous) }
    var body: some View {
        let reached = (hover || focus) && enabled
        Button(action: action) {
            Text(title).font(.system(size: DialLayout.sheet(15), weight: .medium)).monospacedDigit().lineLimit(1)
                .foregroundStyle(InkColor.hex(selected || reached ? CardLook.text : CardLook.quiet))
                .frame(width: width, height: DialLayout.control)
                .background {
                    shape.fill(InkColor.hex(focus && enabled ? CardLook.active : CardLook.raised))
                    if selected { shape.fill(InkColor.hex(CardLook.active)).matchedGeometryEffect(id: "plate", in: plates) }
                }
                .frame(height: DialLayout.preset(0).height).contentShape(Rectangle())
        }
        .buttonStyle(CardPress()).onHover { hover = $0 }.focused($focus).opacity(enabled || selected ? 1 : 0.6)
        .animation(CardLook.motion(.press, reduced: reduce), value: hover)
        .animation(CardLook.motion(.change, reduced: reduce), value: enabled)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension Tile {
    var durationAction: String {
        if timer.ringing { return timerActionLabel }
        return timer.running || timer.paused
            ? orbitText("Sonraki süreyi düzenle", "Edit next duration")
            : orbitText("Süreyi düzenle", "Edit duration")
    }
    var durationHintText: String {
        if timer.ringing { return "" }
        return timer.running || timer.paused
            ? orbitText("Yeni süre sıfırlama veya bitişten sonra uygulanır.", "The new duration applies after reset or completion.")
            : orbitText("Süreyi ve alarmı ayarla.", "Set the duration and alarm.")
    }
    var durationHelp: String { timer.running || timer.paused ? durationHintText : durationAction }
    func durationValue(at now: Date) -> String {
        let value = timer.display(at: now)
        guard !label.isEmpty && !timer.ringing else { return value }
        return value + " · " + label + " · " + InkTimerCaption.duration(timer.activeDuration)
    }
    var resetDestination: String {
        let value = InkTimerCaption.duration(timer.duration)
        return orbitText("Sıfırla · \(value)", "Reset to \(value)")
    }
}

extension Tile {
    var timerSubtitle:String {
        if timer.ringing { return orbitText("Sustur","Silence") }
        if !label.isEmpty { return label }
        let seconds = timer.activeDuration
        let duration = seconds % 60 == 0 ? OrbitFormat.current.minutes(seconds/60) : DurationText.display(seconds)
        return orbitText("Toplam ","of ") + duration
    }

    var timerActionLabel:String {
        if timer.ringing { return orbitText("Alarmı durdur","Stop alarm") }
        if timer.running { return orbitText("Duraklat","Pause") }
        if timer.paused { return orbitText("Devam et","Resume") }
        return orbitText("Başlat","Start")
    }

    func toggleInstalledTimer() {
        guard !isPreview else { return }
        toggle()
    }

    var timerPresetsLocked:Bool { timer.running || timer.paused || timer.ringing }

    func choosePreset(_ m: Int) {
        guard !isStudyMode, !timerPresetsLocked else { return }
        reset()
        timer.configure(minutes:m)
    }
}
