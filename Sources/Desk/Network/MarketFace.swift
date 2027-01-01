import SwiftUI

/// The price first, then the change with what it is measured against, then the
/// way there. A stock and a trading pair share this face.
struct MarketFace: View {
    @ObservedObject var tile: Tile
    let data: Reading
    let code: String
    let session: SourceSession
    let open: () -> Void
    let refresh: () -> Void
    /// The sample under the pointer or chosen with the arrow keys.
    @State private var chosen: Int?
    @FocusState private var focused: Bool
    @State private var ring = false
    @Environment(\.workStill) private var still

    init(tile: Tile, data: Reading, code: String, session: SourceSession, chosen: Int? = nil, open: @escaping () -> Void, refresh: @escaping () -> Void) {
        self.tile = tile
        self.data = data
        self.code = code
        self.session = session
        self.open = open
        self.refresh = refresh
        _chosen = State(initialValue: chosen)
    }

    private static let height: CGFloat = 122
    private var crypto: Bool { tile.kind == .crypto }
    private var zone: TimeZone { data.marketZone ?? .autoupdatingCurrent }
    private var unit: String { data.marketUnit.map { " " + $0 } ?? "" }

    var body: some View {
        // Heights and texts do not depend on the width, so the labels can ask first.
        let plot = MarketPlot(data, crypto: crypto, size: CGSize(width: 100, height: Self.height))
        Arriving(ready: true) { run in
            VStack(spacing: 0) {
                WorkHeader(code, middle: true, hint: code + " · " + hint, open: open) {
                    WorkButton(orbitText("Yenile", "Refresh"), symbol: "arrow.clockwise", iconOnly: true, size: .regular, busy: session.busy, automatic: session.automatic, action: refresh)
                }
                price(run).padding(.top, 8)
                change(plot).padding(.top, 4)
                graph(plot, run).padding(.top, 8)
                Spacer(minLength: 0)
                MoneyFooter(example: tile.isPreview) { note($0) }
            }
        }
        // The card leaves 16 points at its edge. The plate of the button and the letters of the last line end at 20.
        .padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, CardLook.inset - WidgetSize.inset).padding(.bottom, -2)
        .onChange(of: data.marketTime) { _, _ in chosen = nil }
    }
    private func graph(_ plot: MarketPlot, _ run: Double) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 4) {
                GeometryReader { area in chart(MarketPlot(data, crypto: crypto, size: area.size), run) }.frame(height: Self.height)
                times(plot.times(zone))
            }
            labels(plot.prices())
        }
    }
    private var hint: String {
        crypto ? orbitText("İşlem çiftini ve ayarları değiştir", "Change pair and options") : orbitText("Hisse kodunu ve ayarları değiştir", "Change ticker and options")
    }

    // MARK: Price

    private var latest: Double { data.ticks.last?.price ?? 0 }
    private func price(_ run: Double) -> some View {
        MoneyNumber(value: latest, steps: MoneyText.steps(latest, MoneyText.price(latest)), unit: data.marketUnit ?? "", run: run)
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 44)
            .help(MoneyText.exact(latest) + unit)
            .accessibilityElement(children: .ignore).accessibilityLabel(code)
            .accessibilityValue([MoneyText.exact(latest) + unit, data.marketChange.map { MoneyText.spoken($0, day: crypto) } ?? missing].joined(separator: ", "))
    }
    private var missing: String { crypto ? orbitText("24 saatlik değişim yok", "No 24-hour change") : orbitText("Önceki kapanış yok", "No previous close") }
    private var tone: FinanceTone { FinanceTone(percent: data.marketChange.map(MoneyText.shown) ?? 0) }
    private var reference: String { crypto ? orbitText("son 24 saatte", "in 24 hours") : orbitText("önceki kapanışa göre", "vs. previous close") }

    /// A chosen sample takes the place of the change, so nothing below it moves.
    private func change(_ plot: MarketPlot) -> some View {
        Group {
            if let chosen, plot.samples.indices.contains(chosen) {
                Text(verbatim: plot.readout(chosen, unit: data.marketUnit, zone: zone)).cardText(.label, WorkInk.white, minimum: 1).transition(.opacity)
            } else if let percent = data.marketChange {
                let text = MoneyText.change(percent)
                HStack(spacing: 0) {
                    Image(systemName: tone.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(tone.ink).padding(.trailing, 4)
                    Text(verbatim: text).cardText(.title, tone.ink, minimum: 1).workReading(text)
                    mark.padding(.leading, 12).padding(.trailing, 8)
                    Text(verbatim: reference).cardText(.label, WorkInk.gray, minimum: 1)
                }.transition(.opacity)
            } else {
                Text(verbatim: missing).cardText(.label, WorkInk.gray, minimum: 1).transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).frame(height: 20)
        .animation(MarketTrace.follow(still), value: chosen == nil)
        .help(source).accessibilityHidden(true)
    }
    /// The same sign stands in the chart.
    @ViewBuilder private var mark: some View {
        if crypto {
            Circle().fill(WorkInk.black).overlay { Circle().strokeBorder(WorkInk.gray, lineWidth: 2) }.frame(width: 8, height: 8)
        } else {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 1))
                path.addLine(to: CGPoint(x: 16, y: 1))
            }.stroke(WorkInk.gray, style: StrokeStyle(lineWidth: 2, dash: [4, 2])).frame(width: 16, height: 2)
        }
    }
    private var source: String {
        if crypto { return data.comparisonTime.map { orbitText("Karşılaştırma başlangıcı", "Compared with") + " · " + MoneyText.exact($0, zone: zone) } ?? missing }
        return data.previousPrice.map { orbitText("Önceki kapanış", "Previous close") + " · " + MoneyText.exact($0) + unit } ?? missing
    }

    // MARK: Chart

    private func chart(_ plot: MarketPlot, _ run: Double) -> some View {
        MarketTrace(plot: plot, color: tone.ink, chosen: chosen, run: run)
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2).padding(-3).opacity(ring ? 1 : 0).allowsHitTesting(false) }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let place): chosen = plot.nearest(place.x)
                case .ended: chosen = nil
                }
            }
            .focusable(!tile.isPreview).focusEffectDisabled().focused($focused).keyboardMark($ring, focused: focused).takesKeys($focused, !tile.isPreview)
            .onKeyPress(keys: [.leftArrow, .rightArrow, .escape]) { press in
                guard press.key != .escape else {
                    guard chosen != nil else { return .ignored }
                    chosen = nil
                    return .handled
                }
                // The keyboard is used now, also when a click brought the focus.
                ring = true
                chosen = plot.step(chosen, press.key == .leftArrow ? -1 : 1)
                return .handled
            }
            .onChange(of: focused) { _, now in if !now { chosen = nil } }
            .accessibilityElement(children: .ignore).accessibilityLabel(orbitText("Fiyat grafiği", "Price chart"))
            .accessibilityValue(plot.step(chosen, 0).map { plot.readout($0, unit: data.marketUnit, zone: zone) } ?? "")
            .accessibilityAdjustableAction { way in chosen = plot.step(chosen, way == .decrement ? -1 : 1) }
    }
    private func times(_ texts: [String]) -> some View {
        HStack(spacing: 0) {
            if texts.count == 1 { Spacer(minLength: 0) }
            axis(texts.first ?? "")
            Spacer(minLength: 0)
            if texts.count > 1 { axis(texts.last ?? "") }
        }
        .overlay { if texts.count == 3 { axis(texts[1]) } }
        .frame(height: 14).accessibilityHidden(true)
    }
    private func axis(_ text: String) -> some View { Text(verbatim: text).cardText(.note, WorkInk.gray, minimum: 1).fixedSize() }
    private func labels(_ labels: [MarketPlot.Label]) -> some View {
        ZStack(alignment: .topTrailing) {
            ForEach(labels.indices, id: \.self) { index in
                let label = labels[index]
                Text(verbatim: label.text).cardText(.note, label.strong ? WorkInk.white : WorkInk.gray, minimum: 1)
                    .fixedSize().frame(height: MarketPlot.labelHeight).offset(y: label.y - MarketPlot.labelHeight / 2)
                    .animation(CardLook.motion(.arrive, reduced: still), value: label.y)
            }
        }.accessibilityHidden(true)
    }

    // MARK: Age

    private func note(_ now: Date) -> MoneyNote {
        let age = session.age(example: false)
        let state: MoneyNote.State = tile.isPreview ? .example : age.offline ? .offline : age.failed ? .failed : MoneyNote.isOld(tile.kind, fetched: session.updated, now: now) ? .old : .fresh
        let word = orbitText("Fiyat", "Price")
        return MoneyNote(state, source: crypto ? "Coinbase" : "Yahoo Finance", word: word, moment: data.marketTime.map { MoneyText.moment($0, zone: zone, now: now) },
                         help: [data.marketTime.map { word + " " + MoneyText.exact($0, zone: zone) }, age.help(now)])
    }
}

/// The line of the prices and its two marks: now, and the sample under the pointer.
struct MarketTrace: View {
    let plot: MarketPlot
    /// The dot of now has the colour of the change.
    let color: Color
    var chosen: Int?
    /// Where the arrival of the card stands.
    let run: Double
    /// Heights of the line that was there before the last refresh.
    @State private var former = [CGFloat?]()
    /// Every refresh is one turn further. `start` is where the newest one began.
    @State private var turn = 0.0
    @State private var start = 0.0
    @State private var memory = MarketDrawing.Memory()
    /// How many prices came that were higher than all others on the card.
    @State private var highs = 0
    @Environment(\.workStill) private var still

    /// The mark follows the pointer closely. What a key did is there at once.
    static func follow(_ still: Bool) -> Animation? { NSApp?.currentEvent?.type == .keyDown ? nil : CardLook.motion(.press, reduced: still) }

    var body: some View {
        MarketDrawing(plot: plot, former: former, memory: memory, color: color, start: start, goal: turn, run: run, turn: turn)
            .overlay(alignment: .topLeading) {
                if let chosen, plot.points.indices.contains(chosen) {
                    MarketMark(place: plot.points[chosen], color: WorkInk.white).transition(.opacity)
                }
            }
            .animation(Self.follow(still), value: chosen)
            .overlay(alignment: .topLeading) {
                if let last = plot.points.last { PeakRing(turn: Double(highs), goal: Double(highs), color: color).offset(x: last.x - PeakRing.side / 2, y: last.y - PeakRing.side / 2) }
            }
            .onChange(of: plot.samples.map(\.price)) { old, new in
                // The new line starts from the one that is seen now, also in the middle of a change.
                guard !still, let shown = memory.shown, shown.size == plot.size else {
                    former = []
                    return
                }
                former = plot.points.map { shown.height(at: $0.x) }
                start = memory.turn
                withAnimation(CardLook.motion(.arrive, reduced: false)) { turn += 1 }
                guard plot.peaks, new.count != old.count || new.last != old.last else { return }
                // It starts when the line has arrived.
                withAnimation(CardLook.motion(.arrive, reduced: false)?.speed(0.5).delay(0.2)) { highs += 1 }
            }
    }
}

/// A new price above all others lets the dot of now send out one ring.
private struct PeakRing: View, Animatable {
    static let side: CGFloat = 32
    var turn: Double
    let goal: Double
    let color: Color
    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }
    var body: some View {
        // 1 when it leaves the dot, 0 when it is gone.
        let left = min(1, max(0, goal - turn)), width = Self.side - 24 * CGFloat(left)
        Circle().strokeBorder(color, lineWidth: 1.5).frame(width: width, height: width).frame(width: Self.side, height: Self.side)
            .opacity(left).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Only measured samples. The line of a gap is not drawn, also not while the line draws itself or finds a new outline.
private struct MarketDrawing: View, Animatable {
    /// What was drawn last.
    final class Memory {
        var shown: MarketPlot?
        var turn = 0.0
    }
    let plot: MarketPlot
    let former: [CGFloat?]
    let memory: Memory
    let color: Color
    let start: Double, goal: Double
    var run: Double
    var turn: Double
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(run, turn) }
        set { (run, turn) = (newValue.first, newValue.second) }
    }

    var body: some View {
        let shown = plot.coming(from: former, HeatShape.share(turn, from: start, to: goal))
        let drawn = CardArrival.share(run, 1, of: 2)
        Canvas { context, size in
            memory.shown = shown
            memory.turn = turn
            Self.paint(shown, drawn, context, size)
        }
        .overlay(alignment: .topLeading) {
            // From the first sample to now the mark leads the line.
            if let tip = shown.tip(drawn) { MarketMark(place: tip, color: color) }
        }
    }
    nonisolated private static func paint(_ plot: MarketPlot, _ drawn: Double, _ context: GraphicsContext, _ size: CGSize) {
        func disc(_ center: CGPoint, _ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)) }
        if let reference = plot.reference {
            var rule = Path()
            rule.move(to: CGPoint(x: 0, y: reference))
            rule.addLine(to: CGPoint(x: size.width, y: reference))
            context.stroke(rule, with: .color(WorkInk.gray.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        var pen = context
        if drawn < 1, let first = plot.points.first, let last = plot.points.last {
            pen.clip(to: Path(CGRect(x: 0, y: 0, width: first.x + (last.x - first.x) * CGFloat(drawn), height: size.height)))
        }
        for piece in plot.pieces {
            var line = Path()
            line.addLines(piece.points)
            pen.stroke(line, with: .color(WorkInk.gray.opacity(piece.quiet ? 0.45 : 1)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        // Many dots beside each other stay dots and never look like a line.
        let radius = min(2, max(0.8, size.width / CGFloat(max(1, plot.points.count)) * 0.38))
        for point in plot.alone { pen.fill(disc(point, radius), with: .color(WorkInk.gray)) }
        if let start = plot.start {
            pen.fill(disc(plot.points[start], 4), with: .color(WorkInk.black))
            pen.stroke(disc(plot.points[start], 3), with: .color(WorkInk.gray), lineWidth: 2)
        }
    }
}

/// The shared mark at one sample. Its line is made for dark cards, the light finish needs one of its own.
private struct MarketMark: View {
    let place: CGPoint
    let color: Color
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        NowMark(value: place.y, color: color)
            .background { if scheme == .light { Rectangle().fill(WorkInk.white.opacity(0.35)).frame(width: 1) } }
            .offset(x: place.x - 4)
    }
}
