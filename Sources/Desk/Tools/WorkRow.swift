import SwiftUI

/// One entry of a list. Quiet at rest: no plate, no arrow and no control. The
/// pointer or the keyboard brings its menu, the height never changes.
struct WorkRow<Lead: View>: View {
    enum Place { case below, trailing(CGFloat) }
    let title: String
    var lines = 1
    var middle = false
    var detail: String?
    var place = Place.below
    /// Added since the person looked last.
    var fresh = false
    var tone = WorkInk.white
    let height: CGFloat
    var selected = false
    var help: String?
    var commands: [WorkCommand] = []
    var action: (hint: String, perform: () -> Void)?
    /// Delete on the keyboard. Always with a way back.
    var remove: (() -> Void)?
    @ViewBuilder var lead: () -> Lead
    @State private var over = false
    @FocusState private var focused: Bool
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        HStack(spacing: 10) {
            Button { action?.perform() } label: {
                HStack(spacing: Lead.self == EmptyView.self ? 0 : height > 40 ? 12 : 10) {
                    lead()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: title).font(.system(size: 15, weight: .semibold)).foregroundStyle(tone)
                            .lineLimit(lines).truncationMode(middle ? .middle : .tail).multilineTextAlignment(.leading)
                        if case .below = place, detail != nil || fresh { note }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if case .trailing(let room) = place, detail != nil || fresh {
                        note.frame(maxWidth: room, alignment: .trailing).fixedSize(horizontal: true, vertical: false)
                            .opacity(commands.isEmpty || !(over || focused) ? 1 : 0)
                            .animation(CardLook.motion(.press, reduced: still || reduced), value: over)
                    }
                }.frame(height: height).contentShape(Rectangle())
            }
            .buttonStyle(CardPress(dims: true)).disabled(action == nil).focused($focused)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title).accessibilityValue([detail, fresh ? orbitText("Yeni", "New") : nil].compactMap(\.self).joined(separator: ", "))
            .accessibilityHint(action?.hint ?? "").accessibilityAddTraits(selected ? .isSelected : [])
            .onDeleteCommand(perform: remove)
        }
        .overlay(alignment: .trailing) {
            if !commands.isEmpty {
                WorkMenu(title + " · " + orbitText("seçenekler", "options"), size: .small, shown: over || focused, commands)
                    .background { if over || focused, case .below = place { Capsule().fill(WorkInk.black.opacity(0.7)).blur(radius: 6).padding(-4) } }
            }
        }
        .background { if selected { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(WorkInk.ice.opacity(0.12)).padding(.horizontal, -6) } }
        .workHover($over).workCommands(commands).help(help ?? title)
    }
    private var note: some View {
        HStack(spacing: 4) {
            if let detail { Text(verbatim: detail).workType(12, WorkInk.faint, minimum: 0.9).monospacedDigit() }
            if fresh { Text(verbatim: (detail == nil ? "" : "· ") + orbitText("Yeni", "New")).workType(12, WorkInk.mint, .semibold).fixedSize() }
        }
    }
}

extension WorkRow where Lead == EmptyView {
    init(title: String, lines: Int = 1, middle: Bool = false, detail: String? = nil, place: Place = .below, fresh: Bool = false, tone: Color = WorkInk.white, height: CGFloat,
         selected: Bool = false, help: String? = nil, commands: [WorkCommand] = [], action: (hint: String, perform: () -> Void)? = nil, remove: (() -> Void)? = nil) {
        self.init(title: title, lines: lines, middle: middle, detail: detail, place: place, fresh: fresh, tone: tone, height: height, selected: selected, help: help,
                  commands: commands, action: action, remove: remove) { EmptyView() }
    }
}

/// A list that always ends with a whole row. The header says how many there are. Its rows arrive once as a wave. Later a
/// new one pushes the others aside, and they close the gap of one that leaves.
struct WorkRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let height: CGFloat
    var gap: CGFloat = 0
    /// Rows that fit into the room of the card.
    let visible: Int
    /// A line of one point between rows that have neither a mark nor an icon.
    var lined = false
    @ViewBuilder let row: (Item) -> Row
    @State private var there = false
    @Environment(\.workStill) private var still
    @Environment(\.cardIsLive) private var live
    @Environment(\.accessibilityReduceMotion) private var reduced

    static func room(_ count: Int, height: CGFloat, gap: CGFloat) -> CGFloat { max(0, CGFloat(count) * (height + gap) - gap) }

    var body: some View {
        let more = items.count > visible, quiet = still || reduced || !live || WorkKeys.pressed
        ScrollView {
            LazyVStack(spacing: gap) {
                ForEach(Array(items.enumerated()), id: \.element.id) { place, item in
                    row(item).frame(height: height)
                        .overlay(alignment: .bottom) { if lined, item.id != items.last?.id { Rectangle().fill(WorkInk.track).frame(height: 1).offset(y: gap / 2) } }
                        .workWave(there, place, of: visible).transition(.opacity)
                }
            }.scrollTargetLayout().padding(.horizontal, 6)
        }
        .onAppear { there = true }
        .scrollTargetBehavior(.viewAligned).scrollDisabled(!more).scrollIndicators(more ? .automatic : .never)
        .frame(height: Self.room(min(visible, items.count), height: height, gap: gap)).padding(.horizontal, -6)
        // The list becomes lower together with its rows.
        .animation(CardLook.motion(.change, reduced: quiet), value: items.map(\.id))
        .widgetInput(scrollOnly: true)
    }
}

/// 1 / 3 →. Goes on with a click and starts again after the last page.
struct WorkPager: View {
    @Binding var page: Int
    let count: Int
    /// What is turned here, like a page or a quote.
    var word = ("sayfa", "page")
    @State private var over = false
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    static func turned(_ page: Int, by step: Int, of count: Int) -> Int { count > 0 ? ((page + step) % count + count) % count : 0 }

    var body: some View {
        if count > 1 {
            let shown = min(max(0, page), count - 1)
            Button { page = Self.turned(shown, by: 1, of: count) } label: {
                HStack(spacing: 4) {
                    HStack(spacing: 0) {
                        // A click goes on, so the next number comes from below.
                        RollingDigits(text: "\(shown + 1)", height: 12, down: false, still: still || reduced || WorkKeys.pressed)
                        Text(verbatim: " / \(count)")
                    }.monospacedDigit()
                    Image(systemName: "arrow.right")
                }.font(.system(size: 12, weight: .medium)).foregroundStyle(over ? WorkInk.white : WorkInk.gray).fixedSize().frame(height: 28).contentShape(Rectangle())
                    .animation(CardLook.motion(.press, reduced: still || reduced), value: over)
            }
            .buttonStyle(CardPress(dims: true)).onHover { over = $0 }
            .onMoveCommand { way in
                if way == .left { page = Self.turned(shown, by: -1, of: count) } else if way == .right { page = Self.turned(shown, by: 1, of: count) }
            }
            .accessibilityLabel(orbitText("\(word.0.capitalized) \(shown + 1) / \(count)", "\(word.1.capitalized) \(shown + 1) of \(count)"))
            .accessibilityHint(orbitText("Sonraki \(word.0)", "Next \(word.1)"))
            .accessibilityAdjustableAction { page = Self.turned(shown, by: $0 == .decrement ? -1 : 1, of: count) }
            .help(orbitText("Sonraki \(word.0)", "Next \(word.1)"))
            .onChange(of: count) { _, now in if page >= now { page = max(0, now - 1) } }
        }
    }
}
