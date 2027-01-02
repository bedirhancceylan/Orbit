import Foundation
import SwiftUI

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
    /// The currency of a price, for example USD.
    var marketUnit:String?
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
    /// The clock of the chosen city.
    var zone:TimeZone?
    var celsius:Double?
    var feels:Double?
    var outlook=[DayOutlook]()
    var aqi:Double?
    var pollutants=[PollutantSeries]()
    var radarPictures=[Date:RadarPicture]()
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
    var homeShort:String?
    var awayShort:String?
    var matchday:Int?

    func result(_ format:OrbitFormat) -> String {
        if postponed {return format.english ? "Postponed":"Ertelendi"}
        if let score {return score}
        guard !finished,let time else {return "–"}
        return format.time(time)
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
        case .noForecast:return orbitText("Bu konum veya mevsim için polen tahmini yok. Kaynak yalnızca Avrupa’yı kapsar.",
                                          "No pollen forecast for this place or season. The source covers Europe only.")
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
}

enum Feed {
    typealias Map = [String: Any]
    static func hint(_ k: Kind) -> (name: String, example: String) {
        switch k {
        case .weather, .landscape: return ("Open-Meteo", "41.01, 28.98")
        case .air, .pollen: return ("CAMS · Open-Meteo", "41.01, 28.98")
        case .radar: return ("RainViewer", "41.01, 28.98")
        case .currencies: return ("ECB", "EUR")
        case .stocks: return ("Yahoo Finance", "AAPL")
        case .crypto: return ("Coinbase Exchange", "BTC-USD")
        default: return ("OpenLigaDB", "bl1")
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
        } catch OrbitNetworkError.empty where kind == .football {
            // A page that does not exist. A matchday without matches is a list without rows.
            throw SourceProblem.invalidLeague
        } catch OrbitNetworkError.status(400) where kind == .football {
            throw SourceProblem.invalidLeague
        }
        try Task.checkCancellation()
        if kind != .radar { return try parse(kind, input: input, bytes) }
        guard let place=ForecastPlace.parse(input) else {throw SourceProblem.coords}
        let frames=Array(try ForecastRadarSource.frames(bytes,at:place).suffix(6))
        var found=[Int:Data]()
        var failure:Error=SourceProblem.missing
        // Three at a time, like the large radar card.
        for start in stride(from:0,to:frames.count,by:3) {
            try Task.checkCancellation()
            await withTaskGroup(of:(Int,Result<Data,Error>).self) { group in
                for index in start..<min(start+3,frames.count) {
                    group.addTask {
                        do {return (index,.success(try await network.data(frames[index].url,as:.radarPNG)))}
                        catch {return (index,.failure(error))}
                    }
                }
                for await (index,answer) in group {
                    switch answer {
                    case .success(let image):found[index]=image
                    case .failure(let error):failure=error
                    }
                }
            }
        }
        try Task.checkCancellation()
        // Without a single picture the reason is that of the pictures.
        guard !found.isEmpty else { throw failure }
        var result=Reading(headline:"",sub:"",symbol:"cloud.rain")
        for (index,frame) in frames.enumerated() {
            result.radarSlots.append((frame.date,found[index] != nil))
            guard let image=found[index] else {continue}
            result.images.append((frame.date,image))
            result.radarPictures[frame.date]=RadarPicture(image)
        }
        return result
    }

    static func parse(_ kind: Kind, input: String, _ bytes: Data, at moment: Date = .now) throws -> Reading {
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
            result.marketUnit=kind == .crypto ? MoneyText.unit(key):unit.isEmpty ? nil:unit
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
                    return day+"    "+range+"    "+format.percent(value)+(format.english ? " precipitation":" yağış")
                }
                let apparent=feels.map{SourceFormatting.number($0,format:format)+"°"} ?? "–"
                return SourceText(headline:SourceFormatting.number(temp,format:format)+" °C",sub:(format.english ? "Feels like ":"Hissedilen ")+apparent,rows:lines)
            }
            result.zone=PlaceDay.zone(top)
            result.celsius=temp
            result.feels=feels
            result.outlook=days.indices.map { i in
                DayOutlook(day:days[i],low:low[i],high:high[i],rain:rain.indices.contains(i) ? rain[i]:nil)
            }
            result.observedHour=(now["time"] as? String).map{String($0.suffix(5))}
            if let current=now["time"] as? String,let hourly=top["hourly"] as? Map,
               let times=hourly["time"] as? [String],let raw=hourly["temperature_2m"] {
                let temps=try OrbitPayload.optionalNumbers(raw,in:-130...130)
                guard times.count==temps.count else {throw OrbitNetworkError.malformed}
                result.forecastHours=times.indices.filter{times[$0]>current}.prefix(12).map {i in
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
                result.zone=PlaceDay.zone(top)
                result.aqi=aqi
                result.pollutants=PollutantSeries.read(now:now,hourly:hours)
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
            result.zone=PlaceDay.zone(top)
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
            var result=try price(line,interval:3600,base:complete ? day[0].1:nil,unit:"")
            // A candle carries the time at which it began, its price is the last one in it. The newest candle still runs.
            func close(_ start:Date)->Date {min(start+3600,max(start,moment))}
            result.ticks=result.ticks.map {.init(id:$0.id,segment:$0.segment,price:$0.price,date:$0.date.map(close))}
            result.marketTime=result.marketTime.map(close)
            result.comparisonTime=result.comparisonTime.map(close)
            return result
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
            func short(_ team:Map?) -> String? {
                let name=(team?["shortName"] as? String)?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
                return name.isEmpty ? nil:name
            }
            // A round of a cup has a number too, but it is not a matchday.
            func matchday(_ group:Map?) -> Int? {
                let name=(group?["groupName"] as? String)?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
                guard name.isEmpty || name.localizedCaseInsensitiveContains("Spieltag"),
                      let number=OrbitPayload.number(group?["groupOrderID"],in:1...99),number.rounded()==number else {return nil}
                return Int(number)
            }
            let games=matches.compactMap { game -> LeagueMatch? in
                let home=game["team1"] as? Map,away=game["team2"] as? Map
                guard let a=home?["teamName"] as? String,let b=away?["teamName"] as? String else {return nil}
                let scores=game["matchResults"] as? [Map] ?? []
                // Goals are typed in by people and an earlier one can come last.
                // A score only grows, so the highest one is the present one.
                func total(_ goal:Map)->Double {
                    ["scoreTeam1","scoreTeam2"].reduce(0) {$0+(OrbitPayload.number(goal[$1],in:0...10000) ?? 0)}
                }
                let goals=game["goals"] as? [Map] ?? []
                let score=scores.first { $0["resultTypeID"] as? Int == 2 } ?? goals.last {total($0)==goals.map(total).max()}
                let x=OrbitPayload.number(score?["pointsTeam1"] ?? score?["scoreTeam1"],in:0...10000)
                let y=OrbitPayload.number(score?["pointsTeam2"] ?? score?["scoreTeam2"],in:0...10000)
                let result:String?
                if let x,let y,x.rounded()==x,y.rounded()==y {result="\(Int(x)) - \(Int(y))"}
                else {result=nil}
                let date=(game["matchDateTimeUTC"] as? String).flatMap{ISO8601DateFormatter().date(from:$0)}
                let postponed=(game["matchIsPostponed"] as? Bool)==true || (game["matchStatus"] as? String)?.lowercased()=="postponed"
                // The word of the service counts. Without it a final result ends the match.
                let final=game["matchIsFinished"] as? Bool ?? scores.contains{$0["resultTypeID"] as? Int==2}
                return LeagueMatch(home:a,away:b,time:date,score:result,postponed:postponed,finished:final,
                                   homeShort:short(home),awayShort:short(away),matchday:matchday(game["group"] as? Map))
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

/// Synthetic, in-memory examples for the catalog. No feed, profile or location is consulted.
enum SourceExamples {
    static func reading(_ kind:Kind) -> Reading? {
        switch kind {
        case .weather:
            var value=Reading(headline:"28 °C",sub:orbitText("Hissedilen 26°","Feels like 26°"),symbol:"cloud.fill",weatherCode:3)
            value.zone = .gmt
            value.celsius=28
            value.feels=26
            value.observedHour="10:00"
            let next:[Double?]=[29,30,30,29,30,31,30,29,27,26,25,24]
            value.forecastHours=next.enumerated().map {(String($0.offset+11)+":00",$0.element)}
            let first=SourceFormatting.day("2026-12-29")
            value.outlook=[.init(day:first,low:22,high:31,rain:60),.init(day:first?.addingTimeInterval(86400),low:21,high:29,rain:70),
                           .init(day:first?.addingTimeInterval(172800),low:23,high:32,rain:10)]
            return value
        case .air:
            var value=Reading(headline:"34",sub:orbitText("Avrupa AQI","European AQI"),symbol:"aqi.medium")
            value.rows=["PM₂.₅    10 µg/m³","PM₁₀    16 µg/m³","O₃    71 µg/m³","NO₂    14 µg/m³",
                        "UV    "+OrbitFormat.current.number(4.2,digits:1)]
            value.observedHour="10:00"
            value.zone = .gmt
            value.aqi=34
            let night:[Double]=[4.2,5.1,5.8,6,5.6,4.7,3.4,2.1,1,0.3]+Array(repeating:0,count:10)+[0.4,1.1,2.2,3.5]
            let hours:[PollutantSeries.Substance:[Double?]]=[
                .fine:ForecastExamples.air.hours.map(\.particles),
                .coarse:[16,17,19,23,22,21,22,23,25,27,24,19,17,15,11,10,13,15,16,17,18,19,19,17],
                .ozone:[71,76,82,88,92,94,93,90,84,75,66,60,56,53,51,50,49,48,50,55,61,66,70,73],
                .nitrogen:[14,12,11,10,9,9,10,12,16,21,24,22,18,14,11,9,8,9,13,19,22,19,16,14],.ultraviolet:night]
            value.pollutants=PollutantSeries.Substance.allCases.map {substance in
                let list=hours[substance] ?? []
                return .init(substance:substance,value:list.first ?? nil,
                             hours:list.enumerated().map {.init(hour:String(format:"%02d:00",($0.offset+10)%24),value:$0.element)})
            }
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
            value.plantDays=["2026-12-29","2026-12-30","2026-12-31"].compactMap(SourceFormatting.day)
            value.zone = .gmt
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
