import SwiftUI

/// When the work of one day happened. A full bar is a full hour, so days and
/// weeks can be compared without reading a scale.
struct StudyHoursChart: View {
    let hours: [StudyHour]
    let calendar: Calendar
    let now: Date
    var palette = StudyPalette()
    var chosen: String?
    var single = false
    /// Up to when this day was reset. The hours rise again when it is taken back.
    var cut: Date?
    var still = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hovered: Int?

    /// The same ground and the same height as the bars of the week, so a change of the view moves only the bars.
    private static let plot = StudyWeekChart.tallest, top = StudyWeekChart.ground - plot
    private static let width = StudyWeekChart.size.width - StudyWeekChart.gutter
    private var step: CGFloat { Self.width / CGFloat(max(1, hours.count)) }

    static func range(_ hour: StudyHour, calendar: Calendar) -> String {
        let format = OrbitFormat.current
        return format.range(hour.start, hour.end, zone: calendar.timeZone)
    }

    /// Short marks at midnight, morning, noon and evening.
    static func mark(_ hour: StudyHour, calendar: Calendar) -> String? {
        let parts = calendar.dateComponents([.hour, .minute], from: hour.start)
        guard let value = parts.hour, parts.minute == 0, value % 6 == 0 else { return nil }
        guard OrbitFormat.current.usesTwelveHour(nil) else { return String(format: "%02d", value) }
        return "\(value % 12 == 0 ? 12 : value % 12) " + (value < 12 ? "AM" : "PM")
    }

    private func height(_ seconds: Double) -> CGFloat {
        seconds > 0 ? max(2, min(1, seconds / 3600) * Self.plot) : 0
    }

    var body: some View {
        let strong = contrast == .increased
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.white.opacity(strong ? 0.2 : 0.08)).frame(width: Self.width, height: 1).offset(y: Self.top - 0.5)
            Rectangle().fill(.white.opacity(strong ? 0.4 : 0.14)).frame(width: Self.width, height: 1).offset(y: Self.top + Self.plot - 0.5)
            Text(StudyWeekGuides.text(3600)).font(CardLook.Role.note.font).foregroundStyle(InkColor.hex(CardLook.faint))
                .frame(width: StudyWeekChart.gutter - 2, alignment: .trailing)
                .position(x: StudyWeekChart.size.width - (StudyWeekChart.gutter - 2) / 2, y: Self.top).accessibilityHidden(true)
            if let current = hours.firstIndex(where: { $0.start <= now && now < $0.end }) {
                let share = now.timeIntervalSince(hours[current].start) / 3600
                NowMark().frame(height: StudyWeekChart.ground - 8).offset(x: step * (CGFloat(current) + share) - 4, y: 8)
            }
            HStack(spacing: 0) {
                ForEach(hours.indices, id: \.self) { index in column(index) }
            }.animation(cut == nil ? CardLook.travel(reduced: reduced || still) : nil, value: cut)
            ForEach(hours.indices, id: \.self) { index in
                if let mark = Self.mark(hours[index], calendar: calendar) {
                    Text(mark).font(CardLook.Role.note.font).monospacedDigit()
                        .foregroundStyle(InkColor.hex(CardLook.faint)).fixedSize()
                        .offset(x: step * CGFloat(index), y: Self.top + Self.plot + 5.5).accessibilityHidden(true)
                }
            }
            if let hovered, hours.indices.contains(hovered) {
                StudyBubble(parts: Self.brief(hours[hovered], calendar: calendar),
                            center: step * (CGFloat(hovered) + 0.5))
            }
        }
        .frame(width: StudyWeekChart.size.width, height: StudyWeekChart.size.height, alignment: .topLeading)
    }

    /// Every topic of the hour, and all timers if there were others.
    static func value(_ hour: StudyHour) -> String {
        if hour.future { return orbitText("Henüz başlamadı", "Upcoming") }
        let shares = StudyShare.of(hour.pieces)
        let study = shares.contains { $0.topic != nil }
            ? shares.map { StudyTopic.title($0.topic) + " " + StudyTime.text($0.seconds) }.joined(separator: " · ") : StudyTime.text(hour.study)
        guard let total = hour.total, total - hour.study >= 1 else { return study }
        return study + orbitText(" · tüm sayaçlar ", " · all timers ") + StudyTime.text(total)
    }
    /// What the bubble has room for. The two longest topics keep their names,
    /// VoiceOver reads the whole hour.
    static func brief(_ hour: StudyHour, calendar: Calendar) -> [StudyBubble.Part] {
        let shares = StudyShare.of(hour.pieces), span = range(hour, calendar: calendar)
        guard !hour.future, shares.contains(where: { $0.topic != nil }) else { return [.figure(span + " · " + value(hour))] }
        let longest = Set(shares.sorted { $0.seconds > $1.seconds }.prefix(2).map(\.id))
        var parts: [StudyBubble.Part] = [.figure(span.replacingOccurrences(of: ":00", with: "").replacingOccurrences(of: " – ", with: "–"))]
        for share in shares where longest.contains(share.id) {
            parts += [.figure(" · "), .name(StudyTopic.title(share.topic)), .figure(" " + StudyTime.short(share.seconds))]
        }
        if shares.count > longest.count { parts.append(.figure(" · +\(shares.count - longest.count)")) }
        else if shares.count == 1, let total = hour.total, total - hour.study >= 1 {
            parts.append(.figure(orbitText(" · tüm sayaçlar ", " · all timers ") + StudyTime.short(total)))
        }
        return parts
    }

    private func column(_ index: Int) -> some View {
        let hour = hours[index], total = max(hour.study, hour.total ?? 0)
        return ZStack(alignment: .bottom) {
            Color.clear
            // The parts of an hour stand in the order in which they happened, with
            // the other counters above them, like on the bars of the week.
            StudyStack(parts: StudyPart.of(hour.pieces, palette: palette, chosen: chosen), focus: single ? 1 : 0,
                       others: total > 0 ? 1 - hour.study / total : 0)
                .frame(height: height(total))
                .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                .animation(CardLook.motion(.change, reduced: reduced || still), value: single)
        }
        .padding(.horizontal, 1)
        .frame(width: step, height: Self.top + Self.plot)
        .brightness(hovered == index ? 0.16 : 0)
        .contentShape(Rectangle())
        .onHover { over in
            if over { hovered = index } else if hovered == index { hovered = nil }
        }
        .accessibilityElement()
        .accessibilityLabel(Self.range(hour, calendar: calendar))
        .accessibilityValue(Self.value(hour))
        .accessibilityHidden(hour.future)
    }
}

/// The reading under the pointer. It stays inside the chart and never moves
/// anything else. A long name gives way, a figure is never cut.
struct StudyBubble: View {
    enum Part: Equatable {
        case name(String), figure(String)
        var text: String { switch self { case .name(let text), .figure(let text): return text } }
    }
    let parts: [Part]
    var mark: StudyDot?
    let center: CGFloat
    @State private var width: CGFloat = 0

    var body: some View {
        let room = StudyWeekChart.size.width
        HStack(spacing: 5) {
            mark
            Snug(limit: room - (mark == nil ? 16 : 34)) {
                HStack(spacing: 0) {
                    ForEach(parts.indices, id: \.self) { index in
                        switch parts[index] {
                        case .name(let text): Text(verbatim: text).lineLimit(1).truncationMode(.tail)
                        case .figure(let text): Text(verbatim: text).lineLimit(1).fixedSize().layoutPriority(1)
                        }
                    }
                }
            }
        }.font(.system(size: 12, weight: .medium)).monospacedDigit().fixedSize()
            .foregroundStyle(InkColor.hex(CardLook.text)).padding(.horizontal, 8).frame(height: 20)
            .background(InkColor.hex(CardLook.active), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .offset(x: min(max(0, center - width / 2), max(0, room - width)))
            .opacity(width > 0 ? 1 : 0)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// How much of the daily goal is done. Without a goal it stays an empty ring that asks for nothing. Reaching the goal
/// while the card is open closes the ring once more and draws a check. Nothing moves when it was reached earlier.
struct StudyGoalRing: View {
    let progress: StudyGoalProgress?
    /// A different day or goal never celebrates.
    let identity: String
    /// Until then the ring is open. It closes up to its share once.
    var settled = true
    var still = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    /// The last round of the ring, and how much of the check is drawn.
    @State private var round = 1.0
    @State private var check = 1.0
    /// The day and the goal that had their moment. A reset that is taken back reaches nothing new.
    @State private var done: String?

    private struct Moment: Equatable { let identity: String, reached: Bool }

    static func celebrates(_ old: Bool, _ new: Bool, same: Bool, done: Bool = false) -> Bool { same && !old && new && !done }

    var body: some View {
        let resting = reduced || still, mint = InkColor.hex(CardLook.accent)
        let reached = settled || resting ? progress?.share ?? 0 : 0
        ZStack {
            Circle().inset(by: 3).stroke(InkColor.hex(contrast == .increased ? 0x4A4D54 : CardLook.track), lineWidth: 6)
            Circle().inset(by: 3).trim(from: 0, to: reached * round)
                .stroke(mint, style: .init(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(reached > 0 ? 1 : 0)
                .animation(CardLook.motion(.arrive, reduced: resting), value: settled)
                // A running counter closes the ring by a hair every second. That needs no motion.
                .animation(CardLook.travel(reduced: resting), value: progress?.steps)
            if let progress {
                if progress.reached {
                    StudyTick().trim(from: 0, to: check)
                        .stroke(mint, style: .init(lineWidth: 3, lineCap: .round, lineJoin: .round)).frame(width: 17.5, height: 12.5)
                } else {
                    RollingDigits(text: OrbitFormat.current.percent((progress.share * 100).rounded(.down)), height: 16, still: resting).cardText(.label, InkColor.hex(CardLook.text))
                }
            }
        }
        .frame(width: 52, height: 52)
        .onChange(of: Moment(identity: identity, reached: progress?.reached == true), initial: true) { old, new in
            guard new.reached else { return }
            let first = Self.celebrates(old.reached, true, same: old.identity == new.identity, done: done == new.identity)
            done = new.identity
            guard first, !resting else { return }
            round = 0
            check = 0
            withAnimation(CardLook.motion(.arrive, reduced: false)) { round = 1 }
            withAnimation(CardLook.motion(.arrive, reduced: false)?.delay(0.2)) { check = 1 }
        }
    }
}

extension StudyGoalProgress {
    /// Steps of two points along the ring. A smaller change is not worth a motion.
    var steps: Int { Int((share * 72).rounded()) }
}

/// A check that is drawn from its short end.
private struct StudyTick: Shape {
    func path(in room: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: room.minX, y: room.minY + room.height * 0.52))
            path.addLine(to: CGPoint(x: room.minX + room.width * 0.34, y: room.maxY))
            path.addLine(to: CGPoint(x: room.maxX, y: room.minY))
        }
    }
}

/// The goal applies to every day. Recorded time never changes with it.
struct StudyGoalEditor: View {
    let current: Int?
    let save: (Int?) -> Bool
    let close: () -> Void
    @State private var minutes: Int
    @State private var failed = false
    init(current: Int?, save: @escaping (Int?) -> Bool, close: @escaping () -> Void) {
        self.current = current
        self.save = save
        self.close = close
        _minutes = State(initialValue: current ?? 120)
    }

    private func commit(_ value: Int?) {
        if save(value) { close() } else { failed = true }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(orbitText("Günlük hedef", "Daily goal")).font(.headline)
            HStack(spacing: 6) {
                ForEach([60, 120, 180, 240], id: \.self) { value in
                    Button(OrbitFormat.current.duration(minutes: value)) { minutes = value }
                        .buttonStyle(.bordered).tint(value == minutes ? .accentColor : nil)
                }
            }
            Stepper(value: $minutes, in: 15...FocusArchive.goals.upperBound, step: 15) {
                Text(OrbitFormat.current.duration(minutes: minutes)).font(.title3.weight(.semibold)).monospacedDigit()
            }
            Text(failed ? orbitText("Kaydedilemedi. Yeniden dene.", "Could not save. Try again.")
                        : orbitText("Net ders süresi bu hedefle karşılaştırılır.", "Your net study time is compared with this goal."))
                .font(.caption).foregroundStyle(failed ? Color.orange : .secondary)
            HStack {
                if current != nil {
                    Button(orbitText("Hedefi kaldır", "Remove goal"), role: .destructive) { commit(nil) }
                }
                Spacer()
                Button(orbitText("Vazgeç", "Cancel"), action: close).keyboardShortcut(.cancelAction)
                Button(orbitText("Kaydet", "Save")) { commit(minutes) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }.buttonStyle(.automatic).padding(16).frame(width: 340)
    }
}
