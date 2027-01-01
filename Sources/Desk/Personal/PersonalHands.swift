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
    }
    private static let hands = [Hand(back: 0, length: 23, width: 4.25, color: .white),
                                Hand(back: 0, length: 34, width: 2.8, color: PersonalHands.mint),
                                Hand(back: 8, length: 37, width: 1.35, color: PersonalHands.amber)]
    static let pace = 0.18
    /// Width of the line around the dial.
    private static let line: CGFloat = 2.4
    private var shown: PersonalHands?, color: (Color) -> CGColor = { _ in CGColor(gray: 1, alpha: 1) }
    /// `trail` is a picture of the line up to the second before, `head` the piece that belongs to this one.
    private var bars: [CALayer] = [], trail = CALayer(), head = CALayer(), room = CGSize.zero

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
    /// Every step asks for its own frames.
    override func changePace() {}

    override func compose() {
        guard let stage = layer, shown != nil, bounds.width > 0 else { return }
        room = bounds.size
        stage.sublayers = nil
        let middle = CGPoint(x: bounds.midX, y: bounds.midY), radius = bounds.width / 2 - 1.5
        /// Stands at the top and turns around the middle. `reach` is the distance of its outer end.
        func mark(_ size: CGSize, reach: CGFloat) -> CALayer {
            let mark = CALayer()
            mark.bounds = CGRect(origin: .zero, size: size)
            mark.cornerRadius = min(size.width, size.height) / 2
            mark.anchorPoint = CGPoint(x: 0.5, y: reach / size.height)
            mark.position = middle
            stage.addSublayer(mark)
            return mark
        }
        trail = CALayer()
        trail.frame = bounds
        stage.addSublayer(trail)
        // One second is so short that the arc is as good as straight.
        head = mark(CGSize(width: 2 * radius * sin(.pi / 60) + Self.line, height: Self.line), reach: radius + Self.line / 2)
        bars = Self.hands.map { hand in
            // A round end reaches half a width further than the line.
            let bar = mark(CGSize(width: hand.width, height: hand.back + hand.length + hand.width), reach: hand.length + hand.width / 2)
            bar.backgroundColor = color(hand.color)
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

    /// Only what can be seen to move is played. In one second the minute hand goes on by a
    /// twentieth of a point, and the hour hand by far less.
    private func place(moving: Bool) {
        guard let turns = shown?.turns, bars.count == turns.count else { return }
        for (bar, turn) in zip(bars, turns) { bar.transform = CATransform3DMakeRotation(turn * 2 * .pi, 0, 0, 1) }
        let step = 2 * Double.pi / 60, second = Int((turns[2] * 60).rounded())
        // At the full minute the line first closes and then begins again.
        let end = second > 0 ? second : moving ? 60 : 0, angle = (Double(end) - 0.5) * step
        trail.contents = end > 1 ? picture(CGFloat(end - 1) * step) : nil
        head.backgroundColor = tint(at: angle)
        head.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
        for part in [trail, head] { part.opacity = second > 0 ? 1 : 0 }
        ([trail, head] + bars).forEach { $0.removeAllAnimations() }
        guard moving else { return }
        BriefMotion.play(bars[2], "transform.rotation.z", from: (Double(end) - 1) * step, to: Double(end) * step, over: Self.pace)
        if end > 1 { BriefMotion.play(head, "transform.rotation.z", from: angle - step, to: angle, over: Self.pace) }
        if second == 0 {
            for part in [trail, head] { BriefMotion.play(part, "opacity", from: 1, to: 1, over: Self.pace) }
        } else if second == 1 {
            BriefMotion.play(head, "opacity", from: 0, to: 1, over: Self.pace)
        }
    }

    /// The colours run from the upper left to the lower right corner.
    private func tint(at angle: Double) -> CGColor {
        let radius = Double(bounds.width) / 2 - 1.5, x = Double(bounds.midX) + sin(angle) * radius, y = Double(bounds.midY) - cos(angle) * radius
        let share = (x + y) / Double(bounds.width + bounds.height)
        return color(PersonalHands.violet.mix(with: PersonalHands.mint, by: share, in: .device))
    }
    /// The line from the top to this angle.
    private func picture(_ angle: CGFloat) -> CGImage? {
        Self.picture(bounds.size, fineness) { context in
            context.addArc(center: CGPoint(x: bounds.midX, y: bounds.midY), radius: bounds.width / 2 - 1.5,
                           startAngle: -.pi / 2, endAngle: angle - .pi / 2, clockwise: false)
            context.setLineWidth(Self.line)
            context.setLineCap(.round)
            context.replacePathWithStrokedPath()
            context.clip()
            let colors = [color(PersonalHands.violet), color(PersonalHands.mint)] as CFArray
            guard let light = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: nil) else { return }
            context.drawLinearGradient(light, start: .zero, end: CGPoint(x: bounds.width, y: bounds.height), options: [])
        }
    }
}
