import SwiftUI

/// Fractional circular gauge. Its frame includes the full stroke.
struct GaugeRing: View {
    let value: Double
    let color: Color
    let width: CGFloat
    var track: Color = .white.opacity(0.13)
    var start: Double = -90
    var gap: Double = 0
    var cap: CGLineCap = .round

    var body: some View {
        let fraction = value.isFinite ? min(1, max(0, value)) : 0
        let span = 1 - min(360, max(0, gap)) / 360
        let line = StrokeStyle(lineWidth: width, lineCap: cap, lineJoin: .round)
        ZStack {
            Circle().trim(from: 0, to: span).stroke(track, style: line)
            if fraction > 0 {
                Circle().trim(from: 0, to: span * fraction).stroke(color, style: line)
            }
        }
        .padding(width / 2)
        .rotationEffect(.degrees(start))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The vertical scale and history come from the model, never from random numbers.
struct Spark: View {
    var values: [Double]
    var color: Color
    var width: CGFloat = 2
    var dot: Bool = false
    var dash: [CGFloat] = []
    var area: Double = 0

    nonisolated static func points(_ input:[Double],in size:CGSize,margin:CGFloat) -> [CGPoint] {
        guard size.width.isFinite,size.height.isFinite,margin.isFinite else { return [] }
        let values = input.filter(\.isFinite)
        let denominator = CGFloat(max(1,values.count - 1))
        let w = max(0,size.width - margin * 2)
        let h = max(0,size.height - margin * 2)
        return values.enumerated().map { index,number in
            let x = values.count == 1 ? 0.5 : CGFloat(index)/denominator
            return CGPoint(x:margin + w*x,y:margin + h*(1-min(1,max(0,number))))
        }
    }

    var body: some View {
        Canvas { ctx, size in
            let diameter = max(width * 2.35, 3.5)
            let margin = (dot || values.count == 1 ? diameter : width) / 2
            let points = Self.points(values,in:size,margin:margin)
            guard let first = points.first, let last = points.last else { return }
            var p = Path()
            p.move(to: first)
            for j in 1..<points.count {
                let a = points[max(0, j - 2)], b = points[j - 1], c = points[j]
                let d = points[min(j + 1, points.count - 1)]
                let rise = (c.x - b.x) / 3
                func safeY(_ n: CGFloat) -> CGFloat { max(min(b.y, c.y), min(n, max(b.y, c.y))) }
                p.addCurve(to: c, control1: CGPoint(x: b.x + rise, y: safeY(b.y + (c.y - a.y) / 6)),
                           control2: CGPoint(x: c.x - rise, y: safeY(c.y - (d.y - b.y) / 6)))
            }
            if area > 0 {
                var filled = p
                filled.addLine(to: CGPoint(x: last.x, y: size.height))
                filled.addLine(to: CGPoint(x: first.x, y: size.height))
                filled.closeSubpath()
                ctx.fill(filled, with: .linearGradient(Gradient(colors: [color.opacity(area), color.opacity(0)]),
                                                        startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            }
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
            if dot || points.count == 1 {
                ctx.fill(Path(ellipseIn: CGRect(x: last.x - diameter / 2, y: last.y - diameter / 2, width: diameter, height: diameter)), with: .color(color))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum MeterInk {
    static let cyan = Metrics.cyan
    static let lilac = Metrics.lilac
    static let amber = Metrics.amber
    static let mint = Metrics.mint
    static let green = Metrics.green
    static let blue = Color.rgb(0x5EA4F7)
    static let violet = Color.rgb(0xAD6BDC)
    static let channel = Color.white.opacity(0.102)
    static let secondary = Color.white.opacity(0.71)
    static let tertiary = Color.white.opacity(0.57)
}

struct MeterStack: View {
    var fractions: [Double]
    var colors: [Color]

    var body: some View {
        GeometryReader { g in
            HStack(spacing: 0) {
                ForEach(0..<min(fractions.count, colors.count), id: \.self) { i in
                    colors[i].frame(width: g.size.width * min(1, max(0, fractions[i])))
                }
                Spacer(minLength: 0)
            }
        }.background(MeterInk.channel).clipShape(Capsule())
            .allowsHitTesting(false)
    }
}
