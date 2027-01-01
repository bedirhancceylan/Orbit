import AppKit
import Engine
import SwiftUI

/// The sixty ticks around the button of the counter and the point that walks along them.
/// The painted ring and the one in layers share these measures.
enum DialRing {
    static let count = 60, tip: CGFloat = 4.8

    static func radius(_ side: CGFloat) -> CGFloat { side / 2 - 1 }
    /// Distance of the point from the middle.
    static func way(_ side: CGFloat) -> CGFloat { radius(side) - 2.5 }
    static func major(_ tick: Int) -> Bool { tick.isMultiple(of: 5) }
    static func length(_ tick: Int) -> CGFloat { major(tick) ? 5 : 2.6 }
    static func width(_ tick: Int) -> CGFloat { major(tick) ? 1.9 : 1.25 }
    /// How bright a tick is while this share of the time is left.
    static func light(_ tick: Int, at fraction: Double) -> Double {
        0.16 + min(1, max(0, fraction * Double(count) - Double(tick))) * (major(tick) ? 0.84 : 0.60)
    }
}

/// The ring of a counter on the desktop. Between two looks at the clock nothing is painted.
struct DialLayers: NSViewRepresentable {
    let timer: Countdown
    let now: Date
    let tint: Color
    let reduced: Bool

    func makeNSView(context: Context) -> DialStage { DialStage(frame: .zero) }
    func updateNSView(_ view: DialStage, context: Context) {
        view.show(.init(timer: timer, now: now, tint: tint.resolve(in: context.environment), reduced: reduced))
    }
}

@MainActor final class DialStage: LayerStage {
    struct Look: Equatable {
        let timer: Countdown, now: Date, tint: Color.Resolved, reduced: Bool
    }
    /// Seconds from one look of the card at its clock to the next, at most, in a short run.
    private static let wait = 0.6
    private var look: Look?, room = CGSize.zero
    private var ticks: [CALayer] = [], tip = CALayer()
    /// The run that Core Animation plays. `lead` is the distance of the two clocks.
    private var run: (end: Double, lead: Double)?
    /// How often the ring was put in a new place and how often a motion was started. A test counts both.
    private(set) var steps = 0, starts = 0

    func show(_ next: Look) {
        guard next != look else { return }
        let old = look
        look = next
        guard old?.tint == next.tint, room == bounds.size, !ticks.isEmpty else { rebuild(); return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        place()
        CATransaction.commit()
    }
    override func layout() {
        super.layout()
        if room != bounds.size { rebuild() }
    }

    override func compose() {
        guard let stage = layer, let look, bounds.width > 0 else { return }
        room = bounds.size
        run = nil
        stage.sublayers = nil
        let side = bounds.width
        /// A mark at the top of the ring, which turns around its middle. `reach` is its outer end.
        func mark(_ width: CGFloat, _ height: CGFloat, reach: CGFloat, _ color: CGColor) -> CALayer {
            let mark = CALayer()
            mark.bounds = CGRect(x: 0, y: 0, width: width, height: height)
            mark.cornerRadius = width / 2
            mark.backgroundColor = color
            mark.anchorPoint = CGPoint(x: 0.5, y: reach / height)
            mark.position = CGPoint(x: bounds.midX, y: bounds.midY)
            stage.addSublayer(mark)
            return mark
        }
        ticks = (0..<DialRing.count).map { i in
            // A round end reaches half a width further than the line.
            let width = DialRing.width(i), tick = mark(width, DialRing.length(i) + width, reach: DialRing.radius(side) + width / 2, look.tint.cgColor)
            tick.transform = CATransform3DMakeRotation(2 * .pi * CGFloat(i) / CGFloat(DialRing.count), 0, 0, 1)
            return tick
        }
        tip = mark(DialRing.tip, DialRing.tip, reach: DialRing.way(side) + DialRing.tip / 2, CGColor(gray: 1, alpha: 1))
        place()
    }

    private func place() {
        guard let look else { return }
        let timer = look.timer, total = Double(max(1, timer.activeDuration))
        // Points of the display that the white point moves in a second. Mostly it is so slow that it
        // is only put in its new place, by half a point at most. In a run of a minute or three
        // that would be seen as a jump, so Core Animation plays it.
        let speed = 2 * .pi * Double(DialRing.way(bounds.width) * zoom) / total
        if case .running(let end) = timer.phase, !look.reduced, speed * Self.wait > 0.5 {
            play(until: end.timeIntervalSinceReferenceDate, total, Cadence.pace(speed))
            return
        }
        if run != nil {
            run = nil
            ([tip] + ticks).forEach { $0.removeAllAnimations() }
        }
        set(timer.ringing ? 1 : timer.fraction(at: look.now))
    }

    private func set(_ share: Double) {
        let fraction = min(1, max(0, share))
        steps += 1
        tip.isHidden = fraction <= 0 || fraction >= 1
        tip.transform = CATransform3DMakeRotation(2 * .pi * fraction, 0, 0, 1)
        for (i, tick) in ticks.enumerated() {
            let light = Float(DialRing.light(i, at: fraction))
            if tick.opacity != light { tick.opacity = light }
        }
    }

    /// Plays the whole run at once. It starts again only when its end moved or the Mac slept.
    private func play(until end: Double, _ total: Double, _ frames: Double) {
        let moment = EndlessMotion.moment, left = min(total, max(0, end - moment.date)), lead = moment.media - moment.date
        if let run, abs(run.end - end) < 0.05, abs(run.lead - lead) < 0.05 { return }
        run = (end, lead)
        starts += 1
        set(left / total)
        tip.isHidden = false
        // The card hears of the end a moment later. Until then the ring stays empty.
        let round = total + 60, began = moment.media + left - total
        func time(_ fraction: Double) -> Double { (1 - fraction) * total / round }
        EndlessMotion.play(tip, "transform.rotation.z", every: round, began: began, frames: frames,
                           values: [2 * Double.pi, 0.0, 0.0], at: [0, time(0), 1])
        for (i, tick) in ticks.enumerated() {
            let lit = Float(DialRing.light(i, at: 1)), dark = Float(DialRing.light(i, at: 0)), count = Double(DialRing.count)
            EndlessMotion.play(tick, "opacity", every: round, began: began, frames: frames,
                               values: [lit, lit, dark, dark], at: [0, time(Double(i + 1) / count), time(Double(i) / count), 1])
        }
    }
}
