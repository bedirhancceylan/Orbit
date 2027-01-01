import SwiftUI

/// When a control shows the mark of the keyboard. A click takes the focus too, and a panel gives
/// its first control the focus by itself. Neither needs a mark. Only a key that brought it does.
struct KeyboardMark: ViewModifier {
    let focused: Bool
    @Binding var ring: Bool

    static func shows(_ focused: Bool, after event: NSEvent.EventType?) -> Bool { focused && event == .keyDown }

    func body(content: Content) -> some View {
        content.onChange(of: focused) { _, now in ring = Self.shows(now, after: NSApp?.currentEvent?.type) }
    }
}

extension View {
    /// Keeps `ring` true while the keyboard is on this control. The control draws the mark itself.
    func keyboardMark(_ ring: Binding<Bool>, focused: Bool) -> some View { modifier(KeyboardMark(focused: focused, ring: ring)) }
}
