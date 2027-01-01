import AppKit
import SwiftUI

/// The hands of the clock card and the line around them. With every second they move on in
/// one short step. Core Animation plays it, so the plate is not painted again for each frame.
struct PersonalHands: NSViewRepresentable {
    static let violet = Color.rgb(0x9388fb), mint = Color.rgb(0x83ebf8), amber = Color.rgb(0xffb768)
    let parts: DateComponents
    /// The whole second that the card shows.
    let second: TimeInterval

    /// Share of a turn for the hour, the minute and the second.
    var turns: [Double] {
        let seconds = Double(parts.second ?? 0), minutes = Double(parts.minute ?? 0) + seconds / 60, hours = Double(parts.hour ?? 0) + minutes / 60
        return [hours / 12, minutes / 60, seconds / 60]
    }

    func makeNSView(context: Context) -> PersonalHandStage { PersonalHandStage(frame: .zero) }
    func updateNSView(_ view: PersonalHandStage, context: Context) {
        view.show(self) { $0.resolve(in: context.environment).cgColor }
    }
}

@MainActor final class PersonalHandStage: LayerStage {
    private struct Hand {
        let back: CGFloat, length: CGFloat, width: CGFloat, color: Color
        /// What one second adds, as a share of a turn.
        let step: Double
    }
    private static let hands = [Hand(back: 0, length: 23, width: 4.25, color: .white, step: 1 / 43_200),
                                Hand(back: 0, length: 34, width: 2.8, color: PersonalHands.mint, step: 1 / 3600),
                                Hand(back: 8, length: 37, width: 1.35, color: PersonalHands.amber, step: 1 / 60)]
    static let pace = 0.18
    private var shown: PersonalHands?, color: (Color) -> CGColor = { _ in CGColor(gray: 1, alpha: 1) }
    private var bars: [CALayer] = [], orbit = CAShapeLayer(), room = CGSize.zero

    func show(_ next: PersonalHands, _ color: @escaping (Color) -> CGColor) {
        let last = shown
        guard last?.second != next.second || last?.parts != next.parts else { return }
        (shown, self.color) = (next, color)
        if bars.isEmpty || room != bounds.size { rebuild(); return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        place(moving: PersonalTick.advances(from: last?.second, to: next.second))
        CATransaction.commit()
    }
    override func layout() {
        super.layout()
        if room != bounds.size { rebuild() }
    }

    override func compose() {
        guard let stage = layer, shown != nil, bounds.width > 0 else { return }
        room = bounds.size
        stage.sublayers = nil
        let middle = CGPoint(x: bounds.midX, y: bounds.midY), path = CGMutablePath(), light = CAGradientLayer()
        path.addArc(center: middle, radius: bounds.width / 2 - 1.5, startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: false)
        orbit = CAShapeLayer()
        orbit.path = path
        orbit.fillColor = nil
        orbit.strokeColor = CGColor(gray: 0, alpha: 1)
        orbit.lineWidth = 2.4
        orbit.lineCap = .round
        light.frame = bounds
        light.startPoint = .zero
        light.endPoint = CGPoint(x: 1, y: 1)
        light.colors = [color(PersonalHands.violet), color(PersonalHands.mint)]
        light.mask = orbit
        stage.addSublayer(light)
        bars = Self.hands.map { hand in
            // A round end reaches half a width further than the line.
            let bar = CALayer(), whole = hand.back + hand.length + hand.width
            bar.bounds = CGRect(x: 0, y: 0, width: hand.width, height: whole)
            bar.cornerRadius = hand.width / 2
            bar.backgroundColor = color(hand.color)
            bar.anchorPoint = CGPoint(x: 0.5, y: (hand.length + hand.width / 2) / whole)
            bar.position = middle
            stage.addSublayer(bar)
            return bar
        }
        for (radius, tint) in [(4.0, PersonalHands.amber), (1.8, .black)] {
            let hub = CALayer()
            hub.bounds = CGRect(x: 0, y: 0, width: 2 * radius, height: 2 * radius)
            hub.cornerRadius = radius
            hub.backgroundColor = color(tint)
            hub.position = middle
            stage.addSublayer(hub)
        }
        place(moving: false)
    }

    private func place(moving: Bool) {
        guard let turns = shown?.turns, bars.count == turns.count else { return }
        func step(_ layer: CALayer, _ key: String, from: Double, to: Double) {
            guard moving else { layer.removeAnimation(forKey: key); return }
            let motion = CABasicAnimation(keyPath: key)
            motion.fromValue = from
            motion.toValue = to
            motion.duration = Self.pace
            motion.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(motion, forKey: key)
        }
        for (i, bar) in bars.enumerated() {
            let to = turns[i] * 2 * .pi
            bar.transform = CATransform3DMakeRotation(to, 0, 0, 1)
            step(bar, "transform.rotation.z", from: to - Self.hands[i].step * 2 * .pi, to: to)
        }
        // At the full minute the line first closes and then begins again.
        orbit.strokeEnd = turns[2]
        let end = turns[2] > 0 ? turns[2] : 1
        step(orbit, "strokeEnd", from: end - 1.0 / 60, to: end)
    }
}
