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
                    copy["pMarketDate"]=response.marketTime?.formatted(date:.numeric,time:.shortened)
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
    let content:Content
    init(tile:Tile,@ViewBuilder content:()->Content){
        self.tile=tile;session=tile.market;self.content=content()
    }
    var body:some View {
        ZStack {
            if tile.isPreview {content}
            else if session.hasData {
                content
                VStack {
                    Spacer()
                    HStack(spacing:4) {
                        if session.issue != nil || !session.connected {
                            Image(systemName:"clock.arrow.circlepath").foregroundStyle(.yellow)
                        }
                        Text(session.provider+" · "+(tile.options["pMarketDate"] ?? session.downloaded?.formatted(date:.numeric,time:.shortened) ?? ""))
                            .minimumScaleFactor(0.65).opacity(0.83)
                        Spacer()
                        Button {session.connect(recurring:true)} label:{
                            if session.loading {ProgressView().controlSize(.mini)}
                            else {Image(systemName:session.connected ? "arrow.clockwise":"link").frame(width:22,height:18)}
                        }.help(session.issue ?? (session.connected ? orbitText("Yenile","Refresh"):orbitText("Otomatik bağlan","Connect automatically")))
                    }.font(.system(size:10,weight:.medium))
                }.padding(.horizontal,16).padding(.bottom,6)
            } else {
                VStack(alignment:.leading,spacing:6) {
                    HStack {
                        Image(systemName:session.currency ? "banknote":"chart.line.uptrend.xyaxis").foregroundStyle(Metrics.cyan)
                        Text(session.currency ? orbitText("Döviz kurları","Exchange rates"):session.code).font(.system(size:15,weight:.semibold))
                        Spacer()
                        Text(session.provider).font(.caption).opacity(0.77)
                    }
                    Text(session.issue ?? (session.currency ? orbitText("Günlük referans kurları · 6 saatte bir","Daily reference rates · every 6 hours") :
                        orbitText("\(session.code) kodu 15 dk arayla gönderilir.","Sends \(session.code) every 15 minutes.")))
                        .font(.system(size:11)).opacity(0.84).lineLimit(2).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        Button {session.connect(recurring:true)} label:{
                            HStack(spacing:5) {
                                if session.loading {ProgressView().controlSize(.mini)}
                                Text(session.loading ? orbitText("Alınıyor","Loading"):session.issue == nil ? orbitText("Bağlan","Connect"):orbitText("Yeniden dene","Retry"))
                            }.font(.system(size:12,weight:.semibold)).padding(.horizontal,13).frame(height:25)
                                .background(.white.opacity(0.21),in:Capsule())
                        }.disabled(session.loading)
                        Spacer()
                        Button {tile.desktop?.show(tile)} label:{Image(systemName:"slider.horizontal.3").frame(width:30,height:25)}
                    }
                }.padding(.horizontal,16)
            }
        }
        .frame(width:252,height:118)
        .background {if !tile.isPreview {MeterVisibility(visible:$visible)}}
        .onChange(of:visible,initial:true) {_,next in session.observe(client,visible:next)}
        .onDisappear {session.observe(client,visible:false)}
    }
}
