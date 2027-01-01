import SwiftUI

/// Says that something is on its way, but only once it takes a moment. Short work ends before, so nothing flashes.
/// Examples and pictures show the sign at once.
struct LateSign: ViewModifier {
    static let wait = Duration.milliseconds(300)
    /// False for a text that now says something else in the same place.
    let waits: Bool
    @State private var late = false
    @Environment(\.cardIsLive) private var live
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View {
        content.opacity(!waits || late || !live ? 1 : 0)
            .task {
                do { try await Task.sleep(for: Self.wait) } catch { return }
                withAnimation(CardLook.motion(.change, reduced: reduced)) { late = true }
            }
    }
}

extension View {
    /// For a spinner or a word of waiting. Its place is kept from the start, so nothing moves when it shows.
    func lateSign(_ waits: Bool = true) -> some View { modifier(LateSign(waits: waits)) }
}
