import AppKit
import SwiftUI

/// The seven bright stars while they glimmer. Core Animation fades them in and out, each
/// at its own pace. `SkyLights` paints the same stars for a sky that stands still.
struct StarLayers: NSViewRepresentable {
    let motion: ClockStarMotion

    func makeNSView(context: Context) -> StarStage { StarStage(frame: .zero) }
    func updateNSView(_ view: StarStage, context: Context) { view.show(motion) }
}

@MainActor final class StarStage: LayerStage {
    private var motion: ClockStarMotion?

    func show(_ next: ClockStarMotion) {
        guard next != motion else { return }
        motion = next
        rebuild()
    }

    override func compose() {
        guard let stage = layer, let motion else { return }
        stage.sublayers = nil
        let moment = EndlessMotion.moment
        // Media time at which the clock of the stars stood at zero.
        let zero = moment.media - motion.time(Date(timeIntervalSinceReferenceDate: moment.date))
        for star in StarField.night.bright {
            let halo = CAGradientLayer(), disc = CALayer()
            halo.type = .radial
            halo.startPoint = CGPoint(x: 0.5, y: 0.5)
            halo.endPoint = CGPoint(x: 1, y: 1)
            halo.colors = [CGColor(gray: 1, alpha: 0.30), CGColor(gray: 1, alpha: 0)]
            halo.bounds = CGRect(x: 0, y: 0, width: 14, height: 14)
            disc.bounds = CGRect(x: 0, y: 0, width: 2 * star.radius, height: 2 * star.radius)
            disc.cornerRadius = star.radius
            disc.backgroundColor = CGColor(gray: 1, alpha: 1)
            for part in [halo, disc] {
                part.position = CGPoint(x: star.x, y: star.y)
                EndlessMotion.play(part, "opacity", every: star.period, began: zero, frames: Cadence.sky, steps: 24) {
                    Float(star.glimmer(at: $0 * star.period))
                }
                stage.addSublayer(part)
            }
        }
    }
}
