import Foundation
import SwiftUI
import Charts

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
}

enum SourceProblem: String, LocalizedError {
    case coords = "Enlem ve boylamı noktalı ondalıkla, virgülle ayırarak yaz."
    case symbol = "Geçerli bir simge gir."
    case missing = "Kaynak kullanılabilir veri döndürmedi. Kapsamı veya simgeyi kontrol et."
    case unavailable = "Kaynak şu anda kullanılamıyor."
    var errorDescription: String? { rawValue }
}

enum Feed {
    typealias Map = [String: Any]
    static func hint(_ k: Kind) -> (name: String, example: String, prompt: String) {
        switch k {
        case .weather, .landscape: return ("Open-Meteo", "41.01, 28.98", orbitText("Şehir seç", "Choose a city"))
        case .air, .pollen: return ("CAMS · Open-Meteo", "41.01, 28.98", orbitText("Şehir seç", "Choose a city"))
        case .radar: return ("RainViewer", "41.01, 28.98", orbitText("Şehir seç", "Choose a city"))
        case .currencies: return ("ECB", "EUR", "Baz para (TRY, EUR, USD…)")
        case .stocks: return ("Yahoo Finance", "AAPL", "Sembol")
        case .crypto: return ("Coinbase Exchange", "BTC-USD", "İşlem çifti")
        default: return ("OpenLigaDB", "bl1", "Lig (bl1, bl2, bl3)")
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
                query = "https://api.open-meteo.com/v1/forecast?\(pos)&current=temperature_2m,weather_code,apparent_temperature&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto"
            case .radar: query = "https://api.rainviewer.com/public/weather-maps.json"
            default:
                let tags = kind == .air ? "european_aqi,pm2_5,pm10,ozone,nitrogen_dioxide,uv_index" : "alder_pollen,birch_pollen,grass_pollen,mugwort_pollen,olive_pollen,ragweed_pollen"
                query = "https://air-quality-api.open-meteo.com/v1/air-quality?\(pos)&current=\(tags)&hourly=\(tags)&timezone=auto&forecast_days=3"
            }
        } else {
            guard text.range(of: "^[a-zA-Z0-9][a-zA-Z0-9.=-]{0,24}$", options: .regularExpression) != nil else { throw SourceProblem.symbol }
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
        let bytes = try await network.data(address(kind,input:input),as:kind == .currencies ? .xml : .json)
        try Task.checkCancellation()
        if kind != .radar { return try parse(kind, input: input, bytes) }
        guard let doc = try OrbitPayload.json(bytes) as? Map,
              let recent = (doc["radar"] as? Map)?["past"] as? [Map] else { throw SourceProblem.missing }
        let coords = input.components(separatedBy: ",").compactMap { Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard coords.count == 2 else { throw SourceProblem.coords }
        var result = Reading(headline: "Yağış", sub: "Merkez · \(input)", symbol: "cloud.rain")
        for frame in recent.suffix(6) {
            try Task.checkCancellation()
            guard let epoch = OrbitPayload.number(frame["time"],in:1...9_999_999_999), let path = frame["path"] as? String,
                  path.range(of: "^/v2/radar/[a-zA-Z0-9_-]{1,64}\\z", options: .regularExpression) != nil,
                  let url = URL(string: "https://tilecache.rainviewer.com\(path)/256/7/\(coords[0])/\(coords[1])/2/1_1.png") else { continue }
            result.images.append((Date(timeIntervalSince1970: Double(epoch)), try await network.data(url,as:.radarPNG)))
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
            guard parser.parse(), !fx.day.isEmpty, fx.rates.count > 1, let base = fx.rates[key], base > 0 else { throw SourceProblem.missing }
            return Reading(headline: "1 " + key, sub: fx.day, symbol: "eurosign.circle", rates: fx.rates.mapValues { $0 / base })
        }
        let json = try OrbitPayload.json(bytes)
        let top = json as? Map ?? [:]
        func value(_ n: Double) -> String { n.formatted(.number.precision(.fractionLength(0...2))) }
        func price(_ line: [Double], base: Double?, unit: String) throws -> Reading {
            guard let last = line.last, let first = base ?? line.first, (0.0000000001...1e15).contains(first),
                  line.allSatisfy({ (0.0000000001...1e15).contains($0) }) else { throw SourceProblem.missing }
            let change = (last/first - 1) * 100
            return Reading(headline: last.formatted(.number.precision(.fractionLength(2...7))), sub: "\(key)  ·  \(unit)  ·  \(change > 0 ? "+" : "")\(value(change))%", symbol: change >= 0 ? "arrow.up.right" : "arrow.down.right", curve: line, marketChange:change)
        }
        switch kind {
        case .weather, .landscape:
            guard let now = top["current"] as? Map, let temp = OrbitPayload.number(now["temperature_2m"],in:-130...130),
                  let code = now["weather_code"] as? Int, OrbitPayload.number(now["weather_code"],in:0...99) != nil,
                  let daily = top["daily"] as? Map, let dates = daily["time"] as? [String] else { throw SourceProblem.missing }
            let high = try OrbitPayload.numbers(daily["temperature_2m_max"],in:-130...130)
            let low = try OrbitPayload.numbers(daily["temperature_2m_min"],in:-130...130)
            guard dates.count == high.count, high.count == low.count, zip(low,high).allSatisfy({ $0 <= $1 }) else { throw OrbitNetworkError.malformed }
            let rain = daily["precipitation_probability_max"] as? [Int] ?? []
            let icon = code == 0 ? "sun.max.fill" : code < 4 ? "cloud.sun.fill" : code < 50 ? "cloud.fog.fill" : (71...77).contains(code) || (85...86).contains(code) ? "snowflake" : code >= 95 ? "cloud.bolt.rain.fill" : "cloud.rain.fill"
            var lines: [String] = []
            for i in 0..<min(dates.count, low.count, high.count) {
                let probability = rain.indices.contains(i) ? "     %\(rain[i]) yağış" : ""
                lines.append("\(dates[i].suffix(5))      \(value(low[i]))°  –  \(value(high[i]))°\(probability)")
            }
            return Reading(headline: "\(value(temp)) °C", sub: "Hissedilen \(value(now["apparent_temperature"] as? Double ?? temp))°", symbol: icon, rows: lines, weatherCode: code)
        case .air, .pollen:
            guard let now = top["current"] as? Map, let hours = top["hourly"] as? Map else { throw SourceProblem.missing }
            if kind == .air {
                guard let aqi = OrbitPayload.number(now["european_aqi"],in:0...10000) else { throw SourceProblem.missing }
                let fields = [("PM₂.₅", "pm2_5"), ("PM₁₀","pm10"), ("O₃","ozone"), ("NO₂","nitrogen_dioxide"), ("UV indeksi", "uv_index")]
                let rows = fields.compactMap { n,k in OrbitPayload.number(now[k],in:0...100000).map { n + "     " + value($0) + (k == "uv_index" ? "" : " µg/m³") } }
                return Reading(headline: value(aqi), sub: "Avrupa AQI", symbol: "aqi.medium", rows: rows)
            }
            let fields = [("Kızılağaç","alder"),("Huş","birch"),("Çimen","grass"),("Pelin","mugwort"),("Zeytin","olive"),("Ambrosia","ragweed")]
            var rows: [String] = []
            for (name,field) in fields {
                let k = field + "_pollen"
                guard hours[k] != nil else { continue }
                let values = try OrbitPayload.optionalNumbers(hours[k],in:0...1e9)
                let peaks = (0..<3).map { day in values.dropFirst(day*24).prefix(24).compactMap { $0 }.max() }
                if !peaks.compactMap({ $0 }).isEmpty { rows.append(name + "     " + peaks.map { $0.map(value) ?? "–" }.joined(separator: "  /  ")) }
            }
            guard !rows.isEmpty else { throw SourceProblem.missing }
            return Reading(headline: "3 gün", sub: "Bugünden itibaren en yüksek tane/m³", symbol: "leaf", rows: rows)
        case .crypto:
            guard let rows = json as? [[Any]] else { throw SourceProblem.missing }
            let candles = try rows.map { try OrbitPayload.numbers($0,in:0...1e15) }
            let line = candles.filter { $0.count >= 5 }.sorted { $0[0] < $1[0] }.suffix(168).map { $0[4] }
            guard line.count >= 25 else { throw SourceProblem.missing }
            return try price(line, base: line[line.count-25], unit: "24 sa")
        case .stocks:
            guard let result = ((top["chart"] as? Map)?["result"] as? [Map])?.first, let meta = result["meta"] as? Map,
                  let quote = ((result["indicators"] as? Map)?["quote"] as? [Map])?.first, let prices = quote["close"] as? [Any] else { throw SourceProblem.missing }
            guard let base = OrbitPayload.number(meta["chartPreviousClose"],in:0.0000000001...1e15),
                  let currency = meta["currency"] as? String, (1...8).contains(currency.count),
                  currency.allSatisfy({ $0.isASCII && $0.isLetter }) else { throw OrbitNetworkError.malformed }
            let line = try OrbitPayload.optionalNumbers(prices,in:0.0000000001...1e15).compactMap { $0 }
            if let reported=meta["symbol"] as? String,reported.uppercased() != key {throw OrbitNetworkError.malformed}
            var resultLine=line
            if let price=OrbitPayload.number(meta["regularMarketPrice"],in:0.0000000001...1e15),resultLine.last != price {resultLine.append(price)}
            var reading=try price(resultLine,base:base,unit:currency)
            if let time=OrbitPayload.number(meta["regularMarketTime"],in:1...9_999_999_999){reading.marketTime=Date(timeIntervalSince1970:time)}
            return reading
        case .football:
            guard let matches = json as? [Map], let first = matches.first else { throw SourceProblem.missing }
            let rows = matches.compactMap { game -> String? in
                guard let a = (game["team1"] as? Map)?["teamName"] as? String, let b = (game["team2"] as? Map)?["teamName"] as? String else { return nil }
                let scores = game["matchResults"] as? [Map] ?? []
                let score = scores.first { $0["resultTypeID"] as? Int == 2 } ?? (game["goals"] as? [Map])?.last
                let middle: String
                if let x = score?["pointsTeam1"] as? Int ?? score?["scoreTeam1"] as? Int, let y = score?["pointsTeam2"] as? Int ?? score?["scoreTeam2"] as? Int { middle = "\(x) - \(y)" }
                else if let when = game["matchDateTimeUTC"] as? String, let d = ISO8601DateFormatter().date(from: when) { middle = d.formatted(date: .numeric, time: .shortened) }
                else { middle = "·" }
                return "\(a)   \(middle)   \(b)"
            }
            guard !rows.isEmpty else { throw SourceProblem.missing }
            return Reading(headline: key, sub: first["leagueName"] as? String ?? "", symbol: "soccerball", rows: rows)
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
    @State private var error: String?
    @State private var fetching = false
    @State private var task: Task<Void, Never>?
    @State private var requestID = UUID()
    @State private var updated: Date?
    @State private var frame = 0.0
    @State private var amount = "1"
    @State private var automatic = false

    var body: some View {
        let hint = Feed.hint(tile.kind)
        let needsPlace = [Kind.air, .pollen, .weather, .radar, .landscape].contains(tile.kind)
        let field = Binding(get: { tile.options["query"] ?? hint.example }, set: { val in
            tile.options["query"] = String(val.prefix(54)); clear()
        })
        VStack(spacing: 10) {
            HStack {
                Label(tile.kind.name, systemImage: tile.kind.icon).font(.headline)
                Spacer()
                if fetching { ProgressView().controlSize(.small) }
                if let updated {
                    Text(updated, style:.time).font(.caption)
                    if error != nil || fetching {
                        Image(systemName:"clock.arrow.circlepath").help(orbitText("Son başarılı kayıt","Last successful result"))
                    }
                }
                if reading != nil {
                    Toggle("Oto", isOn: $automatic).controlSize(.small).help("15 dakikada bir yenile")
                }
            }
            HStack {
                if needsPlace {
                    PlaceChooser(current: tile.sourcePlace) { match in
                        clear()
                        tile.chooseSourcePlace(match.place)
                    }
                } else {
                    TextField(hint.prompt, text: field).textFieldStyle(.roundedBorder).disabled(fetching).widgetInput()
                }
                Button(reading == nil ? orbitText("Bağlan", "Connect") : orbitText("Yenile", "Refresh")) { refresh() }
                    .disabled(fetching || tile.isPreview || (needsPlace && tile.sourcePlace == nil))
            }
            if let error { Text(error).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            if let data = reading {
                content(data)
            } else {
                Spacer()
                Image(systemName: tile.kind.icon).font(.system(size: 37, weight: .light)).foregroundStyle(tile.tint)
                Text(needsPlace ? tile.sourcePlace?.displayName ?? hint.prompt : hint.prompt).font(.headline)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(needsPlace ? orbitText("Bağlanınca seçilen konumun koordinatları \(hint.name) ile paylaşılır.", "Connect to share the selected coordinates with \(hint.name).") : tile.kind == .currencies ? "Bağlanınca ECB’nin günlük kurları indirilir. Hesaplama yereldir." : "Bağlanınca bu değer \(hint.name) servisine gönderilir. Özel veri girme.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 12)
                Spacer()
            }
            HStack {
                Text(hint.name + ([Kind.weather, .air, .pollen].contains(tile.kind) ? " · CC BY 4.0" : "")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if reading != nil { Button("Kapat") { clear() }.buttonStyle(.plain).font(.caption) }
            }
        }
        .task(id: automatic) {
            while automatic && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(900)) } catch { return }
                if automatic { refresh() }
            }
        }
        .onChange(of:tile.options["query"]) { _,_ in clear() }
        .onDisappear { clear() }
    }

    func clear() {
        requestID = UUID()
        task?.cancel(); task = nil; fetching = false; automatic = false
        reading = nil; updated = nil; error = nil
    }
    func refresh() {
        guard !tile.isPreview && !fetching else { return }
        fetching = true; error = nil
        let id = UUID()
        requestID = id
        let input = tile.options["query"] ?? Feed.hint(tile.kind).example
        task = Task { @MainActor in
            do {
                let value = try await Feed.fetch(tile.kind, input: input)
                guard !Task.isCancelled, requestID == id else { return }
                reading = value; frame = Double(max(0,value.images.count - 1)); updated = .now
            } catch {
                guard !Task.isCancelled, requestID == id else { return }
                self.error = error.localizedDescription
            }
            fetching = false
        }
    }

    @ViewBuilder func content(_ d: Reading) -> some View {
        if !d.images.isEmpty {
            let pair = d.images[min(d.images.count-1, max(0, Int(frame)))]
            if let image = NSImage(data: pair.1) {
                ZStack {
                    Circle().stroke(.secondary.opacity(0.4)).padding(18)
                    Circle().stroke(.secondary.opacity(0.4)).padding(50)
                    Image(nsImage: image).resizable().scaledToFit()
                    Circle().fill(.white).frame(width: 5, height: 5)
                }.frame(maxHeight: .infinity).background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
            } else { Text("Radar karesi okunamadı.") }
            HStack {
                Text(pair.0, style: .time)
                WidgetSlider(value: $frame, in: 0...Double(max(1,d.images.count - 1)), step: 1).accessibilityLabel("Radar zamanı")
            }
        } else {
            HStack {
                Image(systemName: d.symbol).font(.title).foregroundStyle(tile.tint)
                VStack(alignment: .leading) {
                    Text(d.headline).font(.system(size: 26, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(d.sub).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if !d.rates.isEmpty { TextField("Miktar", text: $amount).frame(width: 88).widgetInput() }
            }
            if !d.curve.isEmpty {
                Chart(d.curve.indices, id: \.self) { i in
                    LineMark(x: .value("Sıra", i), y: .value("Fiyat", d.curve[i])).foregroundStyle(tile.tint)
                }.chartYScale(domain: .automatic(includesZero: false)).chartXAxis(.hidden)
                Text(tile.kind == .crypto ? "Son 168 saatlik mum" : "Seans · 5 dk").font(.caption)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(d.rows.indices, id: \.self) { i in
                            Text(d.rows[i]).monospacedDigit().frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3)
                            Divider()
                        }
                        ForEach(d.rates.keys.sorted(), id: \.self) { k in
                            HStack {
                                Text(k).fontWeight(.medium)
                                Spacer()
                                if let m = Double(amount.replacingOccurrences(of: ",", with: ".")), (m * (d.rates[k] ?? 0)).isFinite {
                                    Text((m * (d.rates[k] ?? 0)).formatted(.number.precision(.fractionLength(2...5)))).monospacedDigit()
                                } else { Text("–") }
                            }
                        }
                    }
                }
            }
        }
    }
}
