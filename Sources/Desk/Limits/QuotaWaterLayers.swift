import AppKit
import SwiftUI

/// The liquid at rest on one level. Every surface is a fixed wave that only travels
/// sideways, so its outline is made once and Core Animation moves it. While a level
/// changes, `QuotaLiquid` paints the slope and the way there.
struct QuotaLiquidLayers: NSViewRepresentable, Equatable {
    let provider: LimitProvider
    let level: Double
    let right: Bool

    func makeNSView(context: Context) -> QuotaLiquidStage { QuotaLiquidStage(frame: .zero) }
    func updateNSView(_ view: QuotaLiquidStage, context: Context) { view.show(self) }
}

@MainActor final class QuotaLiquidStage: LayerStage {
    private var liquid: QuotaLiquidLayers?

    func show(_ next: QuotaLiquidLayers) {
        guard next != liquid else { return }
        liquid = next
        rebuild()
    }

    /// A wave of three periods. At rest its left edge is the left edge of the well.
    private func outline(_ layer: QuotaWave.Layer, level: Double, closed: Bool) -> CGPath {
        let size = QuotaWave.diameter, path = CGMutablePath()
        for step in 0...(3 * 52) {
            let unit = Double(step) / 52
            let point = CGPoint(x: unit * size, y: QuotaWave.height(unit, level: level, layer: layer, phase: 0, tilt: 0))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        if closed {
            path.addLine(to: CGPoint(x: 3 * size, y: size))
            path.addLine(to: CGPoint(x: 0, y: size))
            path.closeSubpath()
        }
        return path
    }

    override func compose() {
        guard let stage = layer, let liquid else { return }
        stage.sublayers = nil
        guard liquid.level > 0, liquid.level < 1 else { return }
        let size = QuotaWave.diameter, level = liquid.level, right = liquid.right, loop = QuotaWave.loop
        let palette = QuotaPalette(liquid.provider, level: level), surface = QuotaWave.baseline(level)
        func tint(_ color: Color, _ alpha: CGFloat = 1) -> CGColor { NSColor(color).withAlphaComponent(alpha).cgColor }
        // The same clock as the painted liquid, folded into one loop of whole periods.
        let moment = EndlessMotion.moment, began = moment.media - moment.date.truncatingRemainder(dividingBy: loop)
        let square = CGRect(x: 0, y: 0, width: size, height: size)
        let well = CALayer()
        well.frame = square
        well.cornerRadius = size / 2
        well.masksToBounds = true
        stage.addSublayer(well)

        func wave(_ layer: QuotaWave.Layer, closed: Bool, line: CGFloat = 0) -> CAShapeLayer {
            let shape = CAShapeLayer()
            shape.path = outline(layer, level: level, closed: closed)
            shape.anchorPoint = .zero
            shape.bounds = CGRect(x: 0, y: 0, width: 3 * size, height: size)
            shape.position = .zero
            shape.fillColor = closed ? CGColor(gray: 0, alpha: 1) : nil
            shape.lineWidth = line
            let turns = QuotaWave.phase(0, layer: layer, right: right) / (2 * .pi), rest = turns - turns.rounded(.down)
            // A growing phase shows a later part of the wave, so the outline goes to the left.
            let from = layer.period > 0 ? -rest : -(rest + 1), to = layer.period > 0 ? -(rest + 1) : -rest
            // A crest rises by less than eight points in a second, so it does with the frames of clouds.
            EndlessMotion.slide(shape, from: from * size, to: to * size, every: abs(layer.period), began: began, frames: Cadence.sky)
            return shape
        }
        let layers = QuotaWave.layers(liquid.provider)
        for (index, layer) in layers.dropLast().enumerated() {
            let fill = wave(layer, closed: true), line = wave(layer, closed: false, line: 0.9)
            fill.fillColor = tint(palette.rear, index == 0 ? 0.42 : 0.62)
            line.strokeColor = tint(palette.edge, index == 0 ? 0.34 : 0.55)
            well.addSublayer(fill)
            well.addSublayer(line)
        }
        guard let front = layers.last else { return }

        // Only the surface moves. The depth under it stands still and hides no edge, so nothing needs a mask.
        let body = wave(front, closed: true), line = wave(front, closed: false, line: 1.5)
        body.fillColor = tint(palette.crest)
        line.strokeColor = tint(palette.edge, 0.8)
        well.addSublayer(body)
        let top = surface + QuotaWave.skin
        if top < size {
            let depth = CAGradientLayer()
            depth.frame = CGRect(x: 0, y: top, width: size, height: size - top)
            depth.colors = [tint(palette.body, 0), tint(palette.body), tint(palette.foot)]
            depth.locations = [0, 0.42, 1]
            well.addSublayer(depth)
        }
        well.addSublayer(line)
    }
}
