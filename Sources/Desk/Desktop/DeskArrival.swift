import AppKit
import QuartzCore

/// The cards come to the desktop as one wave from the top left, when Orbit starts or another profile comes. Nothing else
/// plays it, so a window that goes away and comes back never does.
///
/// Core Animation plays it over cards that are there and opaque the whole time. No window and no layer is ever made
/// transparent itself. A slow Orbit, a display that goes away or a card that closes can only end the motion, and what
/// stays is the card.
@MainActor enum DeskArrival {
    nonisolated static let key = "arrival"
    /// A card grows by this on every side. A card that moved instead would be cut at the edge of its own window.
    nonisolated static let way: CGFloat = 6

    /// Numbers of the cards in the order of the wave. Every display has its own top left corner, and all begin at once.
    nonisolated static func order(_ cards: [(frame: CGRect, display: CGRect)]) -> [Int] {
        let far = cards.map { ($0.frame.minX - $0.display.minX) + ($0.display.maxY - $0.frame.maxY) }
        return cards.indices.sorted { far[$0] == far[$1] ? $0 < $1 : far[$0] < far[$1] }
    }

    static func play(_ panels: [DeskPanel], reduced: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) {
        guard !reduced else { return }
        let shown = panels.filter { $0.isVisible && $0.canFit }
        for (place, index) in order(shown.map { (frame: $0.frame, display: $0.screen?.frame ?? $0.frame) }).enumerated() {
            let panel = shown[index], small = scale(panel.frame.size), wait = CardLook.wave(place, of: shown.count)
            for view in panel.arriving {
                view.wantsLayer = true
                if let layer = view.layer { rise(layer, view.bounds.size, from: small, after: wait) }
            }
        }
    }
    nonisolated static func scale(_ size: CGSize) -> CGFloat { max(0.9, 1 - 2 * way / max(1, size.width, size.height)) }

    /// The layer keeps its own values. Before and after this motion it is opaque and has its full size.
    static func rise(_ layer: CALayer, _ size: CGSize, from small: CGFloat, after wait: Double) {
        // The layer of a view has its anchor in a corner, and a card grows from its middle.
        let x = (0.5 - layer.anchorPoint.x) * size.width, y = (0.5 - layer.anchorPoint.y) * size.height
        let start = CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(x, y, 0), small, small, 1), -x, -y, 0)
        let fade = CABasicAnimation(keyPath: "opacity"), grow = CABasicAnimation(keyPath: "transform"), both = CAAnimationGroup()
        fade.fromValue = 0
        fade.toValue = 1
        grow.fromValue = NSValue(caTransform3D: start)
        grow.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        for part in [fade, grow] {
            part.beginTime = wait
            part.duration = CardLook.Pace.arrive.rawValue
            part.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
            // Only while it waits for its turn.
            part.fillMode = .backwards
        }
        // The group has no start of its own. It begins with the first picture of the card, also when Orbit is late with it,
        // and removes itself at its end.
        both.animations = [fade, grow]
        both.duration = wait + CardLook.Pace.arrive.rawValue
        layer.add(both, forKey: key)
    }
}
