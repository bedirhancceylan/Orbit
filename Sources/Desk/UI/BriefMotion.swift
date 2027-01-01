import QuartzCore
import SwiftUI

/// A change that lasts for a moment, like a digit that rolls on or a bar that finds its new
/// length. A card with readings has one every second, and the system would paint each of them
/// as often as the display can show it.
enum BriefMotion {
    /// Moves one value of a layer. Core Animation plays it, so Orbit paints nothing.
    /// A part that waits for its turn until `began` keeps its first value until then.
    @MainActor static func play(_ layer: CALayer, _ key: String, from: Any, to: Any, over duration: TimeInterval, began: CFTimeInterval? = nil) {
        let motion = CABasicAnimation(keyPath: key), pace = Float(1 / Cadence.interval(Cadence.scene))
        motion.fromValue = from
        motion.toValue = to
        motion.duration = duration
        if let began {
            motion.beginTime = began
            motion.fillMode = .backwards
        }
        motion.timingFunction = CAMediaTimingFunction(name: .easeOut)
        motion.preferredFrameRateRange = CAFrameRateRange(minimum: min(15, pace), maximum: pace, preferred: pace)
        layer.add(motion, forKey: key)
    }
}

/// `easeOut` with the frames of a scene, for text and other parts that only SwiftUI can draw.
/// Between two frames the value stays the same, and a view whose values stay is not painted.
struct BriefEase: CustomAnimation {
    let duration: TimeInterval, frames: Double

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        share(time).map { value.scaled(by: Self.way($0)) }
    }
    static func way(_ share: Double) -> Double { UnitCurve.easeOut.value(at: share) }
    /// The part of the time that is shown as passed, or nothing at the end. Each frame already
    /// shows its last moment, so the change begins at once and is never late.
    func share(_ time: TimeInterval) -> Double? {
        guard time < duration else { return nil }
        // A display is not exact to the last bit.
        return min(1, max(0, (time * frames - 0.01).rounded(.up)) / (frames * duration))
    }
}

extension Animation {
    /// Ends after the same time and on the same way as `easeOut(duration:)`.
    static func brief(_ duration: TimeInterval) -> Animation {
        Animation(BriefEase(duration: duration, frames: 1 / Cadence.interval(Cadence.scene)))
    }
}
