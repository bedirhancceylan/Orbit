import AppKit
import SwiftUI

/// The views of one chart. It stands right above what it changes and its plate slides to
/// the chosen side. It is quiet, so the large number of the card stays the first thing seen.
struct CardSwitch: View {
    static let height: CGFloat = 24
    let names: [String]
    @Binding var chosen: Int
    /// 28 where the card has the room.
    var height = Self.height
    @State private var over: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.workStill) private var still

    /// Every side has the same width, so no name moves when another one is chosen.
    static func side(_ width: CGFloat, of count: Int) -> CGFloat { max(0, width - 4) / CGFloat(max(1, count)) }

    var body: some View {
        let corner = height / 4 + 2
        GeometryReader { room in
            let side = Self.side(room.size.width, of: names.count)
            HStack(spacing: 0) {
                ForEach(names.indices, id: \.self) { index in part(index).frame(width: side, height: height - 4) }
            }.background(alignment: .leading) {
                RoundedRectangle(cornerRadius: corner - 2, style: .continuous).fill(WorkInk.track)
                    .frame(width: side).offset(x: side * CGFloat(chosen))
            }.padding(2)
        }.frame(height: height)
            .background(WorkInk.plate, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            // The press goes straight to the switch. It does not wait for a drag of the card.
            .widgetInput()
    }
    private func part(_ index: Int) -> some View {
        Button {
            withTransaction(PagePassage.change(still: still || reduced, after: NSApp?.currentEvent?.type)) { chosen = index }
        } label: {
            Text(verbatim: names[index]).font(.system(size: 12, weight: .medium))
                .foregroundStyle(chosen == index || over == index ? WorkInk.white : WorkInk.gray)
                .lineLimit(1).minimumScaleFactor(0.85).padding(.horizontal, 3)
                .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }.buttonStyle(CardPress()).accessibilityAddTraits(chosen == index ? .isSelected : [])
            .onHover { inside in
                if inside { over = index } else if over == index { over = nil }
            }
    }
}
