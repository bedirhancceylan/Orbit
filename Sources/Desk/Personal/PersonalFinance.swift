import SwiftUI

struct PersonalStock: Codable, Equatable {
    let code: String
    let unit: String
    let price: Double
    let percent: Double
    let samples: [Double]

    var change: String { String(format: "%+.2f %%",percent) }
    var priceLine: String {
        let symbol = ["USD":"$","EUR":"€","GBP":"£","TRY":"₺"][unit] ?? ""
        return symbol + String(format:"%.2f",price)
    }

    static func reading(_ reading:Reading) -> Self? {
        let pieces = reading.sub.components(separatedBy:"·").map { $0.trimmingCharacters(in:.whitespaces) }
        let line = reading.curve
        guard pieces.count == 3, let last = line.last, let low = line.min(), let high = line.max(),
              line.allSatisfy(\.isFinite), high >= low, last > 0 else { return nil }
        let decimal = pieces[2].replacingOccurrences(of:"%",with:"").replacingOccurrences(of:",",with:".")
        guard let percent = reading.marketChange ?? Double(decimal), percent.isFinite else { return nil }
        let points = line.map { high == low ? 0.5 : 0.09 + 0.82*($0-low)/(high-low) }
        return .init(code:pieces[0],unit:pieces[1],price:last,percent:percent,samples:points)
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
                if let stamp=tile.options["pMarketDate"] {Text(session.provider+" · "+stamp).foregroundStyle(.secondary)}
            }
            if let problem=session.issue {Text(problem).foregroundStyle(.orange)}
        }.fixedSize(horizontal:false,vertical:true)
    }
}

struct PersonalPrice:View {
    @ObservedObject var tile:Tile
    var body: some View {
        MarketCard(tile:tile) {
            if tile.isPreview {chart(tile.options["pDecline"] == "1" ? PersonalSamples.falling:PersonalSamples.rising)}
            else if let quote=tile.personalData(PersonalStock.self,"pQuote") {chart(quote)}
        }
    }
    private func chart(_ model:PersonalStock)->some View {
        let up = model.percent >= 0
        let ink = up ? Color.rgb(0x53dc86) : Color.rgb(0xf18ca2)
        return ZStack {
            Text(model.code).minimumScaleFactor(0.55).font(.system(size:13.6,weight:.medium)).opacity(0.76)
                .frame(width:112,alignment:.leading).position(x:70,y:34)
            Text(model.priceLine).minimumScaleFactor(0.52).font(.system(size:23.6,weight:.semibold,design:.rounded)).monospacedDigit()
                .frame(width:113,alignment:.leading).position(x:70.5,y:59)
            HStack(spacing:4) {
                Image(systemName:up ? "arrow.up.right" : "arrow.down.right").font(.system(size:11,weight:.bold))
                Text(model.change).font(.system(size:14.5,weight:.semibold,design:.rounded)).monospacedDigit()
            }.foregroundStyle(ink).frame(width:113,alignment:.leading).position(x:71,y:82)
            Path { p in p.move(to:.init(x:129,y:67)); p.addLine(to:.init(x:235,y:67)) }
                .stroke(.white.opacity(0.29),style:StrokeStyle(lineWidth:1,dash:[3,3]))
            Spark(values:model.samples,color:ink,width:1.85,dot:true)
                .frame(width:108.4,height:49.4).position(x:182,y:63)
        }.frame(width:252,height:118).accessibilityElement(children:.combine)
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
        MarketCard(tile:tile) {
            if tile.isPreview {display(tile.options["pBase"]=="TRY" ? PersonalSamples.rates.merging(["TRY":45]){a,_ in a} : PersonalSamples.rates)}
            else if let rates=tile.personalData([String:Double].self,"pRates") {display(rates)}
        }
    }
    private func display(_ rates:[String:Double])->some View {
        let base = tile.options["pBase"] ?? "EUR"
        let quotes = Self.conversions(rates,base:base)
        return ZStack {
            HStack(spacing:6) {
                PersonalFlag(code:base)
                Text(base).font(.system(size:14.5,weight:.semibold))
                Text(tile.isPreview ? "1 \(base) buys" : "1 \(base) =").font(.system(size:12.5)).opacity(0.70)
            }.frame(width:218,alignment:.leading).position(x:126,y:26)
            ForEach(0..<quotes.count,id:\.self) { index in
                let quote = quotes[index]
                VStack(alignment:.leading,spacing:2.5) {
                    HStack(spacing:5) {
                        PersonalFlag(code:quote.0)
                        Text(quote.0).font(.system(size:13,weight:.medium)).opacity(0.78)
                    }
                    Text(String(format:"%.4f",quote.1)).minimumScaleFactor(0.65).font(.system(size:18.6,weight:.medium,design:.rounded)).monospacedDigit()
                }.frame(width:74,alignment:.leading).position(x:54+CGFloat(index)*77,y:69)
            }
        }.frame(width:252,height:118).accessibilityElement(children:.combine)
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
            .accessibilityHidden(true)
    }
}
