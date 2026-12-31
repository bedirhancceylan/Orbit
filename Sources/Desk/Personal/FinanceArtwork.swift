import SwiftUI

/// Direction refers to the previous close. The first intraday sample may differ from it.
enum FinanceTone {
    case positive, negative, unchanged
    init(percent: Double) {
        self = percent > 0 ? .positive : percent < 0 ? .negative : .unchanged
    }
    var bright: Color {
        switch self {
        case .positive: return .rgb(0x6df8be)
        case .negative: return .rgb(0xff8c95)
        case .unchanged: return .rgb(0xa6cdff)
        }
    }
    /// The same colour as text, dark enough for the light finish.
    var ink: Color {
        let light: Int, dark: Int
        switch self {
        case .positive: (dark, light) = (0x6df8be, 0x096b58)
        case .negative: (dark, light) = (0xff8c95, 0xb3303f)
        case .unchanged: (dark, light) = (0xa6cdff, 0x2f5f9e)
        }
        return Color(nsColor: NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
    var symbol: String {
        switch self {
        case .positive: return "arrow.up.right"
        case .negative: return "arrow.down.right"
        case .unchanged: return "arrow.right"
        }
    }
}

/// Draw only measured intervals. Legacy observations and isolated ticks remain dots.
struct FinanceTrace: View, Animatable {
    let samples: [Double]
    let tone: FinanceTone
    var phase: Double
    var continuous: Bool = false
    var timeline: PersonalStock.Timeline? = nil
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    static func positions(_ samples: [Double], in frame: CGRect, axis: [Double]? = nil) -> [CGPoint] {
        let domain = axis.flatMap { values -> [Double]? in
            guard values.count == samples.count, PersonalStock.Timeline.validAxis(values) else { return nil }
            return values
        }
        return samples.enumerated().map { i, value in
            let fraction: Double
            if samples.count == 1 {
                fraction = 0.5
            } else if let domain, let first = domain.first, let last = domain.last {
                fraction = (domain[i] - first) / (last - first)
            } else {
                fraction = Double(i) / Double(samples.count - 1)
            }
            return CGPoint(x: frame.minX + frame.width * CGFloat(fraction),
                           y: frame.maxY - frame.height * CGFloat(value))
        }
    }

    /// Validate metadata read from storage before using it to slice the sample array.
    static func runs(_ samples: [Double], in frame: CGRect, timeline: PersonalStock.Timeline?,
                     continuous: Bool = false) -> [[CGPoint]] {
        let points = positions(samples, in: frame, axis: timeline?.axis)
        guard !points.isEmpty else { return [] }
        if continuous { return [points] }
        func dots() -> [[CGPoint]] { points.map { [$0] } }
        guard let timeline, timeline.axis.count == points.count,
              PersonalStock.Timeline.validAxis(timeline.axis),
              let lengths = timeline.runLengths else { return dots() }
        var result = [[CGPoint]]()
        var start = 0
        for length in lengths {
            guard length > 0, length <= points.count - start else { return dots() }
            result.append(Array(points[start..<(start + length)]))
            start += length
        }
        return start == points.count ? result : dots()
    }

    var body: some View {
        Canvas { context, size in
            // Room on every side for the last dot while it grows.
            let box = CGRect(x: 2, y: 7, width: size.width - 9, height: size.height - 14)
            let runs = Self.runs(samples, in: box, timeline: timeline, continuous: continuous)
            guard let end = runs.last?.last else { return }
            let color = tone.bright
            func disc(_ center: CGPoint, _ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            }
            for (index, run) in runs.enumerated() {
                guard let first = run.first, let last = run.last else { continue }
                guard run.count > 1 else {
                    if index != runs.count - 1 { context.fill(disc(first, min(2.5, max(0.8, box.width / CGFloat(samples.count) * 0.38))), with: .color(color)) }
                    continue
                }
                // The area ends at the last sample of this run.
                var line = Path()
                line.addLines(run)
                var area = line
                area.addLine(to: CGPoint(x: last.x, y: size.height))
                area.addLine(to: CGPoint(x: first.x, y: size.height))
                area.closeSubpath()
                context.fill(area, with: .linearGradient(Gradient(colors: [color.opacity(0.28), color.opacity(0)]),
                                                         startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            let radius = 4 + 2 * CGFloat(sin(phase * .pi))
            context.fill(disc(end, radius), with: .color(.white))
            context.stroke(disc(end, radius), with: .color(color), lineWidth: 2)
        }.accessibilityHidden(true)
    }
}

/// A minted denomination sign, not a rate history. ECB data is a single snapshot.
struct FinanceCoin: View {
    let code: String

    private var metal: (pale: Color, body: Color, edge: Color, stamp: Color) {
        switch code {
        case "USD": return (.rgb(0xe1ffdf), .rgb(0x7beac1), .rgb(0x288975), .rgb(0x114b47))
        case "TRY": return (.rgb(0xffebbf), .rgb(0xffaa78), .rgb(0xc05f4c), .rgb(0x742f24))
        case "GBP": return (.rgb(0xf5ebff), .rgb(0xc0adff), .rgb(0x745cca), .rgb(0x443180))
        case "CHF": return (.rgb(0xffffff), .rgb(0xc4daf2), .rgb(0x657fa7), .rgb(0x324469))
        default: return (.rgb(0xfff8cd), .rgb(0xffd264), .rgb(0xd28820), .rgb(0x7a410d))
        }
    }
    private var sign: String {
        ["EUR":"€", "USD":"$", "GBP":"£", "TRY":"₺", "CHF":"Fr"][code] ?? code
    }
    var body: some View {
        let alloy = metal
        return ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2 - 1)
                let r = min(size.width, size.height) / 2 - 2
                func disc(_ radius: CGFloat, _ offset: CGFloat = 0) -> Path {
                    Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius + offset,
                                           width: radius * 2, height: radius * 2))
                }
                let light = CGPoint(x: center.x - r * 0.57, y: center.y - r * 0.83)
                let shade = CGPoint(x: center.x + r * 0.57, y: center.y + r * 0.83)
                let bevel = Gradient(colors: [alloy.pale, alloy.body, alloy.edge, alloy.body, alloy.pale])
                context.fill(disc(r, 2.3), with: .linearGradient(
                    Gradient(colors: [alloy.stamp, alloy.body, alloy.edge, alloy.stamp, alloy.edge]),
                    startPoint: CGPoint(x: 1, y: 0), endPoint: CGPoint(x: size.width-1, y: 0)))
                context.fill(disc(r), with: .linearGradient(bevel, startPoint: light, endPoint: shade))
                context.stroke(disc(r - 0.45), with: .color(alloy.pale.opacity(0.62)), lineWidth: 0.8)
                var marks = Path()
                for tick in 0..<64 {
                    let angle = CGFloat(tick) * .pi / 32
                    func point(_ radius: CGFloat) -> CGPoint {
                        CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                    }
                    marks.move(to: point(r - 1.4))
                    marks.addLine(to: point(r - (tick.isMultiple(of: 4) ? 3.65 : 2.9)))
                }
                context.stroke(marks, with: .color(alloy.stamp.opacity(0.48)), lineWidth: 0.64)
                context.fill(disc(r - 4), with: .linearGradient(
                    Gradient(colors: [alloy.edge, alloy.body, alloy.pale, alloy.body]),
                    startPoint: light, endPoint: shade))
                context.stroke(disc(r - 4), with: .linearGradient(
                    Gradient(colors: [alloy.stamp.opacity(0.68), alloy.pale]), startPoint: light, endPoint: shade),
                    lineWidth: 0.9)
            }
            Text(verbatim: sign).font(.system(size: code == "CHF" ? 25 : 35, weight: .bold, design: .rounded))
                .foregroundStyle(alloy.stamp).shadow(color: alloy.pale, radius: 0.5, y: 1).offset(y: -1)
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}
