import SwiftUI
import Engine

/// One render signal per installed timer, driven by Desktop's existing tick.
/// It never owns a timer, and rendering does not publish layout changes on Tile.
final class TimerRenderClock: ObservableObject {
    @Published private(set) var date = Date.now
    private var runID:UUID?
    private var lastSecond:Double?
    func sample(_ timer:Countdown,at now:Date) {
        if case .ringing(let since) = timer.phase {
            if date >= since+0.85 && now >= since+0.85 { return }
        } else if !timer.running { return }
        let remaining = timer.remaining(at:now)
        let second = ceil(remaining)
        let delta = now.timeIntervalSince(date)
        if runID == timer.runID, second == lastSecond, delta >= 0,
           delta < (remaining > 10 ? 0.4 : 0.12) { return }
        runID = timer.runID
        lastSecond = second
        date = now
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

/// Unscaled panel coordinates. The two compact targets retain a gap even at
/// 75%, the smallest user zoom, without scaling down the AppKit focus ring.
struct DialLayout {
    let compact: Bool
    var duration: CGRect {
        compact ? CGRect(x: 17, y: 24, width: 84, height: 38)
                : CGRect(x: 80, y: 10, width: 119, height: 38)
    }
    var transport: CGRect {
        compact ? CGRect(x: 40, y: 64, width: 38, height: 38)
                : CGRect(x: 16, y: 15, width: 52, height: 52)
    }
    var reset: CGRect? { compact ? nil : CGRect(x: 204, y: 23, width: 38, height: 38) }
    static func preset(_ index: Int) -> CGRect {
        CGRect(x: 11 + CGFloat(index) * 47, y: 73, width: 42, height: 38)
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
    private var layout: DialLayout { .init(compact: tile.compact) }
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
        let area = layout.duration
        let small = layout.compact
        let display = timer.display(at: now)
        let label = tile.durationAction
        return Button(action: edit) {
            HStack(spacing: small ? 3 : 5) {
                Text(display).monospacedDigit()
                    .font(.system(size: small ? 21 : 30, weight: .semibold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.60)
                Image(systemName: "pencil")
                    .font(.system(size: small ? 11 : 13, weight: .bold))
                    .foregroundStyle(accent)
                    .opacity(timer.ringing ? 0 : 1)
                    .fixedSize().accessibilityHidden(true)
            }
            .frame(width: area.width, height: area.height, alignment: small ? .center : .leading)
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
        let area = layout.transport
        let icon = timer.ringing ? "stop.fill" : timer.running ? "pause.fill" : "play.fill"
        return Button { tile.toggleInstalledTimer() } label: {
            Image(systemName: icon)
                .font(.system(size: layout.compact ? 13 : 18, weight: .semibold))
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
        let active = timer.running
        let fraction = timer.ringing ? 1 : timer.fraction(at: now)
        ZStack(alignment: .topLeading) {
            DialTrace(progress: fraction, tint: accent)
                .frame(width: layout.compact ? 110 : 66, height: layout.compact ? 110 : 66)
                .position(x: layout.compact ? 59 : 42, y: layout.compact ? 59 : 41)
                .animation(active && !reduce ? .linear(duration: timer.remaining(at: now) > 10 ? 0.34 : 0.10) : nil, value: fraction)
                .allowsHitTesting(false).accessibilityHidden(true)
            timeButton
            play
            if let reset = layout.reset {
                Text(tile.timerSubtitle)
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.80))
                    .lineLimit(1).truncationMode(.tail)
                    .frame(width: 119, height: 20, alignment: .leading)
                    .help(tile.timerSubtitle).position(x: 139.5, y: 57)
                Button { if !tile.isPreview { tile.reset() } } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: reset.width, height: reset.height)
                        .background(.white.opacity(hovering || focused == .reset ? 0.16 : 0.075),
                                    in: Circle().inset(by: 3))
                        .contentShape(Circle())
                }
                .focused($focused, equals: .reset)
                .help(tile.resetDestination).accessibilityLabel(tile.resetDestination)
                .disabled(timer.phase == .ready)
                .opacity(timer.phase == .ready ? 0.42 : 1)
                .onHover { hovering = $0 }
                .animation(reduce ? nil : .easeOut(duration: 0.14), value: hovering)
                .position(x: reset.midX, y: reset.midY)
                ForEach(Array(Countdown.presets.enumerated()), id: \.offset) { index, value in
                    let area = DialLayout.preset(index)
                    PresetChip(value: value, selected: value * 60 == timer.activeDuration, tint: accent) {
                        tile.choosePreset(value)
                    }
                    .disabled(tile.timerPresetsLocked)
                    .position(x: area.midX, y: area.midY)
                }
            }
        }
        .frame(width: tile.size.width, height: tile.size.height)
        .onChange(of: tile.compact) { _, _ in
            returnedByKeyboard = false
            editing = false
            focused = nil
        }
        .onChange(of: timer.ringing) { _, ringing in if ringing { editing = false } }
        .buttonStyle(Feedback())
        .allowsHitTesting(!tile.isPreview).accessibilityHidden(tile.isPreview)
    }
}

private struct DialTrace: View, Animatable {
    var progress: Double
    let tint: Color
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    var body: some View {
        Canvas { context, size in
            let radius = size.width / 2 - 1
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let fraction = min(1, max(0, progress))
            for i in 0..<60 {
                let angle = 2 * Double.pi * Double(i) / 60 - Double.pi / 2
                let major = i.isMultiple(of: 5)
                func point(_ length: CGFloat) -> CGPoint {
                    CGPoint(x: center.x + cos(angle) * length, y: center.y + sin(angle) * length)
                }
                var tick = Path()
                tick.move(to: point(radius - (major ? 5 : 2.6)))
                tick.addLine(to: point(radius))
                let weight = min(1, max(0, fraction * 60 - Double(i)))
                let visible = 0.16 + weight * (major ? 0.84 : 0.60)
                context.stroke(tick, with: .color(tint.opacity(visible)),
                               style: .init(lineWidth: major ? 1.9 : 1.25, lineCap: .round))
            }
            if fraction > 0 && fraction < 1 {
                let angle = 2 * Double.pi * fraction - Double.pi / 2
                let tip = CGPoint(x: center.x + cos(angle) * (radius - 2.5),
                                  y: center.y + sin(angle) * (radius - 2.5))
                context.fill(Path(ellipseIn: CGRect(x: tip.x - 2.4, y: tip.y - 2.4, width: 4.8, height: 4.8)), with: .color(.white))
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
