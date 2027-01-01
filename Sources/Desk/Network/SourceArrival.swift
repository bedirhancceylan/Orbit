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

extension PageWay {
    /// The side from which another page of a `WorkPager` comes: 1 is the right, -1 the left. After the last page the
    /// first one follows.
    static func side(from page: Int, to next: Int, of count: Int) -> CGFloat {
        if page == count - 1, next == 0 { return 1 }
        if count > 2, page == 0, next == count - 1 { return -1 }
        return next < page ? -1 : 1
    }
}
