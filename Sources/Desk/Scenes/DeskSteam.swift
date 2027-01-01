import AppKit
import CoreImage
import SwiftUI

/// Three translucent ribbons. Height is the age of each parcel, so the
/// turbulent bends travel upward and disperse while the coffee stays still.
enum CoffeeVapour {
    static func point(height t: Double, strand i: Int, time: Double, breeze: Double) -> CGPoint {
        let phase = Double(i) * 2.12
        let age = 3.25 * t
        let wobble = sin((time - age) * 1.84 + phase) + 0.53 * sin((time - age) * 2.75 - phase)
        let drift = 4.2 * sin((time - age) * 0.89) + 3.5 * sin(time * 0.56 - t * 2.4)
        let x = 32 + (Double(i) - 1) * 3.35 + wobble * (0.48 + 3.5 * t) + drift * t + breeze * t * t
        let y = 73 - t * (51 + 6 * sin(time * 0.8 + phase) + Double(i) * 3)
        return .init(x: x, y: y)
    }
}

/// Only this 64 x 84 pt layer animates. The full 252 pt composition and its
/// many vector paths stay unchanged between power or clock updates.
struct DeskSteam: View {
    var breeze: Double
    var body: some View {
        VapourLayer(breeze: breeze)
            .frame(width: 64, height: 84).position(x: 195.5, y: 90.5)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct VapourLayer: NSViewRepresentable {
    let breeze: Double
    func makeNSView(context: Context) -> SteamHost { SteamHost(frame: CGRect(x: 0, y: 0, width: 64, height: 84)) }
    func updateNSView(_ view: SteamHost, context: Context) { view.wind(breeze) }
}

private final class SteamHost: NSView {
    private let plume = CALayer()
    private var breeze = 0.0
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    required init?(coder: NSCoder) { nil }

    // Build 20 samples per second once and share the immutable geometry across desks.
    // Core Animation then advances the mask without waking SwiftUI for each frame.
    private static let cycle: Double = 10
    private static let fps: Double = 20
    private static let keys: [[CGPath]] = (0..<3).map { i in
        (0..<Int(cycle * fps)).map { k in
            let t = Double(k) / fps
            // Crossfade positions in the last second to close the loop smoothly.
            let blend = min(1, max(0, t - cycle + 1))
            let amount = blend * blend * (3 - 2 * blend)
            let path = CGMutablePath()
            for n in 0...48 {
                let h = Double(n <= 24 ? n : 48 - n) / 24
                func point(_ time: Double) -> CGPoint {
                    var pt = CoffeeVapour.point(height: h, strand: i, time: time, breeze: 0)
                    let spread = 0.65 + 2.5 * h + 0.38 * sin(time * 1.8 - h * 7 + Double(i))
                    pt.x += n <= 24 ? spread : -spread
                    return pt
                }
                var pt = point(t)
                if amount > 0 {
                    let q = point(t - cycle)
                    pt.x += (q.x - pt.x) * amount
                    pt.y += (q.y - pt.y) * amount
                }
                if n == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.closeSubpath()
            return path
        }
    }
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        let size = CGRect(x: 0, y: 0, width: 64, height: 84)
        plume.frame = size
        // Shear around the coffee surface so the base stays attached to the cup.
        plume.anchorPoint = CGPoint(x: 0.5, y: 73 / 84)
        plume.position = CGPoint(x: 32, y: 73)
        layer?.addSublayer(plume)
        let ribbons = CALayer()
        ribbons.frame = size
        if let filter = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: 1.38]) {
            ribbons.filters = [filter]
        }
        plume.addSublayer(ribbons)
        // Both motions stay when the scene stands in no window for a moment. macOS would take them away.
        for keys in Self.keys {
            let tint = CAGradientLayer()
            tint.frame = size
            tint.startPoint = CGPoint(x: 0.5, y: 77 / 84)
            tint.endPoint = CGPoint(x: 0.5, y: 11 / 84)
            tint.locations = [0, 0.18, 0.49, 0.84, 1]
            tint.colors = [
                CGColor(gray: 1, alpha: 0), CGColor(red: 1, green: 0.97, blue: 0.92, alpha: 0.25),
                CGColor(gray: 1, alpha: 0.18), CGColor(gray: 1, alpha: 0.05), CGColor(gray: 1, alpha: 0),
            ]
            let shape = CAShapeLayer()
            shape.frame = size
            shape.path = keys.first
            tint.mask = shape
            ribbons.addSublayer(tint)
            let move = CAKeyframeAnimation(keyPath: "path")
            move.duration = Self.cycle
            move.repeatCount = .infinity
            move.isRemovedOnCompletion = false
            move.values = keys
            move.calculationMode = .discrete
            shape.add(move, forKey: "steam")
        }
        let glint = CAShapeLayer()
        let p = CGMutablePath()
        p.move(to: .init(x: 22.8, y: 77.2))
        p.addQuadCurve(to: .init(x: 32.8, y: 72.9), control: .init(x: 24.3, y: 73.5))
        glint.path = p
        glint.frame = size
        glint.lineWidth = 0.74
        glint.strokeColor = CGColor(gray: 1, alpha: 0.42)
        glint.fillColor = nil
        glint.lineCap = .round
        let sway = CABasicAnimation(keyPath: "transform.translation.x")
        sway.fromValue = -0.85
        sway.toValue = 0.85
        sway.duration = 2.5
        sway.autoreverses = true
        sway.repeatCount = .infinity
        sway.isRemovedOnCompletion = false
        sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer?.addSublayer(glint)
        glint.add(sway, forKey: "glint")
    }
    /// The steam grows when the desk comes into sight. Without this it would jump into the picture.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        let grow = CABasicAnimation(keyPath: "opacity")
        grow.fromValue = 0
        grow.toValue = 1
        grow.duration = 0.6
        grow.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
        plume.add(grow, forKey: "grow")
    }
    func wind(_ value: Double) {
        guard value != breeze else { return }
        breeze = value
        var shear = CATransform3DIdentity
        shear.m21 = -value / 57
        CATransaction.begin()
        CATransaction.setDisableActions(false)
        CATransaction.setAnimationDuration(0.55)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        plume.transform = shear
        CATransaction.commit()
    }
}
