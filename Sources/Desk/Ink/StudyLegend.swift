import SwiftUI

extension StudyPart {
    static func of(_ pieces: [StudyPiece], palette: StudyPalette, chosen: String? = nil) -> [StudyPart] {
        let whole = pieces.reduce(0) { $0 + $1.seconds }
        guard whole > 0 else { return [] }
        return pieces.map { .init(slot: palette[$0.topic], share: $0.seconds / whole, chosen: StudyTopic.id($0.topic) == chosen) }
    }
}

/// Labels in one row that scrolls sideways. A label that goes on beyond an edge
/// fades there instead of being cut.
struct StudyChipRow<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var before = false
    @State private var after = false

    var body: some View {
        ScrollView(.horizontal) { HStack(spacing: 6) { content } }
            .scrollIndicators(.never)
            .onScrollGeometryChange(for: [Bool].self) { place in
                [place.contentOffset.x > 1, place.contentSize.width - place.contentOffset.x - place.containerSize.width > 1]
            } action: { _, more in
                before = more[0]
                after = more[1]
            }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [before ? .clear : .black, .black], startPoint: .leading, endPoint: .trailing).frame(width: 16)
                    Rectangle()
                    LinearGradient(colors: [.black, after ? .clear : .black], startPoint: .leading, endPoint: .trailing).frame(width: 16)
                }
            }
            .widgetInput(scrollOnly: true)
    }
}

/// The topics of the chosen day in the order in which they were studied. One
/// click keeps a topic bright in the whole week.
struct StudyLegend: View {
    /// Around the words of a topic. The first dot stands at the edge of the text, its plate goes beyond it.
    private static let rim: CGFloat = 6
    let shares: [StudyShare]
    let palette: StudyPalette
    @Binding var chosen: String?
    @State private var over: String?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        StudyChipRow { ForEach(shares) { chip($0) } }
            .padding(.horizontal, -Self.rim)
            .animation(CardLook.motion(.change, reduced: reduced), value: chosen)
            .animation(CardLook.motion(.press, reduced: reduced), value: over)
    }

    private func chip(_ share: StudyShare) -> some View {
        let on = chosen == share.id, name = StudyTopic.title(share.topic)
        let hint = on ? orbitText("Tüm konuları göster", "Show every topic") : orbitText("Haftada öne çıkar", "Highlight in the week")
        return Button { chosen = on ? nil : share.id } label: { face(share, name: name, on: on) }
            .onHover { inside in
                if inside { over = share.id } else if over == share.id { over = nil }
            }
            .help(name + " · " + hint)
            .accessibilityLabel(name + ", " + StudyTime.spoken(share.seconds))
            .accessibilityHint(hint)
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func face(_ share: StudyShare, name: String, on: Bool) -> some View {
        HStack(spacing: 5) {
            StudyDot(slot: palette[share.topic])
            Snug(limit: 104) { Text(verbatim: name).cardText(.label, InkColor.hex(CardLook.text), minimum: 1).truncationMode(.tail) }
            Text(StudyTime.short(share.seconds)).cardText(.label).fixedSize()
        }
        .padding(.horizontal, Self.rim).frame(height: 20)
        .background(InkColor.hex(on ? CardLook.active : CardLook.raised).opacity(on || over == share.id ? 1 : 0), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(InkColor.hex(CardLook.text), lineWidth: 1).opacity(on && contrast == .increased ? 1 : 0)
        }
        .frame(height: 24).contentShape(Rectangle())
    }
}
