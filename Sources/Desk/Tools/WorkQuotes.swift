import SwiftUI

/// One sentence as large as it can be. The line below says how long it stays and
/// leads to the next one.
struct WorkQuotes: View {
    @ObservedObject var tile: Tile
    @State private var editing: Bool
    @State private var visible = false
    @State private var now = Date.now

    init(tile: Tile, editing: Bool = false) {
        self.tile = tile
        _editing = State(initialValue: editing)
    }
    private var period: String { tile.options["period"] ?? "Günlük" }
    private var active: Bool { visible && !tile.isPreview && !editing && period != "Elle" }

    var body: some View {
        Group {
            if editing { editor } else { sentence.workArrival() }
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
        return VStack(alignment: .leading, spacing: 4) {
            WorkQuoteText(text: line, label: "\(name)\(place). \(line)", next: values.count > 1 ? turn : nil)
                .frame(width: 288, height: 104, alignment: .topLeading)
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "quote.opening").font(.system(size: 11, weight: .semibold))
                    Text(verbatim: name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                }.foregroundStyle(WorkInk.violet).accessibilityHidden(true)
                Spacer(minLength: 0)
                WorkPager(page: page, count: values.count, word: ("söz", "quote"))
                WorkMenu(orbitText("Söz seçenekleri", "Quote options"), size: .small, commands)
            }.frame(height: 28)
        }
    }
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
                Text(orbitText("Her satıra bir söz yaz.", "Write one quote per line.")).workType(13, WorkInk.gray)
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
                .buttonStyle(ClockPressure()).accessibilityLabel(label).accessibilityHint(orbitText("Sonraki söz", "Next quote"))
        } else {
            line(size).accessibilityLabel(label)
        }
    }
    private func line(_ size: CGFloat) -> some View {
        Text(verbatim: text).font(.system(size: size, weight: .medium, design: .serif)).foregroundStyle(WorkInk.white)
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            .workReading(text, numeric: false)
    }
}
