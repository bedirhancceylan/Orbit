import AppKit
import SwiftUI

/// The vinyl under the label. Its light stands still while the record turns.
struct RecordPlate: View {
    var body: some View {
        Canvas { context, size in
            var c = context
            let r = min(size.width, size.height) * 0.5
            c.translateBy(x: r, y: r)
            c.scaleBy(x: r / 65, y: r / 65)
            func disk(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)) }
            let highlights: [Color] = [.rgb(0x191b27), .rgb(0x66647e), .rgb(0x1b1b28), .rgb(0x0b0c11), .rgb(0x49495a), .rgb(0x191b27)]
            c.fill(disk(64), with: .conicGradient(.init(colors: highlights), center: .zero, angle: .degrees(-23)))
            for j in 0..<27 {
                c.stroke(disk(24 + CGFloat(j) * 1.49), with: .color(.white.opacity(j % 6 == 0 ? 0.22 : 0.1)), lineWidth: 0.57)
            }
            c.stroke(disk(64), with: .color(.white.opacity(0.24)), lineWidth: 1)
        }
    }
}

/// The label in the middle. Lines on it show that the record turns.
struct RecordLabel: View {
    var body: some View {
        Canvas { context, size in
            var c = context
            let r = min(size.width, size.height) * 0.5
            c.translateBy(x: r, y: r)
            c.scaleBy(x: r / 65, y: r / 65)
            func disk(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)) }
            c.fill(disk(23), with: .linearGradient(.init(colors: [.rgb(0xffd787), .rgb(0xff8466), .rgb(0xb05cff)]),
                                                   startPoint: CGPoint(x: -16, y: -14), endPoint: CGPoint(x: 16, y: 20)))
            for row in 0...3 {
                let y = CGFloat(row) * 3.4 + 4
                c.fill(Path(roundedRect: .init(x: -13 + CGFloat(row) * 2, y: y, width: 26 - CGFloat(row) * 4, height: 1.5), cornerRadius: 0.75),
                       with: .color(.white.opacity(0.82)))
            }
            c.fill(disk(4), with: .color(Color.rgb(0x101219)))
        }
    }
}

/// The label or the cover while music plays. It is one picture, and Core Animation turns it.
struct TurningLabel: NSViewRepresentable {
    static let side = 100.0, cover = 52.0
    /// Degrees in a second.
    static let speed = 31.0
    let image: CGImage?
    /// Degrees at `start`.
    let phase: Double
    let start: Date

    func makeNSView(context: Context) -> TurningLabelStage { TurningLabelStage(frame: .zero) }
    func updateNSView(_ view: TurningLabelStage, context: Context) { view.show(self) }
}

@MainActor final class TurningLabelStage: LayerStage {
    private static let label: CGImage? = {
        let renderer = ImageRenderer(content: RecordLabel().frame(width: TurningLabel.side, height: TurningLabel.side))
        // Twice the pixels of a sharp display, so that the lines stay clear while they turn.
        renderer.scale = 4
        return renderer.cgImage
    }()
    private var shown: TurningLabel?

    func show(_ next: TurningLabel) {
        guard shown?.image !== next.image || shown?.phase != next.phase || shown?.start != next.start else { return }
        shown = next
        rebuild()
    }

    override func compose() {
        guard let stage = layer, let shown else { return }
        stage.sublayers = nil
        let wheel = CALayer(), side = TurningLabel.side, moment = EndlessMotion.moment
        wheel.frame = CGRect(x: 0, y: 0, width: side, height: side)
        wheel.contents = Self.label
        if let image = shown.image {
            let cover = CALayer(), inset = (side - TurningLabel.cover) / 2
            cover.frame = CGRect(x: inset, y: inset, width: TurningLabel.cover, height: TurningLabel.cover)
            cover.cornerRadius = TurningLabel.cover / 2
            cover.masksToBounds = true
            cover.contentsGravity = .resizeAspectFill
            cover.minificationFilter = .trilinear
            cover.contents = image
            wheel.addSublayer(cover)
        }
        let passed = moment.date - shown.start.timeIntervalSinceReferenceDate + shown.phase / TurningLabel.speed
        EndlessMotion.play(wheel, "transform.rotation.z", every: 360 / TurningLabel.speed, began: moment.media - passed, steps: 1) { $0 * 2 * .pi }
        stage.addSublayer(wheel)
    }
}
