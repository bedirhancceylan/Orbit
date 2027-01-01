import AppKit
import QuartzCore

/// Motions that repeat for as long as a card is seen. Core Animation plays them, so
/// Orbit itself sleeps between two changes. The first value also becomes the state of
/// the layer. A still picture of it then shows the moment at which it was built.
@MainActor enum EndlessMotion {
    /// One instant on both clocks. A test holds it, so a slow Mac draws the same picture.
    struct Moment {
        var media = CACurrentMediaTime()
        var date = Date.timeIntervalSinceReferenceDate
    }
    static var held: Moment?
    static var moment: Moment { held ?? Moment() }

    /// Samples one round. `began` is the media time at which `value(0)` was due.
    static func play(_ layer: CALayer, _ key: String, every period: TimeInterval, began: TimeInterval, frames: Double = Cadence.scene,
                     steps: Int, _ value: (Double) -> Any) {
        let motion = CAKeyframeAnimation(keyPath: key)
        motion.values = (0...steps).map { value(Double($0) / Double(steps)) }
        run(motion, on: layer, key, period, began, frames)
        let passed = (moment.media - began) / period
        layer.setValue(value(passed - passed.rounded(.down)), forKeyPath: key)
    }
    /// Plays a round of uneven steps. `times` are shares of it, and between two of them every
    /// value moves evenly. A `leaping` one stays until the next, and `times` then also has the
    /// end of the last. Up to `most` frames are welcome while something beside it needs them.
    /// Who calls gives the layer its state.
    static func play(_ layer: CALayer, _ key: String, every period: TimeInterval, began: TimeInterval, frames: Double = Cadence.scene, most: Double? = nil,
                     values: [Any], at times: [Double], leaping: Bool = false) {
        let motion = CAKeyframeAnimation(keyPath: key)
        motion.values = values
        if leaping { motion.calculationMode = .discrete }
        motion.keyTimes = times.map { NSNumber(value: $0) }
        run(motion, on: layer, key, period, began, frames, most)
    }
    /// A straight way, for a wave that is one period longer than what is seen.
    static func slide(_ layer: CALayer, from start: CGFloat, to end: CGFloat, every period: TimeInterval, began: TimeInterval,
                      frames: Double = Cadence.scene) {
        let motion = CABasicAnimation(keyPath: "position.x")
        motion.fromValue = start
        motion.toValue = end
        run(motion, on: layer, "position.x", period, began, frames)
        let passed = (moment.media - began) / period
        layer.position.x = start + (end - start) * (passed - passed.rounded(.down))
    }
    private static func run(_ motion: CAAnimation, on layer: CALayer, _ key: String, _ period: TimeInterval, _ began: TimeInterval, _ frames: Double, _ most: Double? = nil) {
        motion.duration = period
        motion.repeatCount = .infinity
        // A long round can be older than the Mac is awake. Zero would mean now, so it starts
        // right after it and skips what has passed before.
        motion.beginTime = max(0.001, began)
        motion.timeOffset = max(0, 0.001 - began)
        motion.isRemovedOnCompletion = false
        let pace = Float(1 / Cadence.interval(frames))
        motion.preferredFrameRateRange = CAFrameRateRange(minimum: min(15, pace), maximum: most.map { Float(1 / Cadence.interval($0)) } ?? pace, preferred: pace)
        layer.add(motion, forKey: key)
    }
}

/// Holds layers that are laid out from the top and never take a click.
class LayerStage: NSView {
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        // The Mac may tell it on any thread.
        NotificationCenter.default.addObserver(self, selector: #selector(powerChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc nonisolated private func powerChanged() { DispatchQueue.main.async { [weak self] in self?.changePace() } }
    func compose() {}
    /// Low Power Mode began or ended. A motion keeps the frames that it was started with, so
    /// it has to be played again.
    func changePace() { rebuild() }
    /// Pixels for one point of a layer.
    var density: CGFloat { window?.backingScaleFactor ?? 2 }
    /// Points on the display for one point of this stage. A card is shown in the size that its owner chose.
    final var zoom: CGFloat { scale?.side ?? 1 }
    /// The same point of this stage in its window.
    final func place(_ point: CGPoint) -> CGPoint {
        guard let layer, let whole = window?.contentView?.layer else { return point }
        return scale?.layers == false ? convert(point, to: nil) : layer.convert(point, to: whole)
    }
    /// The scale can lie in the views or only in their layers. The one without it says one.
    private var scale: (layers: Bool, side: CGFloat)? {
        guard let layer, let whole = window?.contentView?.layer else { return nil }
        let point = CGRect(x: 0, y: 0, width: 1, height: 1), sides = [(layers: true, side: layer.convert(point, to: whole).width), (layers: false, side: convert(point, to: nil).width)]
        return sides.filter { $0.side.isFinite && $0.side > 0 }.max { abs(log($0.side)) < abs(log($1.side)) }
    }
    /// Pixels for one point of a picture that is not painted again when the card is shown larger.
    /// Two of them at least keep a thin line even while it moves between the pixels of a display.
    final var fineness: CGFloat { max(2, density * max(1, zoom)) }
    /// A picture for a layer of this size, drawn from the top.
    static func picture(_ size: CGSize, _ density: CGFloat, _ draw: (CGContext) -> Void) -> CGImage? {
        let width = (size.width * density).rounded(.up), height = (size.height * density).rounded(.up)
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              // The order of a display. Core Animation would have to turn another one around.
              let context = CGContext(data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.translateBy(x: 0, y: height)
        context.scaleBy(x: width / size.width, y: -height / size.height)
        draw(context)
        return context.makeImage()
    }
    /// Rebuilds without the implicit fades of new layers.
    final func rebuild() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        compose()
        let scale = density
        func sharpen(_ layer: CALayer) {
            layer.contentsScale = scale
            layer.sublayers?.forEach(sharpen)
            layer.mask.map(sharpen)
        }
        layer?.sublayers?.forEach(sharpen)
        CATransaction.commit()
    }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); rebuild() }
}
