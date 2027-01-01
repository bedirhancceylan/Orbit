import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The chosen file and what was read from it. Neither the path nor a row is
/// stored. A failed second reading keeps the numbers that are there.
@MainActor @Observable final class RevenueSession {
    private(set) var data: LocalRevenue?
    private(set) var source: URL?
    /// When the shown numbers were read. The day and the month count from here.
    private(set) var loaded: Date?
    private(set) var busy = false
    private(set) var failed = false
    private(set) var issue: LocalReadError?
    /// Kept because finding them goes through every row.
    private(set) var currencies = [String]()
    private(set) var currency = ""
    /// 0 everything, 1 the day of the import, 2 its month.
    private(set) var period = 0
    private(set) var summary = LocalRevenue.Group()
    private(set) var columns: LocalRevenue.Columns?
    /// Entries of the shown currency that only belong to the whole file.
    private(set) var undated = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var request = UUID()

    init() {}
    /// A reading that is already there, for the catalog and for tests.
    init(_ data: LocalRevenue, name: String, loaded: Date) {
        self.data = data
        self.loaded = loaded
        source = URL(fileURLWithPath: "/" + name)
        currencies = data.currencies
        currency = currencies.first ?? ""
        count()
    }

    var name: String { source?.lastPathComponent ?? "" }

    func open(_ url: URL, read: @escaping @Sendable (URL) throws -> LocalRevenue = { try LocalRevenue.read(localReadText($0)) }) {
        close()
        source = url
        load(read)
    }
    func load(_ read: @escaping @Sendable (URL) throws -> LocalRevenue = { try LocalRevenue.read(localReadText($0)) }) {
        guard !busy, let source else { return }
        let id = UUID()
        request = id
        busy = true
        failed = false
        issue = nil
        task = Task { @MainActor [weak self] in
            let result = await Task.detached(priority: .utility) { Result { try read(source) } }.value
            guard let self, !Task.isCancelled, self.request == id else { return }
            self.busy = false
            switch result {
            case .success(let data):
                self.data = data
                self.loaded = .now
                self.currencies = data.currencies
                if !self.currencies.contains(self.currency) { self.currency = self.currencies.first ?? "" }
                self.count()
            case .failure(let error):
                self.failed = true
                self.issue = error as? LocalReadError
            }
        }
    }
    func close() {
        request = UUID()
        task?.cancel()
        task = nil
        busy = false
        failed = false
        issue = nil
        data = nil
        source = nil
        loaded = nil
        currencies = []
        currency = ""
        period = 0
        count()
    }
    func show(currency: String) {
        self.currency = currency
        count()
    }
    func show(period: Int) {
        self.period = period
        count()
    }
    /// Once per choice. The pointer over a column must not add up every row again.
    private func count() {
        guard let data, let loaded else {
            summary = .init()
            columns = nil
            undated = 0
            return
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let part: Calendar.Component? = period == 0 ? nil : period == 1 ? .day : .month
        summary = data.group(currency, period: part, now: loaded, calendar: calendar)
        columns = data.columns(currency, period: part, now: loaded, calendar: calendar)
        let shown = currency
        undated = data.entries.lazy.filter { $0.currency == shown && $0.date == nil }.count
    }
}

/// The revenue of one CSV file: what is left, what it is made of, when it came in.
struct RevenueTile: View {
    let example: Bool
    @State private var session: RevenueSession

    init(example: Bool = false, session: RevenueSession? = nil) {
        self.example = example
        _session = State(initialValue: session ?? (example
            ? RevenueSession(CardSamples.revenue, name: orbitText("Satışlar.csv", "Sales.csv"), loaded: CardSamples.revenueRead) : RevenueSession()))
    }
    var body: some View {
        Group {
            if session.data != nil {
                RevenueFace(session: session, example: example, choose: choose)
            } else { intro }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDisappear { if !example { session.close() } }
        .workHideSensitive { if !example { session.close() } }
    }
    @ViewBuilder private var intro: some View {
        if session.failed {
            WorkIntro(art: .symbol("exclamationmark.triangle", WorkInk.ember), title: orbitText("Dosya okunamadı", "Couldn’t read file"),
                      text: session.issue?.errorDescription ?? orbitText("Dosyaya erişilemiyor.", "File unavailable."), style: .failure,
                      primary: (orbitText("Başka dosya seç", "Choose another file"), "folder", choose))
        } else {
            WorkIntro(art: .drawing(.revenue, active: session.busy), title: orbitText("CSV gelir özeti", "CSV Revenue"),
                      text: orbitText("Sütunlar tutar, para birimi ve tarih. İadeler için eksi tutar kullan. Yerel dosya, en çok 32 MB.",
                                      "Columns: amount, currency and date. Enter refunds as negative amounts. Local file, up to 32 MB."),
                      primary: (session.busy ? orbitText("Okunuyor", "Reading") : orbitText("CSV seç", "Choose CSV"), "folder", choose), busy: session.busy)
        }
    }
    private func choose() {
        guard !example, let url = workChoose([.commaSeparatedText]).first else { return }
        session.open(url)
    }
}

private struct RevenueFace: View {
    let session: RevenueSession
    let example: Bool
    let choose: () -> Void
    /// The column under the pointer or chosen with the arrow keys.
    @State private var chosen: Int?
    @State private var details = false

    private var summary: LocalRevenue.Group { session.summary }
    private var empty: Bool { summary.payments + summary.reversals == 0 }
    /// One column says nothing about time.
    private var columns: LocalRevenue.Columns? { session.columns.flatMap { $0.slots.count > 1 ? $0 : nil } }
    private var unit: String? { session.currency == "—" ? nil : session.currency }

    var body: some View {
        Arriving(ready: true) { run in
            VStack(spacing: 0) {
                header
                if empty {
                    Text(orbitText("Bu dönemde işlem yok", "No entries in this period")).cardText(.title, WorkInk.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    net(run).padding(.top, 8)
                    legend.padding(.top, 4)
                    picture.frame(height: 114).padding(.top, 8)
                    Spacer(minLength: 0)
                }
                CardSegments(options: [0, 1, 2], selection: session.period, title: { periods[$0] }, choose: { session.show(period: $0) })
                    .widgetInput().help(orbitText("Gün ve ay, dosyanın okunduğu zamana göredir.", "The day and the month in which the file was read."))
                    .accessibilityElement(children: .contain).accessibilityLabel(orbitText("Dönem", "Period"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                footer.padding(.top, 4)
            }
        }
        // The card leaves 16 points at its edge. The plate of the button and the letters of the last line end at 20.
        .padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, CardLook.inset - WidgetSize.inset).padding(.bottom, -2)
        .workChange(key)
        .onChange(of: key) { _, _ in chosen = nil }
        .onChange(of: session.loaded) { _, _ in chosen = nil }
    }
    /// Another period or currency has other columns. They rise from the line, the same ones only find their new height.
    private var picture: some View {
        ZStack {
            if let columns {
                Arriving(ready: true) { run in
                    RevenueChart(columns: columns, chosen: $chosen, example: example, grown: run > 0, name: name, amounts: amounts)
                }.id(key).transition(.opacity)
            } else {
                Arriving(ready: true) { run in RevenueBars(summary: summary, grown: run > 0) }.transition(.opacity)
            }
        }
    }
    private var header: some View {
        WorkHeader(orbitText("Net gelir", "Net revenue")) {
            if session.currencies.count > 1 {
                MoneyChoice(orbitText("Para birimi", "Currency"), code: session.currency, name: MoneyPair.name(session.currency), width: 78, session.currencies.map { code in
                    WorkCommand(MoneyPair.entry(code), checked: code == session.currency) { session.show(currency: code) }
                })
            }
            if session.busy {
                ProgressView().controlSize(.small).frame(width: WidgetSize.buttonHeight, height: WidgetSize.buttonHeight)
                    .accessibilityLabel(orbitText("Okunuyor", "Reading"))
            } else {
                WorkMenu(orbitText("Dosya seçenekleri", "File options"), [
                    WorkCommand(orbitText("Yeniden oku", "Read again"), "arrow.clockwise") { session.load() },
                    WorkCommand(orbitText("Başka CSV seç…", "Choose another CSV…"), "folder", action: choose),
                    WorkCommand(orbitText("Dosyayı kapat", "Close file"), "xmark", separated: true) { session.close() }
                ])
            }
        }
    }
    private var key: String { session.currency + "·" + String(session.period) }
    private var periods: [String] {
        let day = session.loaded ?? .now, format = OrbitFormat.current
        return [orbitText("Tümü", "All"), format.date(day, template: "d MMM"), format.date(day, template: "MMM y")]
    }

    // MARK: Amounts

    private func net(_ run: Double) -> some View {
        let exact = MoneyText.amount(summary.net) + (unit.map { " " + $0 } ?? "")
        return MoneyNumber(value: NSDecimalNumber(decimal: summary.net).doubleValue, steps: MoneyText.steps(summary.net), unit: unit ?? "", run: run)
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 44)
            .help(exact).accessibilityElement(children: .ignore).accessibilityLabel(orbitText("Net gelir", "Net revenue")).accessibilityValue(exact)
    }
    /// A chosen column takes the place of the sums, so nothing below them moves.
    private var legend: some View {
        Group {
            if let chosen, let columns, columns.slots.indices.contains(chosen) {
                let slot = columns.slots[chosen]
                HStack(spacing: 16) {
                    Text(verbatim: name(slot, columns.unit)).cardText(.label, WorkInk.white, minimum: 1).fixedSize()
                    if slot.sales != 0 { cell(nil, slot.sales, WorkInk.mint) }
                    if slot.refunds != 0 { cell(nil, -slot.refunds, WorkInk.pink) }
                }
            } else {
                HStack(spacing: 8) {
                    cell(orbitText("Brüt", "Gross"), summary.sales, WorkInk.mint).frame(maxWidth: .infinity, alignment: .leading)
                    cell(orbitText("İade", "Refunds"), -summary.refunds, WorkInk.pink).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 20)
    }
    private func cell(_ name: String?, _ amount: Decimal, _ color: Color) -> some View {
        let steps = MoneyText.steps(amount)
        func figure(_ text: String) -> some View { Text(verbatim: text).cardText(.label, WorkInk.white, minimum: 1).workReading(text) }
        return HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
            if let name { Text(verbatim: name).cardText(.label, WorkInk.gray, minimum: 1).fixedSize() }
            ViewThatFits(in: .horizontal) {
                figure(steps.full)
                figure(steps.whole)
                figure(steps.short)
            }
        }.help(steps.full).accessibilityElement(children: .ignore).accessibilityLabel(name ?? "").accessibilityValue(steps.full)
    }
    private func name(_ slot: LocalRevenue.Columns.Slot, _ unit: Calendar.Component) -> String {
        OrbitFormat.current.date(slot.start, template: unit == .day ? "d MMM" : unit == .month ? "MMM y" : "y")
    }
    private func amounts(_ slot: LocalRevenue.Columns.Slot, _ unit: Calendar.Component) -> String {
        [name(slot, unit), orbitText("Brüt", "Gross") + " " + MoneyText.amount(slot.sales), orbitText("İade", "Refunds") + " " + MoneyText.amount(-slot.refunds)].joined(separator: ", ")
    }

    // MARK: File

    /// Which file the numbers come from. What is wrong with it comes first.
    private var footer: some View {
        Button { details = true } label: {
            Group {
                if example { line(.now) } else { TimelineView(.everyMinute) { line($0.date) } }
            }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 20).contentShape(Rectangle())
        }
        .buttonStyle(CardPress()).help(orbitText("Dosyanın ayrıntıları", "File details"))
        .popover(isPresented: $details, arrowEdge: .bottom) { RevenueDetails(session: session) }
    }
    private func line(_ now: Date) -> some View {
        let note = RevenueNote(failed: session.failed, loaded: session.loaded, skipped: session.data?.skipped ?? 0, first: session.data?.firstIssue,
                               undated: session.period == 0 ? 0 : session.undated, example: example, now: now)
        return HStack(spacing: 5) {
            if note.caution { MoneyWarning() }
            if note.named { Text(verbatim: session.name).cardText(.note, WorkInk.gray, minimum: 1).truncationMode(.middle) }
            Text(verbatim: (note.named ? "· " : "") + note.text).cardText(.note, note.caution ? WorkInk.gold : WorkInk.gray, minimum: 0.92).layoutPriority(1)
        }.accessibilityElement(children: .combine)
    }
}

/// What the line under the numbers says. A failed reading and skipped rows
/// matter more than the name of the file.
struct RevenueNote: Equatable {
    let text: String
    let caution: Bool
    /// The name of the file stands before the text.
    let named: Bool

    init(failed: Bool, loaded: Date?, skipped: Int, first: Int?, undated: Int, example: Bool = false, now: Date = .now) {
        if failed {
            let moment = loaded.map { MoneyText.moment($0, now: now) }
            text = orbitText("Dosya okunamadı", "Couldn’t read file") + (moment.map { orbitText(" · \($0) kaydı", " · data from \($0)") } ?? "")
            caution = true
            named = false
        } else if skipped > 0 {
            let rows = OrbitFormat.current.number(Double(skipped), grouping: true)
            text = orbitText(rows + " satır atlandı", rows + (skipped == 1 ? " row skipped" : " rows skipped"))
                + (first.map { orbitText(" · ilki satır \($0)", " · first on line \($0)") } ?? "")
            caution = true
            named = false
        } else if undated > 0 {
            let rows = OrbitFormat.current.number(Double(undated), grouping: true)
            text = orbitText(rows + " tarihsiz kayıt yalnızca Tümü’nde", rows + (undated == 1 ? " undated entry" : " undated entries") + " only in All")
            caution = false
            named = false
        } else {
            text = WorkAge(kind: .file, date: loaded, example: example).text(now)
            caution = false
            named = true
        }
    }
}

private struct RevenueDetails: View {
    let session: RevenueSession
    var body: some View {
        let summary = session.summary, format = OrbitFormat.current
        VStack(alignment: .leading, spacing: 9) {
            Text(orbitText("Dosyanın ayrıntıları", "File details")).font(.system(size: 15, weight: .semibold))
            row(orbitText("Dosya", "File"), session.name)
            if let loaded = session.loaded { row(orbitText("Okundu", "Read"), format.date(loaded, template: "d MMM y") + " " + format.time(loaded, seconds: true)) }
            if let first = summary.start, let last = summary.end { row(orbitText("İşlemler", "Entries"), Self.range(first, last, format)) }
            row(orbitText("Ödeme sayısı", "Payments"), number(summary.payments))
            row(orbitText("İade sayısı", "Refunds"), number(summary.reversals))
            if session.undated > 0 { row(orbitText("Tarihsiz", "Undated"), number(session.undated)) }
            if let data = session.data, data.skipped > 0 {
                row(orbitText("Atlanan satır", "Skipped rows"), number(data.skipped))
                if let line = data.firstIssue { row(orbitText("İlk hata", "First error"), orbitText("Satır \(line)", "Line \(line)")) }
            }
            if session.failed {
                Text(verbatim: session.issue?.errorDescription ?? orbitText("Dosyaya erişilemiyor.", "File unavailable."))
                    .foregroundStyle(WorkInk.ember).fixedSize(horizontal: false, vertical: true)
            }
        }.font(.system(size: 13)).monospacedDigit().clockPanel()
    }
    /// 3 Ara – 17 Ara 2026
    static func range(_ first: Date, _ last: Date, _ format: OrbitFormat) -> String {
        let from = format.date(first, template: "d MMM y"), to = format.date(last, template: "d MMM y")
        if from == to { return to }
        let same = format.date(first, template: "y") == format.date(last, template: "y")
        return (same ? format.date(first, template: "d MMM") : from) + " – " + to
    }
    private func number(_ value: Int) -> String { OrbitFormat.current.number(Double(value), grouping: true) }
    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: title).foregroundStyle(.secondary).fixedSize()
            Spacer(minLength: 0)
            Text(verbatim: value).lineLimit(2).truncationMode(.middle).multilineTextAlignment(.trailing).help(value)
        }.accessibilityElement(children: .combine)
    }
}

// MARK: Pictures

/// Gross rises from the line, refunds hang below it.
private struct RevenueChart: View {
    let columns: LocalRevenue.Columns
    @Binding var chosen: Int?
    let example: Bool
    /// False until the chart arrives. Then the columns rise from the line, one after the other.
    let grown: Bool
    let name: (LocalRevenue.Columns.Slot, Calendar.Component) -> String
    let amounts: (LocalRevenue.Columns.Slot, Calendar.Component) -> String
    @FocusState private var focused: Bool
    @State private var ring = false
    @Environment(\.workStill) private var still
    /// Another period can have fewer columns than the one that was chosen in.
    private var current: Int? { chosen.flatMap { columns.slots.indices.contains($0) ? $0 : nil } }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { area in drawing(RevenuePlot(columns, size: area.size)) }.frame(height: 96)
            HStack(spacing: 0) {
                if let first = columns.slots.first { axis(name(first, columns.unit)) }
                Spacer(minLength: 0)
                if let last = columns.slots.last { axis(name(last, columns.unit)) }
            }.frame(height: 14).accessibilityHidden(true)
        }
    }
    private func axis(_ text: String) -> some View { Text(verbatim: text).cardText(.note, WorkInk.gray, minimum: 1).fixedSize() }
    private func column(_ index: Int, _ plot: RevenuePlot) -> RevenueColumn {
        let slot = columns.slots[index]
        return RevenueColumn(up: plot.height(slot.sales), down: plot.height(slot.refunds), zero: plot.zero, width: plot.width,
                             grown: grown, wait: CardLook.wave(index, of: columns.slots.count))
    }
    private func drawing(_ plot: RevenuePlot) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(columns.slots.indices, id: \.self) { index in
                column(index, plot).opacity(current == nil || current == index ? 1 : 0.45).offset(x: plot.center(index) - plot.width / 2)
            }
            Rectangle().fill(WorkInk.track).frame(height: 1).offset(y: min(plot.size.height - 1, max(0, plot.zero - 0.5)))
        }
        .frame(width: plot.size.width, height: plot.size.height, alignment: .topLeading)
        .animation(NSApp?.currentEvent?.type == .keyDown ? nil : CardLook.motion(.press, reduced: still), value: current)
        .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2).padding(-3).opacity(ring ? 1 : 0).allowsHitTesting(false) }
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let place):
                let index = plot.index(at: place.x, count: columns.slots.count)
                chosen = index.flatMap { columns.slots[$0].isEmpty ? nil : $0 }
            case .ended: chosen = nil
            }
        }
        .focusable(!example).focusEffectDisabled().focused($focused).keyboardMark($ring, focused: focused).takesKeys($focused, !example)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .escape]) { press in
            guard press.key != .escape else {
                guard chosen != nil else { return .ignored }
                chosen = nil
                return .handled
            }
            // The keyboard is used now, also when a click brought the focus.
            ring = true
            chosen = columns.step(current, press.key == .leftArrow ? -1 : 1)
            return .handled
        }
        .onChange(of: focused) { _, now in if !now { chosen = nil } }
        .accessibilityElement(children: .ignore).accessibilityLabel(orbitText("Gelir grafiği", "Revenue chart"))
        .accessibilityValue((current ?? columns.step(nil, 0)).map { amounts(columns.slots[$0], columns.unit) } ?? "")
        .accessibilityAdjustableAction { way in chosen = columns.step(current, way == .decrement ? -1 : 1) }
    }
}

/// One step of time. Both parts stand on the line and can find another height at any moment.
private struct RevenueColumn: View {
    let up: CGFloat, down: CGFloat, zero: CGFloat, width: CGFloat
    let grown: Bool
    /// How long this column waits for its part of the wave.
    let wait: Double
    @Environment(\.workStill) private var still

    var body: some View {
        let rise = grown ? up : 0, fall = grown ? down : 0
        ZStack(alignment: .top) {
            bar(rise, WorkInk.mint).offset(y: zero - rise)
            bar(fall, WorkInk.pink).offset(y: zero)
        }
        .frame(width: width, alignment: .top)
        .animation(CardLook.motion(.arrive, reduced: still)?.delay(wait), value: grown)
        .animation(CardLook.travel(reduced: still), value: [up, down, zero])
    }
    private func bar(_ height: CGFloat, _ color: Color) -> some View {
        RoundedRectangle(cornerRadius: min(4, width / 2)).fill(color).frame(width: width, height: max(0, height))
    }
}

/// Without time there is only a share: what came back out of the gross. When
/// more came back than went in, both stand below each other on one scale.
private struct RevenueBars: View {
    let summary: LocalRevenue.Group
    /// False until the card arrives. Then both parts grow from the left.
    let grown: Bool
    @Environment(\.workStill) private var still
    var body: some View {
        let sales = CGFloat(NSDecimalNumber(decimal: summary.sales).doubleValue), refunds = CGFloat(NSDecimalNumber(decimal: summary.refunds).doubleValue)
        GeometryReader { area in
            VStack(alignment: .leading, spacing: 8) {
                if refunds > sales {
                    bar(WorkInk.mint, area.size.width * sales / refunds)
                    bar(WorkInk.pink, area.size.width)
                } else if sales > 0 {
                    let back = area.size.width * refunds / sales
                    HStack(spacing: back > 0 ? 2 : 0) {
                        bar(WorkInk.mint, max(0, area.size.width - back - (back > 0 ? 2 : 0)))
                        bar(WorkInk.pink, back)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .animation(CardLook.motion(.arrive, reduced: still), value: grown)
        .animation(CardLook.travel(reduced: still), value: [sales, refunds])
        .accessibilityHidden(true)
    }
    @ViewBuilder private func bar(_ color: Color, _ width: CGFloat) -> some View {
        if width > 0 { RoundedRectangle(cornerRadius: 4, style: .continuous).fill(color).frame(width: grown ? max(2, width) : 0, height: 16) }
    }
}
