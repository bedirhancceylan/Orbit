import SwiftUI

/// One sentence as large as it can be. The line below says how long it stays and
/// leads to the next one.
struct WorkQuotes: View {
    @ObservedObject var tile: Tile
    @State private var editing: Bool
    @State private var visible = false
    @State private var now = Date.now
    /// The next sentence comes from the right.
    @State private var way = PageWay()
    @Environment(\.workStill) private var still

    init(tile: Tile, editing: Bool = false) {
        self.tile = tile
        _editing = State(initialValue: editing)
    }
    private var period: String { tile.options["period"] ?? "Günlük" }
    private var active: Bool { visible && !tile.isPreview && !editing && period != "Elle" }

    var body: some View {
        Group {
            if editing { editor } else { sentence }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { if !tile.isPreview { MeterVisibility(visible: $visible) } }
        .task(id: active ? period : "") {
            guard active else { return }
            while !Task.isCancelled {
                now = .now
                let unit: Calendar.Component = period == "Saatlik" ? .hour : .day
                guard let edge = Calendar.autoupdatingCurrent.dateInterval(of: unit, for: now)?.end else { return }
                do { try await Task.sleep(for: .seconds(max(1, edge.timeIntervalSince(now)))) } catch { return }
            }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in now = .now }
    }

    // MARK: Reading

    private var sentence: some View {
        let values = WorkQuotePage.values(tile.options["quotes"] ?? "", english: OrbitFormat.current.english)
        let shift = Int(tile.options["offset"] ?? "") ?? 0
        // The example always starts with the first sentence, on every day.
        let index = tile.showsExample ? 0 : WorkQuotePage.index(period: period, offset: shift, count: values.count, now: now)
        let page = Binding<Int>(get: { index }, set: { tile.options["offset"] = String(WorkQuotePage.offset(shift, from: index, to: $0, count: values.count)) })
        let name = WorkQuotePage.name(period)
        let place = values.count > 1 ? orbitText(", \(index + 1) / \(values.count)", ", \(index + 1) of \(values.count)") : ""
        let line = values[index]
        let turn: () -> Void = { page.wrappedValue = WorkPager.turned(index, by: 1, of: values.count) }
        return Arriving(ready: true) { run in
            VStack(alignment: .leading, spacing: 4) {
                ZStack(alignment: .topLeading) {
                    WorkQuoteText(text: line, label: "\(name)\(place). \(line)", next: values.count > 1 ? turn : nil)
                        .frame(width: Self.room.width, height: Self.room.height, alignment: .topLeading)
                        .id(line).transition(PagePassage(way: way))
                }
                .animation(CardLook.travel(reduced: still || NSApp?.currentEvent?.type == .keyDown), value: line)
                .arrives(run, 0, of: 2)
                HStack(spacing: 8) {
                    Text(verbatim: name).cardText(.label, WorkInk.gray).accessibilityHidden(true)
                    Spacer(minLength: 0)
                    WorkPager(page: page, count: values.count, word: ("söz", "quote"))
                    WorkMenu(orbitText("Söz seçenekleri", "Quote options"), size: .small, commands)
                    // The round button is four points smaller than its room, which reaches over the edge of the line by half of it.
                }.frame(height: 28).padding(.trailing, -2).arrives(run, 1, of: 2)
            }
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.bottom, 2)
    }
    /// What a sentence can fill. The first line begins a few points below its box, as on every card.
    private static let room = CGSize(width: 280, height: 102)
    private var commands: [WorkCommand] {
        let periods = [("Günlük", orbitText("Günlük", "Daily")), ("Saatlik", orbitText("Saatlik", "Hourly")), ("Elle", orbitText("Elle", "Manual"))]
        return [
            WorkCommand(orbitText("Değişme sıklığı", "Change"), children: periods.map { key, name in
                WorkCommand(name, checked: period == key) { tile.options["period"] = key }
            }),
            WorkCommand(orbitText("Sözleri düzenle…", "Edit quotes…"), "pencil", separated: true) { editing = true }
        ]
    }

    // MARK: Writing

    private var editor: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text(orbitText("Her satıra bir söz yaz", "Write one quote per line")).cardText(.label, WorkInk.gray)
                Spacer(minLength: 0)
                WorkButton(orbitText("Bitti", "Done"), WorkInk.ice, symbol: "checkmark", size: .regular) { editing = false }
            }.frame(height: 32)
            WorkTextArea(label: orbitText("Sözler", "Quotes"),
                         prompt: orbitText("Boş bırakırsan Orbit’in soruları görünür.", "Leave it empty to see Orbit’s own questions."),
                         text: tile.workOption("quotes"), opens: !tile.isPreview, leave: { editing = false })
        }
    }
}

/// The largest of four sizes at which the whole sentence can be read. A longer one
/// scrolls. Then only the counter goes on, so reading never loses the place.
private struct WorkQuoteText: View {
    let text: String
    let label: String
    let next: (() -> Void)?

    var body: some View {
        ViewThatFits(in: .vertical) {
            turning(28)
            turning(24)
            turning(20)
            turning(17)
            ScrollView(.vertical) {
                line(17).frame(maxWidth: .infinity, alignment: .leading).accessibilityLabel(label)
            }.workEdgeFade().widgetInput(scrollOnly: true)
        }
    }
    @ViewBuilder private func turning(_ size: CGFloat) -> some View {
        if let next {
            Button(action: next) { line(size).contentShape(Rectangle()) }
                .buttonStyle(CardPress(dims: true)).accessibilityLabel(label).accessibilityHint(orbitText("Sonraki söz", "Next quote"))
        } else {
            line(size).accessibilityLabel(label)
        }
    }
    private func line(_ size: CGFloat) -> some View {
        Text(verbatim: text).font(.system(size: size, weight: .medium, design: .serif)).foregroundStyle(WorkInk.white)
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }
}
