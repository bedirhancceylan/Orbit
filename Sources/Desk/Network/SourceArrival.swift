import SwiftUI

/// One part of a list that comes to the card behind its lead. All parts share one run, and each waits for its turn.
struct SourceArrival: ViewModifier, Animatable {
    /// Where the arrival of the card stands.
    var run: Double
    let index: Int
    let count: Int
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    func body(content: Content) -> some View {
        let share = CardArrival.share(run, index, of: count)
        content.opacity(share).offset(y: 8 * (1 - share))
    }
}

extension View {
    func sourceArrival(_ run: Double, _ index: Int, of count: Int) -> some View {
        modifier(SourceArrival(run: run, index: index, count: count))
    }
}
