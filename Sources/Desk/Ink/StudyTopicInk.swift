import SwiftUI

/// Colours of the topics. Blue belongs to time without a topic. Every pair of
/// hues stays apart on the dark card, also with red-green colour blindness.
/// Further topics repeat the hues as a frame around a darker centre.
enum StudyTopicInk {
    static let hues = [0xFFAB6C, 0x894AC2, 0x29F1B9, 0xE95CB6, 0xFFEA48, 0xD20143, 0x45A66F, 0xD16F02]
    private static let blue = [Color.rgb(0x98E2FF), Color.rgb(0x43B5FF), Color.rgb(0x297FF5)]
    private static let white = ChargeTint.RGB(0xFFFFFF), black = ChargeTint.RGB(0x000000)

    private static func hue(_ slot: Int) -> ChargeTint.RGB { .init(hues[slot % hues.count]) }
    static func framed(_ slot: Int?) -> Bool { (slot ?? 0) >= hues.count }
    static func color(_ slot: Int?) -> Color { slot.map { hue($0).color } ?? blue[1] }
    static func light(_ slot: Int?) -> Color { slot.map { hue($0).toward(white, 0.5).color } ?? Color.rgb(0xA2E4FF) }
    private static func fill(_ slot: Int?) -> Gradient {
        guard let slot else { return Gradient(colors: blue) }
        return Gradient(colors: [hue(slot).toward(white, 0.2).color, hue(slot).color, hue(slot).toward(black, 0.1).color])
    }

    /// Draws a bar from its beginning, the lower or left end, in the order in
    /// which its parts were studied.
    static func draw(_ parts: [StudyPart], in bar: CGRect, across: Bool = false, gap: CGFloat = 1.5, focus: Double = 0,
                     with context: GraphicsContext) {
        let whole = across ? bar.width : bar.height
        var used: CGFloat = 0
        for (index, part) in (parts.isEmpty ? [StudyPart(slot: nil, share: 1, chosen: true)] : parts).enumerated() {
            let length = whole * part.share
            // A thin line of the card separates two topics.
            let inset = index > 0 && length > gap * 2 ? gap : 0
            let area = across ? CGRect(x: bar.minX + used + inset, y: bar.minY, width: length - inset, height: bar.height)
                : CGRect(x: bar.minX, y: bar.maxY - used - length, width: bar.width, height: length - inset)
            used += length
            guard area.width > 0, area.height > 0 else { continue }
            var piece = context
            piece.opacity = part.chosen ? 1 : 1 - 0.76 * focus
            if framed(part.slot), min(area.width, area.height) > 5 {
                piece.fill(Path(area), with: .color(color(part.slot).opacity(0.3)))
                piece.stroke(Path(area.insetBy(dx: 1, dy: 1)), with: .color(color(part.slot)), lineWidth: 2)
            } else {
                // Time without a topic keeps one blue across the whole bar.
                let span = part.slot == nil ? bar : area
                piece.fill(Path(area), with: .linearGradient(fill(part.slot), startPoint: CGPoint(x: span.midX, y: span.minY),
                                                             endPoint: CGPoint(x: span.midX, y: span.maxY)))
            }
        }
    }
}

/// One part of a bar, measured against the whole bar.
struct StudyPart: Equatable {
    let slot: Int?
    let share: Double
    /// Belongs to the topic that is bright at the moment.
    let chosen: Bool

    static func of(_ pieces: [StudyPiece], palette: StudyPalette, chosen: String? = nil) -> [StudyPart] {
        let whole = pieces.reduce(0) { $0 + $1.seconds }
        guard whole > 0 else { return [] }
        return pieces.map { .init(slot: palette[$0.topic], share: $0.seconds / whole, chosen: StudyTopic.id($0.topic) == chosen) }
    }
}

/// A plain bar for small places. The card's own bars add their height, their
/// light and the other counters.
struct StudyStack: View, Animatable {
    let parts: [StudyPart]
    var across = false
    var gap: CGFloat = 1.5
    /// 1 while a topic is chosen. The other parts fade with it.
    var focus: Double = 0
    var animatableData: Double {
        get { focus }
        set { focus = newValue }
    }
    var body: some View {
        Canvas { context, size in
            StudyTopicInk.draw(parts, in: CGRect(origin: .zero, size: size), across: across, gap: gap, focus: focus, with: context)
        }
    }
}

/// The mark beside a name. Names themselves stay in the colour of text.
struct StudyDot: View {
    let slot: Int?
    var size: CGFloat = 8
    var body: some View {
        Group {
            if StudyTopicInk.framed(slot) {
                Circle().strokeBorder(StudyTopicInk.color(slot), lineWidth: size * 0.3)
            } else {
                Circle().fill(StudyTopicInk.color(slot)).overlay(Circle().strokeBorder(.primary.opacity(0.3), lineWidth: 0.75))
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// As wide as its content, but never wider than the limit.
struct Snug: Layout {
    let limit: CGFloat
    private func fit(_ view: LayoutSubview, _ height: CGFloat?) -> CGSize {
        let ideal = view.sizeThatFits(.unspecified)
        return ideal.width <= limit ? ideal : view.sizeThatFits(.init(width: limit, height: height))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first.map { fit($0, proposal.height) } ?? .zero
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: .init(bounds.size))
    }
}

/// The topics of the chosen day in the order in which they were studied. One
/// click keeps a topic bright in the whole week.
struct StudyLegend: View {
    let shares: [StudyShare]
    let palette: StudyPalette
    @Binding var chosen: String?
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(shares) { chip($0) }
            }.font(.system(size: 12, weight: .semibold))
        }
        .scrollIndicators(.never)
        .mask { fade }
        .widgetInput(scrollOnly: true)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: chosen)
    }

    /// A label that goes on beyond the edge fades there instead of being cut.
    private var fade: some View {
        HStack(spacing: 0) {
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 14)
        }
    }

    private func chip(_ share: StudyShare) -> some View {
        let on = chosen == share.id, name = StudyTopic.title(share.topic)
        let hint = on ? orbitText("Tüm konuları göster", "Show every topic") : orbitText("Haftada öne çıkar", "Highlight in the week")
        return Button { chosen = on ? nil : share.id } label: { face(share, name: name, on: on) }
            .help(name + " · " + hint)
            .accessibilityLabel(name + ", " + StudyTime.spoken(share.seconds))
            .accessibilityHint(hint)
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func face(_ share: StudyShare, name: String, on: Bool) -> some View {
        HStack(spacing: 6) {
            StudyDot(slot: palette[share.topic])
            Snug(limit: 104) { Text(verbatim: name).lineLimit(1).truncationMode(.tail) }
            Text(StudyTime.text(share.seconds)).monospacedDigit().foregroundStyle(.white.opacity(0.7)).fixedSize()
        }
        .padding(.horizontal, 10).frame(height: 28)
        .background(.white.opacity(on ? 0.2 : 0.08), in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(on ? 0.55 : 0), lineWidth: 1) }
        .contentShape(Capsule())
    }
}
