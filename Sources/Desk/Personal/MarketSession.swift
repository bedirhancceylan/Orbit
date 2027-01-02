import SwiftUI

/// A single market subscription follows the widget, independent of the
/// desktop, Hub and Inspector hosts. A stored quote is not permission to poll.
@MainActor final class MarketSession: ObservableObject {
    private weak var tile: Tile?
    private var clients=Set<UUID>()
    private var pending:Task<Void,Never>?
    private var wake:Task<Void,Never>?
    private var token=UUID()
    private(set) var retryAfter:Date?
    private let network:OrbitNetwork
    @Published private(set) var loading=false
    @Published private(set) var problem:SourceIssue?
    var issue:String? {problem?.message}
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
    /// What the lower edge of the card says about the numbers above it.
    func state(_ now:Date) -> MoneyNote.State {
        if let problem {return problem.isOffline ? .offline:.failed}
        guard connected else {return .saved}
        guard let downloaded else {return .old}
        return (0..<interval).contains(now.timeIntervalSince(downloaded)) ? .fresh:.old
    }
    /// The day of a rate or the time of a price, as the source gave it. It is
    /// never replaced by the time of the download.
    func moment(_ now:Date) -> String? {
        guard let source=tile?.options["pMarketDate"],!source.isEmpty else {return nil}
        if let day=SourceFormatting.day(source) {return MoneyText.day(day,now:now)}
        if let price=ISO8601DateFormatter().date(from:source) {return MoneyText.moment(price,now:now)}
        // Old records hold a written date instead of a moment.
        return source.count<40 && !source.contains("\n") ? source:nil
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
        retryAfter=nil;problem=nil
        guard let tile else{return}
        var options=tile.options
        for key in ["pSync","pQuote","pRates","pDownload","pMarketDate","pDecline"] {options.removeValue(forKey:key)}
        if let symbol { options["pCode"]=String(symbol.prefix(25)) }
        tile.options=options
    }
    func connect(recurring:Bool) {
        guard let tile, !loading, tile.panel == .stock || tile.panel == .currency else{return}
        guard Self.valid(code) else{problem = .input(.symbol);return}
        if !currency { tile.options["pCode"]=code }
        tile.options["pSync"]=recurring ? code:nil
        retryAfter=nil;problem=nil
        if !tile.isPreview {refresh()}
    }
    private func schedule() {
        wake?.cancel();wake=nil
        guard !clients.isEmpty,connected,!loading else{return}
        let now=Date()
        var delay=0.0
        if let retryAfter {delay=Self.delay(until:retryAfter,now:now,pause:pause)}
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
        guard Self.valid(input) else {problem = .input(.symbol);return}
        let isFX=currency
        wake?.cancel();wake=nil
        loading=true;problem=nil;token=UUID()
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
                self.finish(SourceIssue(error))
            }
        }
    }
    /// How long a failure rests. The service is asked again soon, since a Mac that has just woken up is often not online yet.
    private var pause:TimeInterval {
        if case .service? = problem {return SourceSession.pause}
        return min(interval,900)
    }
    /// None if the clock was set back meanwhile.
    static func delay(until:Date,now:Date,pause:TimeInterval)->Double {
        let left=until.timeIntervalSince(now)
        return left>pause ? 0:left
    }
    private func finish(_ error:SourceIssue?) {
        problem=error;pending=nil;loading=false
        retryAfter=error==nil ? nil:Date().addingTimeInterval(pause)
        schedule()
    }
    deinit {pending?.cancel();wake?.cancel()}
}

/// The frame that the exchange rates and the share price have in common: the
/// first start, the line at the lower edge and the one round button.
struct MarketCard<Content: View>: View {
    @ObservedObject var tile: Tile
    @ObservedObject var session: MarketSession
    @State private var visible = false
    @State private var client = UUID()
    let content: () -> Content

    init(tile: Tile, @ViewBuilder content: @escaping () -> Content) {
        self.tile = tile
        session = tile.market
        self.content = content
    }

    var body: some View {
        Group {
            if tile.isPreview || session.hasData { face } else { intro }
        }
        // Lines of text begin three points below their box and end six points above it.
        .padding(.horizontal, CardLook.inset).padding(.top, CardLook.inset - 3).padding(.bottom, CardLook.inset - 6)
        .frame(width: WidgetSize.wide.size.width, height: WidgetSize.wide.size.height)
        .background {
            // Glass lets the desktop through, so it needs a darker ground.
            if tile.finish.surface == .liquid {
                LinearGradient(colors: [.rgb(0x070a11).opacity(0.46), .rgb(0x05070b).opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            if !tile.isPreview { MeterVisibility(visible: $visible).accessibilityHidden(true) }
        }
        .workMotion(tile).environment(\.workWide, true)
        .onChange(of: visible, initial: true) { _, next in
            if !tile.isPreview { session.observe(client, visible: next) }
        }
        .onDisappear {
            visible = false
            if !tile.isPreview { session.observe(client, visible: false) }
        }
    }

    private var face: some View {
        VStack(spacing: 0) {
            content().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            HStack(spacing: 8) {
                MoneyFooter(example: tile.isPreview, note: note)
                Color.clear.frame(width: 28, height: 20)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            // Connected: the same button fetches now. A saved number gets its connection back.
            let linked = session.connected || tile.isPreview
            WorkButton(linked ? orbitText("Yenile", "Refresh") : orbitText("Otomatik bağlan", "Connect automatically"), symbol: linked ? "arrow.clockwise" : "link",
                       iconOnly: true, size: .small, busy: session.loading) { session.connect(recurring: true) }
                // The plate is drawn two points inside of its room and ends with the letters beside it.
                .offset(x: 2, y: -4)
        }
    }
    private func note(_ now: Date) -> MoneyNote {
        let rates = session.currency, word = rates ? orbitText("ECB kuru", "ECB rate") : orbitText("Fiyat", "Price")
        let moment = session.moment(now)
        guard tile.isPreview || rates || moment != nil else {
            return MoneyNote(session.state(now), source: session.provider, word: orbitText("Fiyat zamanı yok", "No price time"), moment: "", help: [session.issue, session.dates.received])
        }
        return MoneyNote(tile.isPreview ? .example : session.state(now), source: rates ? word : session.provider, word: word, moment: moment,
                         help: tile.isPreview ? [] : [session.issue, session.dates.received])
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: session.problem == nil ? (session.currency ? "eurosign" : "chart.line.uptrend.xyaxis") : session.problem?.isOffline == true ? "wifi.slash" : "exclamationmark.triangle")
                    .font(.system(size: 20, weight: .medium)).foregroundStyle(session.problem == nil ? tile.tint : WorkInk.ember).frame(width: 28).accessibilityHidden(true)
                Text(verbatim: session.currency ? orbitText("Döviz kurları", "Exchange rates") : session.code).cardText(.title, WorkInk.white, minimum: 0.9)
                    .truncationMode(.middle).help(session.code).accessibilityAddTraits(.isHeader)
            }.frame(height: 26)
            Text(verbatim: session.problem?.line(session.currency ? .currencies : .stocks) ?? disclosure)
                .font(.system(size: 13, weight: .medium)).lineSpacing(1.5).foregroundStyle(session.problem == nil ? WorkInk.gray : WorkInk.ember)
                .lineLimit(3).minimumScaleFactor(0.9).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8).help(session.issue ?? "")
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                WorkButton(orbitText("Kart ayarları", "Card settings"), symbol: "slider.horizontal.3", iconOnly: true, size: .regular) { tile.desktop?.show(tile) }
                WorkButton(session.loading ? orbitText("Alınıyor", "Loading") : session.problem == nil ? orbitText("Bağlan", "Connect") : orbitText("Tekrar dene", "Retry"),
                           WorkInk.ice, size: .regular, busy: session.loading) { session.connect(recurring: true) }
            }
        }.padding(.bottom, 6)
    }
    private var disclosure: String {
        session.currency ? orbitText("Günlük ECB referans kurları. 6 saatte bir kontrol edilir.", "Daily ECB reference rates. Checked every 6 hours.")
            : orbitText("\(session.code) kodu Yahoo Finance’e 15 dakikada bir gönderilir. Fiyat gecikebilir.",
                        "Sends \(session.code) to Yahoo Finance every 15 minutes. Quotes may be delayed.")
    }
}
