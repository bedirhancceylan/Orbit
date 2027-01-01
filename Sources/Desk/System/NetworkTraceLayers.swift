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

    init(_ frame: NetworkTrafficFrame, plot: CGRect) {
        let edge = frame.historyEdge
        let shift = edge.previous.map { plot.width * (edge.now - $0) / frame.window } ?? 0
        self.shift = shift
        rescaled = shift > 0 && frame.previousScale != frame.scale
        curves = frame.runs.flatMap { run -> [Curve] in
            let idle = run.allSatisfy { $0.peak == 0 }
            return [true, false].compactMap { incoming -> Curve? in
                guard incoming || !idle, let sample = run.last else { return nil }
                func points(_ scale: NetworkTrafficFrame.Scale) -> [CGPoint] {
                    run.map { .init(x: plot.maxX - plot.width * (frame.now - $0.end) / frame.window,
                                    y: plot.maxY - plot.height * scale.fraction(incoming ? $0.down : $0.up)) }
                }
                let now = points(frame.scale), then = points(frame.previousScale)
                func area(_ points: [CGPoint], _ line: Path) -> CGPath? {
                    guard points.count > 1, now.contains(where: { plot.maxY - $0.y > 1 }) else { return nil }
                    var area = line
                    area.addLine(to: .init(x: points[points.count - 1].x, y: plot.maxY))
                    area.addLine(to: .init(x: points[0].x, y: plot.maxY))
                    area.closeSubpath()
                    return area.cgPath
                }
                let line = NetworkTrace.path(now), old = NetworkTrace.path(then)
                let live = sample.end == frame.now
                return Curve(path: line.cgPath, before: old.cgPath, fill: incoming ? area(now, line) : nil, fillBefore: incoming ? area(then, old) : nil,
                             incoming: incoming, idle: idle, ends: live && shift > 0 ? Self.ends(now, then) : [],
                             marked: live && plot.maxY - now[now.count - 1].y >= 3, single: now.count == 1, last: now[now.count - 1])
            }
        }
    }

    /// Where the newest piece of the curve crosses the right edge, in even steps of time.
    private static func ends(_ now: [CGPoint], _ then: [CGPoint]) -> [CGFloat] {
        guard now.count > 1 else { return [] }
        func height(_ points: [CGPoint], _ t: CGFloat) -> CGFloat {
            let a = points[points.count - 2], b = points[points.count - 1]
            let slope = NetworkTrace.tangents(points), rest = 1 - t, third = (b.x - a.x) / 3
            let c1 = a.y + third * slope[points.count - 2], c2 = b.y - third * slope[points.count - 1]
            return rest * rest * rest * a.y + 3 * rest * rest * t * c1 + 3 * rest * t * t * c2 + t * t * t * b.y
        }
        return (0...10).map { step in
            let t = CGFloat(step) / 10
            return height(then, t) * (1 - t) + height(now, t) * t
        }
    }
}

/// The history of a card. It moves in layers while the card is live and is painted
/// once where nothing may move.
struct NetworkTraceView: View {
    let shown: NetworkTrafficFrame
    let colors: NetworkColors
    let compact: Bool, moving: Bool
    @Environment(\.accessibilityDifferentiateWithoutColor) private var apart

    var body: some View {
        Group {
            if moving {
                NetworkTraceLayers(frame: shown, look: colors.trace(compact: compact, apart: apart),
                                   duration: shown.revealDuration(live: true, reduced: false))
            } else {
                NetworkHistory(frame: shown, colors: colors, compact: compact, cursor: shown.historyEdge, motion: NetworkPlotMotion(shown))
            }
        }.id(shown.window)
    }
}

/// Between two readings the trace only moves to the left. It is drawn once for each of
/// them and Core Animation moves it, at the pace of any display and without Orbit.
struct NetworkTraceLayers: NSViewRepresentable {
    struct Look: Equatable {
        let down: NSColor, up: NSColor, idle: NSColor, grid: NSColor, core: NSColor, ink: NSColor
        let compact: Bool, apart: Bool
    }
    let frame: NetworkTrafficFrame
    let look: Look
    let duration: TimeInterval?

    func makeNSView(context: Context) -> NetworkTraceHost { NetworkTraceHost(frame: .zero) }
    func updateNSView(_ view: NetworkTraceHost, context: Context) { view.show(frame, look, duration) }
}

@MainActor final class NetworkTraceHost: NSView {
    private let grid = CAShapeLayer(), knee = CAShapeLayer(), cut = CAShapeLayer(), window30 = CALayer(), belt = CALayer(), marks = CALayer()
    private var shown: (frame: NetworkTrafficFrame, look: NetworkTraceLayers.Look, size: CGSize)?
    private var pending: TimeInterval?
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        window30.masksToBounds = true
        window30.addSublayer(belt)
        for part in [grid, knee, cut, window30, marks] { layer?.addSublayer(part) }
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ frame: NetworkTrafficFrame, _ look: NetworkTraceLayers.Look, _ duration: TimeInterval?) {
        if let shown, shown.frame == frame, shown.look == look, shown.size == bounds.size { return }
        // The same reading in another look or size does not arrive twice.
        pending = shown?.frame == frame ? nil : duration
        shown = (frame, look, bounds.size)
        build()
    }
    override func layout() {
        super.layout()
        guard let shown, shown.size != bounds.size else { return }
        self.shown = (shown.frame, shown.look, bounds.size)
        build()
    }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); build() }

    private func build() {
        guard let (frame, look, size) = shown, size.width > 6, size.height > 6 else { return }
        let plot = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3), shape = NetworkTraceShape(frame, plot: plot)
        let scale = window?.backingScaleFactor ?? 2, duration = pending
        pending = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        grid.isHidden = !frame.hasActivity
        let lines = CGMutablePath()
        for i in 1...3 {
            let x = plot.minX + plot.width * CGFloat(i) / 4
            lines.move(to: .init(x: x, y: 0))
            lines.addLine(to: .init(x: x, y: plot.maxY))
        }
        grid.path = lines
        grid.strokeColor = look.grid.cgColor
        grid.lineWidth = 1
        grid.lineDashPattern = [1, 4]
        grid.contentsScale = scale
        let compressed = NetworkForm.knee(frame.scale, plot: plot)
        knee.path = compressed?.line.cgPath
        knee.strokeColor = look.ink.withAlphaComponent(0.3).cgColor
        knee.lineWidth = 1
        knee.lineDashPattern = [3, 3]
        knee.contentsScale = scale
        cut.path = compressed?.cut.cgPath
        cut.strokeColor = look.ink.withAlphaComponent(0.75).cgColor
        cut.fillColor = nil
        cut.lineWidth = NetworkForm.rim
        cut.lineCap = .round
        cut.contentsScale = scale
        // The line may be as wide as it is at both ends, nothing else leaves the plot.
        let rim = NetworkForm.width(incoming: true, idle: false, compact: look.compact) / 2
        window30.frame = CGRect(x: plot.minX - rim, y: 0, width: plot.width + 2 * rim, height: size.height)
        belt.removeAllAnimations()
        belt.frame = CGRect(x: rim - plot.minX, y: 0, width: size.width, height: size.height)
        belt.sublayers = nil
        marks.frame = CGRect(origin: .zero, size: size)
        marks.sublayers = nil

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
            layer.add(animation, forKey: key)
        }
        for curve in shape.curves {
            let color = curve.idle ? look.idle : curve.incoming ? look.down : look.up
            let width = NetworkForm.width(incoming: curve.incoming, idle: curve.idle, compact: look.compact)
            func dot(_ radius: CGFloat, in parent: CALayer) -> CALayer {
                let dot = CALayer()
                dot.bounds = CGRect(x: 0, y: 0, width: 2 * radius, height: 2 * radius)
                dot.cornerRadius = radius
                dot.backgroundColor = color.cgColor
                dot.position = curve.last
                dot.contentsScale = scale
                parent.addSublayer(dot)
                return dot
            }
            if curve.single { _ = dot(width / 2, in: belt); continue }
            if let fill = curve.fill {
                let fade = CAGradientLayer(), mask = CAShapeLayer()
                // The newest piece starts to the right of the plot.
                fade.frame = CGRect(x: 0, y: 0, width: plot.maxX, height: plot.maxY)
                fade.colors = [color.withAlphaComponent(CGFloat(NetworkForm.fill) * color.alphaComponent).cgColor, color.withAlphaComponent(0.01 * color.alphaComponent).cgColor]
                mask.path = fill
                mask.contentsScale = scale
                fade.mask = mask
                belt.addSublayer(fade)
                if shape.rescaled, let before = curve.fillBefore { move(mask, "path", from: before, to: fill) }
            }
            let line = CAShapeLayer()
            line.path = curve.path
            line.fillColor = nil
            line.strokeColor = color.cgColor
            line.lineWidth = width
            line.lineCap = .round
            line.lineJoin = .round
            line.contentsScale = scale
            if !curve.incoming, look.apart { line.lineDashPattern = [5, 4] }
            belt.addSublayer(line)
            if shape.rescaled { move(line, "path", from: curve.before, to: curve.path) }
            if curve.marked {
                let end = dot(NetworkForm.radius, in: marks)
                if !curve.incoming {
                    end.backgroundColor = look.core.cgColor
                    end.borderColor = color.cgColor
                    end.borderWidth = NetworkForm.rim
                }
                if !curve.ends.isEmpty { move(end, "position.y", from: nil, to: nil, steps: curve.ends) }
            }
        }
        if shape.shift > 0 { move(belt, "position.x", from: belt.position.x + shape.shift, to: belt.position.x) }
    }
}
