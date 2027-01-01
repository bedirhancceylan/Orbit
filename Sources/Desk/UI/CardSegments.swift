import SwiftUI

/// Two or three choices side by side. The plate of the chosen one slides under its word and can change its way at any time.
struct CardSegments<Value: Hashable>: View {
    let options: [Value]
    let selection: Value
    let title: (Value) -> String
    /// What VoiceOver says instead of the short word.
    var spoken: ((Value) -> String)?
    /// The width of every choice, for a switch that fills its row. Without it a choice is as wide as its word.
    var side: CGFloat?
    /// Of the plate. The switch around it is four points higher.
    var height: CGFloat = 24
    let choose: (Value) -> Void
    @Namespace private var plates
    @State private var over: Value?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.workStill) private var still
    private var reduced: Bool { reduceMotion || still }

    var body: some View {
        let light = scheme == .light, edge = ((height + 4) / 3).rounded()
        // A choice is as wide as its word, or all of them share the width of the row.
        let loose = side == nil, margin: CGFloat = loose ? 8 : 3
        let text = InkColor.hex(light ? 0x151920 : CardLook.text), quiet = InkColor.hex(light ? 0x505969 : CardLook.quiet)
        HStack(spacing: loose ? 2 : 0) {
            ForEach(options, id: \.self) { option in
                let on = option == selection
                Button { choose(option) } label: {
                    Text(title(option)).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.85)
                        .fixedSize(horizontal: loose, vertical: loose)
                        .foregroundStyle(on || over == option ? text : quiet).padding(.horizontal, margin).frame(width: side, height: height)
                        .background {
                            if on {
                                let plate = RoundedRectangle(cornerRadius: edge - 2, style: .continuous)
                                plate.fill(InkColor.hex(light ? 0xFFFFFF : CardLook.active))
                                    .overlay { if contrast == .increased { plate.strokeBorder(text, lineWidth: 1) } }
                                    .matchedGeometryEffect(id: "plate", in: plates)
                            }
                        }.contentShape(Rectangle())
                }
                .buttonStyle(CardPress()).onHover { over = $0 ? option : over == option ? nil : over }
                .accessibilityLabel(spoken?(option) ?? title(option)).accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(2).background(InkColor.hex(light ? 0xE4E9F1 : CardLook.raised), in: RoundedRectangle(cornerRadius: edge, style: .continuous))
        // A key answers at once, only a click lets the plate travel.
        .animation(NSApp?.currentEvent?.type == .keyDown ? nil : CardLook.travel(reduced: reduced), value: selection)
        .animation(CardLook.motion(.press, reduced: reduced), value: over)
    }
}
