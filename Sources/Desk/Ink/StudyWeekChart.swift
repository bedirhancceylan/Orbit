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
    /// The line that the bars stand on, and the tallest bar above it.
    nonisolated static let ground: CGFloat = 78, tallest: CGFloat = 66
    let page: StudyPage
    let selection: Date
    var palette = StudyPalette()
    /// Everything else steps back while one topic is chosen.
    var chosen: String?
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

    static func spoken(_ day: StudyColumn, today: Date) -> String {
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
            if day.reset { parts.append(orbitText("Bu gün kartta sıfırlandı", "Reset on this card")) }
        }
        return parts.joined(separator: ", ")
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
    static func brief(_ piece: StudyPiece, zone: TimeZone) -> String {
        let format = OrbitFormat.current
        return StudyTopic.title(piece.topic) + " · " + StudyTime.text(piece.seconds) + " · " +
            format.time(piece.start, zone: zone) + "–" + format.time(piece.end, zone: zone)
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
            value = StudyWeekChart.spoken(item, today: page.today)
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
            StudyWeekPlot(page: page, scale: scale, selected: selected, palette: palette, chosen: chosen, english: language.english,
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
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
        .overlay(alignment: .topLeading) {
            if let hovered, page.days.indices.contains(hovered) {
                let day = page.days[hovered], zone = page.calendar.timeZone
                let piece = height.flatMap { Self.piece(at: $0, of: day, scale: scale) }
                StudyBubble(text: piece.map { Self.brief($0, zone: zone) } ?? Self.brief(day, zone: zone),
                            mark: piece.map { StudyDot(slot: palette[$0.topic], size: 7) },
                            center: Self.size.width / 7 * (CGFloat(hovered) + 0.5)).offset(y: -9)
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
    let english: Bool
    let reduced: Bool
    let increasedContrast: Bool

    private let step = StudyWeekChart.size.width / 7
    private let ice = Color.rgb(0x96DAFF)

    var body: some View {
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
                .offset(x: step * Double(selected) + 2, y: 1)
                .animation(StudyWeekMotion.curve(StudyWeekMotion.slide, reduced: reduced), value: selected)

            Canvas { context, size in
                let ground = StudyWeekChart.ground, tallest = StudyWeekChart.tallest
                for y in [ground - tallest, ground - tallest * 2 / 3, ground - tallest / 3, ground] {
                    var guide = Path()
                    guide.move(to: CGPoint(x: 5, y: y))
                    guide.addLine(to: CGPoint(x: size.width - 5, y: y))
                    let solid = y == ground
                    context.stroke(guide, with: .color(.white.opacity(solid ? 0.21 : 0.14)),
                                   style: StrokeStyle(lineWidth: solid ? 0.75 : 1, lineCap: .round,
                                                      dash: solid ? [] : [1, 4]))
                }
                if let goal = page.goal, Double(goal * 60) <= scale.seconds {
                    let y = ground - tallest * Double(goal * 60) / scale.seconds
                    var line = Path()
                    line.move(to: CGPoint(x: 3, y: y))
                    line.addLine(to: CGPoint(x: size.width - 3, y: y))
                    context.stroke(line, with: .color(Color.rgb(0x77EAD2).opacity(increasedContrast ? 1 : 0.75)),
                                   style: .init(lineWidth: 1.25, lineCap: .round, dash: [5, 4]))
                }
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
                                     focus: chosen == nil ? 0 : 1)
                            .animation(StudyWeekMotion.curve(StudyWeekMotion.change, reduced: reduced), value: level)
                            .animation(StudyWeekMotion.curve(StudyWeekMotion.change, reduced: reduced), value: chosen)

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
            }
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
            var light = context
            light.addFilter(.shadow(color: glow.opacity(0.32 * min(1, height / 10)), radius: 4))
            light.fill(Path(roundedRect: CGRect(x: x - 6, y: top, width: 12, height: min(2, height)),
                            cornerRadius: 1), with: .color(glow))
            context.clip(to: hull)
            if net > 0 {
                StudyTopicInk.draw(parts, in: CGRect(x: left, y: split, width: 22, height: net), focus: focus, with: context)
            }
            if extra {
                var cap = context
                cap.clip(to: Path(CGRect(x: left, y: top, width: 22, height: height - net)))
                cap.fill(Path(rect), with: .linearGradient(
                    Gradient(colors: [Color.rgb(0xDDCCFF), Color.rgb(0xAB94F5)]),
                    startPoint: CGPoint(x: x, y: top), endPoint: CGPoint(x: x, y: split)))
                var stripes = Path()
                for d in stride(from: split + 22, through: top, by: -5) {
                    stripes.move(to: CGPoint(x: left, y: d))
                    stripes.addLine(to: CGPoint(x: left + 22, y: d - 22))
                }
                cap.stroke(stripes, with: .color(Color.rgb(0x5D42A3).opacity(contrast ? 1 : 0.72)),
                           lineWidth: contrast ? 2 : 1.5)
                if net > 0 {
                    cap.fill(Path(CGRect(x: left, y: split - 1, width: 22, height: 1)),
                             with: .color(Color.rgb(0x151B3B)))
                }
            }
            context.stroke(hull, with: .color(.white.opacity(0.27)), lineWidth: 1)
            context.fill(Path(CGRect(x: left, y: top, width: 22, height: 1.5)),
                         with: .color(glow.opacity(0.95)))
        }
    }
}
