import SwiftUI

/// Where hourly values stand. It draws nothing, so the line, its labels, the
/// pointer and the tests all ask the same points.
struct HourPlot: Equatable {
    let left: CGFloat
    let step: CGFloat
    /// The filled area ends there.
    let floor: CGFloat
    private(set) var points: [CGPoint?] = []

    /// At least `span` units between top and bottom, so a quiet day looks quiet.
    init(_ values: [Double?], left: CGFloat, step: CGFloat, top: CGFloat, bottom: CGFloat, floor: CGFloat, span: Double) {
        self.left = left
        self.step = step
        self.floor = floor
        let known = values.compactMap(\.self)
        let low = known.min() ?? 0, high = known.max() ?? 0
        let middle = (low + high) / 2, room = max(span, high - low)
        place(values) { value in
            let share = CGFloat((middle - value) / room)
            return (top + bottom) / 2 + share * (bottom - top)
        }
    }
    /// From zero to the largest value. A day of zeros lies on the floor.
    init(fromZero values: [Double?], left: CGFloat = 0, step: CGFloat, height: CGFloat, floor: CGFloat) {
        self.left = left
        self.step = step
        self.floor = floor
        let high = values.compactMap(\.self).max() ?? 0
        place(values) { value in
            let share = high > 0 ? CGFloat(value / high) : 0
            return floor - share * height
        }
    }
    private mutating func place(_ values: [Double?], _ height: (Double) -> CGFloat) {
        points = values.enumerated().map { index, value in
            guard let value else { return nil }
            return CGPoint(x: x(index), y: height(value))
        }
    }
    func x(_ index: Int) -> CGFloat { left + CGFloat(index) * step }

    /// The hours between two gaps. A missing hour is never bridged.
    var runs: [[CGPoint]] {
        points.split { $0 == nil }.map { $0.compactMap(\.self) }
    }
    /// Two control points for every step of a smooth line. It goes through each point and never beyond a neighbour,
    /// so it shows no value that nobody forecast.
    static func turns(_ run: [CGPoint]) -> [(CGPoint, CGPoint)] {
        let steps = zip(run, run.dropFirst()).map { from, to -> CGFloat in to.x > from.x ? (to.y - from.y) / (to.x - from.x) : 0 }
        /// Level at a peak. Elsewhere between the way before and the way after, nearer to the flatter one.
        func lean(_ index: Int) -> CGFloat {
            guard index > 0 else { return steps.first ?? 0 }
            guard index < steps.count else { return steps.last ?? 0 }
            let before = steps[index - 1], after = steps[index]
            return before * after > 0 ? 2 * before * after / (before + after) : 0
        }
        return steps.indices.map { index in
            let from = run[index], to = run[index + 1], third = (to.x - from.x) / 3
            return (CGPoint(x: from.x + third, y: from.y + lean(index) * third), CGPoint(x: to.x - third, y: to.y - lean(index + 1) * third))
        }
    }
    static func line(_ run: [CGPoint]) -> Path {
        var path = Path()
        guard let first = run.first else { return path }
        path.move(to: first)
        for (index, turn) in turns(run).enumerated() { path.addCurve(to: run[index + 1], control1: turn.0, control2: turn.1) }
        return path
    }
    /// The hour under the pointer, also one without a value.
    func nearest(_ x: CGFloat) -> Int? {
        guard !points.isEmpty, step > 0 else { return nil }
        return min(points.count - 1, max(0, Int(((x - left) / step).rounded())))
    }
}

/// Hourly values as one soft line with a quiet area below it.
struct HourCurve: View {
    let plot: HourPlot
    var lineWidth: CGFloat = 3
    var fill = 0.11
    var ink = WorkInk.ice
    /// The line may touch the edge of its place. The canvas is larger, so nothing is cut.
    private static let margin: CGFloat = 4

    var body: some View {
        Canvas { context, _ in
            context.translateBy(x: Self.margin, y: Self.margin)
            for run in plot.runs {
                guard let first = run.first, let last = run.last else { continue }
                if run.count == 1 {
                    let side = lineWidth * 1.5
                    context.fill(Path(ellipseIn: CGRect(x: first.x - side / 2, y: first.y - side / 2, width: side, height: side)), with: .color(ink))
                    continue
                }
                let line = HourPlot.line(run)
                var area = line
                area.addLine(to: CGPoint(x: last.x, y: plot.floor))
                area.addLine(to: CGPoint(x: first.x, y: plot.floor))
                area.closeSubpath()
                context.fill(area, with: .color(ink.opacity(fill)))
                context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            }
        }
        .padding(-Self.margin).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The same line as a shape, for hours without a gap. Another reading bends it, and it can be drawn from its beginning.
struct HourLine: Shape {
    let left: CGFloat, step: CGFloat
    var heights: HourHeights
    var animatableData: HourHeights {
        get { heights }
        set { heights = newValue }
    }

    init(_ plot: HourPlot) {
        left = plot.left
        step = plot.step
        heights = HourHeights(list: plot.points.compactMap { $0.map { Double($0.y) } })
    }
    func path(in room: CGRect) -> Path {
        HourPlot.line(heights.list.enumerated().map { CGPoint(x: left + CGFloat($0.offset) * step, y: CGFloat($0.element)) })
    }
}

/// All heights of one line on their way to the next ones.
struct HourHeights: VectorArithmetic {
    var list: [Double] = []
    static let zero = HourHeights()

    private static func each(_ a: Self, _ b: Self, _ sum: (Double, Double) -> Double) -> Self {
        func height(_ list: [Double], _ index: Int) -> Double { list.indices.contains(index) ? list[index] : 0 }
        return .init(list: (0..<max(a.list.count, b.list.count)).map { sum(height(a.list, $0), height(b.list, $0)) })
    }
    static func + (a: Self, b: Self) -> Self { each(a, b, +) }
    static func - (a: Self, b: Self) -> Self { each(a, b, -) }
    mutating func scale(by factor: Double) { for index in list.indices { list[index] *= factor } }
    var magnitudeSquared: Double { list.reduce(0) { $0 + $1 * $1 } }
}
