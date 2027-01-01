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
            // Match MarketPlot. Never mix wall-clock seconds with sequence numbers.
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

/// One share: the price, its change against the previous close and the session
/// as a picture. The detailed chart is a card of its own.
struct PersonalPrice: View {
    @ObservedObject var tile: Tile
    @State private var phase = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        MarketCard(tile: tile) {
            if tile.isPreview {
                face(tile.options["pDecline"] == "1" ? PersonalSamples.falling : PersonalSamples.rising)
            } else if let quote = tile.personalData(PersonalStock.self, "pQuote") {
                face(quote)
            }
        }
        .onChange(of: tile.options["pQuote"]) { old, new in
            // Fetching the same quote again must not look like a trade.
            guard let old, let new,
                  let a = try? JSONDecoder().decode(PersonalStock.self, from: Data(old.utf8)),
                  let b = try? JSONDecoder().decode(PersonalStock.self, from: Data(new.utf8)),
                  a.code == b.code, a.unit == b.unit, a.price != b.price || a.samples != b.samples else { return }
            guard !tile.isPreview, !tile.motionPaused, !reduced, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
            withAnimation(.easeInOut(duration: 0.2)) { phase = phase == 0 ? 1 : 0 }
        }
    }

    /// $24,20 and 24,20 SEK. A long price gives up its decimals before its size.
    static func steps(_ price: Double, unit: String, _ format: OrbitFormat = .current) -> MoneyText.Steps {
        let sign = ["USD": "$", "EUR": "€", "GBP": "£", "TRY": "₺"][unit]
        return MoneyText.steps(price, MoneyText.price(price, format), format).map { figure in sign.map { $0 + figure } ?? figure + " " + unit }
    }

    private func face(_ model: PersonalStock) -> some View {
        let known = model.changeUnavailable != true, percent = MoneyText.shown(model.percent), tone = FinanceTone(percent: known ? percent : 0)
        let steps = Self.steps(model.price, unit: model.unit), exact = MoneyText.exact(model.price) + " " + model.unit
        let reference = known ? orbitText("önceki kapanışa göre", "vs. previous close") : orbitText("önceki kapanış yok", "no previous close")
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: model.code).workType(15, WorkInk.white, .semibold, minimum: 1).truncationMode(.middle).frame(height: 20).help(model.code)
                HStack(alignment: .top, spacing: 8) {
                    MoneyFigure(steps: steps, size: 34).frame(maxWidth: .infinity, alignment: .leading).frame(height: 42).help(exact)
                    VStack(alignment: .trailing, spacing: 1) {
                        HStack(spacing: 4) {
                            if known {
                                Image(systemName: tone.symbol).font(.system(size: 13, weight: .bold))
                                Text(verbatim: MoneyText.change(percent)).font(.system(size: 17, weight: .semibold)).monospacedDigit().lineLimit(1).workReading(percent)
                            }
                        }.foregroundStyle(tone.ink).frame(height: 22)
                        Text(verbatim: reference).workType(11, WorkInk.gray, minimum: 1)
                    }.fixedSize(horizontal: true, vertical: false)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(model.code)
            .accessibilityValue(exact + ", " + (known ? MoneyText.spoken(model.percent, day: false) : reference))
            FinanceTrace(samples: model.samples, tone: tone, phase: phase, continuous: tile.isPreview && model.timeline == nil, timeline: model.timeline)
                .frame(height: 44).padding(.top, 4).allowsHitTesting(false)
        }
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
        MarketCard(tile: tile) {
            if tile.isPreview {
                display(base == "TRY" ? PersonalSamples.rates.merging(["TRY": 45]) { current, _ in current } : PersonalSamples.rates)
            } else if let rates = tile.personalData([String:Double].self, "pRates") {
                display(rates)
            }
        }
    }
    private var base: String { tile.options["pBase"] ?? "EUR" }

    /// The first currency is the answer, the other two stand below it.
    private func display(_ rates: [String:Double]) -> some View {
        let quotes = Self.conversions(rates, base: base)
        return HStack(alignment: .top, spacing: 16) {
            MoneyBase(code: base, fixed: tile.isPreview) { tile.options["pBase"] = $0 }
            VStack(spacing: 0) {
                ForEach(quotes.indices, id: \.self) { index in
                    let quote = quotes[index]
                    row(quote.0, quote.1, first: index == 0)
                    if index == 0 { Rectangle().fill(WorkInk.track).frame(height: 1).padding(.top, 5).padding(.bottom, 6).accessibilityHidden(true) }
                }
            }
        }
    }
    private func row(_ code: String, _ rate: Double, first: Bool) -> some View {
        let value = MoneyText.rate(rate)
        return HStack(spacing: 6) {
            PersonalFlag(code: code)
            Text(verbatim: code).workType(first ? 15 : 14, first ? WorkInk.white : WorkInk.gray, first ? .semibold : .medium, minimum: 1).fixedSize()
            Text(verbatim: value).clockType(first ? 34 : 18, WorkInk.white, first ? .semibold : .medium, minimum: 0.83)
                .workReading(value).id(base + ":" + code).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: first ? 44 : 26).help(MoneyPair.name(code))
        .accessibilityElement(children: .ignore).accessibilityLabel(code).accessibilityValue(value)
    }
}

/// The coin is the way to another base currency. That is worked out on this
/// Mac, so no choice here asks the network.
private struct MoneyBase: View {
    let code: String
    /// A picture in the catalog has no menu.
    let fixed: Bool
    let choose: (String) -> Void
    @State private var over = false
    @FocusState private var focused: Bool
    @State private var ring = false

    var body: some View {
        if fixed { picture.accessibilityElement(children: .ignore).accessibilityLabel("1 " + code) } else {
            Menu {
                WorkCommandList(commands: PersonalCurrency.currencies.map { item in
                    WorkCommand(MoneyPair.entry(item), checked: item == code) { choose(item) }
                })
            } label: { Color.clear.frame(width: 72, height: 104).contentShape(Rectangle()) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 72, height: 104)
                .focused($focused).keyboardMark($ring, focused: focused)
                .overlay { picture.allowsHitTesting(false).accessibilityHidden(true) }
                .widgetInput().onHover { over = $0 }
                .accessibilityLabel(orbitText("Baz para", "Base currency")).accessibilityValue(code + ", " + MoneyPair.name(code))
                .help(orbitText("Baz para", "Base currency") + " · " + MoneyPair.name(code))
        }
    }
    private var picture: some View {
        VStack(spacing: 6) {
            FinanceCoin(code: code).frame(width: 64, height: 64)
            HStack(spacing: 4) {
                Text(verbatim: "1 " + code).workType(15, WorkInk.white, .semibold, minimum: 1)
                if !fixed { Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(WorkInk.gray) }
            }
            .frame(width: 72, height: 24).background(over ? WorkInk.track : .clear, in: Capsule())
            .overlay { Capsule().strokeBorder(WorkInk.ice, lineWidth: 2).opacity(ring ? 1 : 0) }
        }.padding(.top, 4).frame(width: 72, height: 104, alignment: .top)
    }
}

/// Small flags drawn from basic shapes so each stays within the same line box.
private struct PersonalFlag:View {
    let code:String
    var body:some View {
        Canvas { sheet,size in
            // Drawn in units of 15 x 10 at the size it has, so its edges stay sharp.
            var context=sheet
            context.scaleBy(x:size.width/(code == "CHF" ? 10:15),y:size.height/10)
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
        }.frame(width:code == "CHF" ? 14:20,height:14)
            .clipShape(RoundedRectangle(cornerRadius:2)).frame(width:20,height:14).accessibilityHidden(true)
    }
}
