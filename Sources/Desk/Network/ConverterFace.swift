import SwiftUI

/// An amount above and its worth below. Every rate is on this Mac, so a change
/// of the amount or of a currency never waits for the network.
struct ConverterFace: View {
    @ObservedObject var tile: Tile
    let data: Reading
    let session: SourceSession
    let open: () -> Void
    let refresh: () -> Void
    @State private var amount: String
    /// The format in which the amount stands there. The language can change.
    @State private var written = OrbitFormat.current
    /// Counts how often the two currencies changed their places.
    @State private var turns = 0
    @State private var over = false
    @FocusState private var editing: Bool
    @Environment(\.workStill) private var still
    /// From one line to the other.
    private static let way: CGFloat = 100

    init(tile: Tile, data: Reading, session: SourceSession, amount: String? = nil, open: @escaping () -> Void, refresh: @escaping () -> Void) {
        self.tile = tile
        self.data = data
        self.session = session
        self.open = open
        self.refresh = refresh
        _amount = State(initialValue: amount ?? "1")
    }

    private func worth(_ pair: MoneyPair) -> Double? {
        if tile.isPreview { return data.converted(FinanceExamples.amount, from: pair.from, to: pair.to) }
        guard let value = MoneyText.typed(amount, written) else { return nil }
        return data.converted(NSDecimalNumber(decimal: value).doubleValue, from: pair.from, to: pair.to)
    }

    var body: some View {
        let codes = data.rates.keys.sorted(), pair = MoneyPair(tile.options, codes: codes)
        Arriving(ready: true) { run in
            VStack(spacing: 0) {
                WorkHeader(tile.kind.localizedToolName) {
                    WorkButton(orbitText("Yenile", "Refresh"), symbol: "arrow.clockwise", iconOnly: true, size: .regular, busy: session.busy, automatic: session.automatic, action: refresh)
                    WorkButton(orbitText("Kur ayarları", "Rate options"), symbol: "ellipsis", iconOnly: true, size: .regular, action: open)
                }
                row(orbitText("Kaynak para birimi", "From currency"), pair.from, codes, Self.way, { MoneyPair.choose(from: $0, tile.options, codes: codes) }) { field }
                    .padding(.top, 12).zIndex(1)
                HStack(spacing: 4) {
                    line
                    turn(codes)
                    line
                }.padding(.top, 4)
                row(orbitText("Hedef para birimi", "To currency"), pair.to, codes, -Self.way, { MoneyPair.choose(to: $0, tile.options, codes: codes) }) { result(worth(pair), pair.to, run) }
                rate(pair).padding(.top, 16)
                Spacer(minLength: 0)
                MoneyFooter(example: tile.isPreview) { note($0) }
            }
        }
        // The card leaves 16 points at its edge. The plate of the button and the letters of the last line end at 20.
        .padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, CardLook.inset - WidgetSize.inset).padding(.bottom, -2)
        .onChange(of: pair) { old, new in
            // The button turns the pair around, and so does a menu with the currency of the other line.
            guard old.from == new.to, old.to == new.from else { return }
            withAnimation(NSApp?.currentEvent?.type == .keyDown ? nil : CardLook.travel(reduced: still)) { turns += 1 }
        }
    }

    // MARK: Rows

    private func row<Value: View>(_ title: String, _ code: String, _ codes: [String], _ way: CGFloat, _ choose: @escaping (String) -> [String: String],
                                  @ViewBuilder _ value: () -> Value) -> some View {
        let name = MoneyPair.name(code)
        return HStack(alignment: .top, spacing: 8) {
            MoneyChoice(title, code: code, name: name, codes.map { item in
                WorkCommand(MoneyPair.entry(item), checked: item == code) { tile.options = choose(item) }
            }).padding(.top, 12).modifier(MoneyTurn(turn: Double(turns), goal: Double(turns), way: way))
            VStack(alignment: .trailing, spacing: 0) {
                value().frame(maxWidth: .infinity, alignment: .trailing).frame(height: 48)
                Text(verbatim: name).cardText(.note, WorkInk.gray, minimum: 1).truncationMode(.tail).workReading(name, numeric: false).frame(maxWidth: .infinity, alignment: .trailing).frame(height: 16).help(name)
            }
        }.frame(height: 64, alignment: .top)
    }
    @ViewBuilder private var field: some View {
        if tile.isPreview {
            Text(verbatim: OrbitFormat.current.number(FinanceExamples.amount, digits: 2)).clockType(28, WorkInk.white, .medium, minimum: 1)
        } else {
            TextField(orbitText("Miktar", "Amount"), text: $amount).textFieldStyle(.plain).multilineTextAlignment(.trailing)
                .clockType(28, WorkInk.white, .medium, minimum: 1).disableAutocorrection(true)
                .widgetInput().focused($editing)
                .overlay(alignment: .bottom) { Capsule().fill(WorkInk.ice).frame(height: 2).opacity(editing ? 1 : 0).allowsHitTesting(false) }
                .onChange(of: editing) { _, active in
                    if active { loosen() } else { tidy() }
                }
                .onChange(of: amount) { old, new in
                    if MoneyText.isTooLong(new) { amount = old }
                }
                .onSubmit { tidy() }
                .onChange(of: OrbitFormat.current) { _, _ in if !editing { tidy() } }
                .accessibilityLabel(orbitText("Miktar", "Amount"))
        }
    }
    private func result(_ worth: Double?, _ code: String, _ run: Double) -> some View {
        Group {
            if let worth {
                MoneyNumber(value: worth, steps: MoneyText.steps(worth, MoneyText.result(worth)), run: run)
            } else {
                Text(verbatim: "–").cardText(.figure, WorkInk.gray)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        // What is typed has its answer at once. Another currency and a new rate let the digits roll.
        .transaction(value: amount) { change in
            change.animation = nil
            change.disablesAnimations = true
        }
        .help(worth.map { MoneyText.exact($0) + " " + code } ?? orbitText("Geçerli bir miktar yaz.", "Enter a valid amount."))
        .accessibilityElement(children: .ignore).accessibilityLabel(code).accessibilityValue(worth.map { MoneyText.exact($0) } ?? orbitText("Sonuç yok", "No result"))
    }
    private var line: some View { Rectangle().fill(WorkInk.track).frame(height: 1).accessibilityHidden(true) }
    private func turn(_ codes: [String]) -> some View {
        Button {
            tile.options = MoneyPair.turn(tile.options, codes: codes)
        } label: {
            Image(systemName: "arrow.up.arrow.down").font(.system(size: WidgetSize.symbol, weight: .semibold)).foregroundStyle(WorkInk.ice)
                .rotationEffect(.degrees(Double(turns) * 180))
                .frame(width: WidgetSize.buttonHeight, height: WidgetSize.buttonHeight).background(over ? WorkInk.track : WorkInk.plate, in: Circle()).contentShape(Circle())
                .animation(CardLook.motion(.press, reduced: still), value: over)
        }
        .buttonStyle(CardPress()).onHover { over = $0 }
        .accessibilityLabel(orbitText("Ters çevir", "Swap currencies")).help(orbitText("Ters çevir", "Swap currencies"))
    }
    private func rate(_ pair: MoneyPair) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: "1 \(pair.from) =").cardText(.label, WorkInk.gray, minimum: 1)
            if let one = data.converted(1, from: pair.from, to: pair.to) {
                let text = MoneyText.rate(one)
                Text(verbatim: text + " " + pair.to).cardText(.label, WorkInk.white, minimum: 1).workReading(text)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 20).accessibilityElement(children: .combine)
    }

    // MARK: Amount

    /// Groups would be in the way while a digit is added or taken out.
    private func loosen() {
        guard let value = MoneyText.typed(amount, written) else { return }
        written = .current
        amount = MoneyText.plain(value)
    }
    private func tidy() {
        guard let value = MoneyText.typed(amount, written) else { return }
        let text = MoneyText.amount(value)
        guard !MoneyText.isTooLong(text) else { return }
        written = .current
        amount = text
    }

    // MARK: Age

    private func note(_ now: Date) -> MoneyNote {
        let source = orbitText("ECB kuru", "ECB rate"), age = session.age(example: false), day = SourceFormatting.day(data.sub)
        let state: MoneyNote.State = tile.isPreview ? .example : age.offline ? .offline : age.failed ? .failed : MoneyNote.isOld(.currencies, fetched: session.updated, day: day, now: now) ? .old : .fresh
        return MoneyNote(state, source: source, word: source, moment: day.map { MoneyText.day($0, now: now) }, help: [age.help(now)])
    }
}

/// One of two lines that change their places. They go around each other like the ends of a bar that turns, the upper one
/// in front.
private struct MoneyTurn: ViewModifier, Animatable {
    /// Grows by one with every turn. `goal` is where it ends.
    var turn: Double
    let goal: Double
    /// From this line to the other one.
    let way: CGFloat
    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }
    func body(content: Content) -> some View {
        let depth = MoneyPair.depth(turn, goal) * (way > 0 ? 1 : -1)
        return content.scaleEffect(CGFloat(1 + 0.05 * depth)).opacity(1 + 0.6 * min(0, depth)).offset(y: way * CGFloat(MoneyPair.shift(turn, goal)))
    }
}
