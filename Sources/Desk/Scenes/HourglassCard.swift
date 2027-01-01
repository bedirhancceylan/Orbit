import Engine
import SwiftUI

/// Where the sand stands. It follows the clock in every second, or in steps of
/// five percent while nothing may move. Start, reset and end are always exact.
enum IslandSand {
    static func level(_ fraction: Double, still: Bool) -> Double {
        let share = fraction.isFinite ? min(1, max(0, fraction)) : 0
        guard still else { return share }
        // Rounded up like the seconds on the card, so the glass is empty at the end and not before.
        return min(1, (share * 20 - 0.000_001).rounded(.up) / 20)
    }
}

/// What the large time stands for, in one or two short lines.
enum HourglassNote {
    static func text(_ timer: Countdown, now: Date, format: OrbitFormat = .current, zone: TimeZone = .autoupdatingCurrent) -> String {
        switch timer.phase {
        case .ready: return format.english ? "Duration" : "Süre"
        case .paused: return format.english ? "Paused" : "Duraklatıldı"
        case .ringing: return format.english ? "Time’s up" : "Süre doldu"
        case .finished: return format.english ? "Finished" : "Tamamlandı"
        case .running(let end):
            let time = format.at(end, zone: zone)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            if calendar.isDate(end, inSameDayAs: now) { return format.english ? "Ends " + time : time + " biter" }
            let day = WorkWhen.day(end, now: now, format: format, zone: zone)
            return format.english ? "Ends " + (day == "Tomorrow" ? "tomorrow" : day) + " " + time : day + " " + time + " biter"
        }
    }
}

/// The time on the left, the glass over the full height on the right.
struct HourglassCard: View {
    @ObservedObject var tile: Tile
    let stage: IslandPresentation
    let now: Date
    /// The pointer is on the card.
    @State var over = false
    @State private var angle = IslandPose.front
    @State private var overTime = false
    @State private var editing = false
    @State private var request: UUID?
    @State private var returns = false
    @FocusState private var focused: Control?
    @Environment(\.workStill) private var still
    private enum Control: Hashable { case time, start, reset }
    private var timer: Countdown { tile.timer }
    private var writable: Bool { tile.desktop?.writable != false }

    var body: some View {
        ZStack(alignment: .topLeading) {
            picture.frame(width: 148, height: 272).padding(.leading, 140).padding(.top, 8)
            VStack(alignment: .leading, spacing: 0) {
                SceneHeader(title: tile.title, over: over, knobs: stage.supports3D && (over || !tile.isPreview) ? [.turn($angle)] : [])
                time.padding(.top, 60)
                note.padding(.top, 4)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    start
                    reset
                }.disabled(!writable)
            }
            // The content room already keeps 16 points.
            .padding(.horizontal, 4).padding(.bottom, 4)
        }
        .sceneRoom($over)
        .onChange(of: timer.ringing) { _, ringing in if ringing { editing = false } }
        .onChange(of: editing) { _, open in
            guard !open else { return }
            request = nil
            if returns { focused = .time }
            returns = false
        }
    }

    // MARK: Picture

    private var picture: some View {
        let sand = timer.fraction(at: now)
        let share = OrbitFormat.current.number(sand * 100)
        let name = tile.kind.localizedToolName
        return SceneStage(tile: tile, stage: stage,
                          pose: .init(angle: angle, sand: IslandSand.level(sand, still: still), pouring: timer.running && !still),
                          label: orbitText("\(name), yüzde \(share) kum üstte", "\(name), \(share) percent of the sand on top"), angle: $angle)
            .overlay {
                // A shortcut for the pointer. The keyboard and VoiceOver have the button below the time.
                Button(action: tile.toggleInstalledTimer) { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain).focusable(false).accessibilityHidden(true).disabled(!writable)
            }
    }

    // MARK: Time

    private func edit() {
        guard !tile.isPreview else { return }
        if timer.ringing {
            tile.acknowledge()
            return
        }
        guard !editing else { return }
        returns = focused == .time
        request = UUID()
        editing = true
    }

    private var time: some View {
        Button(action: edit) {
            // It counts up once when the card arrives, and the last ten seconds beat once each.
            Arriving(ready: true) { run in
                CounterFigure(run: run, seconds: timer.remaining(at: now), running: timer.running, still: still || tile.isPreview, color: WorkInk.white)
            }.frame(width: 128, height: 50, alignment: .leading).contentShape(Rectangle())
        }
        .focused($focused, equals: .time)
        .disabled(!writable)
        .overlay(alignment: .topTrailing) {
            Image(systemName: "pencil").font(.system(size: 13, weight: .medium)).foregroundStyle(WorkInk.gray)
                .frame(width: 14, height: 14).offset(y: -18)
                .opacity(!timer.ringing && (overTime || focused == .time) ? 1 : 0)
                .animation(CardLook.motion(.press, reduced: still), value: overTime)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
        .onHover { overTime = $0 }
        .accessibilityLabel(tile.durationAction).accessibilityValue(tile.durationValue(at: now)).accessibilityHint(tile.durationHintText)
        .help(timer.ringing ? tile.durationAction : tile.durationHelp)
        .popover(isPresented: $editing) {
            TimeSettingsPanel { TimerEditor(tile: tile) }
                .environment(\.requestedDuration, request)
                .onExitCommand { editing = false }
        }
    }

    /// What the time stands for. At the end a check draws itself beside it.
    private var note: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if timer.ringing || timer.phase == .finished {
                DoneCheck(tint: timer.ringing ? WorkInk.gold : WorkInk.mint, still: still || tile.isPreview).frame(width: 11, height: 9).accessibilityHidden(true)
            }
            Text(verbatim: HourglassNote.text(timer, now: now)).font(CardLook.Role.label.font)
                .foregroundStyle(timer.ringing ? WorkInk.gold : WorkInk.gray).lineLimit(2)
        }.frame(width: 128, height: 34, alignment: .topLeading)
    }

    // MARK: Buttons

    private var start: some View {
        CounterButton(icon: "stop.fill", title: "", hint: tile.timerActionLabel, main: true, playing: timer.ringing ? nil : timer.running) { tile.toggleInstalledTimer() }
            .frame(width: 80).focused($focused, equals: .start)
            .animation(CardLook.travel(reduced: still), value: timer.running)
    }

    private var reset: some View {
        CounterButton(icon: "arrow.counterclockwise", hint: tile.resetDestination) { if !tile.isPreview { tile.reset() } }
            .focused($focused, equals: .reset)
            // Off at once, it would drop the keyboard that has just pressed it.
            .disabled(timer.phase == .ready && focused != .reset).opacity(timer.phase == .ready && focused == .reset ? 0.42 : 1)
    }
}
