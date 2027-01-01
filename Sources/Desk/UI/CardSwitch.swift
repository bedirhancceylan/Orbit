import SwiftUI

/// The views of one chart. It stands right above what it changes and its plate slides to
/// the chosen side. It is quiet, so the large number of the card stays the first thing seen.
struct CardSwitch: View {
    static let height: CGFloat = 24
    let names: [String]
    @Binding var chosen: Int
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.workStill) private var still

    /// Every side has the same width, so no name moves when another one is chosen.
    static func side(_ width: CGFloat, of count: Int) -> CGFloat { max(0, width - 4) / CGFloat(max(1, count)) }

    var body: some View {
        GeometryReader { room in
            CardSegments(options: Array(names.indices), selection: chosen, title: { names.indices.contains($0) ? names[$0] : "" },
                         side: Self.side(room.size.width, of: names.count), height: Self.height - 4) { index in
                // The chart below changes in the same move.
                withAnimation(CardLook.travel(reduced: still || reduced || WorkKeys.pressed)) { chosen = index }
            }
        }.frame(height: Self.height)
            // The press goes straight to the switch. It does not wait for a drag of the card.
            .widgetInput()
    }
}
