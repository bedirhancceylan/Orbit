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
    static let room: CGFloat = 10
    let lines: [Line]
    /// Where the goal lies, and where its name stands beside it.
    let goal: CGFloat?, name: CGFloat?

    init(_ scale: StudyWeekScale, goal minutes: Int?, ground: CGFloat = StudyWeekChart.ground, tallest: CGFloat = StudyWeekChart.tallest) {
        func height(_ seconds: Double) -> CGFloat { ground - tallest * seconds / scale.seconds }
        // At most three lines, so two names always fit between them.
        let steps: [Double] = [1, 2, 5, 10, 15, 30, 60, 120, 240, 480, 720]
        let step = (steps.first { scale.seconds / 60 / $0 <= 3 } ?? 720) * 60
        lines = stride(from: step, through: scale.seconds, by: step).map { Line(seconds: $0, y: height($0)) }
        guard let minutes, Double(minutes * 60) <= scale.seconds else {
            goal = nil
            name = nil
            return
        }
        let place = height(Double(minutes * 60))
        goal = place
        // The value of a line stays at its line. The name of the goal makes way for it.
        guard let near = lines.map(\.y).min(by: { abs($0 - place) < abs($1 - place) }), abs(near - place) < Self.room else {
            name = place
            return
        }
        name = near + (place <= near ? -Self.room : Self.room)
    }

    func holdsGoal(_ line: Line) -> Bool { goal.map { abs($0 - line.y) < 0.5 } ?? false }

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

enum StudyWeekMotion {
    static let slide = 0.18
    static let change = 0.22
    static let turn = 0.26

    static func curve(_ duration: Double, reduced: Bool) -> Animation? {
        reduced ? nil : .timingCurve(0.22, 0.78, 0.22, 1, duration: duration)
    }
}

@MainActor
struct StudyWeekChart: View {
    nonisolated static let size = CGSize(width: 284, height: 118)
    /// The line that the bars stand on, and the tallest bar above it. The name of
    /// the goal fits above the highest line.
    nonisolated static let ground: CGFloat = 78, tallest: CGFloat = 62
    /// The values of the lines stand left of the days.
    nonisolated static let gutter: CGFloat = 40, step = (size.width - gutter) / 7
    let page: StudyPage
    let selection: Date
    var palette = StudyPalette()
    /// Everything but this topic steps back while a single one is followed.
    var chosen: String?
    var single = false
    let select: (Date) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var prior: StudyWeekScale?
    @State private var hovered: Int?
    @State private var height: CGFloat?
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

    private func choose(_ index: Int) {
        guard page.days.indices.contains(index) else { return }
        focused = index
        select(page.days[index].day)
    }

    var body: some View {
        let scale = StudyWeekScale(page: page, previous: prior)
        let selected = Self.index(selection, in: page)
        let direction: CGFloat = scale.monday < (prior?.monday ?? scale.monday) ? -1 : 1
        let language = OrbitFormat.current
        ZStack {
            StudyWeekPlot(page: page, scale: scale, selected: selected, palette: palette, chosen: chosen, single: single, english: language.english,
                          reduced: reduced, increasedContrast: contrast == .increased)
                .id(scale.monday)
                .transition(.asymmetric(
                    insertion: .offset(x: direction * 32).combined(with: .opacity),
                    removal: .opacity
                ))
                .animation(StudyWeekMotion.curve(StudyWeekMotion.turn, reduced: reduced), value: scale.monday)
                .accessibilityHidden(true)
                .allowsHitTesting(false)

            HStack(spacing: 0) {
                ForEach(page.days.indices, id: \.self) { index in
                    let reading = DayReading(index: index, page: page, selectedIndex: selected)
                    Button { choose(index) } label: {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(.white.opacity(hovered == index && selected != index ? 0.075 : 0))
                            .overlay(alignment: .top) {
                                if focused == index {
                                    Capsule().fill(.white).frame(width: 12, height: 2).padding(.top, 6)
                                }
                            }
                            .padding(.horizontal, 1)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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
                    .accessibilityLabel(Text(verbatim: reading.date))
                    .accessibilityValue(Text(verbatim: reading.value))
                    .accessibilityAddTraits(reading.selected ? .isSelected : [])
                    .accessibilityIdentifier(reading.identifier)
                    .onKeyPress(keys: [.leftArrow, .rightArrow, .home, .end]) { event in
                        switch event.key {
                        case .home: choose(0)
                        case .end: choose(6)
                        case .leftArrow:
                            guard index > 0 else { return .ignored }
                            choose(index - 1)
                        default:
                            guard index < 6 else { return .ignored }
                            choose(index + 1)
                        }
                        return .handled
                    }
                }
            }
            .padding(.leading, Self.gutter)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
        .overlay(alignment: .topLeading) {
            if let hovered, page.days.indices.contains(hovered) {
                let day = page.days[hovered], zone = page.calendar.timeZone
                let piece = height.flatMap { Self.piece(at: $0, of: day, scale: scale) }
                StudyBubble(parts: piece.map { Self.brief($0, zone: zone) } ?? [.figure(Self.brief(day, zone: zone))],
                            mark: piece.map { StudyDot(slot: palette[$0.topic], size: 7) },
                            center: Self.gutter + Self.step * (CGFloat(hovered) + 0.5)).offset(y: -9)
            }
        }
        // Keep the native drag-exclusion marker behind the SwiftUI surface;
        // ImageRenderer cannot draw an NSViewRepresentable over the graph.
        .background(Color.rgb(0x090A0D))
        .widgetInput()
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: scale, initial: true) { _, current in prior = current }
        // AppKit initially offers the first editable view. Enter the week
        // on the selected day, while preserving Tab navigation inside it.
        .onChange(of: focused) { old, next in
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

    private let step = StudyWeekChart.step, gutter = StudyWeekChart.gutter
    private let ice = Color.rgb(0x96DAFF), mint = Color.rgb(0x77EAD2)

    private func mark(_ text: String, _ color: Color, at y: CGFloat, weight: Font.Weight = .medium) -> some View {
        Text(verbatim: text).font(.system(size: 11, weight: weight)).foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(0.85)
            .frame(width: gutter - 3, alignment: .trailing).position(x: (gutter - 3) / 2, y: y)
    }

    var body: some View {
        let guides = StudyWeekGuides(scale, goal: page.goal)
        ZStack(alignment: .topLeading) {
            let outline = RoundedRectangle(cornerRadius: 14, style: .continuous)
            outline.fill(LinearGradient(colors: [ice.opacity(0.07), ice.opacity(0.19)],
                                        startPoint: .top, endPoint: .bottom))
                .overlay {
                    outline.strokeBorder(LinearGradient(colors: [ice, ice.opacity(0.55), ice],
                                                         startPoint: .top, endPoint: .bottom),
                                         lineWidth: increasedContrast ? 2 : 1.25)
                }
                .frame(width: step - 4, height: StudyWeekChart.size.height - 2)
                .offset(x: gutter + step * Double(selected) + 2, y: 1)
                .animation(StudyWeekMotion.curve(StudyWeekMotion.slide, reduced: reduced), value: selected)

            Canvas { context, size in
                let ground = StudyWeekChart.ground
                for y in guides.lines.map(\.y) + [ground] {
                    var guide = Path()
                    guide.move(to: CGPoint(x: gutter + 1, y: y))
                    guide.addLine(to: CGPoint(x: size.width - 5, y: y))
                    let solid = y == ground
                    context.stroke(guide, with: .color(.white.opacity(solid ? 0.21 : 0.14)),
                                   style: StrokeStyle(lineWidth: solid ? 0.75 : 1, lineCap: .round,
                                                      dash: solid ? [] : [1, 4]))
                }
                if let y = guides.goal {
                    var line = Path()
                    line.move(to: CGPoint(x: gutter + 1, y: y))
                    line.addLine(to: CGPoint(x: size.width - 3, y: y))
                    context.stroke(line, with: .color(mint.opacity(increasedContrast ? 1 : 0.75)),
                                   style: .init(lineWidth: 1.25, lineCap: .round, dash: [5, 4]))
                }
            }
            ForEach(guides.lines, id: \.seconds) { line in
                // A goal on the line shares its color with the value, so the two read as one.
                mark(StudyWeekGuides.text(line.seconds), guides.holdsGoal(line) ? mint : Color.rgb(0xA7AFBF), at: line.y)
            }
            if let name = guides.name {
                mark(orbitText("Hedef", "Goal"), mint, at: name, weight: .semibold)
            }
            HStack(spacing: 0) {
                ForEach(page.days.indices, id: \.self) { index in
                    let day = page.days[index]
                    let active = selected == index
                    let today = page.today == day.day
                    let level = StudyWeekLevel(day, scale: scale)
                    let color = active ? Color.white : today ? ice : Color.rgb(0xD6DCE8)
                    ZStack {
                        StudyWeekBar(level: level, future: day.future, missing: day.total == nil,
                                     contrast: increasedContrast, parts: StudyPart.of(day.pieces, palette: palette, chosen: chosen),
                                     focus: single ? 1 : 0)
                            .animation(StudyWeekMotion.curve(StudyWeekMotion.change, reduced: reduced), value: level)
                            .animation(StudyWeekMotion.curve(StudyWeekMotion.change, reduced: reduced), value: single)

                        Text(verbatim: StudyWeekChart.weekday(index, english: english))
                            .font(.system(size: 11, weight: active ? .bold : .medium))
                            .foregroundStyle(active || today ? color : Color.rgb(0xA7AFBF))
                            .position(x: step / 2, y: 88)
                        Text(verbatim: String(page.calendar.component(.day, from: day.day)))
                            .font(.system(size: 14, weight: active ? .bold : .semibold, design: .rounded))
                            .monospacedDigit().foregroundStyle(color)
                            .position(x: step / 2, y: 102.5)
                        if today {
                            Circle().fill(ice).frame(width: 4, height: 4)
                                .shadow(color: ice, radius: 2).position(x: step / 2, y: 112.5)
                        }
                    }
                    .frame(width: step, height: StudyWeekChart.size.height)
                }
            }.offset(x: gutter)
        }
        .frame(width: StudyWeekChart.size.width, height: StudyWeekChart.size.height)
    }
}

/// Interpolate both endpoints together. SwiftUI retargets from the visible
/// heights, including an undo that arrives before the collapse has finished.
private struct StudyWeekBar: View, Animatable {
    var level: StudyWeekLevel
    let future: Bool
    let missing: Bool
    let contrast: Bool
    /// Bottom to top, in the order of the day.
    var parts: [StudyPart] = []
    /// 1 while a topic is chosen. The other parts fade with it.
    var focus: Double = 0

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, Double> {
        get { .init(.init(level.study, level.total), focus) }
        set { level.study = newValue.first.first; level.total = newValue.first.second; focus = newValue.second }
    }

    var body: some View {
        Canvas { context, size in
            let x = size.width / 2
            let y = StudyWeekChart.ground
            // A positive duration smaller than one point still gets a luminous tip.
            let height = level.total > 0 ? max(1, level.total * StudyWeekChart.tallest) : 0
            let net = level.total > 0 ? height * (level.study / level.total) : 0
            let top = y - height
            let split = y - net
            if future {
                context.stroke(Path(ellipseIn: CGRect(x: x - 2, y: y - 9, width: 4, height: 4)),
                               with: .color(Color.rgb(0x707889)), lineWidth: 1)
                return
            }
            if missing {
                let dash = CGRect(x: x - 4, y: top - 7, width: 8, height: 1.5)
                context.fill(Path(roundedRect: dash, cornerRadius: 1), with: .color(.white))
            }
            guard height > 0 else {
                if !missing {
                    context.fill(Path(roundedRect: CGRect(x: x - 8, y: y - 2.5, width: 16, height: 2.5),
                                      cornerRadius: 1.25), with: .color(Color.rgb(0x737F93)))
                }
                return
            }
            let left = x - 11
            let rect = CGRect(x: left, y: top, width: 22, height: height)
            let hull = Path(roundedRect: rect, cornerRadius: min(7, height / 2), style: .continuous)
            let extra = height > net
            let glow = extra ? Color.rgb(0xD8C7FF) : StudyTopicInk.light(parts.last?.slot)
            // The upper edge shines, unless it belongs to something that steps back.
            let shine = !extra && parts.last?.chosen != false ? 1 : 1 - focus
            var light = context
            light.opacity = shine
            light.addFilter(.shadow(color: glow.opacity(0.32 * min(1, height / 10)), radius: 4))
            light.fill(Path(roundedRect: CGRect(x: x - 6, y: top, width: 12, height: min(2, height)),
                            cornerRadius: 1), with: .color(glow))
            context.clip(to: hull)
            if net > 0 {
                StudyTopicInk.draw(parts, in: CGRect(x: left, y: split, width: 22, height: net), focus: focus, with: context)
            }
            if extra {
                var cap = context
                cap.opacity = 1 - 0.76 * focus
                StudyTopicInk.others(in: CGRect(x: left, y: top, width: 22, height: height - net), contrast: contrast, with: cap)
                if net > 0 {
                    context.fill(Path(CGRect(x: left, y: split - 1, width: 22, height: 1)),
                                 with: .color(Color.rgb(0x151B3B)))
                }
            }
            context.stroke(hull, with: .color(.white.opacity(0.27)), lineWidth: 1)
            context.fill(Path(CGRect(x: left, y: top, width: 22, height: 1.5)),
                         with: .color(glow.opacity(0.95 * shine)))
        }
    }
}
