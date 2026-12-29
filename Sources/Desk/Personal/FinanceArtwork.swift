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
    var deep: Color {
        switch self {
        case .positive: return .rgb(0x12bca7)
        case .negative: return .rgb(0xfb536e)
        case .unchanged: return .rgb(0x6f97ec)
        }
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
            let box = CGRect(x: 1, y: 5, width: size.width - 9, height: size.height - 10)
            let runs = Self.runs(samples, in: box, timeline: timeline, continuous: continuous)
            guard let end = runs.last?.last else { return }
            let bright = tone.bright, dark = tone.deep
            let pulse = sin(phase * .pi)
            let radius: CGFloat = min(2.1, max(0.6, box.width / CGFloat(samples.count) * 0.38))
            var line = Path(), area = Path()
            for (index, run) in runs.enumerated() {
                guard let first = run.first, let last = run.last else { continue }
                if run.count == 1 {
                    if index != runs.count - 1 {
                        let rect = CGRect(x: first.x - radius, y: first.y - radius,
                                          width: radius * 2, height: radius * 2)
                        context.fill(Path(ellipseIn: rect), with: .color(bright.opacity(0.90)))
                    }
                    continue
                }
                // Each fill and its clipped hatching stop at this segment's last tick.
                line.move(to: first)
                area.move(to: first)
                for point in run.dropFirst() {
                    line.addLine(to: point)
                    area.addLine(to: point)
                }
                area.addLine(to: CGPoint(x: last.x, y: box.maxY))
                area.addLine(to: CGPoint(x: first.x, y: box.maxY))
                area.closeSubpath()
            }
            if !line.isEmpty {
                context.fill(area, with: .linearGradient(
                    Gradient(colors: [bright.opacity(0.46), dark.opacity(0.19), dark.opacity(0)]),
                    startPoint: CGPoint(x: 0, y: box.minY), endPoint: CGPoint(x: 0, y: box.maxY)))
                var ruled = context
                ruled.clip(to: area)
                var hatching = Path()
                for x in stride(from: box.minX, through: box.maxX, by: 3.5) {
                    hatching.move(to: CGPoint(x: x, y: box.minY))
                    hatching.addLine(to: CGPoint(x: x, y: box.maxY))
                }
                ruled.stroke(hatching, with: .linearGradient(
                    Gradient(colors: [bright.opacity(0.32), bright.opacity(0)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: box.maxY)), lineWidth: 0.6)
                // A short, non-looping reflection follows the true price trace.
                let x = CGFloat(phase) * (size.width + 44) - 22
                let light = Gradient(colors: [bright.opacity(0), .white.opacity(0.95), bright.opacity(0)])
                let shine = GraphicsContext.Shading.linearGradient(light,
                    startPoint: CGPoint(x: x - 19, y: 0), endPoint: CGPoint(x: x + 19, y: 0))
                let cap: CGLineCap = continuous ? .round : .butt
                let stroke = StrokeStyle(lineWidth: 2.05, lineCap: cap, lineJoin: .round)
                context.stroke(line, with: .color(dark.opacity(0.13)),
                               style: StrokeStyle(lineWidth: 5, lineCap: cap, lineJoin: .round))
                context.stroke(line, with: .linearGradient(Gradient(colors: [dark, bright, bright]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)), style: stroke)
                if pulse > 0.001 { context.stroke(line, with: shine, style: stroke) }
            }
            func disc(_ radius: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: end.x-radius, y: end.y-radius, width: radius*2, height: radius*2))
            }
            context.fill(disc(6.3 + CGFloat(pulse) * 1.4), with: .color(bright.opacity(0.18)))
            context.fill(disc(3.3), with: .color(bright))
            context.fill(disc(1.5), with: .color(.white.opacity(0.9)))
        }.accessibilityHidden(true)
    }
}

/// A minted denomination sign, not a rate history. ECB data is a single snapshot.
struct FinanceCoin: View, Animatable {
    let code: String
    var phase: Double
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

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
                let x = CGFloat(phase) * (size.width + 80) - 40
                if phase > 0.001 && phase < 0.999 {
                    context.fill(disc(r), with: .linearGradient(
                        Gradient(colors: [.clear, .white.opacity(0.74), .clear]),
                        startPoint: CGPoint(x: x - 12, y: 21), endPoint: CGPoint(x: x + 12, y: 33)))
                }
            }
            Text(verbatim: sign).font(.system(size: code == "CHF" ? 22 : 31, weight: .bold, design: .rounded))
                .foregroundStyle(alloy.stamp).shadow(color: alloy.pale, radius: 0.5, y: 1).offset(y: -1)
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}
