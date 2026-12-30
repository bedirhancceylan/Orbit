import SwiftUI

struct PersonalStock: Codable, Equatable {
    let code: String
    let unit: String
    let price: Double
    let percent: Double
    let samples: [Double]
    var changeUnavailable: Bool? = nil
    // Absent from older pQuote records. Their sample order alone proves no continuity.
    var timeline: Timeline? = nil

    struct Timeline: Codable, Equatable {
        let axis: [Double]
        let runLengths: [Int]?

        static func make(from reading: Reading, prices: [Double]) -> Self? {
            let ticks = reading.ticks
            guard !ticks.isEmpty, ticks.map(\.price) == prices else { return nil }
            let dates = ticks.compactMap { $0.date?.timeIntervalSinceReferenceDate }
            // Match SourceMarket. Never mix wall-clock seconds with sequence numbers.
            let timed = dates.count == ticks.count
            let axis = timed ? dates : ticks.map { Double($0.id) }
            guard validAxis(axis) else { return nil }

            var lengths = [Int]()
            var index = 0
            for run in reading.curveRuns {
                for offset in run.indices {
                    let current = ticks[index]
                    // The feed owns candle cadence and splits a late quote from a gap.
                    // A missing timestamp or skipped input slot cannot prove a join.
                    if offset > 0, current.segment >= 0,
                       let start = ticks[index - 1].date, let end = current.date,
                       start < end, current.id > Int.min, current.id - 1 == ticks[index - 1].id {
                        lengths[lengths.count - 1] += 1
                    } else {
                        lengths.append(1)
                    }
                    index += 1
                }
            }
            return Self(axis: axis, runLengths: lengths)
        }

        static func validAxis(_ axis: [Double]) -> Bool {
            guard let first = axis.first, let last = axis.last,
                  (last - first).isFinite else { return false }
            return zip(axis, axis.dropFirst()).allSatisfy { $0 < $1 }
        }
    }

    var change: String { changeUnavailable == true ? "—" : String(format: "%+.2f %%",percent) }
    var priceLine: String {
        let symbol = ["USD":"$","EUR":"€","GBP":"£","TRY":"₺"][unit] ?? ""
        return symbol + String(format:"%.2f",price)
    }

    static func reading(_ reading:Reading) -> Self? {
        let pieces = reading.sub.components(separatedBy:"·").map { $0.trimmingCharacters(in:.whitespaces) }
        let line = reading.curve.isEmpty ? reading.ticks.map(\.price) : reading.curve
        guard pieces.count == 3, let last = line.last, let low = line.min(), let high = line.max(),
              line.allSatisfy({ $0.isFinite && $0 > 0 }) else { return nil }
        // Only pre-tick readings need the old localized percentage parser.
        var percent = reading.marketChange
        if percent == nil, reading.ticks.isEmpty {
            let decimal = pieces[2].replacingOccurrences(of: "%", with: "")
                .replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "−", with: "-")
                .trimmingCharacters(in: .whitespaces)
            if !["—", "-", "–", ""].contains(decimal) {
                guard let value = Double(decimal) else { return nil }
                percent = value
            }
        }
        guard percent?.isFinite != false else { return nil }
        let points = line.map { high == low ? 0.5 : 0.09 + 0.82 * (($0 - low) / (high - low)) }
        return .init(code: pieces[0], unit: pieces[1], price: last, percent: percent ?? 0,
                     samples: points, changeUnavailable: percent == nil ? true : nil,
                     timeline: Timeline.make(from: reading, prices: line))
    }
}

struct PersonalPriceOptions:View {
    @ObservedObject var tile:Tile
    let currency:Bool
    @ObservedObject var session:MarketSession
    init(tile:Tile,currency:Bool) {self.tile=tile;self.currency=currency;self.session=tile.market}
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            if currency {
                Picker(orbitText("Baz para","Base"),selection:tile.personalOption("pBase","EUR")) {
                    ForEach(PersonalCurrency.currencies,id:\.self) {Text($0).tag($0)}
                }
                Text(orbitText("ECB günlük kurları 6 saatte bir kontrol edilir. Baz para yerel hesaplanır.","Checks daily ECB reference rates every 6 hours. Base currency is calculated locally."))
            } else {
                TextField(orbitText("Hisse kodu","Ticker"),text:Binding(get:{tile.options["pCode"] ?? "AAPL"},set:{session.reset(symbol:$0)}))
                    .textFieldStyle(.roundedBorder)
                Text(orbitText("Yahoo Finance’e yalnızca hisse kodu gönderilir. 15 dakikada bir kontrol edilir. Fiyatlar gecikebilir.","Only the ticker is sent to Yahoo Finance. Checks every 15 minutes. Quotes may be delayed."))
            }
            if tile.isPreview {
                Toggle(orbitText("Yerleştirince otomatik bağlan","Connect when placed"),
                    isOn:Binding(get:{tile.options["pSync"] != nil},set:{ if $0 {session.connect(recurring:true)} else {session.reset()} }))
                Text(orbitText("Önizleme ağ kullanmaz.","No network access in previews.")).foregroundStyle(.secondary)
            } else {
                HStack {
                    if session.connected {
                        Button(orbitText("Yenile","Refresh")){session.refresh()}.disabled(session.loading)
                        Button(orbitText("Bağlantıyı kes","Disconnect")){session.reset()}
                    } else {
                        Button(orbitText("Otomatik bağlan","Connect")){session.connect(recurring:true)}.disabled(session.loading)
                        Button(orbitText("Bir kez al","Fetch once")){session.connect(recurring:false)}.disabled(session.loading)
                    }
                    if session.loading { ProgressView().controlSize(.small) }
                }
                if session.hasData {
                    Text(verbatim: session.provider + " · " + session.dates.market)
                        .foregroundStyle(.secondary)
                    Text(verbatim: session.dates.received).foregroundStyle(.secondary)
                }
            }
            if let problem=session.issue {Text(problem).foregroundStyle(.orange)}
        }.fixedSize(horizontal:false,vertical:true)
    }
}

/// A reference date has no time zone. A quote timestamp and a receipt timestamp do.
/// Never substitute one date for another, including for older saved quotes.
struct FinanceDates {
    let market: String
    let received: String

    init(source: String?, downloaded: Date?, english: Bool, zone: TimeZone = .current) {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: english ? "en_US" : "tr_TR")
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.timeZone = zone
        fmt.dateFormat = english ? "MMM d, yyyy · h:mm a" : "d MMM yyyy · HH:mm"
        let arrival = downloaded.map { fmt.string(from: $0) } ?? "—"
        received = (english ? "Fetched " : "Alındı ") + arrival
        var value = "—"
        if let source, !source.isEmpty {
            if let quote = ISO8601DateFormatter().date(from: source) {
                value = fmt.string(from: quote)
            } else if source.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil {
                fmt.timeZone = TimeZone(secondsFromGMT: 0)
                fmt.dateFormat = "yyyy-MM-dd"
                if let reference = fmt.date(from: source), fmt.string(from: reference) == source {
                    fmt.dateFormat = english ? "MMM d, yyyy" : "d MMM yyyy"
                    value = fmt.string(from: reference)
                }
            } else if source.count < 40, !source.contains("\n") {
                // Legacy stock records contain a localized date rather than an instant.
                value = source
            }
        }
        market = (english ? "As of " : "Veri ") + value
    }
}

/// Formatting is explicit because Orbit's selected language can differ from the Mac's.
struct FinanceFormat {
    let english: Bool
    var locale: Locale { Locale(identifier: english ? "en_US" : "tr_TR") }

    func number(_ value: Double, places: Int) -> String {
        guard value.isFinite else { return "—" }
        // Preserve the first significant digits for fractional quotes. Never display a
        // nonzero sub-cent value as zero, or silently truncate a very long price.
        let magnitude = abs(value)
        if magnitude >= 10_000_000 || (magnitude > 0 && magnitude < 0.0001) {
            return value.formatted(.number.locale(locale).notation(.scientific).precision(.significantDigits(4)))
        }
        let decimals = magnitude > 0 && magnitude < 0.01 ? max(places, 6) : places
        return value.formatted(.number.locale(locale).precision(.fractionLength(decimals)))
    }
    func change(_ value: Double) -> String {
        let sign = value == 0 ? "" : value < 0 ? "−" : "+"
        let figure = number(abs(value), places: 2)
        return sign + (english ? figure+"%" : "%"+figure)
    }
    func price(_ value: Double, unit: String) -> String {
        let figure = number(value, places: 2)
        guard let symbol = ["USD":"$", "EUR":"€", "GBP":"£", "TRY":"₺"][unit] else {
            return figure + " " + unit
        }
        return symbol + figure
    }
}

struct PersonalPrice: View {
    @ObservedObject var tile: Tile

    var body: some View {
        MarketCard(tile: tile) { phase in
            if tile.isPreview {
                chart(tile.options["pDecline"] == "1" ? PersonalSamples.falling : PersonalSamples.rising, phase: phase)
            } else if let quote = tile.personalData(PersonalStock.self, "pQuote") {
                chart(quote, phase: phase)
            }
        }
    }

    private func chart(_ model: PersonalStock, phase: Double) -> some View {
        let tone = FinanceTone(percent: model.changeUnavailable == true ? 0 : model.percent)
        let format = FinanceFormat(english: OrbitLanguage.english)
        let price = tile.isPreview && tile.options["pDecline"] != "1"
            ? FinanceExamples.stock.personalPrice(.current) : format.price(model.price, unit: model.unit)
        let missing = model.changeUnavailable == true
        let movement = missing ? "—" : format.change(model.percent)
        return HStack(spacing: 2) {
            VStack(alignment: .leading, spacing: tile.isPreview ? 7 : 4) {
                Text(verbatim: model.code)
                    .font(.system(size: 14, weight: .bold)).tracking(0.45)
                    .minimumScaleFactor(0.65).truncationMode(.middle)

                Text(verbatim: price)
                    .font(.system(size: 27, weight: .semibold, design: .rounded))
                    .monospacedDigit().minimumScaleFactor(0.48)
                HStack(spacing: 4) {
                    if !missing { Image(systemName: tone.symbol).font(.system(size: 12, weight: .bold)) }
                    Text(verbatim: movement).font(.system(size: 14, weight: .semibold, design: .rounded))
                        .monospacedDigit().minimumScaleFactor(0.65)
                }.foregroundStyle(tone.bright)
            }.frame(width: 108, alignment: .leading)
            FinanceTrace(samples: model.samples, tone: tone, phase: phase, continuous: tile.isPreview && model.timeline == nil,
                         timeline: model.timeline)
                .frame(width: 114, height: tile.isPreview ? 88 : 77).allowsHitTesting(false)
        }
        .frame(width: 224, height: tile.isPreview ? 90 : 78).padding(.top, tile.isPreview ? 0 : 5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(model.code), \(model.unit)"))
        .accessibilityValue(Text(verbatim: "\(price), \(movement)"))
    }
}

struct PersonalCurrency:View {
    static let currencies = ["EUR","USD","GBP","CHF","TRY"]
    @ObservedObject var tile:Tile
    static func conversions(_ rates:[String:Double], base:String) -> [(String,Double)] {
        guard let unit = rates[base], unit.isFinite, unit > 0 else { return [] }
        let order = rates["TRY"]==nil ? currencies : ["TRY","USD","EUR","GBP","CHF"]
        return Array(order.filter { $0 != base }.compactMap { name -> (String,Double)? in
            guard let factor=rates[name],factor>0,(factor/unit).isFinite else{return nil}
            return (name,factor/unit)
        }.prefix(3))
    }
    var body: some View {
        MarketCard(tile: tile) { phase in
            if tile.isPreview {
                let rates = tile.options["pBase"] == "TRY"
                    ? PersonalSamples.rates.merging(["TRY": 45]) { current, _ in current }
                    : PersonalSamples.rates
                display(rates, phase: phase)
            } else if let rates = tile.personalData([String:Double].self, "pRates") {
                display(rates, phase: phase)
            }
        }
    }

    private func display(_ rates: [String:Double], phase: Double) -> some View {
        let base = tile.options["pBase"] ?? "EUR"
        let quotes = Self.conversions(rates, base: base)
        let format = FinanceFormat(english: OrbitLanguage.english)
        let label = tile.isPreview ? orbitText("1 \(base) =", "1 \(base) buys") : "1 \(base) ="
        let row: CGFloat = tile.isPreview ? 31 : 26
        return HStack(spacing: 10) {
            VStack(spacing: tile.isPreview ? 4 : 2) {
                FinanceCoin(code: base, phase: phase)
                    .frame(width: tile.isPreview ? 64 : 56, height: tile.isPreview ? 64 : 56)
                Text(verbatim: label)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.85)
            }.frame(width: 70)
            VStack(spacing: 0) {
                ForEach(quotes.indices, id: \.self) { index in
                    let quote = quotes[index]
                    let value = format.number(quote.1, places: 4)
                    HStack(spacing: 6) {
                        PersonalFlag(code: quote.0)
                        Text(verbatim: quote.0).font(.system(size: 12.5, weight: .semibold))
                            .opacity(0.85).fixedSize()
                        Spacer(minLength: 0)
                        Text(verbatim: value)
                            .font(.system(size: 18.5, weight: .medium, design: .rounded))
                            .monospacedDigit().minimumScaleFactor(0.64)
                            .readingChange(value, numbers: true)
                            .id(base + ":" + quote.0)
                    }
                    .frame(width: 144, height: row)
                    .overlay(alignment: .bottom) {
                        if index < quotes.count - 1 {
                            Rectangle().fill(.white.opacity(0.12)).frame(height: 0.5)
                        }
                    }
                }
            }
        }.frame(width: 224, height: 3 * row).padding(.top, tile.isPreview ? 0 : 5)
            .accessibilityElement(children: .combine)
    }
}

/// Small flags drawn from basic shapes so each stays within the same line box.
private struct PersonalFlag:View {
    let code:String
    var body:some View {
        Canvas { context,size in
            let red = Color.rgb(0xe44258), blue = Color.rgb(0x204eaa)
            func rect(_ c:Color,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat) {
                context.fill(Path(CGRect(x:x,y:y,width:w,height:h)),with:.color(c))
            }
            func slash(_ color:Color,_ w:CGFloat,_ reverse:Bool) {
                var p = Path()
                p.move(to:.init(x:0,y:reverse ? 10 : 0))
                p.addLine(to:.init(x:15,y:reverse ? 0 : 10))
                context.stroke(p,with:.color(color),lineWidth:w)
            }
            switch code {
            case "USD":
                rect(.white,0,0,15,10)
                for i in 0..<7 { rect(red,0,CGFloat(i)*20/13,15,10/13) }
                rect(blue,0,0,7,5.4)
                for i in 0..<4 { for j in 0..<3 { rect(.white,1+CGFloat(i)*1.5,0.7+CGFloat(j)*1.6,0.7,0.7) } }
            case "GBP":
                rect(blue,0,0,15,10)
                for c in [false,true] { slash(.white,2,c); slash(red,0.8,c) }
                rect(.white,0,3.1,15,3.8); rect(.white,5.6,0,3.8,10)
                rect(red,0,4,15,2); rect(red,6.5,0,2,10)
            case "TRY":
                rect(red,0,0,15,10)
                context.fill(Path(ellipseIn:.init(x:2.3,y:2.3,width:5.4,height:5.4)),with:.color(.white))
                context.fill(Path(ellipseIn:.init(x:3.7,y:2.8,width:4.4,height:4.4)),with:.color(red))
                var star = Path()
                for n in 0..<10 {
                    let r = n.isMultiple(of:2) ? 1.5 : 0.6
                    let a = Double(n)*Double.pi/5
                    let point=CGPoint(x:9.4+r*cos(a),y:5+r*sin(a))
                    if n==0 {star.move(to:point)} else {star.addLine(to:point)}
                }
                context.fill(star,with:.color(.white))
            case "CHF":
                rect(red,0,0,10,10)
                rect(.white,2,4,6,2); rect(.white,4,2,2,6)
            default:
                rect(blue,0,0,15,10)
                for i in 0..<12 {
                    let a = CGFloat(i)*CGFloat.pi/6
                    rect(.yellow,7 + 3.2*cos(a),4.5 + 3.2*sin(a),0.85,0.85)
                }
            }
        }.frame(width:code == "CHF" ? 10 : 15,height:10)
            .clipShape(RoundedRectangle(cornerRadius:1)).shadow(color:.black.opacity(0.32),radius:1.1,y:1)
            .scaleEffect(1.2).frame(width:18,height:12).accessibilityHidden(true)
    }
}
