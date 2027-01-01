import SwiftUI

/// The converter, a stock and a crypto price. They share the connection, the
/// panel behind the header and the line at the lower edge.
struct MoneySource: View {
    @ObservedObject var tile: Tile
    @State private var session: SourceSession
    /// The code that the shown price was asked for.
    @State private var asked: String?
    @State private var panel = false

    init(tile: Tile, session: SourceSession? = nil) {
        self.tile = tile
        _session = State(initialValue: session ?? SourceSession(example: tile.isPreview ? SourceExamples.reading(tile.kind) : nil))
    }

    /// What goes to the service. The rates of all currencies come in one file,
    /// so neither the amount nor a chosen currency is part of a request.
    static func input(_ kind: Kind, _ options: [String: String]) -> String {
        kind == .currencies ? "EUR" : options["query"] ?? Feed.hint(kind).example
    }
    private var input: String { Self.input(tile.kind, tile.options) }
    private var crypto: Bool { tile.kind == .crypto }
    private var code: String {
        if tile.isPreview { return crypto ? FinanceExamples.crypto.code : FinanceExamples.stock.code }
        return MarketSession.normalize(input)
    }

    var body: some View {
        Group {
            if let data = session.reading {
                if tile.kind == .currencies {
                    ConverterFace(tile: tile, data: data, session: session, open: { panel = true }, refresh: connect)
                } else {
                    MarketFace(tile: tile, data: data, code: code, session: session, open: { panel = true }, refresh: connect)
                }
            } else { intro }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The panel points at the button that opens it: the three dots of the
        // converter, the symbol of a price.
        .overlay(alignment: tile.kind == .currencies ? .topTrailing : .topLeading) {
            Color.clear.frame(width: tile.kind == .currencies ? 32 : 96, height: 32).allowsHitTesting(false).accessibilityHidden(true)
                .popover(isPresented: $panel, arrowEdge: .bottom) { options }
        }
        .sourceSession(session, tile, input: input)
        .onChange(of: tile.options["query"]) { _, _ in
            // Another base currency is in the same file. Another symbol needs a new start.
            guard tile.kind != .currencies, input != asked else { return }
            session.clear()
        }
        .inert(tile)
    }

    private func connect() {
        guard !tile.isPreview else { return }
        asked = input
        session.refresh(tile.kind, input)
    }

    // MARK: First start

    @ViewBuilder private var intro: some View {
        let issue = session.issue
        let button = issue == nil ? orbitText("Bağlan", "Connect") : orbitText("Tekrar dene", "Retry")
        let sign = issue.map { $0.isOffline ? "wifi.slash" : "exclamationmark.triangle" }
        if tile.kind == .currencies {
            WorkIntro(art: .symbol(sign ?? "eurosign", tile.tint), title: orbitText("Günlük kurlarla çevir", "Convert at daily rates"), text: disclosure,
                      style: issue == nil ? .setup : .failure, error: issue?.line(tile.kind), primary: (button, nil, connect), busy: session.busy)
        } else {
            WorkIntro(art: .symbol(sign ?? tile.kind.icon, tile.tint),
                      title: crypto ? orbitText("Bir işlem çifti yaz", "Enter a trading pair") : orbitText("Bir hisse kodu yaz", "Enter a ticker"), text: disclosure,
                      style: issue == nil ? .setup : .failure, label: Self.field(tile.kind), error: issue?.line(tile.kind), primary: (button, nil, connect),
                      enabled: !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, busy: session.busy) {
                WorkField(prompt: Feed.hint(tile.kind).example, text: Binding(get: { input }, set: { tile.options["query"] = String($0.prefix(54)) }),
                          label: Self.field(tile.kind), submit: connect).disabled(session.busy)
            }
        }
    }
    private var disclosure: String {
        switch tile.kind {
        case .currencies: return orbitText("ECB günlük kurları indirilir. Hesaplama bu Mac’te kalır.", "Downloads daily ECB rates. Conversion stays on this Mac.")
        case .crypto: return orbitText("Yalnızca bu çift Coinbase’e gönderilir. Özel bilgi yazma.", "Only this pair is sent to Coinbase. Leave out private information.")
        default: return orbitText("Yalnızca bu kod Yahoo Finance’e gönderilir. Özel bilgi yazma. Fiyat gecikebilir.",
                                  "Only this ticker is sent to Yahoo Finance. Leave out private information. Quotes may be delayed.")
        }
    }
    static func field(_ kind: Kind) -> String { kind == .crypto ? orbitText("İşlem çifti", "Trading pair") : orbitText("Hisse kodu", "Ticker") }

    // MARK: Panel

    private var options: some View {
        WorkSourcePanel(title: tile.kind.localizedToolName, automatic: $session.automatic, connected: session.reading != nil,
                        age: session.age(example: false), issue: session.issue?.message, close: disconnect) {
            if tile.kind != .currencies {
                MoneyCode(kind: tile.kind, code: input, note: disclosure, apply: change)
                if crypto, let start = session.reading?.comparisonTime {
                    Text(verbatim: orbitText("Karşılaştırma başlangıcı", "Compared with") + " · " + MoneyText.exact(start, zone: session.reading?.marketZone ?? .autoupdatingCurrent))
                        .foregroundStyle(.secondary).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    /// The symbol and the currencies stay, only the data and the refreshing end.
    private func disconnect() {
        panel = false
        session.clear()
    }
    private func change(_ typed: String) {
        let code = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        panel = false
        guard !code.isEmpty else { return }
        if code != input {
            session.clear()
            tile.options["query"] = String(code.prefix(54))
        }
        connect()
    }
}

/// Another symbol for a card that already shows one.
private struct MoneyCode: View {
    let kind: Kind
    let note: String
    let apply: (String) -> Void
    @State private var code: String
    @FocusState private var focused: Bool

    init(kind: Kind, code: String, note: String, apply: @escaping (String) -> Void) {
        self.kind = kind
        self.note = note
        self.apply = apply
        _code = State(initialValue: code)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField(MoneySource.field(kind), text: $code).textFieldStyle(.roundedBorder).disableAutocorrection(true).focused($focused)
                    .onSubmit { apply(code) }.accessibilityLabel(MoneySource.field(kind))
                Button(orbitText("Uygula", "Apply")) { apply(code) }.disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Text(verbatim: note).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.onAppear { focused = true }
    }
}

extension SourceIssue {
    var isOffline: Bool {
        if case .service(.offline) = self { return true }
        return false
    }
    /// One short line for a card that has nothing to show. No number of a
    /// server and no word that only a developer knows.
    func line(_ kind: Kind) -> String {
        let rates = kind == .currencies
        switch self {
        case .input(.symbol): return kind == .crypto ? orbitText("Geçerli bir işlem çifti yaz.", "Enter a valid trading pair.") : orbitText("Geçerli bir hisse kodu yaz.", "Enter a valid ticker.")
        case .input: return rates ? orbitText("Kullanılabilir kur yok.", "No usable rates.") : orbitText("Bu kod için veri yok.", "No data for this code.")
        case .service(let issue):
            switch issue {
            case .offline: return orbitText("Çevrimdışısın.", "You’re offline.")
            case .timeout: return orbitText("Kaynak yanıt vermedi.", "The source didn’t answer.")
            case .connection: return orbitText("Kaynağa ulaşılamadı.", "Couldn’t reach the source.")
            case .denied: return orbitText("Kaynak isteği reddetti.", "The source refused the request.")
            case .limited: return orbitText("Çok sık soruldu. Biraz sonra dene.", "Too many requests. Try again later.")
            case .empty where !rates: return orbitText("Bu kod bulunamadı.", "This code wasn’t found.")
            default: return orbitText("Kaynak şu anda kullanılamıyor.", "The source is unavailable right now.")
            }
        }
    }
}

// MARK: Shared pieces

/// The number of a money card with its quiet unit. It counts up once while the card arrives, later only the digits that
/// differ roll on. A long one first becomes smaller, then it gives up its decimals and at last it is written short. The
/// exact one is in the help.
struct MoneyNumber: View {
    let value: Double
    let steps: MoneyText.Steps
    var unit = ""
    /// Where the arrival of the card stands.
    var run = 1.0
    var color = WorkInk.white
    var body: some View {
        ViewThatFits(in: .horizontal) {
            number(steps.full, .hero)
            number(steps.full, .figure)
            number(steps.whole, .figure)
            number(steps.short, .figure)
        }
    }
    private func number(_ text: String, _ role: CardLook.Role) -> CardNumber {
        CardNumber(run: run, value: value, unit: unit, role: role, color: color, quiet: WorkInk.gray) { shown in
            MoneyText.counted(text, value == 0 ? 1 : shown / value)
        }
    }
}

/// A main value. A long one first becomes 28 points high, then it gives up its
/// decimals and at last it is written short. The exact one is in the help.
struct MoneyFigure: View {
    let steps: MoneyText.Steps
    var size: CGFloat = 40
    var color = WorkInk.white
    var unit: String?
    var body: some View {
        ViewThatFits(in: .horizontal) {
            line(steps.full, size)
            line(steps.full, 34)
            line(steps.full, 28)
            line(steps.whole, 28)
            line(steps.short, 28, minimum: 0.7)
        }
    }
    private func line(_ text: String, _ size: CGFloat, minimum: CGFloat = 1) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(verbatim: text).clockType(size, color, .semibold, minimum: minimum).workReading(text)
            if let unit { Text(verbatim: unit).workType(17, WorkInk.gray, .medium, minimum: 1) }
        }
    }
}

/// A code with a small arrow. The native menu lies under the drawing, so the
/// arrow keys and typing the first letters work as in every menu.
struct MoneyChoice: View {
    let title: String
    let code: String
    var name = ""
    var width: CGFloat = 84
    let commands: [WorkCommand]
    @State private var over = false
    @FocusState private var focused: Bool
    /// The mark for the keyboard. A click takes the focus too, but needs no mark.
    @State private var ring = false

    init(_ title: String, code: String, name: String = "", width: CGFloat = 84, _ commands: [WorkCommand]) {
        self.title = title
        self.code = code
        self.name = name
        self.width = width
        self.commands = commands
    }
    var body: some View {
        Menu { WorkCommandList(commands: commands) } label: { Color.clear.frame(width: width, height: WidgetSize.buttonHeight).contentShape(Rectangle()) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: width, height: WidgetSize.buttonHeight)
            .focused($focused)
            .keyboardMark($ring, focused: focused)
            .overlay {
                HStack(spacing: 6) {
                    Text(verbatim: code).workType(15, WorkInk.white, .semibold, minimum: 1)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(WorkInk.gray)
                }
                .frame(width: width, height: WidgetSize.buttonHeight).background(over ? WorkInk.track : WorkInk.plate, in: Capsule())
                .overlay { Capsule().strokeBorder(WorkInk.ice, lineWidth: 2).opacity(ring ? 1 : 0) }
                .allowsHitTesting(false).accessibilityHidden(true)
            }
            .widgetInput().onHover { over = $0 }
            .accessibilityLabel(title).accessibilityValue(name.isEmpty ? code : code + ", " + name)
            .help(name.isEmpty ? title : title + " · " + name)
    }
}

/// The lower edge of a money card. Only this line follows the clock.
struct MoneyFooter: View {
    /// The example in the catalog has no clock.
    var example = false
    let note: (Date) -> MoneyNote
    var body: some View {
        Group {
            if example { line(note(.now)) } else { TimelineView(.everyMinute) { line(note($0.date)) } }
        }.frame(height: 20)
    }
    private func line(_ note: MoneyNote) -> some View {
        HStack(spacing: 5) {
            if note.caution { MoneyWarning() }
            ViewThatFits(in: .horizontal) {
                text(note.text, note.caution)
                text(note.short, note.caution)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.help(note.help).accessibilityElement(children: .combine)
    }
    private func text(_ text: String, _ caution: Bool) -> some View {
        Text(verbatim: text).cardText(.note, caution ? WorkInk.gold : WorkInk.gray, minimum: 1)
    }
}

struct MoneyWarning: View {
    var body: some View {
        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(WorkInk.gold).accessibilityHidden(true)
    }
}
