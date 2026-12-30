import Foundation
import SwiftUI
import Charts

struct SourceText {
    let headline: String
    let sub: String
    var rows: [String] = []
}

struct Reading {
    var headline: String
    var sub: String
    var symbol: String
    var rows: [String] = []
    var curve: [Double] = []
    var images: [(Date, Data)] = []
    var rates: [String: Double] = [:]
    var weatherCode: Int?
    var marketChange: Double?
    var marketTime: Date?
    var ticks:[PriceSample]=[]
    var previousPrice:Double?
    var comparisonTime:Date?
    var marketZone:TimeZone?
    var curveRuns:[[Double]] {
        var runs=[[Double]]()
        var previous:Int?
        for tick in ticks {
            if previous != tick.segment {runs.append([])}
            runs[runs.count-1].append(tick.price)
            previous=tick.segment
        }
        return runs
    }
    var radarSlots:[(time:Date,available:Bool)]=[]
    var forecastHours:[(hour:String,temp:Double?)]=[]
    var observedHour:String?
    var plants=[PlantForecast]()
    var plantDays=[Date]()
    var matches=[LeagueMatch]()
    // Reformat the measured values on a language change, without downloading
    // again or rewriting a stored symbol, currency code or ISO exchange date.
    var text: ((OrbitFormat) -> SourceText)?

    func display(_ format:OrbitFormat = .current) -> SourceText {
        text?(format) ?? SourceText(headline:headline,sub:sub,rows:rows)
    }

    static func localized(_ symbol:String, weatherCode:Int? = nil, make:@escaping (OrbitFormat)->SourceText) -> Self {
        let current=make(.current)
        return Reading(headline:current.headline,sub:current.sub,symbol:symbol,rows:current.rows,weatherCode:weatherCode,text:make)
    }
}

struct PriceSample:Identifiable {
    let id:Int
    let segment:Int
    let price:Double
    let date:Date?
}

struct LeagueMatch {
    let home:String
    let away:String
    let time:Date?
    let score:String?
    let postponed:Bool
    let finished:Bool

    func result(_ format:OrbitFormat) -> String {
        if postponed {return format.english ? "Postponed":"Ertelendi"}
        if let score {return score}
        guard !finished,let time else {return "–"}
        return format.time(time)
    }

    func when(_ format:OrbitFormat) -> String {
        guard let time else {return "–"}
        return format.date(time,template:"d MMM y")+" "+format.time(time)
    }
}

struct PlantForecast {
    let labelTR:String
    let labelEN:String
    let amounts:[Double?]
}

extension Reading {
    func converted(_ value:Double, from:String, to:String) -> Double? {
        guard let a=rates[from],a>0,let b=rates[to],b>0 else {return nil}
        let converted=value/a*b
        return converted.isFinite ? converted : nil
    }
}


enum SourceProblem: LocalizedError {
    case coords, symbol, missing, unavailable, noMatches, invalidLeague, noForecast
    var errorDescription: String? {
        switch self {
        case .noMatches:return orbitText("Maç yok","No matches")
        case .invalidLeague:return orbitText("Geçersiz lig","Invalid league")
        case .noForecast:return orbitText("Tahmin yok","No forecast")
        case .coords: return orbitText("Enlem ve boylamı noktalı ondalıkla, virgülle ayırarak yaz.","Use decimal points and separate latitude and longitude with a comma.")
        case .symbol: return orbitText("Geçerli bir simge gir.","Enter a valid symbol.")
        case .missing: return orbitText("Kullanılabilir veri yok.","No usable data.")
        case .unavailable: return orbitText("Kaynak şu anda kullanılamıyor.","The source is currently unavailable.")
        }
    }
}

enum SourceIssue {
    case input(SourceProblem)
    case service(OrbitNetworkError)
    init(_ error:Error) {
        if let problem=error as? SourceProblem {self = .input(problem)}
        else {self = .service(OrbitNetworkError.describe(error))}
    }
    var message:String {
        switch self {
        case .input(let problem):return problem.localizedDescription
        case .service(let issue):
            switch issue {
            case .server,.status:return orbitText("Yenilenemedi","Couldn’t refresh")
            default:return issue.localizedDescription
            }
        }
    }
}

enum SourceFormatting {
    static func clock(_ input:String, compact:Bool = false, format:OrbitFormat = .current) -> String {
        if input == "Now" { return format.english ? "Now":"Şimdi" }
        let parts = input.split(separator:":",omittingEmptySubsequences:false)
        guard (1...2).contains(parts.count),let hour=Int(parts[0]),(0...23).contains(hour),
              let minute = parts.count == 1 ? 0 : Int(parts[1]),(0...59).contains(minute) else { return "–" }
        let local = Date(timeIntervalSince1970:Double(hour*3600 + minute*60))
        let text = format.time(local,zone:.gmt)
        return compact && minute == 0 ? text.replacingOccurrences(of:":00",with:"") : text
    }

    static func number(_ value:Double, format:OrbitFormat, digits:ClosedRange<Int> = 0...2) -> String {
        value.formatted(.number.locale(format.numberLocale).grouping(.never).precision(.fractionLength(digits)))
    }

    static func day(_ iso:String) -> Date? {
        guard iso.utf8.count==10 else {return nil}
        let parser=DateFormatter()
        parser.calendar=Calendar(identifier:.gregorian)
        parser.locale=Locale(identifier:"en_US_POSIX")
        parser.timeZone = .gmt
        parser.dateFormat="yyyy-MM-dd"
        guard let date=parser.date(from:iso),parser.string(from:date)==iso else {return nil}
        return date
    }

    static func amount(_ input:String,format:OrbitFormat) -> Double? {
        let separator=format.numberLocale.decimalSeparator ?? "."
        let value=input.trimmingCharacters(in:.whitespacesAndNewlines)
        let unsigned=value.first=="-" || value.first=="+" ? String(value.dropFirst()):value
        let components=unsigned.components(separatedBy:separator)
        guard !value.isEmpty,components.count<=2,
              components.allSatisfy({$0.allSatisfy({$0.isASCII && $0.isNumber})}),
              let result=Double(value.replacingOccurrences(of:separator,with:".")),result.isFinite else {return nil}
        return result
    }
}

enum Feed {
    typealias Map = [String: Any]
    static func hint(_ k: Kind) -> (name: String, example: String, prompt: String) {
        switch k {
        case .weather, .landscape: return ("Open-Meteo", "41.01, 28.98", orbitText("Şehir seç", "Choose a city"))
        case .air, .pollen: return ("CAMS · Open-Meteo", "41.01, 28.98", orbitText("Şehir seç", "Choose a city"))
        case .radar: return ("RainViewer", "41.01, 28.98", orbitText("Şehir seç", "Choose a city"))
        case .currencies: return ("ECB", "EUR", orbitText("Baz para (TRY, EUR, USD…)","Base currency (TRY, EUR, USD…)"))
        case .stocks: return ("Yahoo Finance", "AAPL", orbitText("Sembol","Ticker"))
        case .crypto: return ("Coinbase Exchange", "BTC-USD", orbitText("İşlem çifti","Trading pair"))
        default: return ("OpenLigaDB", "bl1", orbitText("Lig (bl1, bl2, bl3)","League (bl1, bl2, bl3)"))
        }
    }
    static func address(_ kind: Kind, input: String) throws -> URL {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let query: String
        if [.weather, .landscape, .pollen, .air, .radar].contains(kind) {
            let c = text.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard c.count == 2, let a = Double(c[0]), let b = Double(c[1]), (-90...90).contains(a), (-180...180).contains(b) else { throw SourceProblem.coords }
            let pos = "latitude=\(a)&longitude=\(b)"
            switch kind {
            case .weather, .landscape:
                query = "https://api.open-meteo.com/v1/forecast?\(pos)&current=temperature_2m,weather_code,apparent_temperature&hourly=temperature_2m&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto"
            case .radar: query = "https://api.rainviewer.com/public/weather-maps.json"
            default:
                let tags = kind == .air ? "european_aqi,pm2_5,pm10,ozone,nitrogen_dioxide,uv_index" : "alder_pollen,birch_pollen,grass_pollen,mugwort_pollen,olive_pollen,ragweed_pollen"
                query = "https://air-quality-api.open-meteo.com/v1/air-quality?\(pos)&current=\(tags)&hourly=\(tags)&timezone=auto&forecast_days=3"
            }
        } else {
            guard text.range(of: "^[a-zA-Z0-9][a-zA-Z0-9.=-]{0,24}$", options: .regularExpression) != nil else { throw kind == .football ? SourceProblem.invalidLeague : SourceProblem.symbol }
            switch kind {
            case .currencies: query = "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml"
            case .stocks: query = "https://query1.finance.yahoo.com/v8/finance/chart/\(text.uppercased())?interval=5m&range=1d"
            case .crypto: query = "https://api.exchange.coinbase.com/products/\(text.uppercased())/candles?granularity=3600"
            case .football: query = "https://api.openligadb.de/getmatchdata/\(text.lowercased())"
            default: throw SourceProblem.missing
            }
        }
        guard let url = URL(string: query) else { throw SourceProblem.symbol }
        return url
    }

    static func fetch(_ kind: Kind, input: String, network:OrbitNetwork = .shared) async throws -> Reading {
        let bytes:Data
        do {
            bytes=try await network.data(address(kind,input:input),as:kind == .currencies ? .xml : .json)
        } catch OrbitNetworkError.status(let status) where kind == .football && [400,404].contains(status) {
            throw SourceProblem.invalidLeague
        }
        try Task.checkCancellation()
        if kind != .radar { return try parse(kind, input: input, bytes) }
        guard let place=ForecastPlace.parse(input) else {throw SourceProblem.coords}
        let frames=try ForecastRadarSource.frames(bytes,at:place).suffix(6)
        var result=Reading(headline:"",sub:"",symbol:"cloud.rain")
        for frame in frames {
            try Task.checkCancellation()
            do {
                let image=try await network.data(frame.url,as:.radarPNG)
                try Task.checkCancellation()
                result.images.append((frame.date,image))
                result.radarSlots.append((frame.date,true))
            } catch {
                try Task.checkCancellation()
                result.radarSlots.append((frame.date,false))
            }
        }
        guard !result.images.isEmpty else { throw SourceProblem.missing }
        return result
    }

    static func parse(_ kind: Kind, input: String, _ bytes: Data) throws -> Reading {
        let key = input.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if kind == .currencies {
            guard let text = String(data:bytes,encoding:.utf8), !text.contains("\0"), !text.contains("<!DOCTYPE"), !text.contains("<!ENTITY") else { throw OrbitNetworkError.malformed }
            let parser = XMLParser(data: bytes)
            parser.shouldResolveExternalEntities = false
            parser.externalEntityResolvingPolicy = .never
            let fx = ECBRates()
            parser.delegate = fx
            guard parser.parse(), SourceFormatting.day(fx.day) != nil, fx.rates.count > 1, let base = fx.rates[key], base > 0 else { throw SourceProblem.missing }
            return Reading(headline: "1 " + key, sub: fx.day, symbol: "eurosign.circle", rates: fx.rates.mapValues { $0 / base })
        }
        let json:Any
        do {json = try OrbitPayload.json(bytes)}
        catch OrbitNetworkError.empty where kind == .football {throw SourceProblem.noMatches}
        let top = json as? Map ?? [:]
        func price(_ samples:[(Date?,Double?)], interval:TimeInterval, base:Double?, unit:String,
                   quote:Double? = nil, quoteTime:Date? = nil, zone:TimeZone? = nil) throws -> Reading {
            var points=[PriceSample]()
            var previous:Date?
            var run=0
            var gap=true
            for (index,sample) in samples.enumerated() {
                let (time,value)=sample
                if let time,let previous {
                    let delta=time.timeIntervalSince(previous)
                    guard delta > 0 else {throw OrbitNetworkError.malformed}
                    if delta != interval {gap=true}
                } else {gap=true}
                previous=time
                guard let value else {gap=true;continue}
                if gap {run+=1}
                points.append(.init(id:index,segment:run,price:value,date:time))
                gap=false
            }
            let latest=points.last
            let lastTime=latest?.date
            let accept=quoteTime.map { stamp in lastTime.map {stamp >= $0} ?? true } ?? true
            if let quote, accept {
                if let lastTime,let quoteTime,quoteTime==lastTime,let latest {
                    points[points.count-1] = .init(id:latest.id,segment:latest.segment,price:quote,date:quoteTime)
                } else if latest?.price != quote || quoteTime != lastTime {
                    // A current quote is not a replacement for a missing candle.
                    if gap || lastTime == nil || quoteTime == nil ||
                        (quoteTime?.timeIntervalSince(lastTime ?? .distantPast) ?? 0) > interval {run+=1}
                    points.append(.init(id:samples.count,segment:run,price:quote,date:quoteTime))
                }
            }
            guard let last=points.last else {throw SourceProblem.missing}
            let change=base.map { (last.price/$0-1)*100 }
            let symbol=change.map{$0>=0 ? "arrow.up.right" : "arrow.down.right"} ?? "minus"
            var result=Reading.localized(symbol) { format in
                let delta=change.map { ($0>0 ? "+":"")+format.percent($0,digits:2) } ?? "–"
                let period=kind == .crypto ? (change == nil ? "" : format.duration(minutes:1440)) : unit
                let details=[key,period,delta].filter{!$0.isEmpty}.joined(separator:"  ·  ")
                return SourceText(headline:SourceFormatting.number(last.price,format:format,digits:2...7),sub:details)
            }
            result.curve=points.map(\.price)
            result.ticks=points
            result.marketChange=change
            result.marketTime=last.date
            result.marketZone=zone
            result.previousPrice=base
            if kind == .crypto,change != nil {result.comparisonTime=samples[samples.count-25].0}
            return result
        }

        switch kind {
        case .weather, .landscape:
            guard let now=top["current"] as? Map,let temp=OrbitPayload.number(now["temperature_2m"],in:-130...130),
                  let code=now["weather_code"] as? Int,OrbitPayload.number(now["weather_code"],in:0...99) != nil,
                  let daily=top["daily"] as? Map, let dates=daily["time"] as? [String] else {throw SourceProblem.missing}
            let high=try OrbitPayload.numbers(daily["temperature_2m_max"],in:-130...130)
            let low=try OrbitPayload.numbers(daily["temperature_2m_min"],in:-130...130)
            guard dates.count==high.count,high.count==low.count,zip(low,high).allSatisfy({$0 <= $1}) else {throw OrbitNetworkError.malformed}
            let days=dates.map(SourceFormatting.day)
            let rain=(daily["precipitation_probability_max"] as? [Any] ?? []).map {OrbitPayload.number($0,in:0...100)}
            let feels=OrbitPayload.number(now["apparent_temperature"],in:-160...160)
            let icon = code == 0 ? "sun.max.fill" : code < 4 ? "cloud.sun.fill" : code < 50 ? "cloud.fog.fill" : (71...77).contains(code) || (85...86).contains(code) ? "snowflake" : code >= 95 ? "cloud.bolt.rain.fill" : "cloud.rain.fill"
            var result=Reading.localized(icon,weatherCode:code) { format in
                let lines=days.indices.map { i -> String in
                    let day=days[i].map{format.date($0,zone:.gmt,template:"d MMM")} ?? "–"
                    let range=SourceFormatting.number(low[i],format:format)+"° – "+SourceFormatting.number(high[i],format:format)+"°"
                    guard rain.indices.contains(i),let value=rain[i] else {return day+"    "+range}
                    return day+"    "+range+"    "+format.percent(value)+(format.english ? " rain":" yağış")
                }
                let apparent=feels.map{SourceFormatting.number($0,format:format)+"°"} ?? "–"
                return SourceText(headline:SourceFormatting.number(temp,format:format)+" °C",sub:(format.english ? "Feels like ":"Hissedilen ")+apparent,rows:lines)
            }
            if let current=now["time"] as? String,let hourly=top["hourly"] as? Map,
               let times=hourly["time"] as? [String],let raw=hourly["temperature_2m"] {
                let temps=try OrbitPayload.optionalNumbers(raw,in:-130...130)
                guard times.count==temps.count else {throw OrbitNetworkError.malformed}
                result.forecastHours=times.indices.filter{times[$0]>current}.prefix(3).map {i in
                    (String(times[i].suffix(5)),temps[i])
                }
            }
            return result
        case .air, .pollen:
            guard let now=top["current"] as? Map, let hours=top["hourly"] as? Map else {throw SourceProblem.missing}
            if kind == .air {
                let aqi=OrbitPayload.number(now["european_aqi"],in:0...10000)
                let fields=["pm2_5","pm10","ozone","nitrogen_dioxide","uv_index"].map{OrbitPayload.number(now[$0],in:0...100000)}
                guard aqi != nil || fields.contains(where:{$0 != nil}) else {throw SourceProblem.missing}
                var result=Reading.localized("aqi.medium") { format in
                    let names=["PM₂.₅","PM₁₀","O₃","NO₂",format.english ? "UV index":"UV indeksi"]
                    let rows=fields.indices.map{ i in
                        names[i]+"     "+(fields[i].map{SourceFormatting.number($0,format:format)+(i==4 ? "" : " µg/m³")} ?? "–")
                    }
                    return SourceText(headline:aqi.map{SourceFormatting.number($0,format:format)} ?? "–",sub:format.english ? "European AQI":"Avrupa AQI",rows:rows)
                }
                result.observedHour=(now["time"] as? String).map{String($0.suffix(5))}
                return result
            }
            let fields=["alder","birch","grass","mugwort","olive","ragweed"]
            let times=(hours["time"] as? [String]) ?? []
            let days=Array(Set(times.map{String($0.prefix(10))})).sorted().prefix(3)
            let groups=days.map { day in times.indices.filter{times[$0].hasPrefix(day)} }
            let tr=["Kızılağaç","Huş","Çimen","Pelin","Zeytin","Ambrosia"]
            let en=["Alder","Birch","Grass","Mugwort","Olive","Ragweed"]
            var plants=[PlantForecast]()
            for (i,field) in fields.enumerated() {
                guard let data=hours[field+"_pollen"] else {continue}
                let values=try OrbitPayload.optionalNumbers(data,in:0...1e9)
                guard times.isEmpty || times.count==values.count else {throw OrbitNetworkError.malformed}
                let amounts=(0..<3).map { day -> Double? in
                    if times.isEmpty {return values.dropFirst(day*24).prefix(24).compactMap{$0}.max()}
                    guard groups.indices.contains(day) else {return nil}
                    return groups[day].compactMap{values[$0]}.max()
                }
                plants.append(.init(labelTR:tr[i],labelEN:en[i],amounts:amounts))
            }
            guard plants.contains(where:{$0.amounts.contains(where:{$0 != nil})}) else {throw SourceProblem.noForecast}
            var result=Reading.localized("leaf") {format in
                let rows=plants.map {plant in
                    (format.english ? plant.labelEN:plant.labelTR)+"     "+plant.amounts.map{$0.map{SourceFormatting.number($0,format:format)} ?? "–"}.joined(separator:"  /  ")
                }
                return SourceText(headline:format.english ? "3 days":"3 gün",sub:format.english ? "Peak · grains/m³":"En yüksek · tane/m³",rows:rows)
            }
            result.plants=plants
            result.plantDays=days.compactMap(SourceFormatting.day)
            return result
        case .crypto:
            guard let rows=json as? [[Any]] else {throw SourceProblem.missing}
            var candles=[(Date?,Double?)]()
            for raw in rows {
                guard raw.count>=5,let stamp=OrbitPayload.number(raw.first,in:1...9_999_999_999), stamp.rounded()==stamp else {throw OrbitNetworkError.malformed}
                let close=OrbitPayload.number(raw[4],in:0.0000000001...1e15)
                guard close != nil || raw[4] is NSNull else {throw OrbitNetworkError.malformed}
                candles.append((Date(timeIntervalSince1970:stamp),close))
            }
            candles.sort{ ($0.0 ?? .distantPast)<($1.0 ?? .distantPast) }
            let line=Array(candles.suffix(168))
            let day=Array(line.suffix(25))
            let complete=day.count==25 && day.allSatisfy{$0.1 != nil} && zip(day,day.dropFirst()).allSatisfy {
                guard let a=$0.0,let b=$1.0 else {return false}
                return b.timeIntervalSince(a)==3600
            }
            return try price(line,interval:3600,base:complete ? day[0].1:nil,unit:"")
        case .stocks:
            guard let result=((top["chart"] as? Map)?["result"] as? [Map])?.first,let meta=result["meta"] as? Map,
                  let quote=((result["indicators"] as? Map)?["quote"] as? [Map])?.first,let prices=quote["close"] as? [Any] else {throw SourceProblem.missing}
            let base=OrbitPayload.number(meta["chartPreviousClose"],in:0.0000000001...1e15)
            guard let currency=meta["currency"] as? String,(1...8).contains(currency.count),
                  currency.allSatisfy({$0.isASCII && $0.isLetter}) else {throw OrbitNetworkError.malformed}
            if let reported=meta["symbol"] as? String,reported.uppercased() != key {throw OrbitNetworkError.malformed}
            let closes=try OrbitPayload.optionalNumbers(prices,in:0.0000000001...1e15)
            let times=try (result["timestamp"] as? [Any]).map{try OrbitPayload.numbers($0,in:1...9_999_999_999)}
            guard times == nil || times?.count==closes.count else {throw OrbitNetworkError.malformed}
            let samples=closes.indices.map { i in (times.map{Date(timeIntervalSince1970:$0[i])},closes[i]) }
            let latest=OrbitPayload.number(meta["regularMarketPrice"],in:0.0000000001...1e15)
            let stamp=OrbitPayload.number(meta["regularMarketTime"],in:1...9_999_999_999).map{Date(timeIntervalSince1970:$0)}
            let zone=(meta["exchangeTimezoneName"] as? String).flatMap{TimeZone(identifier:$0)}
            return try price(samples,interval:300,base:base,unit:currency,quote:latest,quoteTime:stamp,zone:zone)
        case .football:
            guard let matches=json as? [Map],let first=matches.first else {throw SourceProblem.missing}
            let games=matches.compactMap { game -> LeagueMatch? in
                guard let a=(game["team1"] as? Map)?["teamName"] as? String,let b=(game["team2"] as? Map)?["teamName"] as? String else {return nil}
                let scores=game["matchResults"] as? [Map] ?? []
                let score=scores.first { $0["resultTypeID"] as? Int == 2 } ?? (game["goals"] as? [Map])?.last
                let x=OrbitPayload.number(score?["pointsTeam1"] ?? score?["scoreTeam1"],in:0...10000)
                let y=OrbitPayload.number(score?["pointsTeam2"] ?? score?["scoreTeam2"],in:0...10000)
                let result:String?
                if let x,let y,x.rounded()==x,y.rounded()==y {result="\(Int(x)) - \(Int(y))"}
                else {result=nil}
                let date=(game["matchDateTimeUTC"] as? String).flatMap{ISO8601DateFormatter().date(from:$0)}
                let postponed=(game["matchIsPostponed"] as? Bool)==true || (game["matchStatus"] as? String)?.lowercased()=="postponed"
                let final=(game["matchIsFinished"] as? Bool)==true || scores.contains{$0["resultTypeID"] as? Int==2}
                return LeagueMatch(home:a,away:b,time:date,score:result,postponed:postponed,finished:final)
            }
            guard !games.isEmpty else {throw SourceProblem.missing}
            let league=first["leagueName"] as? String ?? ""
            var result=Reading.localized("soccerball") {format in
                let rows=games.map {"\($0.home)   \($0.result(format))   \($0.away)"}
                return SourceText(headline:key,sub:league,rows:rows)
            }
            result.matches=games
            return result
        default: throw SourceProblem.missing
        }
    }
}

private final class ECBRates: NSObject, XMLParserDelegate {
    var rates = ["EUR": 1.0]
    var day = ""
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attrs: [String: String] = [:]) {
        if let date = attrs["time"] { day = date }
        if let code = attrs["currency"], let rate = attrs["rate"].flatMap(Double.init), (0.00000001...1_000_000_000).contains(rate),
           code.count == 3, code.allSatisfy({ $0.isASCII && $0.isUppercase }) {
            rates[code] = rate
        } else if attrs["currency"] != nil || attrs["rate"] != nil { parser.abortParsing() }
    }
}

struct SourceTile: View {
    @ObservedObject var tile: Tile
    @State private var reading: Reading?
    @State private var issue: SourceIssue?
    @State private var fetching = false
    @State private var task: Task<Void, Never>?
    @State private var requestID = UUID()
    @State private var updated: Date?
    @State private var automatic = false
    @State private var reconnectPlace: String?

    private var needsPlace:Bool { [Kind.air, .pollen, .weather, .radar, .landscape].contains(tile.kind) }
    private var feedInput:String? {
        if needsPlace {return tile.sourcePlace?.coordinates}
        return tile.options["query"] ?? Feed.hint(tile.kind).example
    }

    var body: some View {
        let hint = Feed.hint(tile.kind)
        let displayed = tile.isPreview ? SourceExamples.reading(tile.kind) : reading
        let field = Binding(get: { tile.options["query"] ?? hint.example }, set: { val in
            let query=String(val.prefix(54))
            // macOS commits the field again when focus moves to a credit.
            // Leaving an unchanged league must not clear the displayed score.
            if tile.kind == .football && query == (tile.options["query"] ?? hint.example) {return}
            tile.options["query"] = query; clear()
        })
        VStack(spacing: 10) {
            HStack {
                Label(tile.kind.localizedToolName, systemImage: tile.kind.icon).font(.headline).lineLimit(1).minimumScaleFactor(0.78)
                Spacer()
                if fetching { ProgressView().controlSize(.small) }
                if let updated=tile.isPreview ? Calendar.current.date(bySettingHour:10,minute:0,second:0,of:.now):updated {
                    let format=OrbitFormat.current
                    let stamp = (Calendar.current.isDateInToday(updated) ? "" : format.date(updated,template:"d MMM")+" ")+format.time(updated)
                    Text(orbitText("Alındı ","Fetched ")+stamp).font(.caption).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.85)
                    if issue != nil || fetching {
                        Image(systemName:"clock.arrow.circlepath").help(orbitText("Son başarılı kayıt","Last successful result"))
                    }
                }
                if reading != nil || tile.isPreview {
                    Toggle(orbitText("Oto","Auto"), isOn: $automatic).controlSize(.small).help(orbitText("15 dakikada bir yenile","Refresh every 15 minutes"))
                }
            }
            HStack {
                if tile.isPreview && needsPlace {
                    PlaceChooser(current:.init(name:tile.kind == .radar ? RadarExamples.historyCity:"Rettenberg",
                                               latitude:0,longitude:0)) {_ in}
                } else if tile.isPreview {
                    // The outline of the live field, without an input.
                    Text(tile.kind == .stocks ? FinanceExamples.stock.code:
                         tile.kind == .crypto ? FinanceExamples.crypto.code:hint.example)
                        .font(.system(size:13)).padding(.horizontal,7).frame(height:22)
                        .frame(maxWidth:.infinity,alignment:.leading)
                        .background(.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:5))
                        .overlay(RoundedRectangle(cornerRadius:5).strokeBorder(.primary.opacity(0.13)))
                } else if needsPlace {
                    PlaceChooser(current: tile.sourcePlace) { match in
                        let place=match.place
                        guard place.isValid else { return }
                        if place.coordinates != feedInput {
                            let reconnect=reading != nil
                            clear()
                            if reconnect { reconnectPlace=place.coordinates }
                        }
                        tile.chooseSourcePlace(place)
                    }
                } else {
                    TextField(hint.prompt, text: field).textFieldStyle(.roundedBorder).disabled(fetching).widgetInput()
                }
                if feedInput != nil && !tile.isPreview {
                    Button(issue != nil ? orbitText("Tekrar dene","Retry") :
                            reading == nil ? orbitText("Bağlan","Connect") : orbitText("Yenile","Refresh")) { refresh() }
                        .disabled(fetching)
                } else if tile.isPreview {
                    Button(orbitText("Yenile","Refresh")) {}
                }
            }
            if let issue {
                Text(issue.message).font(.caption).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
            }
            if let data=displayed {
                content(data).id(tile.options["query"])
            } else {
                Spacer()
                Image(systemName: tile.kind.icon).font(.system(size: 37, weight: .light)).foregroundStyle(tile.tint)
                if feedInput != nil && issue == nil {
                    if !needsPlace { Text(hint.prompt).font(.headline).lineLimit(1).minimumScaleFactor(0.7) }
                    Text(disclosure(hint.name))
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal,12)
                }
                Spacer()
            }
            if let credit=SourceCredit(tile.kind,preview:tile.isPreview) {
                SourceAttribution(credit:credit,hasResult:reading != nil,close:clear)
            } else if tile.isPreview {
                Text(orbitText("Örnek veri","Example data")).font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth:.infinity,alignment:.leading)
            } else {
                HStack {
                    Text(attribution(hint.name)).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if reading != nil { Button(orbitText("Kapat","Close")) { clear() }.buttonStyle(.plain).font(.caption) }
                }
            }
        }
        .allowsHitTesting(!tile.isPreview)
        .focusDisabled(tile.isPreview)
        .task(id: automatic) {
            guard !tile.isPreview else{return}
            while automatic && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(900)) } catch { return }
                if automatic { refresh() }
            }
        }
        .onChange(of:tile.options["query"]) { _,newValue in
            // Refresh only after the connected card's own explicit city selection.
            let reload=needsPlace && newValue != nil && newValue==reconnectPlace
            clear()
            if reload { refresh() }
        }
        .onDisappear { clear() }
    }

    private func attribution(_ name:String) -> String {
        switch tile.kind {
        case .air,.pollen:return "CAMS ENSEMBLE · Open-Meteo · CC BY 4.0"
        case .weather:return "Open-Meteo · CC BY 4.0"
        default:return name
        }
    }

    private func disclosure(_ service:String) -> String {
        if needsPlace {
            return orbitText("Bağlanınca seçilen konumun koordinatları \(service) ile paylaşılır.",
                             "Connect to share the selected coordinates with \(service).")
        }
        if tile.kind == .currencies {
            return orbitText("ECB günlük kurları indirilir. Hesaplama yereldir.",
                             "Downloads daily ECB rates. Conversion stays on this Mac.")
        }
        return orbitText("Bu değer \(service) servisine gönderilir. Özel veri girme.",
                         "This value is sent to \(service). Leave out private information.")
    }

    func clear() {
        requestID = UUID()
        task?.cancel(); task = nil; fetching = false; automatic = false
        reading = nil; updated = nil; issue = nil; reconnectPlace = nil
    }
    func refresh() {
        guard !tile.isPreview,!fetching,let input=feedInput else { return }
        fetching = true; issue = nil
        let id = UUID()
        requestID = id
        task = Task { @MainActor in
            do {
                let value = try await Feed.fetch(tile.kind, input: input)
                guard !Task.isCancelled, requestID == id, input == feedInput else { return }
                reading = value; updated = .now
            } catch {
                guard !Task.isCancelled, requestID == id, input == feedInput else { return }
                self.issue = SourceIssue(error)
            }
            fetching = false
        }
    }

    @ViewBuilder private func content(_ d: Reading) -> some View {
        if !d.rates.isEmpty {
            SourceConverter(data:d,preview:tile.isPreview)
        } else if !d.ticks.isEmpty {
            SourceMarket(data:d,crypto:tile.kind == .crypto,tint:tile.tint)
        } else if !d.matches.isEmpty {
            SourceMatches(data:d,preview:tile.isPreview)
        } else if tile.kind == .radar {
            SourceRadar(data:d,preview:tile.isPreview)
        } else {
            SourceWeather(data:d,kind:tile.kind,tint:tile.tint,preview:tile.isPreview)
        }
    }
}

private struct SourceWeather:View {
    let data:Reading
    let kind:Kind
    let tint:Color
    let preview:Bool
    @State private var selected:Int?
    @State private var selectedDay:Date?
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var motion:Animation? {preview || reduced ? nil:.easeOut(duration:0.18)}
    var body:some View {
        let text=data.display()
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:8) {
                Image(systemName:text.headline == "–" ? "minus":data.symbol)
                    .font(.title).foregroundStyle(tint).accessibilityHidden(true)
                    .contentTransition(reduced ? .identity:.opacity)
                    .animation(motion,value:data.symbol)
                Text(text.headline).font(.system(size:30,weight:.semibold,design:.rounded)).lineLimit(1)
                    .monospacedDigit().minimumScaleFactor(0.72)
                Text(text.sub).font(.system(size:13,weight:.medium)).foregroundStyle(ClockInk.gray)
                Spacer(minLength:2)
                if let hour=data.observedHour {Text(SourceFormatting.clock(hour)).monospacedDigit().font(.caption)}
            }
            if !data.plants.isEmpty {
                plantRows
            } else if !data.forecastHours.isEmpty {
                Spacer()
                VStack(spacing:6) {
                    HStack(spacing:0) {
                        ForEach(data.forecastHours.indices,id:\.self) {i in
                            let entry=data.forecastHours[i]
                            Text(entry.temp.map{OrbitFormat.current.number($0)+"°"} ?? "–")
                                .font(.system(size:23,weight:.semibold,design:.rounded))
                                .frame(maxWidth:.infinity)
                        }
                    }
                    SourceTemperatureBand(values:data.forecastHours.map(\.temp),tint:ClockInk.ice)
                        .frame(minHeight:24,idealHeight:56,maxHeight:72)
                    HStack(spacing:0) {
                        ForEach(data.forecastHours.indices,id:\.self) {i in
                            Text(SourceFormatting.clock(data.forecastHours[i].hour))
                                .font(.system(size:14,weight:.medium)).foregroundStyle(ClockInk.gray)
                                .frame(maxWidth:.infinity)
                        }
                    }
                }.monospacedDigit()
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing:3) {
                        ForEach(text.rows.indices,id:\.self) {i in
                            ForecastSelection(preview:preview) {selected=i} label:{
                                HStack {
                                    Capsule().fill(selected==i ? ClockInk.ice:ClockInk.track)
                                        .frame(width:4,height:selected==i ? 19:7)
                                        .animation(motion,value:selected==i).accessibilityHidden(true)
                                    Text(text.rows[i]).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
                                    Spacer()
                                    if selected==i,let hour=data.observedHour {
                                        Text(SourceFormatting.clock(hour)).font(.system(size:12,weight:.semibold))
                                            .monospacedDigit().foregroundStyle(ClockInk.ice)
                                    }
                                }.padding(.horizontal,8).frame(height:31).contentShape(Rectangle())
                                    .background(selected==i ? ClockInk.ice.opacity(0.12):.clear,in:RoundedRectangle(cornerRadius:7))
                            }.buttonStyle(.plain).accessibilityAddTraits(selected==i ? .isSelected:[])
                        }
                    }
                }
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
    }

    private var plantRows:some View {
        let maximum=data.plants.flatMap(\.amounts).compactMap{$0}.max() ?? 0
        return ScrollView {
            VStack(spacing:0) {
                HStack(spacing:4) {
                    Spacer()
                    ForEach(0..<3,id:\.self) {i in
                        if data.plantDays.indices.contains(i) {
                            let day=data.plantDays[i]
                            ForecastSelection(preview:preview) {selectedDay=selectedDay==day ? nil:day} label:{
                                Text(OrbitFormat.current.date(day,zone:.gmt,template:"d MMM"))
                                    .font(.system(size:12,weight:.semibold))
                                    .foregroundStyle(selectedDay==day ? ClockInk.black:ClockInk.gray)
                                    .frame(width:57,height:28)
                                    .background(selectedDay==day ? ClockInk.mint:.clear,in:Capsule())
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityAddTraits(selectedDay==day ? .isSelected:[])
                        } else {Text("–").frame(width:57,height:28)}
                    }
                }.padding(.horizontal,7)
                ForEach(data.plants.indices,id:\.self) {i in
                    let plant=data.plants[i]
                    ForecastSelection(preview:preview) {selected=i} label:{
                        HStack(spacing:4) {
                            Text(orbitText(plant.labelTR,plant.labelEN)).lineLimit(1).minimumScaleFactor(0.8)
                                .fontWeight(selected==i ? .bold:.medium)
                            Spacer(minLength:0)
                            ForEach(plant.amounts.indices,id:\.self) {j in
                                let amount=plant.amounts[j]
                                let chosen=data.plantDays.indices.contains(j) && selectedDay==data.plantDays[j]
                                Text(amount.map{SourceFormatting.number($0,format:.current)} ?? "–")
                                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
                                    .frame(width:57,height:28)
                                    .background(chosen ? ClockInk.mint.opacity(0.16):.clear)
                                    .overlay(alignment:.bottom) {
                                        if let amount,amount>0,maximum>0 {
                                            Capsule().fill(ClockInk.mint).frame(width:48*amount/maximum,height:2)
                                                .padding(.bottom,2).accessibilityHidden(true)
                                        }
                                    }
                                    .animation(motion,value:chosen)
                            }
                        }.padding(.horizontal,7).frame(height:28).contentShape(Rectangle())
                            .background(selected==i ? ClockInk.ice.opacity(0.13):.clear,in:RoundedRectangle(cornerRadius:7))
                    }.buttonStyle(.plain).accessibilityAddTraits(selected==i ? .isSelected:[])
                }
            }
        }.scrollBounceBehavior(.basedOnSize)
    }
}

// A missing sample breaks the curve. Tiny temperature changes keep a minimum
// vertical scale rather than being magnified to the full graph height.
private struct SourceTemperatureBand:View {
    let values:[Double?]
    let tint:Color

    var body:some View {
        Canvas {ctx,size in
            let samples=values.compactMap{$0}
            guard let minValue=samples.min(),let maxValue=samples.max() else{return}
            let mid=(maxValue+minValue)/2
            let span=max(4,maxValue-minValue)
            let step=size.width/CGFloat(values.count)
            var previous:CGPoint?
            var anchors=[CGPoint]()
            for (i,value) in values.enumerated() {
                guard let value else {previous=nil;continue}
                let x=(CGFloat(i)+0.5)*step
                let y=size.height/2+(mid-value)/span*max(0,size.height-16)
                let point=CGPoint(x:x,y:y)
                if let previous {
                    let center=(x+previous.x)/2
                    var segment=Path()
                    segment.move(to:previous)
                    segment.addCurve(to:point,control1:CGPoint(x:center,y:previous.y),control2:CGPoint(x:center,y:y))
                    ctx.stroke(segment,with:.color(tint),style:StrokeStyle(lineWidth:3,lineCap:.round))
                    segment.addLine(to:CGPoint(x:x,y:size.height))
                    segment.addLine(to:CGPoint(x:previous.x,y:size.height))
                    segment.closeSubpath()
                    ctx.fill(segment,with:.linearGradient(Gradient(colors:[tint.opacity(0.25),.clear]),
                                                            startPoint:.zero,endPoint:CGPoint(x:0,y:size.height)))
                }
                anchors.append(point)
                previous=point
            }
            for point in anchors {
                let pin=Path(ellipseIn:CGRect(x:point.x-4,y:point.y-4,width:8,height:8))
                ctx.fill(pin,with:.color(ClockInk.white))
                ctx.stroke(pin,with:.color(tint),lineWidth:2)
            }
        }.accessibilityHidden(true)
    }
}

private struct SourceMatches:View {
    let data:Reading
    let preview:Bool
    @State private var selection:Int?
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        let matches=data.matches, format=OrbitFormat.current
        ScrollView {
            VStack(spacing:4) {
                ForEach(matches.indices,id:\.self) {i in
                    let match=matches[i]
                    Button {selection=i} label:{
                        VStack(spacing:6) {
                            HStack(spacing:6) {
                                Text(match.home).frame(maxWidth:.infinity,alignment:.leading)
                                Text(preview ? MatchExamples.result(match,format:format):match.result(format)).fontWeight(.semibold).monospacedDigit().frame(width:86)
                                    .contentTransition(reduced ? .identity:.numericText())
                                    .animation(reduced || match.postponed || match.score==nil ? nil:.easeOut(duration:0.18),
                                               value:match.score)
                                Text(match.away).frame(maxWidth:.infinity,alignment:.trailing)
                            }.lineLimit(1).minimumScaleFactor(0.74)
                            if selection==i {
                                HStack {
                                    Text(match.when(format))
                                    Spacer()
                                    if match.finished && !match.postponed {
                                        Text(orbitText("Bitti","Final"))
                                    }
                                }.font(.caption).foregroundStyle(.secondary)
                            }
                        }.padding(8).contentShape(Rectangle())
                            .background(.primary.opacity(selection==i ? 0.12:0.045),in:RoundedRectangle(cornerRadius:8))
                    }.buttonStyle(.plain).accessibilityAddTraits(selection==i ? .isSelected:[])
                }
            }
        }
    }
}

private struct SourceRadar:View {
    let data:Reading
    let preview:Bool
    @State private var frame:Double?
    @Environment(\.accessibilityReduceMotion) private var reduced
    private func time(_ date:Date)->String {
        preview ? RadarExamples.clock(date):OrbitFormat.current.time(date)
    }
    var body:some View {
        let count=data.images.count
        if count>0 {
            let initial=preview ? RadarExamples.selected:count-1
            let index=max(0,min(count-1,Int(frame ?? Double(initial))))
            let pair=data.images[index]
            VStack(spacing:5) {
                ZStack {
                    if preview {
                        Image(decorative:RadarTerrain.land,scale:1).resizable()
                        Image(decorative:RadarTerrain.band,scale:1).resizable()
                    } else if let image=NSImage(data:pair.1) {
                        Image(nsImage:image).resizable()
                    } else {Text(orbitText("Radar karesi okunamadı.","Radar frame unavailable."))}
                    Circle().fill(.white).frame(width:6,height:6)
                }.aspectRatio(1,contentMode:.fit).background(.black.opacity(0.25),in:RoundedRectangle(cornerRadius:10))
                HStack(spacing:6) {
                    Text(time(pair.0)).font(.caption).monospacedDigit()
                    if count>1 {
                        WidgetSlider(value:Binding(get:{Double(index)},set:{frame=$0}),in:0...Double(count-1),step:1)
                            .accessibilityLabel(orbitText("Radar zamanı","Radar time"))
                    }
                    Button { frame=nil } label:{Image(systemName:"forward.end.fill")}
                        .accessibilityLabel(orbitText("Son kare","Last frame")).disabled(index==count-1)
                }
                HStack {
                    ForEach(data.radarSlots.indices,id:\.self) {i in
                        let slot=data.radarSlots[i]
                        let selected=slot.available && slot.time==pair.0
                        Text(slot.available ? time(slot.time):"–")
                            .foregroundStyle(selected ? ClockInk.ice:ClockInk.gray)
                            .frame(maxWidth:.infinity).lineLimit(1).minimumScaleFactor(0.8)
                            .padding(.bottom,4)
                            .overlay(alignment:.bottom) {
                                Capsule().fill(ClockInk.ice).frame(width:selected ? 18:0,height:2)
                                    .animation(reduced || preview ? nil:.easeOut(duration:0.16),value:selected)
                            }
                    }
                }.font(.system(size:12,weight:.medium)).monospacedDigit()
            }.onChange(of:data.radarSlots.map(\.time)) {_,_ in frame=nil}
        }
    }
}

private struct SourceConverter:View {
    let data:Reading
    @State private var inputFormat = OrbitFormat.current
    let preview:Bool
    @State private var amount:String

    init(data:Reading,preview:Bool) {
        self.data=data
        self.preview=preview
        _amount=State(initialValue:preview ? OrbitFormat.current.number(FinanceExamples.amount,digits:2):"1")
        _to=State(initialValue:preview ? "USD":nil)
    }
    @State private var from:String?
    @State private var to:String?
    @FocusState private var editing:Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var codes:[String] {data.rates.keys.sorted()}
    private var source:String {from ?? String(data.headline.suffix(3))}
    private var destination:String {to ?? codes.first(where:{$0 != source}) ?? ""}
    private var converted:String {
        guard let value=SourceFormatting.amount(amount,format:inputFormat),
              let result=data.converted(value,from:source,to:destination) else {return "–"}
        return SourceFormatting.number(result,format:.current,digits:2...5)
    }
    var body:some View {
        VStack(spacing:10) {
            HStack {
                if preview {
                    Text(verbatim:amount).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)
                } else {
                    TextField(orbitText("Miktar","Amount"),text:$amount).textFieldStyle(.plain)
                        .widgetInput().focused($editing)
                        .onChange(of:editing) { _,active in
                            if active {inputFormat = .current} else {reformat()}
                        }
                        .onSubmit {reformat()}
                        .onChange(of:OrbitFormat.current) { _,_ in if !editing {reformat()} }
                }
                picker(orbitText("Kaynak","From"),selection:Binding(get:{source},set:{from=$0}))
            }
            Button {let old=source;from=destination;to=old} label:{
                Image(systemName:"arrow.up.arrow.down").frame(minWidth:28,minHeight:28).contentShape(Rectangle())
            }.accessibilityLabel(orbitText("Ters çevir","Swap currencies"))
            HStack {
                Text(converted).lineLimit(1).minimumScaleFactor(0.65).frame(maxWidth:.infinity,alignment:.leading)
                    .foregroundStyle(ClockInk.mint).contentTransition(reduced ? .identity:.numericText())
                    .animation(preview || reduced || converted=="–" ? nil:.easeOut(duration:0.18),value:converted)
                picker(orbitText("Hedef","To"),selection:Binding(get:{destination},set:{to=$0}))
            }
            if let date=SourceFormatting.day(data.sub) {
                Text(orbitText("Kur tarihi ","Rate date ")+OrbitFormat.current.date(date,zone:.gmt,template:"d MMM y"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.font(.system(size:25,weight:.semibold,design:.rounded)).monospacedDigit()
            .frame(maxHeight:.infinity)
            .onAppear {
                if to == nil { to=destination }
            }
    }
    private func picker(_ name:String,selection:Binding<String>)->some View {
        Picker(name,selection:selection) {
            ForEach(codes,id:\.self){code in Text(code).tag(code)}
        }.labelsHidden().font(.body).frame(width:85)
    }
    private func reformat() {
        guard let value=SourceFormatting.amount(amount,format:inputFormat) else {return}
        inputFormat = .current
        amount=SourceFormatting.number(value,format:inputFormat,digits:0...15)
    }
}


private struct SourceMarket:View {
    let data: Reading
    let crypto: Bool
    let tint: Color
    @State private var cursor:Double?
    @State private var compare=false
    private var zone:TimeZone {data.marketZone ?? .autoupdatingCurrent}
    private var dated:Bool {data.ticks.allSatisfy{$0.date != nil}}

    private func stamp(_ date:Date?) -> String {
        guard let date else {return "–"}
        let format=OrbitFormat.current
        let zoneLabel=zone.abbreviation(for:date) ?? zone.identifier
        return format.date(date,zone:zone,template:"d MMM y")+" "+format.time(date,zone:zone)+" "+zoneLabel
    }

    var body:some View {
        let latest=data.display()
        let timed=dated
        let selected=cursor.flatMap { position in
            data.ticks.min {abs(x($0,timed)-position)<abs(x($1,timed)-position)}.flatMap { point -> PriceSample? in
                let radius:Double = timed ? (crypto ? 1800:150):0.5
                return abs(x(point,timed)-position) <= radius ? point:nil
            }
        }
        VStack(alignment:.leading,spacing:5) {
            HStack(spacing:6){
                Text(latest.headline).font(.system(size:24,weight:.semibold,design:.rounded))
                    .lineLimit(1).minimumScaleFactor(0.60)
                Text(latest.sub).lineLimit(1).minimumScaleFactor(0.75).font(.caption)
            }
            Text((crypto ? orbitText("Son mum","Last candle"):orbitText("Fiyat zamanı","Price time"))+" · "+stamp(data.marketTime))
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.77)
            marketChart(timed,selected:selected)
            if let selected {
                Text(stamp(selected.date)+" · "+SourceFormatting.number(selected.price,format:.current,digits:2...7))
                    .lineLimit(1).minimumScaleFactor(0.75).font(.caption)
            } else if crypto,let previous=data.comparisonTime {
                Button {compare=true} label:{
                    Label(orbitText("Karşılaştırma zamanı","Comparison time"),systemImage:"clock")
                }.buttonStyle(.plain).font(.caption)
                    .popover(isPresented:$compare) {
                        VStack(alignment:.leading,spacing:6) {
                            Text(stamp(previous))
                            Text(stamp(data.marketTime))
                        }.padding(14)
                    }
            }
        }.monospacedDigit().frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        .onChange(of:data.marketTime) {_,_ in cursor=nil;compare=false}
    }

    private func x(_ point:PriceSample,_ dated:Bool) -> Double {
        if dated,let date=point.date {return date.timeIntervalSince1970}
        return Double(point.id)
    }

    private func marketChart(_ timed:Bool,selected:PriceSample?) -> some View {
        let position=orbitText("Sıra","Sequence"),price=orbitText("Fiyat","Price")
        let low=data.ticks.first.map {x($0,timed)} ?? 0
        let high=data.ticks.last.map {x($0,timed)} ?? low
        let domain=high > low ? low...high : (low-1)...(low+1)
        let labels=data.ticks.count>2 ? [low,x(data.ticks[data.ticks.count/2],timed),high] :
            data.ticks.map { x($0,timed) }
        let series=orbitText("Aralık","Interval")
        let unit=orbitText("Önceki kapanış","Previous close")
        let groups=Dictionary(grouping:data.ticks,by:\.segment)
        return Chart {
            if !crypto,let base=data.previousPrice {
                RuleMark(y:.value(unit,base)).foregroundStyle(.secondary).lineStyle(.init(lineWidth:1,dash:[4,4]))
            }
            ForEach(data.ticks) { point in
                let value=x(point,timed)
                if (groups[point.segment]?.count ?? 0)>1 {
                    LineMark(x:.value(position,value),y:.value(price,point.price),
                             series:.value(series,point.segment)).foregroundStyle(tint)
                }
                if groups[point.segment]?.count == 1 || selected?.id == point.id ||
                    (crypto && ((point.date != nil && point.date==data.comparisonTime) || point.id==data.ticks.last?.id)) {
                    PointMark(x:.value(position,value),y:.value(price,point.price)).foregroundStyle(tint)
                }
            }
            if let selected {
                RuleMark(x:.value(position,x(selected,timed))).foregroundStyle(.secondary)
            }
        }.chartXScale(domain:domain)
        .chartYScale(domain:.automatic(includesZero:false))
        .chartXAxis {
            if timed {
                AxisMarks(values:labels) { value in
                    if let epoch=value.as(Double.self) {
                        AxisValueLabel(OrbitFormat.current.time(Date(timeIntervalSince1970:epoch),zone:zone))
                    }
                }
            }
        }
        .chartXSelection(value:$cursor)
    }
}


/// Synthetic, in-memory examples for the catalog. No feed, profile or location is consulted.
enum SourceExamples {
    static func reading(_ kind:Kind) -> Reading? {
        let t=Date(timeIntervalSince1970:1798192800)
        switch kind {
        case .weather:
            var value=Reading(headline:"28 °C",sub:orbitText("Hissedilen 26°","Feels like 26°"),symbol:"cloud.fill")
            value.forecastHours=[("11:00",29),("12:00",30),("13:00",30)]
            return value
        case .air:
            var value=Reading(headline:"34",sub:orbitText("Avrupa AQI","European AQI"),symbol:"aqi.medium")
            value.rows=["PM₂.₅    10 µg/m³","PM₁₀    16 µg/m³","O₃    71 µg/m³","NO₂    14 µg/m³",
                        "UV    "+OrbitFormat.current.number(4.2,digits:1)]
            value.observedHour="10:00"
            return value
        case .radar:
            var value=Reading(headline:"",sub:"",symbol:"cloud.rain")
            value.images=RadarExamples.historyFrames.map{($0,Data())}
            value.radarSlots=value.images.map{($0.0,true)}
            return value
        case .pollen:
            var value=Reading(headline:orbitText("3 gün","3 days"),sub:orbitText("En yüksek · tane/m³","Peak · grains/m³"),symbol:"leaf")
            value.plants=[
                .init(labelTR:"Huş",labelEN:"Birch",amounts:[38,34,22]),
                .init(labelTR:"Çimen",labelEN:"Grass",amounts:[6,4,8]),
                .init(labelTR:"Kızılağaç",labelEN:"Alder",amounts:[0,0,0]),
                .init(labelTR:"Pelin",labelEN:"Mugwort",amounts:[2,nil,4]),
                .init(labelTR:"Zeytin",labelEN:"Olive",amounts:[5,3,5]),
                .init(labelTR:"Ambrosia",labelEN:"Ragweed",amounts:[nil,0,12])]
            value.plantDays=(0..<3).map{t.addingTimeInterval(Double($0)*86400)}
            return value
        case .football:
            var value=Reading(headline:"",sub:"",symbol:"soccerball")
            value.matches=MatchExamples.matches
            return value
        case .currencies:
            return FinanceExamples.currency
        case .stocks:return FinanceExamples.stock.reading
        case .crypto:return FinanceExamples.crypto.reading
        default:return nil
        }
    }
}
