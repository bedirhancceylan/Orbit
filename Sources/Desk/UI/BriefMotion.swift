import QuartzCore

/// A change that lasts for a moment, like a digit that rolls on or a bar that finds its new
/// length. A card with readings has one every second, and the system would paint each of them
/// as often as the display can show it.
enum BriefMotion {
    /// Moves one value of a layer. Core Animation plays it, so Orbit paints nothing.
    @MainActor static func play(_ layer: CALayer, _ key: String, from: Any, to: Any, over duration: TimeInterval) {
        let motion = CABasicAnimation(keyPath: key), pace = Float(1 / Cadence.interval(Cadence.scene))
        motion.fromValue = from
        motion.toValue = to
        motion.duration = duration
        motion.timingFunction = CAMediaTimingFunction(name: .easeOut)
        motion.preferredFrameRateRange = CAFrameRateRange(minimum: min(15, pace), maximum: pace, preferred: pace)
        layer.add(motion, forKey: key)
    }
}
