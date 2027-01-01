import AppKit
import SwiftUI

/// The bars of the band while time runs. Each one breathes in the same round,
/// a little later than its neighbour. Ticks, plans and the needle are painted around them.
struct OrbitGapBars: NSViewRepresentable {
    struct Shape: Equatable {
        let start: CGFloat, end: CGFloat
        var tint = CardLook.accent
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
        let list = OrbitGapRibbon.bars(from: bars.shape.start, to: bars.shape.end)
        guard !list.isEmpty else { return }
        let period = OrbitGapRibbon.period, began = bars.uptime - bars.elapsed, size = CGRect(x: 0, y: 0, width: 292, height: 44)

        /// One set of bars. `opacity` depends on the light that travels along the band.
        func row(_ tint: CGColor, opacity: ((Double) -> Double)? = nil) -> CALayer {
            let row = CALayer()
            row.frame = size
            for bar in list {
                let one = CALayer(), width = OrbitGapRibbon.Bar.width
                one.backgroundColor = tint
                one.cornerRadius = width / 2
                one.bounds = CGRect(x: 0, y: 0, width: width, height: 1.5)
                one.position = CGPoint(x: bar.center, y: 22)
                row.addSublayer(one)
                EndlessMotion.play(one, "bounds.size.height", every: period, began: began, frames: Cadence.sky, steps: 16) {
                    2 * bar.cover * OrbitGapRibbon.halfHeight(at: bar.unit, phase: 0.07 + $0, ready: false)
                }
                if let opacity {
                    EndlessMotion.play(one, "opacity", every: period, began: began, frames: Cadence.sky, steps: 24) {
                        Float(opacity(OrbitGapRibbon.light(at: bar.unit, phase: 0.07 + $0)))
                    }
                }
            }
            return row
        }
        stage.addSublayer(row(color(bars.shape.tint)) { 0.87 + 0.13 * $0 })
        stage.addSublayer(row(color(0xffffff), opacity: OrbitGapRibbon.shine))
        if !bars.passed.isEmpty {
            let worked = row(color(OrbitGapRibbon.worked(bars.shape.tint)))
            done.path = passedPath()
            worked.mask = done
            stage.addSublayer(worked)
        }
    }
}
