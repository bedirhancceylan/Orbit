import QuartzCore
import SceneKit
import SwiftUI

/// An empty glass is turned over for the next run. All the sand lies below then, and after half a turn it lies above.
/// The frame looks the same on its head, so the model stands at the end from the start and the turn only plays over it.
enum GlassTurn {
    static let length = 0.6
    /// The middle of the glass.
    static let middle = 1.9

    /// Nothing is left above and all of it comes back. A glass with sand on both sides only gets its sand back.
    static func begins(_ old: Double, _ new: Double) -> Bool { old <= 0.001 && new > 0.5 }
    /// The top comes towards the viewer, whatever side the model shows. The glass also turns around itself, by 60 degrees
    /// at most, so that its three bars end where three bars stood.
    static func spin(_ angle: Double) -> Double { (-2 * angle - .pi).remainder(dividingBy: 2 * .pi / 3) }
    /// How high the glass is held at a share of the turn. Its edge clears the stand below and stays in the picture above.
    static func lift(_ share: Double) -> Double { 0.335 * min(1, 2.3 * max(0, sin(.pi * share))) }
    /// The thin outline belongs to a glass that stands. It goes at the start of the turn and is back at the end.
    static func outline(_ share: Double) -> Double { max(0, 1 - 8 * min(share, 1 - share)) }

    /// Slow at both ends, like a hand that takes the glass and puts it down.
    private static let shares: [Double] = {
        let hand = UnitCurve.bezier(startControlPoint: .init(x: 0.77, y: 0), endControlPoint: .init(x: 0.175, y: 1))
        return (0...36).map { hand.value(at: Double($0) / 36) }
    }()

    /// `side` holds `tilt` and `tilt` holds the glass. Each of them turns around one axis only.
    static func play(side: SCNNode, tilt: SCNNode, glass: SCNNode, edges: [SCNNode], angle: Double) {
        let way = spin(angle)
        keep(side, "eulerAngles.y", -angle)
        move(side, "position.y", shares.map { middle + lift($0) })
        move(tilt, "eulerAngles.x", shares.map { .pi * $0 })
        move(glass, "eulerAngles.y", shares.map { angle + way * $0 })
        for edge in edges { move(edge, "opacity", shares.map { outline($0) }) }
    }
    private static func move(_ node: SCNNode, _ key: String, _ values: [Double]) {
        let motion = CAKeyframeAnimation(keyPath: key)
        motion.values = values
        motion.duration = length
        node.addAnimation(motion, forKey: "turn." + key)
    }
    /// Holds a value for as long as the glass turns. The new one shows when it stands again.
    static func keep(_ node: SCNNode, _ key: String, _ value: Any) {
        let motion = CABasicAnimation(keyPath: key)
        motion.fromValue = value
        motion.toValue = value
        motion.duration = length
        node.addAnimation(motion, forKey: "turn." + key)
    }
}
