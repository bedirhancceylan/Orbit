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
        let palette = QuotaPalette(liquid.provider), surface = QuotaWave.baseline(level)
        func tint(_ color: Color, _ alpha: CGFloat = 1) -> CGColor { NSColor(color).withAlphaComponent(alpha).cgColor }
        // The same clock as the painted liquid, folded into one loop of whole periods.
        let clock = Date.timeIntervalSinceReferenceDate, began = CACurrentMediaTime() - clock.truncatingRemainder(dividingBy: loop)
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
            EndlessMotion.slide(shape, from: from * size, to: to * size, every: abs(layer.period), began: began)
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

        // The body, and in it the light that falls through the surface and wanders slowly.
        let body = CALayer(), colors = CAGradientLayer(), glow = CAGradientLayer()
        body.frame = square
        body.mask = wave(front, closed: true)
        colors.frame = CGRect(x: 0, y: surface - 5, width: size, height: size - surface + 5)
        colors.colors = [tint(palette.crest), tint(palette.body), tint(palette.foot)]
        colors.locations = [0, 0.42, 1]
        body.addSublayer(colors)
        // A crest can stand higher than the place where the colours begin.
        let crest = CALayer()
        crest.frame = CGRect(x: 0, y: surface - 12, width: size, height: 7.5)
        crest.backgroundColor = tint(palette.crest)
        body.insertSublayer(crest, below: colors)
        glow.type = .radial
        glow.bounds = CGRect(x: 0, y: 0, width: 80, height: 80 * 0.62)
        glow.position = CGPoint(x: size / 2, y: surface + 13)
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        // Fades like the painted light, which mixes towards clear in even steps.
        glow.colors = (0...8).map { tint(palette.edge, 0.34 * (1 - CGFloat($0) / 8)) }
        body.addSublayer(glow)
        well.addSublayer(body)
        func spot(_ share: Double) -> CGFloat { size * (0.5 + 0.24 * sin(2 * .pi * share + (right ? 1.9 : 0))) }
        EndlessMotion.play(glow, "position.x", every: loop / 2, began: began, steps: 48) { spot($0) }

        let depth = size - (surface + 6)
        if depth > 16 {
            for (index, count) in [7.0, 5, 8, 6].enumerated() {
                let bubble = CALayer(), radius = [1.5, 1.0, 1.9, 1.2][index], start = size * [0.36, 0.62, 0.50, 0.70][index]
                let offset = Double(index) * 0.29 + (right ? 0.13 : 0)
                // Each round begins at the bottom, where the bubble can not be seen yet.
                let period = loop / count, rise = began - offset * period
                bubble.bounds = CGRect(x: 0, y: 0, width: 2 * radius, height: 2 * radius)
                bubble.cornerRadius = radius
                bubble.backgroundColor = tint(palette.edge)
                EndlessMotion.play(bubble, "position", every: period, began: rise, steps: 32) { share in
                    NSValue(point: CGPoint(x: start + 2.4 * sin(2 * .pi * (2 * share + Double(index) * 0.3)), y: size - 5 - share * (depth - 8)))
                }
                EndlessMotion.play(bubble, "opacity", every: period, began: rise, steps: 16) { Float(0.34 * sin(.pi * $0)) }
                EndlessMotion.play(bubble, "transform.scale", every: period, began: rise, steps: 2) { 0.75 + 0.25 * $0 }
                well.addSublayer(bubble)
            }
        }

        let line = wave(front, closed: false, line: 1.5)
        line.strokeColor = tint(palette.edge)
        well.addSublayer(line)
        let glint = CALayer(), shine = CAGradientLayer(), thin = wave(front, closed: false, line: 0.7)
        glint.frame = square
        thin.strokeColor = CGColor(gray: 0, alpha: 1)
        glint.mask = thin
        shine.bounds = CGRect(x: 0, y: 0, width: 68, height: size)
        shine.position = CGPoint(x: size / 2, y: size / 2)
        shine.startPoint = CGPoint(x: 0, y: 0.5)
        shine.endPoint = CGPoint(x: 1, y: 0.5)
        shine.colors = [CGColor(gray: 1, alpha: 0), CGColor(gray: 1, alpha: 0.55), CGColor(gray: 1, alpha: 0)]
        EndlessMotion.play(shine, "position.x", every: loop / 2, began: began, steps: 48) { spot($0) }
        glint.addSublayer(shine)
        well.addSublayer(glint)
    }
}
