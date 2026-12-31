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

extension StudyTopicInk {
    /// Time of the other counters. The stripes keep it apart from a violet topic.
    static func others(in area: CGRect, contrast: Bool = false, with context: GraphicsContext) {
        guard area.width > 0, area.height > 0 else { return }
        var cap = context
        cap.clip(to: Path(area))
        cap.fill(Path(area), with: .linearGradient(Gradient(colors: [Color.rgb(0xDDCCFF), Color.rgb(0xAB94F5)]),
                                                   startPoint: CGPoint(x: area.midX, y: area.minY), endPoint: CGPoint(x: area.midX, y: area.maxY)))
        var stripes = Path()
        for d in stride(from: area.maxY + area.width, through: area.minY, by: -5) {
            stripes.move(to: CGPoint(x: area.minX, y: d))
            stripes.addLine(to: CGPoint(x: area.maxX, y: d - area.width))
        }
        cap.stroke(stripes, with: .color(Color.rgb(0x5D42A3).opacity(contrast ? 1 : 0.72)), lineWidth: contrast ? 2 : 1.5)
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
    /// Share of the height that belongs to the other counters, at the top.
    var others: Double = 0
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(focus, others) }
        set { focus = newValue.first; others = newValue.second }
    }
    var body: some View {
        Canvas { context, size in
            let cap = size.height * min(1, max(0, others)), study = size.height - cap
            if cap > 0 {
                var dim = context
                dim.opacity = 1 - 0.76 * focus
                StudyTopicInk.others(in: CGRect(x: 0, y: 0, width: size.width, height: cap - (cap > 2 && study > 0 ? 1 : 0)), with: dim)
            }
            guard study > 0 else { return }
            StudyTopicInk.draw(parts, in: CGRect(x: 0, y: cap, width: size.width, height: study), across: across, gap: gap, focus: focus, with: context)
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
    let shares: [StudyShare]
    let palette: StudyPalette
    @Binding var chosen: String?
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        StudyChipRow { ForEach(shares) { chip($0) } }
            .font(.system(size: 12, weight: .semibold))
            .animation(reduced ? nil : .easeOut(duration: 0.18), value: chosen)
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
        HStack(spacing: 5) {
            StudyDot(slot: palette[share.topic])
            Snug(limit: 104) { Text(verbatim: name).lineLimit(1).truncationMode(.tail) }
            Text(StudyTime.short(share.seconds)).monospacedDigit().foregroundStyle(.white.opacity(0.7)).fixedSize()
        }
        .padding(.horizontal, 9).frame(height: 28)
        .background(.white.opacity(on ? 0.2 : 0.08), in: Capsule(style: .circular))
        .overlay { Capsule(style: .circular).strokeBorder(.white.opacity(on ? 0.55 : 0), lineWidth: 1) }
        .contentShape(Capsule())
    }
}
