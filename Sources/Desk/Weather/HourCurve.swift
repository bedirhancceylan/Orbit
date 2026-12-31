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
    /// The line may touch the edge of its place. The canvas is larger, so nothing is cut.
    private static let margin: CGFloat = 4

    /// Level at every hour, the turn lies half way.
    static func line(_ run: [CGPoint]) -> Path {
        var path = Path()
        guard let first = run.first else { return path }
        path.move(to: first)
        for (from, to) in zip(run, run.dropFirst()) {
            let half = (from.x + to.x) / 2
            path.addCurve(to: to, control1: CGPoint(x: half, y: from.y), control2: CGPoint(x: half, y: to.y))
        }
        return path
    }

    var body: some View {
        Canvas { context, _ in
            context.translateBy(x: Self.margin, y: Self.margin)
            for run in plot.runs {
                guard let first = run.first, let last = run.last else { continue }
                if run.count == 1 {
                    let side = lineWidth * 1.5
                    context.fill(Path(ellipseIn: CGRect(x: first.x - side / 2, y: first.y - side / 2, width: side, height: side)), with: .color(WorkInk.ice))
                    continue
                }
                let line = Self.line(run)
                var area = line
                area.addLine(to: CGPoint(x: last.x, y: plot.floor))
                area.addLine(to: CGPoint(x: first.x, y: plot.floor))
                area.closeSubpath()
                context.fill(area, with: .color(WorkInk.ice.opacity(fill)))
                context.stroke(line, with: .color(WorkInk.ice), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            }
        }
        .padding(-Self.margin).allowsHitTesting(false).accessibilityHidden(true)
    }
}
