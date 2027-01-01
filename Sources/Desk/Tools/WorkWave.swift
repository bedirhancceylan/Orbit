import SwiftUI

/// One part of a tool card while the card arrives. It rises a little and becomes clear, after the parts before it.
private struct WorkPart: ViewModifier, Animatable {
    /// From `Arriving`, 0 to 1 for the whole card.
    var run: Double
    let index: Int
    let count: Int
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    func body(content: Content) -> some View {
        let share = CardArrival.share(run, index, of: count)
        content.offset(y: CGFloat(1 - share) * 8).opacity(share)
    }
}

/// Two lines that change places go around each other. Each of them shows its new content at once and starts where that
/// has just been. A second press on the way adds another half circle, so nothing jumps.
struct WorkTurn: ViewModifier, Animatable {
    /// On its way to `goal`. Each press is one turn.
    var turns: Double
    let goal: Double
    /// From the place of this line to the one of the other.
    let way: CGFloat
    var animatableData: Double {
        get { turns }
        set { turns = newValue }
    }
    nonisolated static func offset(_ left: Double, way: CGFloat) -> CGSize {
        let angle = left * Double.pi, side: CGFloat = way > 0 ? 12 : -12
        return CGSize(width: side * CGFloat(sin(angle)), height: way * CGFloat(1 - cos(angle)) / 2)
    }
    func body(content: Content) -> some View {
        let left = goal - turns
        content.offset(Self.offset(left, way: way)).opacity(1 - 0.4 * abs(sin(left * Double.pi)))
    }
}

extension View {
    func workPart(_ run: Double, _ index: Int, of count: Int) -> some View { modifier(WorkPart(run: run, index: index, count: count)) }
}

/// Something went well: the ring closes and the check draws itself, once for each time that it appears.
struct WorkCheck: View {
    let side: CGFloat
    var body: some View {
        let pen = StrokeStyle(lineWidth: max(1.5, side * 0.09), lineCap: .round, lineJoin: .round)
        Arriving(ready: true) { run in
            ZStack {
                Circle().trim(from: 0, to: run).stroke(WorkInk.mint, style: pen).rotationEffect(.degrees(-90)).padding(pen.lineWidth / 2)
                CheckMark().trim(from: 0, to: run).stroke(WorkInk.mint, style: pen).frame(width: side * 0.4, height: side * 0.32)
            }.frame(width: side, height: side)
        }.accessibilityHidden(true)
    }
}
