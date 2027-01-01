import AppKit
import QuartzCore

/// How the window of a card answers a hand. Only its picture moves. The place and the size that are saved stand at
/// their goal from the first moment, and a click hits what it hit before.
@MainActor enum CardHand {
    /// Pictures and tests show the end state at once. A test sets its own.
    static var moves: @MainActor () -> Bool = { Bundle.main.bundleIdentifier == "local.kiyi.desktop" }
    static var reduced: @MainActor () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// How much a card gives when it is put down, and where something begins that arrives or leaves.
    nonisolated static let give: CGFloat = 0.985, small: CGFloat = 0.96

    /// The picture in another size. `point` stays where it is, `anchor` is the place that the layer is hung up at.
    nonisolated static func scaled(_ scale: CGFloat, holding point: CGPoint, from anchor: CGPoint) -> CATransform3D {
        let way = CATransform3DMakeTranslation((point.x - anchor.x) * (1 - scale), (point.y - anchor.y) * (1 - scale), 0)
        return CATransform3DScale(way, scale, scale, 1)
    }
    /// The part of a card that does not move while its size changes, from 0 to 1 on both axes. The left edge is 0 and
    /// the lower one is 0. Nothing when the card changes its shape or becomes smaller, because a window never draws
    /// outside of itself.
    nonisolated static func held(from old: CGRect, to new: CGRect) -> (scale: CGFloat, part: CGPoint)? {
        guard old.width > 0, old.height > 0, new.width > old.width, new.height > old.height else { return nil }
        let scale = old.width / new.width
        guard abs(old.height / new.height - scale) < 0.02 else { return nil }
        func part(_ before: CGFloat, _ now: CGFloat, _ grown: CGFloat) -> CGFloat { min(1, max(0, (before - now) / grown)) }
        return (scale, .init(x: part(old.minX, new.minX, new.width - old.width), y: part(old.minY, new.minY, new.height - old.height)))
    }

    /// The spring of `CardLook.travel` for a layer.
    static func spring(_ key: String) -> CASpringAnimation {
        let spring = CASpringAnimation(keyPath: key), length = 0.4, bounce = 0.12
        spring.mass = 1
        spring.stiffness = CGFloat(pow(2 * Double.pi / length, 2))
        spring.damping = CGFloat(4 * Double.pi * (1 - bounce) / length)
        spring.duration = spring.settlingDuration
        return spring
    }
    /// The curve of `CardLook.motion` for a layer.
    static func change(_ key: String, _ pace: CardLook.Pace) -> CABasicAnimation {
        let change = CABasicAnimation(keyPath: key)
        change.duration = pace.rawValue
        change.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
        return change
    }
    /// Plays once from a first value to the one that the layer has. A part that waits shows its first value until then.
    static func play(_ motion: CABasicAnimation, on layer: CALayer, from: Any, to: Any, after delay: Double = 0) {
        motion.fromValue = from
        motion.toValue = to
        if delay > 0 {
            motion.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
            motion.fillMode = .backwards
        }
        layer.add(motion, forKey: motion.keyPath)
    }
    static func scale(_ motion: CABasicAnimation, _ layer: CALayer, from first: CGFloat = 1, to last: CGFloat = 1,
                      holding part: CGPoint = .init(x: 0.5, y: 0.5), after delay: Double = 0) {
        let frame = layer.frame, point = CGPoint(x: frame.minX + frame.width * part.x, y: frame.minY + frame.height * part.y)
        play(motion, on: layer, from: NSValue(caTransform3D: scaled(first, holding: point, from: layer.position)),
             to: NSValue(caTransform3D: scaled(last, holding: point, from: layer.position)), after: delay)
    }
}

/// The shadow of a card that is held. It lies in a window of its own below the card, because a window never draws
/// outside of itself, and it never takes a click.
@MainActor final class LiftShadow {
    private static let room: CGFloat = 44
    private let window: NSPanel
    private let holder = CALayer(), shadow = CALayer()

    init(below card: DeskPanel, radius: CGFloat) {
        let size = card.frame.size, room = Self.room
        window = NSPanel(contentRect: card.frame.insetBy(dx: -room, dy: -room), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.animationBehavior = .none
        window.collectionBehavior = card.collectionBehavior
        window.level = card.level
        let all = CGRect(x: 0, y: 0, width: size.width + 2 * room, height: size.height + 2 * room)
        let body = CGRect(x: room, y: room, width: size.width, height: size.height)
        let corner = min(radius, min(size.width, size.height) / 2)
        let shape = CGPath(roundedRect: body, cornerWidth: corner, cornerHeight: corner, transform: nil)
        // A card that lets the desktop through must not become darker, so the shadow ends at its edge.
        let ring = CGMutablePath(), mask = CAShapeLayer(), rim = CAShapeLayer()
        ring.addRect(all)
        ring.addPath(shape)
        mask.path = ring
        mask.fillRule = .evenOdd
        for layer in [holder, shadow, mask, rim] {
            layer.frame = all
            layer.contentsScale = card.backingScaleFactor
        }
        shadow.shadowPath = shape
        shadow.shadowColor = .black
        shadow.shadowOpacity = 0.42
        shadow.shadowRadius = 15
        shadow.shadowOffset = CGSize(width: 0, height: -10)
        // On a dark picture a shadow is hard to see. A thin light edge is not.
        rim.path = shape
        rim.fillColor = nil
        rim.strokeColor = NSColor.white.withAlphaComponent(0.26).cgColor
        rim.lineWidth = 2
        holder.mask = mask
        holder.addSublayer(shadow)
        holder.addSublayer(rim)
        let view = NSView(frame: all)
        view.wantsLayer = true
        view.layer?.addSublayer(holder)
        window.contentView = view
        card.addChildWindow(window, ordered: .below)
    }
    func level(_ value: NSWindow.Level) { window.level = value }

    /// The shadow appears close to the card and falls deeper while the card comes up.
    func rise(after delay: Double) {
        CardHand.play(CardHand.change("opacity", .press), on: holder, from: 0, to: 1, after: delay)
        guard !CardHand.reduced() else { return }
        CardHand.play(CardHand.change("transform.translation.y", .arrive), on: shadow, from: 9, to: 0, after: delay)
    }
    /// The card is down. The window goes with the last of its shadow.
    func fall() {
        let now = holder.presentation()?.opacity ?? 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        holder.opacity = 0
        CATransaction.commit()
        CardHand.play(CardHand.change("opacity", .change), on: holder, from: now, to: 0)
        let window = window
        DispatchQueue.main.asyncAfter(deadline: .now() + CardLook.Pace.change.rawValue) {
            MainActor.assumeIsolated {
                window.parent?.removeChildWindow(window)
                window.orderOut(nil)
                window.contentView = nil
                window.close()
            }
        }
    }
}

extension DeskPanel {
    private var still: Bool { !canFit || !isVisible || !CardHand.moves() }

    /// A held card stands one step above the others.
    func rise(after delay: Double = 0) {
        lift?.fall()
        lift = nil
        guard !still else { return }
        let shadow = LiftShadow(below: self, radius: tile.cardRadius * tile.scale)
        shadow.rise(after: delay)
        lift = shadow
    }
    /// The card is on the desk again. It gives a little where a hand has put it down. What Esc takes back does not move.
    func putDown(settling: Bool, after delay: Double = 0) {
        lift?.fall()
        lift = nil
        if settling { settle(after: delay) }
    }
    func settle(after delay: Double = 0) {
        guard !still, !CardHand.reduced(), let layer = contentView?.layer else { return }
        CardHand.scale(CardHand.spring("transform"), layer, from: CardHand.give, after: delay)
    }
    /// The size has changed already. The picture follows from the corner that stays.
    func grow(from old: CGRect) {
        guard !still, !CardHand.reduced(), let layer = contentView?.layer, let held = CardHand.held(from: old, to: frame) else { return }
        // A second step on the way goes on from the size that is seen.
        let seen = layer.presentation().map { CGFloat($0.transform.m11) } ?? 1
        CardHand.scale(CardHand.change("transform", .arrive), layer, from: held.scale * min(1, max(0.5, seen)), holding: held.part)
        showShadow(after: 0)
    }

    /// A new card comes up at its place. It can be used from the first moment.
    func arrive(after delay: Double = 0) {
        guard !still, let layer = contentView?.layer else { return }
        CardHand.play(CardHand.change("opacity", .arrive), on: layer, from: 0, to: 1, after: delay)
        showShadow(after: delay)
        guard !CardHand.reduced() else { return }
        CardHand.scale(CardHand.change("transform", .arrive), layer, from: CardHand.small, after: delay)
    }
    /// The shadow that some cards have in a window of their own.
    private func showShadow(after delay: Double) {
        for window in childWindows ?? [] where window.ignoresMouseEvents && !window.canBecomeKey {
            guard let layer = window.contentView?.layer else { continue }
            CardHand.play(CardHand.change("opacity", .arrive), on: layer, from: 0, to: 1, after: delay)
        }
    }
    /// The desk has forgotten this window already and nothing on it can be pressed any more. Only its picture stays for
    /// a moment and leaves, a little faster than a new card comes.
    func leave() {
        guard !still else { dispose(); return }
        desk?.closeCardPanel(for: tile.id)
        cancelDrag()
        makeFirstResponder(nil)
        ignoresMouseEvents = true
        let length = CardLook.Pace.change.rawValue
        NSAnimationContext.runAnimationGroup { context in
            context.duration = length
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
            animator().alphaValue = 0
            for window in childWindows ?? [] { window.animator().alphaValue = 0 }
        }
        if !CardHand.reduced(), let layer = contentView?.layer {
            CardHand.scale(CardHand.change("transform", .change), layer, to: CardHand.small)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + length) {
            MainActor.assumeIsolated { self.dispose() }
        }
    }
}
