import AppKit
import SwiftUI

/// The side from which the next page of a card comes: 1 is the right, -1 the left.
final class PageWay { var side: CGFloat = 1 }

/// Two pages that follow each other. The new one comes from the side that was asked for and the old one leaves to the other.
/// A page that leaves keeps its last picture, so both ask for the side only when they move.
struct PagePassage: Transition {
    static let room: CGFloat = 18
    let way: PageWay

    /// The value of a phase is below zero before a page comes and above it after the page has left.
    static func offset(_ value: Double, side: CGFloat) -> CGFloat { -CGFloat(value) * side * room }

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.offset(x: Self.offset(phase.value, side: way.side)).opacity(phase.isIdentity ? 1 : 0)
    }

    /// The eye follows what the pointer did. What a key did is there at once, because keys come one after the other.
    static func change(still: Bool, after event: NSEvent.EventType?) -> Transaction {
        let keys = event == .keyDown
        var change = Transaction(animation: keys ? nil : CardLook.travel(reduced: still))
        change.disablesAnimations = keys
        return change
    }
}

/// A press answers at once.
struct PagePress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !reduced ? 0.97 : 1).opacity(configuration.isPressed ? 0.8 : 1)
            .animation(CardLook.motion(.press, reduced: reduced), value: configuration.isPressed)
    }
}
