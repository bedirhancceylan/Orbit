import AppKit
import SwiftUI

/// The light that runs through the charged cells while the battery charges. Each cell has a
/// white layer of its own, and Core Animation fades it in and out. `BatteryCells` can paint
/// one moment of the same light.
struct BatterySweep: NSViewRepresentable {
    /// One run takes this long. After it the battery rests until the round is over.
    static let run = 1.7
    static var round: Double { Cadence.saving ? 10 : 5 }
    let level: Double
    /// Media time of the first run. Without it the light starts when the card is seen.
    var began: TimeInterval? = nil

    /// Where the light is after a share of its run, from 0 to 1.
    static func way(_ share: Double) -> Double { UnitCurve.easeInOut.value(at: min(1, max(0, share))) }

    func makeNSView(context: Context) -> BatterySweepStage { BatterySweepStage(frame: .zero) }
    func updateNSView(_ view: BatterySweepStage, context: Context) { view.show(level, began) }
}

@MainActor final class BatterySweepStage: LayerStage {
    private var level = -1.0, began = 0.0, room = CGSize.zero

    func show(_ next: Double, _ start: TimeInterval?) {
        guard next != level else { return }
        if let start { began = start } else if level < 0 { began = EndlessMotion.moment.media }
        level = next
        rebuild()
    }
    override func layout() {
        super.layout()
        if room != bounds.size { rebuild() }
    }

    override func compose() {
        guard let stage = layer, level >= 0, bounds.width > 0 else { return }
        room = bounds.size
        stage.sublayers = nil
        let round = BatterySweep.round, steps = 68, share = BatterySweep.run / round
        // Fine steps while the light runs, and one long one for the rest.
        let times = (0...steps).map { Double($0) / Double(steps) * share } + [1]
        let passed = (EndlessMotion.moment.media - began) / BatterySweep.round, now = (passed - passed.rounded(.down)) / share
        for index in 0..<20 {
            let fraction = BatteryCells.fraction(at: index, level: level)
            guard fraction > 0 else { break }
            let box = BatteryCells.box(index, in: bounds.size), cell = CALayer(), light = CALayer()
            cell.frame = box
            cell.cornerRadius = BatteryCells.corner(box.width)
            cell.masksToBounds = true
            light.frame = CGRect(x: 0, y: 0, width: box.width * fraction, height: box.height)
            light.backgroundColor = CGColor(gray: 1, alpha: 1)
            light.opacity = now < 1 ? Float(BatteryCells.light(index, level: level, sweep: BatterySweep.way(now))) : 0
            let values = (0...steps).map { Float(BatteryCells.light(index, level: level, sweep: BatterySweep.way(Double($0) / Double(steps)))) } + [0]
            EndlessMotion.play(light, "opacity", every: round, began: began, values: values, at: times)
            cell.addSublayer(light)
            stage.addSublayer(cell)
        }
    }
}
