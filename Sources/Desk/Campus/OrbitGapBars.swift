import AppKit
import SwiftUI

/// The coloured bars of the ribbon while time runs. Each one breathes in the same round,
/// a little later than its neighbour. Ticks, plans and the marker are painted around them.
struct OrbitGapBars: NSViewRepresentable {
    struct Shape: Equatable {
        let start: CGFloat, end: CGFloat
        let ready: Bool
    }
    let shape: Shape
    let passed: [Range<CGFloat>]
    /// Seconds that the wave has run, at `uptime`. That is also the clock of the layers.
    let elapsed: Double, uptime: Double

    func makeNSView(context: Context) -> OrbitGapBarStage { OrbitGapBarStage(frame: .zero) }
    func updateNSView(_ view: OrbitGapBarStage, context: Context) { view.show(self) }
}

/// From one frame to the next a bar grows by less than a tenth of a point and its light changes
/// by about a hundredth, so it does with the frames of clouds.
@MainActor final class OrbitGapBarStage: LayerStage {
    private var bars: OrbitGapBars?
    private let done = CAShapeLayer()

    func show(_ next: OrbitGapBars) {
        let same = bars?.shape == next.shape && bars?.passed.isEmpty == next.passed.isEmpty
        if same, bars?.passed == next.passed { return }
        bars = next
        // A running session only makes the finished part longer.
        if same { CATransaction.begin(); CATransaction.setDisableActions(true); done.path = passedPath(); CATransaction.commit() } else { rebuild() }
    }
    private func passedPath() -> CGPath {
        let path = CGMutablePath()
        for span in bars?.passed ?? [] { path.addRect(CGRect(x: span.lowerBound, y: 0, width: span.upperBound - span.lowerBound, height: 44)) }
        return path
    }
    private func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    override func compose() {
        guard let stage = layer, let bars else { return }
        stage.sublayers = nil
        let start = bars.shape.start, width = bars.shape.end - start, ready = bars.shape.ready
        guard width > 0 else { return }
        let count = max(1, Int((width / 4.5).rounded())), pitch = width / CGFloat(count), bar = min(pitch * 0.79, 3.26)
        let period = OrbitGapRibbon.period, began = bars.uptime - bars.elapsed

        func gradient(_ stops: [(Int, CGFloat)]) -> CAGradientLayer {
            let layer = CAGradientLayer()
            layer.frame = CGRect(x: start, y: 0, width: width, height: 44)
            layer.colors = stops.map { color($0.0) }
            layer.locations = stops.map { NSNumber(value: Double($0.1)) }
            layer.startPoint = CGPoint(x: 0, y: 0.5)
            layer.endPoint = CGPoint(x: 1, y: 0.5)
            return layer
        }
        /// One set of bars. `opacity` depends on the light that travels along the ribbon.
        func row(_ tint: CGColor, cap: Bool = false, opacity: ((Double) -> Double)? = nil) -> CALayer {
            let row = CALayer()
            row.frame = CGRect(x: 0, y: 0, width: width, height: 44)
            for i in 0..<count {
                let unit = (Double(i) + 0.5) / Double(count), one = CALayer()
                func half(_ t: Double) -> CGFloat { OrbitGapRibbon.halfHeight(at: unit, phase: 0.07 + t, ready: ready) }
                one.backgroundColor = tint
                one.cornerRadius = cap ? min(0.75, (bar - 1) / 2) : bar / 2
                one.bounds = CGRect(x: 0, y: 0, width: cap ? bar - 1 : bar, height: 1.5)
                one.position = CGPoint(x: CGFloat(unit) * width, y: 22)
                row.addSublayer(one)
                if cap {
                    EndlessMotion.play(one, "position.y", every: period, began: began, frames: Cadence.sky, steps: 16) { 22 - half($0) + 1.25 }
                } else {
                    EndlessMotion.play(one, "bounds.size.height", every: period, began: began, frames: Cadence.sky, steps: 16) { 2 * half($0) }
                }
                if let opacity {
                    EndlessMotion.play(one, "opacity", every: period, began: began, frames: Cadence.sky, steps: 24) {
                        Float(opacity(0.5 + 0.5 * cos(2 * .pi * (unit - 0.07 - $0))))
                    }
                }
            }
            return row
        }
        let wash = gradient([(0x4ccde9, 0), (0x60f0d1, 0.54), (0xbbffce, 1)]), amplitude = ready ? 1 : 0.58
        wash.mask = row(color(0)) { 0.87 + 0.12 * $0 }
        let shine = row(color(0xd2fff3)) { amplitude * 0.48 * pow($0, 5) }, caps = row(color(0xffffff, 0.22), cap: true)
        shine.frame.origin.x = start
        caps.frame.origin.x = start
        for part in [wash, shine, caps] { stage.addSublayer(part) }
        if !bars.passed.isEmpty {
            let box = CALayer(), worked = gradient([(0x117d99, 0), (0x069b75, 1)])
            box.frame = CGRect(x: 0, y: 0, width: 292, height: 44)
            worked.mask = row(color(0))
            box.addSublayer(worked)
            done.path = passedPath()
            box.mask = done
            stage.addSublayer(box)
        }
    }
}
