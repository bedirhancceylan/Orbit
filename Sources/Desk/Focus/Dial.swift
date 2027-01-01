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

private struct Feedback: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.62 : 1)
            .animation(reduce ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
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

/// Coordinates on the sheet of a wide card. The targets keep a gap even at
/// 75%, the smallest user zoom.
enum DialLayout {
    static let duration = CGRect(x: 86, y: 15, width: 113, height: 38)
    static let subtitle = CGRect(x: 86, y: 53, width: 113, height: 20)
    static let transport = CGRect(x: 20, y: 20, width: 52, height: 52)
    static let reset = CGRect(x: 201, y: 27, width: 38, height: 38)
    static func preset(_ index: Int) -> CGRect {
        CGRect(x: 11 + CGFloat(index) * 47, y: 83, width: 42, height: 38)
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
    @State private var hovering = false
    private enum Control: Hashable { case duration, reset }
    private var timer: Countdown { tile.timer }
    private var accent: Color {
        if timer.ringing { return .rgb(0xFFBA76) }
        if tile.accent == .blue { return .rgb(0x7DF1D5) }
        return tile.tint.mix(with: .white, by: 0.24)
    }

    private func edit() {
        guard !tile.isPreview else { return }
        if timer.ringing { tile.acknowledge(); return }
        guard !editing else { return }
        returnedByKeyboard = focused == .duration
        request = UUID()
        editing = true
    }

    private var timeButton: some View {
        let area = DialLayout.duration
        let display = timer.display(at: now)
        let label = tile.durationAction
        return Button(action: edit) {
            HStack(spacing: 5) {
                Text(display).monospacedDigit()
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.60)
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(accent)
                    .opacity(timer.ringing ? 0 : 1)
                    .fixedSize().accessibilityHidden(true)
            }
            .frame(width: area.width, height: area.height, alignment: .leading)
            .contentShape(Rectangle())
        }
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
        let area = DialLayout.transport
        let icon = timer.ringing ? "stop.fill" : timer.running ? "pause.fill" : "play.fill"
        return Button { tile.toggleInstalledTimer() } label: {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .offset(x: !timer.running && !timer.ringing ? 1 : 0)
                .foregroundStyle(accent)
                .frame(width: area.width, height: area.height)
                .background(accent.opacity(0.12), in: Circle().inset(by: 2))
                .contentShape(Circle())
        }
        .accessibilityLabel(tile.timerActionLabel).help(tile.timerActionLabel)
        .position(x: area.midX, y: area.midY)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Group {
                if tile.isPreview {
                    DialTrace(progress: timer.ringing ? 1 : timer.fraction(at: now), tint: accent)
                } else {
                    DialLayers(timer: timer, now: now, tint: accent, reduced: reduce)
                }
            }
            .frame(width: 66, height: 66)
            .position(x: DialLayout.transport.midX, y: DialLayout.transport.midY)
            .allowsHitTesting(false).accessibilityHidden(true)
            timeButton
            play
            Text(tile.timerSubtitle)
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.80))
                .lineLimit(1).truncationMode(.tail)
                .frame(width: DialLayout.subtitle.width, height: DialLayout.subtitle.height, alignment: .leading)
                .help(tile.timerSubtitle)
                .position(x: DialLayout.subtitle.midX, y: DialLayout.subtitle.midY)
            Button { if !tile.isPreview { tile.reset() } } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: DialLayout.reset.width, height: DialLayout.reset.height)
                    .background(.white.opacity(hovering || focused == .reset ? 0.16 : 0.075),
                                in: Circle().inset(by: 3))
                    .contentShape(Circle())
            }
            .focused($focused, equals: .reset)
            .help(tile.resetDestination).accessibilityLabel(tile.resetDestination)
            // Off at once, it would drop the keyboard that has just pressed it.
            .disabled(timer.phase == .ready && focused != .reset)
            .opacity(timer.phase == .ready ? 0.42 : 1)
            .onHover { hovering = $0 }
            .animation(reduce ? nil : .easeOut(duration: 0.14), value: hovering)
            .position(x: DialLayout.reset.midX, y: DialLayout.reset.midY)
            ForEach(Array(Countdown.presets.enumerated()), id: \.offset) { index, value in
                let area = DialLayout.preset(index)
                PresetChip(value: value, selected: value * 60 == timer.activeDuration, tint: accent) {
                    tile.choosePreset(value)
                }
                .disabled(tile.timerPresetsLocked)
                .position(x: area.midX, y: area.midY)
            }
        }
        .frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
        .onChange(of: timer.ringing) { _, ringing in if ringing { editing = false } }
        .buttonStyle(Feedback())
        .allowsHitTesting(!tile.isPreview).accessibilityHidden(tile.isPreview)
    }
}

/// The ring at one moment, for an example that stands still.
struct DialTrace: View {
    let progress: Double
    let tint: Color
    var body: some View {
        Canvas { context, size in
            let radius = DialRing.radius(size.width), way = DialRing.way(size.width)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let fraction = min(1, max(0, progress))
            for i in 0..<DialRing.count {
                let angle = 2 * Double.pi * Double(i) / Double(DialRing.count) - Double.pi / 2
                func point(_ length: CGFloat) -> CGPoint {
                    CGPoint(x: center.x + cos(angle) * length, y: center.y + sin(angle) * length)
                }
                var tick = Path()
                tick.move(to: point(radius - DialRing.length(i)))
                tick.addLine(to: point(radius))
                context.stroke(tick, with: .color(tint.opacity(DialRing.light(i, at: fraction))),
                               style: .init(lineWidth: DialRing.width(i), lineCap: .round))
            }
            if fraction > 0 && fraction < 1 {
                let angle = 2 * Double.pi * fraction - Double.pi / 2
                let tip = CGPoint(x: center.x + cos(angle) * way, y: center.y + sin(angle) * way), side = DialRing.tip
                context.fill(Path(ellipseIn: CGRect(x: tip.x - side / 2, y: tip.y - side / 2, width: side, height: side)), with: .color(.white))
            }
        }
    }
}

private struct PresetChip: View {
    let value: Int
    let selected: Bool
    let tint: Color
    var action: () -> Void
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @FocusState private var focus: Bool
    var body: some View {
        Button(action: action) {
            Text(String(value)).font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(selected ? Color.rgb(0x081412) : Metrics.white)
                .frame(width: 42, height: 28)
                .background(selected ? tint : .white.opacity(hover || focus ? 0.18 : 0.10), in: Capsule())
                .frame(height: 38).contentShape(Rectangle())
        }
        .onHover { hover = $0 }.focused($focus)
        .animation(reduce ? nil : .easeOut(duration: 0.14), value: hover)
        .animation(reduce ? nil : .easeOut(duration: 0.17), value: selected)
        .accessibilityLabel(orbitText("\(value) dakika","\(value) minutes"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(orbitText("\(value) dakika seç","Choose \(value) minutes"))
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
