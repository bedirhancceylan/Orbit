import SwiftUI

/// The views of one chart. It stands right above what it changes and its light slides to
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
            let side = Self.side(room.size.width, of: names.count)
            HStack(spacing: 0) {
                ForEach(names.indices, id: \.self) { index in part(index).frame(width: side, height: Self.height - 4) }
            }.background(alignment: .leading) {
                RoundedRectangle(cornerRadius: 6.5, style: .continuous).fill(WorkInk.white.opacity(0.2))
                    .frame(width: side).offset(x: side * CGFloat(chosen))
            }.padding(2)
        }.frame(height: Self.height)
            .background(WorkInk.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8.5, style: .continuous))
            // The press goes straight to the switch. It does not wait for a drag of the card.
            .widgetInput()
    }
    private func part(_ index: Int) -> some View {
        Button { withAnimation(still || reduced ? nil : .spring(duration: 0.26, bounce: 0.1)) { chosen = index } } label: {
            Text(verbatim: names[index]).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(chosen == index ? WorkInk.white : WorkInk.gray)
                .lineLimit(1).minimumScaleFactor(0.85).padding(.horizontal, 3)
                .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(chosen == index ? .isSelected : [])
    }
}
