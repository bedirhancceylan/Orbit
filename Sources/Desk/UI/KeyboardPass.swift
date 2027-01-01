import SwiftUI

/// A control that comes to rest by its own press, like a refresh that is on its way. Switched off at once it would drop
/// the keyboard, so it stays on for as long as the keyboard is there. Its action knows that there is nothing to do.
struct KeyboardRest: ViewModifier {
    let rest: Bool
    let dim: Double
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content.focused($focused).disabled(rest && !focused).opacity(rest && focused ? dim : 1)
    }
}

/// A control that goes away by its own press hands the keyboard to another one. A click gives no button the focus, so it
/// moves nothing.
struct KeyboardPass<Spot: Hashable, Stage: Equatable>: ViewModifier {
    let focus: FocusState<Spot?>.Binding
    /// What decides which controls are there.
    let stage: Stage
    /// Who has the keyboard now. Nothing, or the same one, for a control that is still there.
    let next: (Spot) -> Spot?

    func body(content: Content) -> some View {
        content
            .onChange(of: stage) { _, _ in if let spot = focus.wrappedValue { pass(spot) } }
            // The focus may be dropped before the change is told. Leaving a control that is still there passes nothing on.
            .onChange(of: focus.wrappedValue) { old, now in if now == nil, let old, next(old) != old { pass(old) } }
    }
    private func pass(_ spot: Spot) {
        guard let heir = next(spot) else { return }
        // The other one exists only after the card was drawn again.
        DispatchQueue.main.async { if focus.wrappedValue == nil || focus.wrappedValue == spot { focus.wrappedValue = heir } }
    }
}

extension View {
    /// The look at rest is the one that the style of the card gives a control that is switched off.
    func keyboardRest(_ rest: Bool, dim: Double = 0.42) -> some View { modifier(KeyboardRest(rest: rest, dim: dim)) }
    func keyboardPass<Spot: Hashable, Stage: Equatable>(_ focus: FocusState<Spot?>.Binding, when stage: Stage, next: @escaping (Spot) -> Spot?) -> some View {
        modifier(KeyboardPass(focus: focus, stage: stage, next: next))
    }
}
