import AppKit
import SwiftUI

/// One of the two lights behind the music stage. While music plays it breathes, and Core
/// Animation does that alone. A light that stands still is painted.
struct StageGlow: NSViewRepresentable {
    static let radius = 110.0, pace = 1.8
    let color: Color
    /// The strength in the dark, without the breath.
    let rest: Double

    /// How strong the light is at a time of the system.
    static func strength(_ uptime: Double, rest: Double) -> Double { rest + 0.13 + 0.085 * sin(uptime * pace) }
    /// The share of that strength at which the painted light stood before the music.
    static func dawn(_ uptime: Double, rest: Double) -> Double { rest / strength(uptime, rest: rest) }

    func makeNSView(context: Context) -> StageGlowView { StageGlowView(frame: .zero) }
    func updateNSView(_ view: StageGlowView, context: Context) { view.show(color.resolve(in: context.environment), rest) }
}

@MainActor final class StageGlowView: LayerStage {
    private var color: Color.Resolved?, rest = 0.0, room = CGSize.zero

    func show(_ next: Color.Resolved, _ strength: Double) {
        guard next != color || strength != rest else { return }
        (color, rest) = (next, strength)
        rebuild()
    }
    override func layout() {
        super.layout()
        if room != bounds.size { rebuild() }
    }
    /// Music begins. The light grows from where the painted one stood and does not jump into its breath.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Without its strength it would begin in the dark.
        guard window != nil, rest > 0 else { return }
        let dawn = CABasicAnimation(keyPath: "opacity")
        dawn.fromValue = StageGlow.dawn(EndlessMotion.moment.media, rest: rest)
        dawn.toValue = 1
        dawn.duration = 0.6
        dawn.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
        layer?.add(dawn, forKey: "dawn")
    }

    override func compose() {
        guard let stage = layer, let color, bounds.width > 0, bounds.height > 0 else { return }
        room = bounds.size
        stage.sublayers = nil
        let light = CAGradientLayer(), clear = CGColor(srgbRed: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: 0)
        light.type = .radial
        light.frame = bounds
        light.startPoint = CGPoint(x: 0.5, y: 0.5)
        light.endPoint = CGPoint(x: 0.5 + StageGlow.radius / bounds.width, y: 0.5 + StageGlow.radius / bounds.height)
        light.colors = [color.cgColor, clear]
        light.locations = [NSNumber(value: 2 / StageGlow.radius), 1]
        let period = 2 * Double.pi / StageGlow.pace, rest = rest
        // The time of the system is the time of the layers, so a breath goes on where it was.
        EndlessMotion.play(light, "opacity", every: period, began: 0, steps: 24) { Float(StageGlow.strength($0 * period, rest: rest)) }
        stage.addSublayer(light)
    }
}
