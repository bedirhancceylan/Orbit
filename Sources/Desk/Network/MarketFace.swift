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
        VStack(spacing: 0) {
            WorkHeader(code, middle: true, hint: code + " · " + hint, open: open) {
                WorkButton(orbitText("Yenile", "Refresh"), symbol: "arrow.clockwise", iconOnly: true, size: .regular, busy: session.busy, automatic: session.automatic, action: refresh)
            }
            price.padding(.top, 8)
            change(plot).padding(.top, 2)
            HStack(alignment: .top, spacing: 6) {
                VStack(spacing: 4) {
                    GeometryReader { area in chart(MarketPlot(data, crypto: crypto, size: area.size)) }.frame(height: Self.height)
                    times(plot.times(zone))
                }
                labels(plot.prices())
            }.padding(.top, 10)
            Spacer(minLength: 0)
            MoneyFooter(example: tile.isPreview) { note($0) }
        }
        .onChange(of: data.marketTime) { _, _ in chosen = nil }
    }
    private var hint: String {
        crypto ? orbitText("İşlem çiftini ve ayarları değiştir", "Change pair and options") : orbitText("Hisse kodunu ve ayarları değiştir", "Change ticker and options")
    }

    // MARK: Price

    private var latest: Double { data.ticks.last?.price ?? 0 }
    private var price: some View {
        MoneyFigure(steps: MoneyText.steps(latest, MoneyText.price(latest)), size: 40, unit: data.marketUnit)
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 44)
            .help(MoneyText.exact(latest) + unit)
            .accessibilityElement(children: .ignore).accessibilityLabel(code)
            .accessibilityValue([MoneyText.exact(latest) + unit, data.marketChange.map { MoneyText.spoken($0, day: crypto) } ?? missing].joined(separator: ", "))
    }
    private var missing: String { crypto ? orbitText("24 saatlik değişim yok", "No 24-hour change") : orbitText("Önceki kapanış yok", "No previous close") }
    private var reference: String { crypto ? orbitText("son 24 saatte", "in 24 hours") : orbitText("önceki kapanışa göre", "vs. previous close") }

    /// A chosen sample takes the place of the change, so nothing below it moves.
    private func change(_ plot: MarketPlot) -> some View {
        Group {
            if let chosen, plot.samples.indices.contains(chosen) {
                Text(verbatim: plot.readout(chosen, unit: data.marketUnit, zone: zone)).workType(13, WorkInk.white, minimum: 1)
            } else if let percent = data.marketChange {
                let tone = FinanceTone(percent: MoneyText.shown(percent)), text = MoneyText.change(percent)
                HStack(spacing: 0) {
                    Image(systemName: tone.symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(tone.ink).padding(.trailing, 4)
                    Text(verbatim: text).workType(15, tone.ink, .semibold, minimum: 1).workReading(text)
                    mark.padding(.leading, 10).padding(.trailing, 6)
                    Text(verbatim: reference).workType(13, WorkInk.gray, minimum: 1)
                }
            } else {
                Text(verbatim: missing).workType(13, WorkInk.gray, minimum: 1)
            }
        }
        .monospacedDigit().frame(maxWidth: .infinity, alignment: .leading).frame(height: 20)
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

    private func chart(_ plot: MarketPlot) -> some View {
        MarketDrawing(plot: plot, tint: tile.tint, chosen: chosen)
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
    private func axis(_ text: String) -> some View { Text(verbatim: text).workType(11, WorkInk.gray, minimum: 1).monospacedDigit().fixedSize() }
    private func labels(_ labels: [MarketPlot.Label]) -> some View {
        ZStack(alignment: .topTrailing) {
            ForEach(labels.indices, id: \.self) { index in
                let label = labels[index]
                Text(verbatim: label.text).workType(11, label.strong ? WorkInk.white : WorkInk.gray, label.strong ? .semibold : .medium, minimum: 1).monospacedDigit()
                    .fixedSize().frame(height: MarketPlot.labelHeight).offset(y: label.y - MarketPlot.labelHeight / 2)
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

/// Only measured samples. The line of a gap is not drawn, its area is not
/// filled, and nothing moves from one price to the next.
private struct MarketDrawing: View {
    let plot: MarketPlot
    let tint: Color
    let chosen: Int?
    var body: some View {
        Canvas { context, size in
            func disc(_ center: CGPoint, _ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)) }
            func rule(_ from: CGPoint, _ to: CGPoint) -> Path {
                var path = Path()
                path.move(to: from)
                path.addLine(to: to)
                return path
            }
            if let reference = plot.reference {
                context.stroke(rule(CGPoint(x: 0, y: reference), CGPoint(x: size.width, y: reference)), with: .color(WorkInk.gray.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            for piece in plot.pieces {
                guard let first = piece.points.first, let last = piece.points.last else { continue }
                var line = Path()
                line.addLines(piece.points)
                var area = line
                area.addLine(to: CGPoint(x: last.x, y: size.height))
                area.addLine(to: CGPoint(x: first.x, y: size.height))
                area.closeSubpath()
                context.fill(area, with: .linearGradient(Gradient(colors: [tint.opacity(piece.quiet ? 0.1 : 0.28), tint.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                context.stroke(line, with: .color(tint.opacity(piece.quiet ? 0.38 : 1)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            for point in plot.alone { context.fill(disc(point, 2.5), with: .color(tint)) }
            if let start = plot.start {
                context.fill(disc(plot.points[start], 4), with: .color(WorkInk.black))
                context.stroke(disc(plot.points[start], 3), with: .color(WorkInk.gray), lineWidth: 2)
            }
            if let last = plot.points.last {
                context.fill(disc(last, 4), with: .color(WorkInk.white))
                context.stroke(disc(last, 4), with: .color(tint), lineWidth: 2)
            }
            if let chosen, plot.points.indices.contains(chosen) {
                let point = plot.points[chosen]
                context.stroke(rule(CGPoint(x: point.x, y: 0), CGPoint(x: point.x, y: size.height)), with: .color(WorkInk.gray), lineWidth: 1)
                context.fill(disc(point, 4), with: .color(WorkInk.white))
            }
        }
    }
}
