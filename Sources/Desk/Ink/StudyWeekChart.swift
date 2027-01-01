import SwiftUI

/// Both series use the same origin. Preserve the current week's headroom when
/// the tallest bar is cleared so resetting Wednesday cannot stretch Tuesday.
struct StudyWeekScale: Equatable {
    let monday: Date
    let seconds: Double

    init(page: StudyPage, previous: StudyWeekScale? = nil) {
        monday = page.days[0].day
        // The goal belongs to the picture, even on a quiet week.
        let peak = max(page.maximum, Double(page.goal ?? 0) * 60)
        if let previous, previous.monday == monday, previous.seconds >= peak {
            seconds = previous.seconds
        } else {
            let step: Double = peak < 600 ? 60 : peak < 3600 ? 300 : peak < 14400 ? 900 : 3600
            seconds = ceil(peak * 1.06 / step) * step
        }
    }
}

/// The lines behind the bars stand on round values, and each one says which.
struct StudyWeekGuides: Equatable {
    struct Line: Equatable {
        let seconds: Double
        let y: CGFloat
    }
    /// Room for one line of small text.
    static let room: CGFloat = 12
    /// The goal says its name above its line and its value below. A round value needs this distance to it.
    static let clear: CGFloat = 1.5 * room
    let lines: [Line]
    let goal: CGFloat?

    init(_ scale: StudyWeekScale, goal minutes: Int?, ground: CGFloat = StudyWeekChart.ground, tallest: CGFloat = StudyWeekChart.tallest) {
        func height(_ seconds: Double) -> CGFloat { ground - tallest * seconds / scale.seconds }
        // Two lines at most. They give the height of the bars a measure and nothing more.
        let steps: [Double] = [1, 2, 5, 10, 15, 30, 60, 120, 240, 480, 720]
        let step = (steps.first { scale.seconds / 60 / $0 < 3 } ?? 720) * 60
        let place = minutes.flatMap { Double($0 * 60) <= scale.seconds ? height(Double($0 * 60)) : nil }
        goal = place
        // "2 h" right above "Goal" would read as a goal of two hours.
        lines = stride(from: step, through: scale.seconds, by: step).map { Line(seconds: $0, y: height($0)) }
            .filter { line in place.map { abs($0 - line.y) >= Self.clear } ?? true }
    }

    /// The goal in one short unit, like 1.5 h.
    static func text(goal minutes: Int) -> String {
        guard minutes >= 60 else { return OrbitFormat.current.minutes(minutes) }
        let hours = Double(minutes) / 60, digits = minutes % 60 == 0 ? 0 : minutes % 30 == 0 ? 1 : 2
        return OrbitFormat.current.number(hours, digits: digits) + " " + orbitText("sa", "h")
    }
    /// Round values only, so one short unit is enough.
    static func text(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        return minutes < 60 ? OrbitFormat.current.minutes(minutes) : "\(minutes / 60) " + orbitText("sa", "h")
    }
}

struct StudyWeekLevel: Equatable {
    var study: Double
    var total: Double

    init(_ day: StudyColumn, scale: StudyWeekScale) {
        study = day.future ? 0 : min(1, max(0, day.study / scale.seconds))
        total = day.future ? 0 : min(1, max(study, (day.total ?? day.study) / scale.seconds))
    }
}

@MainActor
struct StudyWeekChart: View {
    nonisolated static let size = CGSize(width: 280, height: 118)
    /// The line that the bars stand on, and the tallest bar above it. The name of
    /// the goal fits above the highest line.
    nonisolated static let ground: CGFloat = 80, tallest: CGFloat = 62
    /// The values of the lines stand right of the days, so the bars begin at the edge of the text.
    nonisolated static let gutter: CGFloat = 36, step = (size.width - gutter) / 7
    let page: StudyPage
    let selection: Date
    var palette = StudyPalette()
    /// Everything but this topic steps back while a single one is followed.
    var chosen: String?
    var single = false
    /// Takes the place of the bars in a week without any time.
    var note: String?
    /// Until then no bar has left the ground. They rise once, as a wave.
    var settled = true
    var still = false
    /// The side from which the next week comes.
    var way = PageWay()
    let select: (Date) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var prior: StudyWeekScale?
    @State private var hovered: Int?
    @State private var height: CGFloat?
    /// The keys chose the day. A click never leaves the mark of the keyboard behind.
    @State private var keyed = false
    @FocusState private var focused: Int?

    static func index(_ date: Date, in page: StudyPage) -> Int {
        let day = page.calendar.startOfDay(for: date)
        return page.days.firstIndex(where: { $0.day == day }) ?? 0
    }

    static func weekday(_ index: Int, english: Bool) -> String {
        (english ? ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
                 : ["Pzt", "Sal", "Çar", "Per", "Cum", "Cmt", "Paz"])[index]
    }

    static func spoken(_ day: StudyColumn, today: Date, zone: TimeZone = .autoupdatingCurrent) -> String {
        var parts = [String]()
        if day.day == today { parts.append(orbitText("Bugün", "Today")) }
        if day.future {
            parts.append(orbitText("Henüz başlamadı", "Upcoming"))
        } else {
            parts.append(orbitText("Net ders ", "Study time ") + StudyTime.spoken(day.study))
            if let total = day.total {
                parts.append(orbitText("Tüm sayaçlar ", "All timers ") + StudyTime.spoken(total))
            } else {
                parts.append(orbitText("Tüm sayaçlar, eksik geçmiş", "All timers, incomplete history"))
            }
            let shares = StudyShare.of(day.pieces)
            if shares.contains(where: { $0.topic != nil }) {
                parts += shares.map { StudyTopic.title($0.topic) + " " + StudyTime.spoken($0.seconds) }
            }
            if day.resetUntil != nil { parts.append(resetNote(day, zone: zone)) }
            else if day.reset { parts.append(orbitText("Bu gün kartta sıfırlandı", "Reset on this card")) }
        }
        return parts.joined(separator: ", ")
    }

    /// A day that went on after its reset names the moment up to which it is empty.
    static func resetNote(_ day: StudyColumn, zone: TimeZone = .autoupdatingCurrent) -> String {
        guard let until = day.resetUntil else { return orbitText("Kartta sıfırlandı", "Card reset") }
        let format = OrbitFormat.current
        return format.english ? "Reset until " + format.time(until, zone: zone) : format.until(until, zone: zone) + " sıfırlandı"
    }

    /// The bubble under the pointer.
    static func brief(_ day: StudyColumn, zone: TimeZone) -> String {
        let date = OrbitFormat.current.date(day.day, zone: zone, template: "d MMM")
        if day.future { return date + " · " + orbitText("Henüz başlamadı", "Upcoming") }
        let study = date + " · " + StudyTime.text(day.study)
        guard let total = day.total, total - day.study >= 1 else { return study }
        return study + " / " + StudyTime.text(total)
    }

    /// The part of the bar at a height above the ground.
    nonisolated static func piece(at rise: CGFloat, of day: StudyColumn, scale: StudyWeekScale) -> StudyPiece? {
        guard rise >= 0, day.pieces.contains(where: { $0.topic != nil }) else { return nil }
        var top: CGFloat = 0
        for piece in day.pieces {
            top += tallest * piece.seconds / scale.seconds
            if rise <= top { return piece }
        }
        return nil
    }
    static func brief(_ piece: StudyPiece, zone: TimeZone) -> [StudyBubble.Part] {
        [.name(StudyTopic.title(piece.topic)), .figure(" · " + StudyTime.text(piece.seconds) + " · " + OrbitFormat.current.range(piece.start, piece.end, zone: zone))]
    }

    @MainActor struct DayReading {
        let identifier: String
        let date: String
        let value: String
        let selected: Bool

        init(index: Int, page: StudyPage, selectedIndex: Int) {
            let item = page.days[index]
            identifier = "study.week.day.\(index)"
            date = OrbitFormat.current.date(item.day, zone: page.calendar.timeZone, template: "EEEE d MMMM y")
            value = StudyWeekChart.spoken(item, today: page.today, zone: page.calendar.timeZone)
            selected = index == selectedIndex
        }
    }

    private func choose(_ index: Int, keys: Bool = false) {
        guard page.days.indices.contains(index) else { return }
        keyed = keys
        focused = index
        select(page.days[index].day)
    }

    var body: some View {
        let scale = StudyWeekScale(page: page, previous: prior)
        let selected = Self.index(selection, in: page)
        let language = OrbitFormat.current
        ZStack {
            StudyWeekPlot(page: page, scale: scale, selected: selected, palette: palette, chosen: chosen, single: single, english: language.english,
                          reduced: reduced, increasedContrast: contrast == .increased, keyed: keyed && focused != nil, note: note, settled: settled, still: still)
                .id(scale.monday)
                .transition(PagePassage(way: way))
                .accessibilityHidden(true)
                .allowsHitTesting(false)

            HStack(spacing: 0) {
                ForEach(page.days.indices, id: \.self) { index in
                    let reading = DayReading(index: index, page: page, selectedIndex: selected)
                    // No button: while keyboard navigation is on, a day that was one got no focus from a click, and the
                    // arrows had nowhere to start.
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.white.opacity(hovered == index && selected != index ? 0.06 : 0))
                        .padding(.horizontal, 1)
                        .contentShape(Rectangle())
                        .animation(CardLook.motion(.press, reduced: reduced), value: hovered)
                        .onTapGesture { choose(index) }
                        .focusable(true, interactions: .edit)
                        .focusEffectDisabled()
                        .focused($focused, equals: index)
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let point):
                                hovered = index
                                height = Self.ground - point.y
                            case .ended:
                                if hovered == index { hovered = nil }
                            }
                        }
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: reading.date))
                        .accessibilityValue(Text(verbatim: reading.value))
                        .accessibilityAddTraits(reading.selected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { choose(index) }
                        .accessibilityIdentifier(reading.identifier)
                        .onKeyPress(keys: [.leftArrow, .rightArrow, .home, .end]) { event in
                            switch event.key {
                            case .home: choose(0, keys: true)
                            case .end: choose(6, keys: true)
                            case .leftArrow:
                                guard index > 0 else { return .ignored }
                                choose(index - 1, keys: true)
                            default:
                                guard index < 6 else { return .ignored }
                                choose(index + 1, keys: true)
                            }
                            return .handled
                        }
                }
            }
            .padding(.trailing, Self.gutter)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .overlay(alignment: .topLeading) {
            if let hovered, page.days.indices.contains(hovered) {
                let day = page.days[hovered], zone = page.calendar.timeZone
                let piece = height.flatMap { Self.piece(at: $0, of: day, scale: scale) }
                StudyBubble(parts: piece.map { Self.brief($0, zone: zone) } ?? [.figure(Self.brief(day, zone: zone))],
                            mark: piece.map { StudyDot(slot: palette[$0.topic], size: 7) },
                            center: Self.step * (CGFloat(hovered) + 0.5))
                    .transition(.opacity)
            }
        }
        // Keep the native drag-exclusion marker behind the SwiftUI surface;
        // ImageRenderer cannot draw an NSViewRepresentable over the graph.
        .background(InkColor.hex(CardLook.ground))
        .widgetInput().takesKeys()
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: scale, initial: true) { _, current in prior = current }
        // AppKit initially offers the first editable view. Enter the week
        // on the selected day, while preserving Tab navigation inside it.
        .onChange(of: focused) { old, next in
            if old == nil, next != nil, NSApp?.currentEvent?.type == .keyDown { keyed = true }
            if old == nil, next != nil, next != selected { focused = selected }
        }
        .onChange(of: selection) { _, _ in
            if focused != nil { focused = selected }
        }
        .transaction { transaction in
            if reduced {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
    }
}

private struct StudyWeekPlot: View {
    let page: StudyPage
    let scale: StudyWeekScale
    let selected: Int
    let palette: StudyPalette
    let chosen: String?
    let single: Bool
    let english: Bool
    let reduced: Bool
    let increasedContrast: Bool
    let keyed: Bool
    let note: String?
    let settled: Bool
    let still: Bool

    private let step = StudyWeekChart.step, gutter = StudyWeekChart.gutter, ground = StudyWeekChart.ground
    private let text = InkColor.hex(CardLook.text), faint = InkColor.hex(CardLook.faint), mint = InkColor.hex(CardLook.accent)

    private func mark(_ words: String, _ color: Color, at y: CGFloat) -> some View {
        Text(verbatim: words).font(CardLook.Role.note.font).foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(0.85)
            .frame(width: gutter - 2, alignment: .trailing)
            .position(x: StudyWeekChart.size.width - (gutter - 2) / 2, y: y)
    }

    var body: some View {
        let guides = StudyWeekGuides(scale, goal: page.goal), days = StudyWeekChart.size.width - gutter
        let resting = reduced || still
        ZStack(alignment: .topLeading) {
            // Today needs no plate, its own mark says enough. Any other day gets one that slides there from today.
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(InkColor.hex(increasedContrast ? 0x44474D : CardLook.active))
                .overlay { if keyed { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(mint, lineWidth: 2) } }
                .frame(width: step - 2, height: 32)
                .offset(x: step * Double(selected) + 1, y: ground + 5)
                .opacity(page.days[selected].day == page.today && !keyed ? 0 : 1)

            Canvas { context, _ in
                func line(_ y: CGFloat, _ color: Color) {
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: days, y: y))
                    context.stroke(path, with: .color(color), lineWidth: 1)
                }
                if note == nil { for guide in guides.lines { line(guide.y, .white.opacity(increasedContrast ? 0.2 : 0.08)) } }
                line(ground, .white.opacity(increasedContrast ? 0.4 : 0.14))
                if let y = guides.goal { line(y, mint.opacity(increasedContrast ? 1 : 0.55)) }
            }
            if note == nil {
                ForEach(guides.lines, id: \.seconds) { line in mark(StudyWeekGuides.text(line.seconds), faint, at: line.y) }
            }
            if let y = guides.goal, let goal = page.goal {
                mark(orbitText("Hedef", "Goal"), mint, at: y - StudyWeekGuides.room / 2 - 0.5)
                mark(StudyWeekGuides.text(goal: goal), mint, at: y + StudyWeekGuides.room / 2 + 0.5)
            }
            if let now = page.days.firstIndex(where: { $0.day == page.today }) {
                NowMark().frame(height: ground - 8).offset(x: step * (CGFloat(now) + 0.5) - 4, y: 8)
            }
            HStack(spacing: 0) {
                ForEach(page.days.indices, id: \.self) { index in
                    let day = page.days[index]
                    let active = selected == index
                    let today = page.today == day.day
                    let level = settled || resting ? StudyWeekLevel(day, scale: scale) : .init(study: 0, total: 0)
                    let ahead = day.future && !increasedContrast ? 0.7 : 1.0
                    ZStack {
                        StudyWeekBar(level: level, contrast: increasedContrast, parts: StudyPart.of(day.pieces, palette: palette, chosen: chosen),
                                     focus: single ? 1 : 0)
                            .animation(CardLook.motion(.arrive, reduced: resting)?.delay(CardLook.wave(index, of: 7)), value: settled)
                            // A running counter grows by less than a point a second. That needs no motion.
                            .animation(CardLook.travel(reduced: resting), value: level.steps)
                            .animation(CardLook.motion(.change, reduced: resting), value: single)

                        Text(verbatim: StudyWeekChart.weekday(index, english: english))
                            .font(CardLook.Role.note.font).foregroundStyle(active ? text : faint).opacity(active ? 1 : ahead)
                            .position(x: step / 2, y: ground + 12.5)
                        Text(verbatim: String(page.calendar.component(.day, from: day.day)))
                            .font(CardLook.Role.label.font).monospacedDigit()
                            .foregroundStyle(today ? mint : active ? text : day.future ? faint : InkColor.hex(CardLook.quiet)).opacity(active ? 1 : ahead)
                            .position(x: step / 2, y: ground + 28.5)
                    }
                    .frame(width: step, height: StudyWeekChart.size.height)
                }
            }
            if let note {
                Text(verbatim: note).font(CardLook.Role.label.font).foregroundStyle(InkColor.hex(CardLook.quiet))
                    .multilineTextAlignment(.center).lineLimit(2).frame(width: days - 20)
                    .background(InkColor.hex(CardLook.ground))
                    .position(x: days / 2, y: ground - 36)
            }
        }
        .frame(width: StudyWeekChart.size.width, height: StudyWeekChart.size.height)
    }
}

extension StudyWeekLevel {
    init(study: Double, total: Double) {
        self.study = study
        self.total = total
    }
    /// Half points of height. Smaller changes are not worth a motion.
    var steps: [Int] { [study, total].map { Int(($0 * 2 * StudyWeekChart.tallest).rounded()) } }
}

/// Interpolate both endpoints together. SwiftUI retargets from the visible
/// heights, including an undo that arrives before the collapse has finished.
private struct StudyWeekBar: View, Animatable {
    static let width: CGFloat = 20, corner: CGFloat = 4
    var level: StudyWeekLevel
    let contrast: Bool
    /// Bottom to top, in the order of the day.
    var parts: [StudyPart] = []
    /// 1 while a topic is chosen. The other parts fade with it.
    var focus: Double = 0
    /// A day that was reset has no parts any more. Its bar sinks in the colours that it had.
    @State private var last: [StudyPart] = []

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, Double> {
        get { .init(.init(level.study, level.total), focus) }
        set { level.study = newValue.first.first; level.total = newValue.first.second; focus = newValue.second }
    }

    var body: some View {
        Canvas { context, size in
            // A day without time leaves its place empty. The line and the date are there.
            guard level.total > 0 else { return }
            let x = size.width / 2, y = StudyWeekChart.ground - 0.5
            // A positive duration smaller than one point still gets a tip.
            let height = max(2, level.total * StudyWeekChart.tallest - 0.5)
            let net = height * (level.study / level.total), left = x - Self.width / 2
            let hull = CGRect(x: left, y: y - height, width: Self.width, height: height)
            context.clip(to: Path(roundedRect: hull, cornerRadius: min(Self.corner, height / 2), style: .continuous))
            if net > 0 {
                StudyTopicInk.draw(parts.isEmpty ? last : parts, in: CGRect(x: left, y: y - net, width: Self.width, height: net), focus: focus, with: context)
            }
            if height > net {
                var cap = context
                cap.opacity = 1 - 0.76 * focus
                let gap: CGFloat = net > 0 && height - net > 3 ? 1.5 : 0
                StudyTopicInk.others(in: CGRect(x: left, y: y - height, width: Self.width, height: height - net - gap), contrast: contrast, with: cap)
            }
        }
        .onChange(of: parts, initial: true) { _, next in if !next.isEmpty { last = next } }
    }
}
