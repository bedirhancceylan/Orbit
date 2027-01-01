import AppKit
import SwiftUI

/// One planned bar above the clock of Nova. Its height follows the wave that travels
/// through the ribbon, and so does its light where time has passed.
struct GapCounterBar: Equatable {
    static let width: CGFloat = 3.35, length: CGFloat = 280
    let x: CGFloat
    /// Its place within its own part of the plan.
    let unit: Double
    let tint: Color
    /// Nothing where the light of the wave arrives.
    let opacity: Double?

    func height(_ phase: Double) -> CGFloat { 1.48 * OrbitGapRibbon.halfHeight(at: unit, phase: phase, ready: false) }
    func light(_ phase: Double) -> Double {
        opacity ?? 0.80 + 0.20 * cos((Double(x / Self.length) * 2.4 - phase) * 2 * .pi)
    }
}

/// The planned bars while their counter runs. Core Animation plays the wave. The axis, the
/// laps and the marker are painted above them once in a second.
struct GapCounterBars: NSViewRepresentable {
    let bars: [GapCounterBar]
    /// What the counter had counted at `now`.
    let elapsed: Double
    let now: Date

    func makeNSView(context: Context) -> GapCounterBarStage { GapCounterBarStage(frame: .zero) }
    func updateNSView(_ view: GapCounterBarStage, context: Context) {
        view.show(self) { $0.resolve(in: context.environment).cgColor }
    }
}

@MainActor final class GapCounterBarStage: LayerStage {
    private var bars: [GapCounterBar] = [], layers: [CALayer] = []
    /// Media time at which the wave was at its start.
    private var began = -1.0

    /// The next second finds no bars and plays all of them in the new pace.
    override func changePace() { bars = [] }

    /// Every second brings the same bars again. Only one that the time has reached changes.
    func show(_ next: GapCounterBars, _ color: (Color) -> CGColor) {
        let moment = EndlessMotion.moment, period = OrbitGapRibbon.period
        let start = moment.media - next.elapsed - (moment.date - next.now.timeIntervalSinceReferenceDate)
        let rounds = (start - began) / period, moved = bars.isEmpty || abs(rounds - rounds.rounded()) * period > 0.05
        if moved { began = start }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        while layers.count > next.bars.count { layers.removeLast().removeFromSuperlayer() }
        while layers.count < next.bars.count {
            let bar = CALayer()
            bar.cornerRadius = GapCounterBar.width / 2
            bar.bounds = CGRect(x: 0, y: 0, width: GapCounterBar.width, height: 1)
            layer?.addSublayer(bar)
            layers.append(bar)
        }
        for (i, bar) in next.bars.enumerated() where moved || !bars.indices.contains(i) || bars[i] != bar {
            let one = layers[i]
            one.backgroundColor = color(bar.tint)
            one.position = CGPoint(x: 6 + bar.x, y: 14)
            EndlessMotion.play(one, "bounds.size.height", every: period, began: began, frames: Cadence.drift, steps: 16) { bar.height($0) }
            if let still = bar.opacity {
                one.removeAnimation(forKey: "opacity")
                one.opacity = Float(still)
            } else {
                EndlessMotion.play(one, "opacity", every: period, began: began, frames: Cadence.drift, steps: 16) { Float(bar.light($0)) }
            }
        }
        bars = next.bars
    }
}
