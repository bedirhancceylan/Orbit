import SwiftUI

/// A single market subscription follows the widget, independent of the
/// desktop, Hub and Inspector hosts. A stored quote is not permission to poll.
@MainActor final class MarketSession: ObservableObject {
    private weak var tile: Tile?
    private var clients=Set<UUID>()
    private var pending:Task<Void,Never>?
    private var wake:Task<Void,Never>?
    private var token=UUID()
    private var retryAfter:Date?
    private let network:OrbitNetwork
    @Published private(set) var loading=false
    @Published private(set) var issue:String?
    init(tile:Tile, network:OrbitNetwork = .shared) {self.tile=tile;self.network=network}
    var currency:Bool {tile?.panel == .currency}
    var code:String {currency ? "EUR" : Self.normalize(tile?.options["pCode"] ?? "AAPL")}
    var provider:String {currency ? "ECB" : "Yahoo Finance"}
    var interval:TimeInterval {currency ? 21600 : 900}
    var connected:Bool {tile?.options["pSync"] == code && !code.isEmpty && tile?.isPreview==false}
    var downloaded:Date? {
        guard let raw=tile?.options["pDownload"],let time=Double(raw), (1...9_999_999_999).contains(time) else{return nil}
        return Date(timeIntervalSince1970:time)
    }
    var dates: FinanceDates {
        FinanceDates(source: tile?.options["pMarketDate"], downloaded: downloaded, english: OrbitLanguage.english)
    }
    var hasData:Bool {
        guard let tile,downloaded != nil else{return false}
        if currency {
            guard let rates=tile.personalData([String:Double].self,"pRates") else{return false}
            return PersonalCurrency.conversions(rates,base:tile.options["pBase"] ?? "EUR").count == 3
        }
        guard let quote=tile.personalData(PersonalStock.self,"pQuote") else{return false}
        return quote.code == code && quote.price>0 && !quote.samples.isEmpty
    }
    var status:String {
        if loading {return orbitText("Yenileniyor","Refreshing")}
        if issue != nil {return hasData ? orbitText("Son kayıt","Cached"):orbitText("Bağlanamadı","Unavailable")}
        guard connected else{return hasData ? orbitText("Son kayıt","Cached"):orbitText("Bağlan","Connect")}
        guard let time=downloaded,hasData else{return orbitText("Bağlantı hazır","Ready")}
        return (0..<interval).contains(-time.timeIntervalSinceNow) ? provider : orbitText("Güncel değil","Stale")
    }
    static func normalize(_ symbol:String) -> String {
        symbol.trimmingCharacters(in:.whitespacesAndNewlines).uppercased()
    }
    static func valid(_ code:String)->Bool {
        code.utf8.count<=25 && (try? Feed.address(.stocks,input:code)) != nil
    }
    func observe(_ id:UUID, visible:Bool) {
        guard tile?.isPreview==false else{return}
        if visible {
            guard clients.insert(id).inserted,clients.count==1 else{return}
            schedule()
        } else if clients.remove(id) != nil && clients.isEmpty {stop()}
    }
    func stop() {
        token=UUID()
        pending?.cancel();pending=nil;wake?.cancel();wake=nil
        loading=false
    }
    func reset(symbol:String?=nil) {
        stop()
        retryAfter=nil;issue=nil
        guard let tile else{return}
        var options=tile.options
        for key in ["pSync","pQuote","pRates","pDownload","pMarketDate","pDecline"] {options.removeValue(forKey:key)}
        if let symbol { options["pCode"]=String(symbol.prefix(25)) }
        tile.options=options
    }
    func connect(recurring:Bool) {
        guard let tile, !loading, tile.panel == .stock || tile.panel == .currency else{return}
        guard Self.valid(code) else{issue=SourceProblem.symbol.localizedDescription;return}
        if !currency { tile.options["pCode"]=code }
        tile.options["pSync"]=recurring ? code:nil
        retryAfter=nil;issue=nil
        if !tile.isPreview {refresh()}
    }
    private func schedule() {
        wake?.cancel();wake=nil
        guard !clients.isEmpty,connected,!loading else{return}
        let now=Date()
        var delay=0.0
        if let retryAfter {delay=retryAfter.timeIntervalSince(now)}
        else if hasData,let downloaded,downloaded<=now {delay=downloaded.addingTimeInterval(interval).timeIntervalSince(now)}
        if delay<=0 {refresh();return}
        wake=Task { [weak self] in
            do {try await Task.sleep(for:.seconds(min(delay,21600)))} catch {return}
            guard !Task.isCancelled else{return}
            self?.schedule()
        }
    }
    func refresh() {
        guard let tile, !tile.isPreview, !loading, (tile.panel == .stock || tile.panel == .currency) else{return}
        let input=code
        guard Self.valid(input) else {issue=SourceProblem.symbol.localizedDescription;return}
        let isFX=currency
        wake?.cancel();wake=nil
        loading=true;issue=nil;token=UUID()
        let ticket=token, transport=network
        pending=Task { @MainActor [weak self,weak tile] in
            do {
                let response=try await Feed.fetch(isFX ? .currencies:.stocks,input:input,network:transport)
                guard let self,let tile,!Task.isCancelled,self.token==ticket else{return}
                guard input==self.code else{self.stop();return}
                var copy=tile.options
                if isFX {
                    let rates=response.rates.filter{PersonalCurrency.currencies.contains($0.key) && $0.value.isFinite && $0.value>0}
                    guard rates.count==PersonalCurrency.currencies.count,
                          response.sub.range(of:#"^\d{4}-\d{2}-\d{2}$"#,options:.regularExpression) != nil
                    else{throw SourceProblem.missing}
                    copy["pRates"]=String(decoding:try JSONEncoder().encode(rates),as:UTF8.self)
                    copy["pMarketDate"]=response.sub
                } else {
                    guard let price=PersonalStock.reading(response),price.code==input else{throw SourceProblem.missing}
                    copy["pQuote"]=String(decoding:try JSONEncoder().encode(price),as:UTF8.self)
                    copy["pMarketDate"]=response.marketTime.map { ISO8601DateFormatter().string(from:$0) }
                }
                copy["pDownload"]=String(Date().timeIntervalSince1970)
                tile.options=copy
                self.finish(nil)
            } catch {
                guard let self,!Task.isCancelled,self.token==ticket else{return}
                self.finish(error.localizedDescription)
            }
        }
    }
    private func finish(_ error:String?) {
        issue=error;pending=nil;loading=false
        retryAfter=error==nil ? nil:Date().addingTimeInterval(min(interval,900))
        schedule()
    }
    deinit {pending?.cancel();wake?.cancel()}
}

struct MarketCard<Content:View>:View {
    @ObservedObject var tile:Tile
    @ObservedObject var session:MarketSession
    @State private var visible=false
    @State private var client=UUID()
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var phase = 0.0
    let content: (Double) -> Content
    init(tile:Tile, @ViewBuilder content: @escaping (Double) -> Content) {
        self.tile=tile;session=tile.market;self.content=content
    }
    private static var sampleDates: FinanceDates {
        FinanceDates(source: FinanceExamples.day, downloaded: FinanceExamples.midnight.addingTimeInterval(16*3600),
                     english: OrbitLanguage.english, zone: .gmt)
    }
    private var accent: Color { session.currency ? .rgb(0xffda81) : .rgb(0x76f1cf) }
    private var artworkPhase: Double { reduced || !visible ? 0 : phase }
    private func gleam() {
        guard visible, !reduced, !tile.isPreview, !session.currency, session.hasData else { return }
        withAnimation(.easeInOut(duration: 0.2)) { phase = phase == 0 ? 1 : 0 }
    }
    var body:some View {
        ZStack {
            if tile.isPreview || session.hasData {
                content(artworkPhase).frame(width:252, height:100).position(x:126, y:54)
                VStack {
                    Spacer()
                    HStack(spacing:4) {
                        if !tile.isPreview && (session.issue != nil || !session.connected) {
                            Image(systemName:"clock.arrow.circlepath").foregroundStyle(.yellow)
                        }
                        let dates = tile.isPreview ? Self.sampleDates : session.dates
                        let provider = tile.isPreview ? orbitText("Örnek","Example") : session.provider
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: provider + " · " + dates.market)
                            Text(verbatim: dates.received).opacity(contrast == .increased ? 1 : 0.83)
                        }
                        .font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.82)
                        .monospacedDigit().accessibilityElement(children: .combine)
                        Spacer(minLength: 0)
                        Button {session.connect(recurring:true)} label:{
                            if session.loading {ProgressView().controlSize(.mini)}
                            else {Image(systemName:session.connected || tile.isPreview ? "arrow.clockwise":"link").frame(width:22,height:20)}
                        }.help(session.issue ?? (session.connected ? orbitText("Yenile","Refresh"):orbitText("Otomatik bağlan","Connect automatically")))
                    }.font(.system(size:10.5,weight:.medium))
                }.padding(.horizontal,15).padding(.bottom,6)
            } else {
                VStack(alignment:.leading,spacing:6) {
                    HStack {
                        Image(systemName:session.currency ? "banknote":"chart.line.uptrend.xyaxis").foregroundStyle(accent)
                        Text(session.currency ? orbitText("Döviz kurları","Exchange rates"):session.code).font(.system(size:16,weight:.semibold)).minimumScaleFactor(0.64).truncationMode(.middle)
                        Spacer()
                        Text(session.provider).font(.system(size:11,weight:.medium)).opacity(0.8).fixedSize()
                    }
                    Text(session.issue ?? (session.currency ? orbitText("Günlük referans kurları · 6 saatte bir","Daily reference rates · every 6 hours") :
                        orbitText("\(session.code) kodu 15 dk arayla gönderilir.","Sends \(session.code) every 15 minutes.")))
                        .font(.system(size:12)).lineLimit(2).minimumScaleFactor(0.85)
                        .foregroundStyle(session.issue == nil ? .white.opacity(0.84) : Color.rgb(0xffc393))
                        .frame(height:32,alignment:.leading)
                    HStack {
                        Button {session.connect(recurring:true)} label:{
                            HStack(spacing:5) {
                                if session.loading {ProgressView().controlSize(.mini)}
                                Text(session.loading ? orbitText("Alınıyor","Loading"):session.issue == nil ? orbitText("Bağlan","Connect"):orbitText("Yeniden dene","Retry"))
                            }.font(.system(size:12,weight:.semibold)).padding(.horizontal,14).frame(height:27)
                                .foregroundStyle(.black).background(accent,in:Capsule())
                        }.disabled(session.loading)
                        Spacer()
                        Button {tile.desktop?.show(tile)} label:{Image(systemName:"slider.horizontal.3").frame(width:30,height:25)}
                            .accessibilityLabel(orbitText("Kart ayarları","Card settings"))
                    }
                }.padding(.horizontal,16)
            }
        }
        .frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
        .background {
            if tile.finish.surface != .clear {
                let dark = tile.finish.surface == .dusk
                LinearGradient(colors: [.rgb(0x070a11).opacity(dark ? 0.24 : 0.46),
                                        .rgb(0x05070b).opacity(dark ? 0.46 : 0.55)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            if !tile.isPreview { MeterVisibility(visible:$visible).accessibilityHidden(true) }
        }
        .onChange(of:visible,initial:true) { _, next in
            if !tile.isPreview { session.observe(client,visible:next) }
        }
        .onChange(of:tile.options["pQuote"]) { old, new in
            // Re-fetching an unchanged quote must not look like a trade.
            guard let old, let new,
                  let a = try? JSONDecoder().decode(PersonalStock.self, from: Data(old.utf8)),
                  let b = try? JSONDecoder().decode(PersonalStock.self, from: Data(new.utf8)),
                  a.code == b.code, a.unit == b.unit, a.price != b.price || a.samples != b.samples else { return }
            gleam()
        }
        .onDisappear {
            visible = false
            if !tile.isPreview { session.observe(client,visible:false) }
        }
    }
}
