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
    @State private var editing = false
    @State private var hovering = false
    @FocusState private var resetFocus: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    private var miniature: Bool { tile.compact }
    private var timer: Countdown { tile.timer }
    private var reference: CGSize { miniature ? CGSize(width: 96,height: 96) : CGSize(width: 296,height: 139) }

    var body: some View {
        TimerFrames(tile:tile) { date in
            let color = timer.ringing ? Color.orange : (tile.accent == .blue ? Color.rgb(0x3063c8).opacity(tile.finish.surface == .clear ? 0.78 : 0.96) : tile.tint)
            let remaining = timer.remaining(at: date)
            let progress = timer.ringing ? 1 : timer.fraction(at: date)
            let pulse = !reduce && timer.running && remaining <= 10 ? 0.85 + 0.15 * cos(remaining * .pi * 2) : 1
            ZStack(alignment: .topLeading) {
                GaugeRing(value: progress, color: color, width: miniature ? 2.55 : 2.95, track: .white.opacity(0.11))
                    .frame(width: miniature ? 75 : 69, height: miniature ? 75 : 69)
                    .shadow(color: .black.opacity(tile.finish.surface == .clear ? 0.04 : 0.20), radius: 1.6, y: 1.5)
                    .position(x: miniature ? 48 : 49, y: miniature ? 48 : 50)
                Button {
                    guard !tile.isPreview else { return }
                    if timer.ringing { tile.acknowledge() } else { editing = true }
                } label: {
                    Text(timer.display(at: date))
                        .font(.system(size: digitSize, weight: .semibold, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .shadow(color: .black.opacity(tile.finish.surface == .clear ? 0.08 : 0.21),radius: 2,y: 2)
                        .opacity(pulse)
                        .frame(width: miniature ? 67 : 143, height: miniature ? 22 : 41, alignment: miniature ? .center : .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(timer.ringing ? tile.timerActionLabel : orbitText("Süreyi düzenle","Edit duration"))
                .accessibilityValue(timer.display(at: date))
                .help(timer.ringing ? tile.timerActionLabel : orbitText("Süre ve alarm","Duration and alarm"))
                .popover(isPresented: $editing) { TimeSettingsPanel { TimerEditor(tile:tile) } }
                .position(x: miniature ? 48 : 167.5, y: miniature ? 36 : 40)
                if !miniature {
                    Text(tile.timerSubtitle).font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(Metrics.white.opacity(0.74))
                        .lineLimit(2).minimumScaleFactor(0.82)
                        .frame(width:142,height:32,alignment:.leading)
                        .help(tile.timerSubtitle)
                        .shadow(color: .black.opacity(0.22), radius: 1.5, y: 1.3)
                        .position(x: 168,y: 74)
                    Button { if !tile.isPreview { tile.reset() } } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 18,weight: .regular)).frame(width: 41,height: 44)
                            .contentShape(Rectangle())
                    }.help(orbitText("Sıfırla","Reset")).accessibilityLabel(orbitText("Sıfırla","Reset")).focused($resetFocus)
                    .opacity(hovering || resetFocus ? 0.96 : timer.phase == .ready ? 0.13 : 0.68)
                    .onHover { hovering = $0 }.animation(reduce ? nil : .easeInOut(duration: 0.13),value: hovering)
                    .position(x: 262,y: 51)
                    ForEach(Array(Countdown.presets.enumerated()), id: \.offset) { offset, value in
                        PresetChip(value: value, selected: value * 60 == timer.activeDuration) {
                            tile.choosePreset(value)
                        }
                        .disabled(tile.timerPresetsLocked)
                        .position(x: [38.0,92.5,148,203,257.5][offset], y: 108)
                    }
                }
                Button { tile.toggleInstalledTimer() } label: {
                    Image(systemName: timer.ringing ? "stop.fill" : timer.running ? "pause.fill" : "play.fill")
                        .font(.system(size: miniature ? 9 : 20, weight: .semibold))
                        .offset(x: !timer.running && !timer.ringing ? (miniature ? 0.6 : 1.6) : 0)
                        .frame(width: miniature ? 21 : 62, height: miniature ? 21 : 62)
                        .background(.white.opacity(miniature ? 0.15 : 0),in:Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(miniature ? 0.20 : 0),lineWidth:0.6))
                        .shadow(color: .black.opacity(0.34), radius: 2,y: 2).contentShape(Circle())
                }.accessibilityLabel(tile.timerActionLabel).help(tile.timerActionLabel)
                .position(x: miniature ? 48 : 49, y: miniature ? 60 : 50)
                if !reduce, case let .ringing(instant) = timer.phase {
                    Color.orange.opacity(max(0,1-date.timeIntervalSince(instant)/0.85)*0.32).allowsHitTesting(false)
                }
            }
            .frame(width: reference.width,height: reference.height)
            .buttonStyle(Feedback())
            .allowsHitTesting(!tile.isPreview).accessibilityHidden(tile.isPreview)
            .scaleEffect(tile.size.width / reference.width)
            .frame(width: tile.size.width, height: tile.size.height)
        }
    }
    private var digitSize: CGFloat {
        if miniature { return timer.activeDuration >= 6000 ? 15 : 17.5 }
        return timer.activeDuration >= 60000 ? 30 : 34
    }
}

private struct PresetChip: View {
    let value: Int
    let selected: Bool
    var action: () -> Void
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @FocusState private var focus: Bool
    var body: some View {
        Button(action: action) {
            Text("\(value)").font(.system(size: 17.5, weight: selected ? .semibold : .medium, design: .rounded))
                .foregroundStyle(Metrics.white.opacity(selected || hover || focus ? 1 : 0.68))
                .frame(width: 48,height: 32)
                .background(Capsule().fill(selected ? Color.black.opacity(0.13) : .white.opacity(hover || focus ? 0.16 : 0.082)))
                .overlay(Capsule().strokeBorder(selected ? Color.rgb(0x3286ee).opacity(0.92) : .white.opacity(0.035),lineWidth:selected ? 1.5 : 0.5))
                .clipShape(Capsule())
                .shadow(color: .black.opacity(selected ? 0.24 : 0.04),radius: 2.1,y: 2.5)
                .contentShape(Capsule())
        }.onHover { hover = $0 }.focused($focus).animation(reduce ? nil : .easeOut(duration:0.13),value:hover)
            .accessibilityLabel(orbitText("\(value) dakika","\(value) minutes")).help(orbitText("\(value) dakika seç","Choose \(value) minutes"))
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
