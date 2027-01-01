import AppKit
import SwiftUI

/// The curves of one reading, ready to be moved. They are built for the moment at which
/// the reading has arrived. Before that everything stands `shift` points further right.
struct NetworkTraceShape {
    struct Curve {
        let path: CGPath, before: CGPath
        let fill: CGPath?, fillBefore: CGPath?
        let incoming: Bool, idle: Bool
        /// Heights of the end of the line while it reaches the new reading.
        let ends: [CGFloat]
        let marked: Bool, single: Bool
        let last: CGPoint
    }
    let curves: [Curve]
    let shift: CGFloat
    let rescaled: Bool

    init(_ frame: NetworkTrafficFrame, plot: CGRect, mirrored: Bool = false) {
        let edge = frame.historyEdge
        let shift = edge.previous.map { plot.width * (edge.now - $0) / frame.window } ?? 0
        self.shift = shift
        let rescaled = shift > 0 && frame.previousScale != frame.scale
        self.rescaled = rescaled
        let floor = NetworkForm.floor(plot, mirrored: mirrored)
        curves = frame.runs.flatMap { run -> [Curve] in
            let idle = run.allSatisfy { $0.peak == 0 }
            return [true, false].compactMap { incoming -> Curve? in
                guard incoming || !idle, let sample = run.last else { return nil }
                func points(_ scale: NetworkTrafficFrame.Scale) -> [CGPoint] {
                    run.map { .init(x: plot.maxX - plot.width * (frame.now - $0.end) / frame.window,
                                    y: NetworkForm.level(scale.fraction(incoming ? $0.down : $0.up), incoming: incoming, plot: plot, mirrored: mirrored)) }
                }
                let live = sample.end == frame.now
                let now = points(frame.scale)
                var then = rescaled ? points(frame.previousScale) : now
                let growing = live && rescaled && now.count > 1
                if growing { then.removeLast() }
                func area(_ points: [CGPoint], _ line: Path) -> CGPath? {
                    guard now.count > 1, now.contains(where: { floor - $0.y > 1 }) else { return nil }
                    var area = line
                    area.addLine(to: .init(x: points[points.count - 1].x, y: floor))
                    area.addLine(to: .init(x: points[0].x, y: floor))
                    area.closeSubpath()
                    return area.cgPath
                }
                let line = NetworkTrace.path(now)
                var old = rescaled ? NetworkTrace.path(then) : line
                let ends: [CGFloat]
                if growing, let start = then.last, let end = now.last {
                    // Keep the same cubic count for Core Animation, but grow the new
                    // segment from the old tip. Its end stays at the right edge as
                    // the belt moves, without ever plotting a new rate on the old scale.
                    old.addCurve(to: start, control1: start, control2: start)
                    ends = [start.y, end.y]
                } else {
                    ends = live && shift > 0 ? Self.ends(now) : []
                }
                return Curve(path: line.cgPath, before: old.cgPath, fill: incoming ? area(now, line) : nil, fillBefore: incoming ? area(then, old) : nil,
                             incoming: incoming, idle: idle, ends: ends,
                             marked: live && NetworkForm.marked(now[now.count - 1].y, incoming: incoming, plot: plot, mirrored: mirrored), single: now.count == 1, last: now[now.count - 1])
            }
        }
    }

    /// Points in a second, at most, of the whole trace and of the marks at its end.
    func speed(over duration: TimeInterval) -> Double {
        // A new scale moves every height by a fifth or more.
        if rescaled { return .infinity }
        let rises = curves.filter(\.marked).flatMap { curve in
            zip(curve.ends, curve.ends.dropFirst()).map { abs($1 - $0) * CGFloat(curve.ends.count - 1) }
        }
        return Double(max(shift, rises.max() ?? 0)) / duration
    }

    /// With an unchanged scale only the belt moves. Follow the cubic at the right edge.
    private static func ends(_ points: [CGPoint]) -> [CGFloat] {
        guard points.count > 1 else { return [] }
        let a = points[points.count - 2], b = points[points.count - 1]
        let slope = NetworkTrace.tangents(points), third = (b.x - a.x) / 3
        let c1 = a.y + third * slope[points.count - 2], c2 = b.y - third * slope[points.count - 1]
        return (0...10).map { step -> CGFloat in
            let t = CGFloat(step) / 10, rest = 1 - t
            let left = rest * rest * (rest * a.y + 3 * t * c1)
            let right = t * t * (3 * rest * c2 + t * b.y)
            return left + right
        }
    }
}

/// The history of a card. It moves in layers while the card is live and is painted
/// once where nothing may move.
struct NetworkTraceView: View {
    let shown: NetworkTrafficFrame
    let colors: NetworkColors
    let mirrored: Bool, moving: Bool
    /// False until the card arrives. Then the trace comes out from left to right.
    var grown = true
    @Environment(\.accessibilityDifferentiateWithoutColor) private var apart

    var body: some View {
        Group {
            if moving {
                NetworkTraceLayers(frame: shown, look: colors.trace(mirrored: mirrored, apart: apart),
                                   duration: shown.revealDuration(live: true, reduced: false), grown: grown)
            } else {
                NetworkHistory(frame: shown, colors: colors, mirrored: mirrored, cursor: shown.historyEdge, motion: NetworkPlotMotion(shown))
            }
        }.id(shown.window)
    }
}

/// Between two readings the trace only moves to the left. It is drawn once for each of
/// them, and Core Animation moves that picture.
struct NetworkTraceLayers: NSViewRepresentable {
    struct Look: Equatable {
        let down: NSColor, up: NSColor, upMark: NSColor, idle: NSColor, core: NSColor, ink: NSColor
        let mirrored: Bool, apart: Bool

        func color(_ curve: NetworkTraceShape.Curve) -> NSColor { curve.idle ? idle : curve.incoming ? down : up }
        func width(_ curve: NetworkTraceShape.Curve) -> CGFloat { NetworkForm.width(incoming: curve.incoming, idle: curve.idle, mirrored: mirrored) }
        /// The side says enough on a mirrored chart.
        func dashed(_ curve: NetworkTraceShape.Curve) -> Bool { !curve.incoming && apart && !mirrored }
        /// From the top of the plot to its floor.
        func fade(_ curve: NetworkTraceShape.Curve) -> [CGColor] {
            let color = color(curve)
            return NetworkForm.fill(mirrored: mirrored).map { color.withAlphaComponent(CGFloat($0) * color.alphaComponent).cgColor }
        }
    }
    let frame: NetworkTrafficFrame
    let look: Look
    let duration: TimeInterval?
    var grown = true

    func makeNSView(context: Context) -> NetworkTraceHost { NetworkTraceHost(frame: .zero) }
    func updateNSView(_ view: NetworkTraceHost, context: Context) { view.show(frame, look, duration, grown: grown) }
}

@MainActor final class NetworkTraceHost: LayerStage {
    private let axis = CALayer(), window30 = CALayer(), belt = CALayer(), marks = CALayer()
    /// The lines with their fill, as one picture.
    private let trace = CALayer()
    private var shown: (frame: NetworkTrafficFrame, look: NetworkTraceLayers.Look, size: CGSize)?
    private var pending: TimeInterval?
    private var grown = true
    /// When the card arrived. Layers that are built again in the middle of it go on from there.
    private var arrived: CFTimeInterval?

    override init(frame: NSRect) {
        super.init(frame: frame)
        window30.masksToBounds = true
        window30.addSublayer(belt)
        for part in [axis, window30, marks] { layer?.addSublayer(part) }
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ frame: NetworkTrafficFrame, _ look: NetworkTraceLayers.Look, _ duration: TimeInterval?, grown: Bool = true) {
        if let shown, shown.frame == frame, shown.look == look, shown.size == bounds.size, self.grown == grown { return }
        if grown, !self.grown { arrived = EndlessMotion.moment.media }
        self.grown = grown
        // The same reading in another look or size does not arrive twice.
        pending = shown?.frame == frame ? nil : duration
        shown = (frame, look, bounds.size)
        rebuild()
    }
    override func layout() {
        super.layout()
        guard let shown, shown.size != bounds.size else { return }
        self.shown = (shown.frame, shown.look, bounds.size)
        rebuild()
    }
    /// The next reading moves in the new pace.
    override func changePace() {}

    override func compose() {
        guard let (frame, look, size) = shown, size.width > 6, size.height > 6 else { return }
        let plot = NetworkForm.plot(size, mirrored: look.mirrored), shape = NetworkTraceShape(frame, plot: plot, mirrored: look.mirrored)
        let duration = pending
        pending = nil
        axis.frame = CGRect(origin: .zero, size: size)
        axis.sublayers = NetworkForm.axis(frame, plot: plot, mirrored: look.mirrored).map { rule in
            let line = CAShapeLayer()
            line.path = rule.path.cgPath
            line.fillColor = nil
            line.strokeColor = look.ink.withAlphaComponent(rule.opacity).cgColor
            line.lineWidth = rule.width
            line.lineCap = rule.round ? .round : .butt
            line.lineDashPattern = rule.dash.isEmpty ? nil : rule.dash.map { NSNumber(value: Double($0)) }
            return line
        }
        // The line may be as wide as it is at both ends, nothing else leaves the plot.
        let rim = NetworkForm.width(incoming: true, idle: false, mirrored: look.mirrored) / 2
        window30.frame = CGRect(x: plot.minX - rim, y: 0, width: plot.width + 2 * rim, height: size.height)
        belt.removeAllAnimations()
        belt.frame = CGRect(x: rim - plot.minX, y: 0, width: size.width, height: size.height)
        belt.sublayers = nil
        marks.frame = CGRect(origin: .zero, size: size)
        marks.sublayers = nil
        arrive()

        let pace = Cadence.pace(duration.map { shape.speed(over: $0) * Double(zoom) } ?? 0), frames = Float(1 / Cadence.interval(pace))
        func move(_ layer: CALayer, _ key: String, from: Any?, to: Any?, steps: [Any]? = nil) {
            guard let duration else { return }
            let animation: CAPropertyAnimation
            if let steps {
                let path = CAKeyframeAnimation(keyPath: key)
                path.values = steps
                animation = path
            } else {
                let line = CABasicAnimation(keyPath: key)
                line.fromValue = from
                line.toValue = to
                animation = line
            }
            animation.duration = duration
            animation.timingFunction = CAMediaTimingFunction(name: .linear)
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: min(15, frames), maximum: frames, preferred: frames)
            layer.add(animation, forKey: key)
        }
        // An outline that changes needs layers of its own. They cost a second pass for every
        // frame, so a curve that only moves on is one picture.
        if shape.rescaled, duration != nil {
            trace.contents = nil
            for curve in shape.curves { reshape(curve, look, in: plot, move) }
        } else {
            // It starts `shift` further right and shows an older piece on the left.
            let left = (plot.minX - rim - shape.shift).rounded(.down), area = CGRect(x: left, y: 0, width: (plot.maxX + rim).rounded(.up) - left, height: size.height)
            trace.frame = area
            trace.contents = Self.picture(area.size, fineness) { context in
                context.translateBy(x: -area.minX, y: 0)
                for curve in shape.curves { Self.draw(curve, look, in: plot, context) }
            }
            belt.addSublayer(trace)
        }
        for curve in shape.curves where curve.marked && !curve.single {
            let end = dot(NetworkForm.radius(mirrored: look.mirrored), curve, look, in: marks), color = look.color(curve)
            if look.mirrored, !curve.incoming {
                end.backgroundColor = look.upMark.cgColor
            } else if !curve.incoming {
                end.backgroundColor = look.core.cgColor
                end.borderColor = color.cgColor
                end.borderWidth = NetworkForm.rim
            }
            if !curve.ends.isEmpty { move(end, "position.y", from: nil, to: nil, steps: curve.ends) }
        }
        if shape.shift > 0 { move(belt, "position.x", from: belt.position.x + shape.shift, to: belt.position.x) }
    }

    /// The window over the trace opens from left to right, and the marks land with its edge.
    private func arrive() {
        for part in [window30, marks] { part.removeAllAnimations(); part.isHidden = !grown }
        guard let arrived, EndlessMotion.moment.media < arrived + CardArrival.length else { return }
        let length = CardLook.Pace.arrive.rawValue, began = arrived + CardLook.wave(1, of: 2), room = window30.frame
        BriefMotion.play(window30, "bounds.size.width", from: 0, to: room.width, over: length, began: began)
        BriefMotion.play(window30, "position.x", from: room.minX, to: room.midX, over: length, began: began)
        let landing = CardLook.Pace.press.rawValue
        BriefMotion.play(marks, "opacity", from: 0, to: 1, over: landing, began: arrived + CardArrival.length - landing)
    }

    private func dot(_ radius: CGFloat, _ curve: NetworkTraceShape.Curve, _ look: NetworkTraceLayers.Look, in parent: CALayer) -> CALayer {
        let dot = CALayer()
        dot.bounds = CGRect(x: 0, y: 0, width: 2 * radius, height: 2 * radius)
        dot.cornerRadius = radius
        dot.backgroundColor = look.color(curve).cgColor
        dot.position = curve.last
        parent.addSublayer(dot)
        return dot
    }

    /// The same marks as `reshape` in a picture.
    private static func draw(_ curve: NetworkTraceShape.Curve, _ look: NetworkTraceLayers.Look, in plot: CGRect, _ context: CGContext) {
        let color = look.color(curve), width = look.width(curve)
        if curve.single {
            context.setFillColor(color.cgColor)
            context.fillEllipse(in: CGRect(x: curve.last.x - width / 2, y: curve.last.y - width / 2, width: width, height: width))
            return
        }
        if let fill = curve.fill, let fade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: look.fade(curve) as CFArray, locations: nil) {
            context.saveGState()
            context.addPath(fill)
            context.clip()
            context.drawLinearGradient(fade, start: .zero, end: CGPoint(x: 0, y: plot.maxY), options: [])
            context.restoreGState()
        }
        context.addPath(curve.path)
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setLineDash(phase: 0, lengths: look.dashed(curve) ? [5, 4] : [])
        context.strokePath()
    }

    /// A curve whose heights follow a new scale while it moves on.
    private func reshape(_ curve: NetworkTraceShape.Curve, _ look: NetworkTraceLayers.Look, in plot: CGRect,
                         _ move: (CALayer, String, Any?, Any?, [Any]?) -> Void) {
        let color = look.color(curve), width = look.width(curve)
        if curve.single { _ = dot(width / 2, curve, look, in: belt); return }
        if let fill = curve.fill {
            let fade = CAGradientLayer(), mask = CAShapeLayer()
            // The newest piece starts to the right of the plot.
            fade.frame = CGRect(x: 0, y: 0, width: plot.maxX, height: plot.maxY)
            fade.colors = look.fade(curve)
            mask.path = fill
            fade.mask = mask
            belt.addSublayer(fade)
            if let before = curve.fillBefore { move(mask, "path", before, fill, nil) }
        }
        let line = CAShapeLayer()
        line.path = curve.path
        line.fillColor = nil
        line.strokeColor = color.cgColor
        line.lineWidth = width
        line.lineCap = .round
        line.lineJoin = .round
        if look.dashed(curve) { line.lineDashPattern = [5, 4] }
        belt.addSublayer(line)
        move(line, "path", curve.before, curve.path, nil)
    }
}
