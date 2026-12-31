import SwiftUI
import XCTest
@testable import Desk

/// The money cards in the states that the catalog cannot show, for review.
extension CardStateTests {
    @MainActor private func tool(_ kind: Kind, _ options: [String: String] = [:], finish: Finish = .dusk) -> Tile {
        let tile = Tile(Record(kind: kind, finish: finish))
        tile.options = options
        return tile
    }
    /// The room, the ground and the environment of a tool card around one face.
    @MainActor private func stage<V: View>(_ tile: Tile, _ face: V) -> AnyView {
        AnyView(face.frame(width: 288, height: 288).padding(16).background { GlassFinish(style: tile.finish, demo: true) }
            .environment(\.colorScheme, tile.finish == .pearl ? .light : .dark).tint(tile.tint).buttonStyle(.borderless)
            .workMotion(tile).environment(\.locale, OrbitFormat.current.locale))
    }
    @MainActor private func rest(_ busy: () -> Bool) async throws {
        for _ in 0..<200 where busy() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(busy())
    }
    /// A connection that got this answer and then, if asked for, failed once.
    @MainActor private func session(_ kind: Kind, _ data: Reading?, then issue: OrbitNetworkError? = nil) async throws -> SourceSession {
        let session = SourceSession()
        if let data {
            session.refresh(kind, "EX") { _, _ in data }
            try await rest { session.busy }
        }
        if let issue {
            session.refresh(kind, "EX") { _, _ in throw issue }
            try await rest { session.busy }
        }
        return session
    }
    @MainActor private func waiting(_ kind: Kind) -> SourceSession {
        let session = SourceSession()
        session.refresh(kind, "EX") { _, _ in
            try await Task.sleep(for: .seconds(60))
            throw OrbitNetworkError.timeout
        }
        return session
    }
    private func market(_ prices: [Double?], unit: String, change: Double?, previous: Double? = nil, step: TimeInterval = 300, compared: Int? = nil) -> Reading {
        var data = Reading(headline: "", sub: "", symbol: ""), segment = 0
        let end = FinanceExamples.midnight.addingTimeInterval(16 * 3600)
        data.ticks = prices.enumerated().compactMap { index, price in
            guard let price else {
                segment += 1
                return nil
            }
            return PriceSample(id: index, segment: segment, price: price, date: end.addingTimeInterval(Double(index + 1 - prices.count) * step))
        }
        data.marketChange = change
        data.marketTime = data.ticks.last?.date
        data.previousPrice = previous
        data.marketUnit = unit
        data.marketZone = .gmt
        data.comparisonTime = compared.map { data.ticks[$0].date } ?? nil
        return data
    }

    @MainActor func testConverterStates() async throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        var rates = FinanceExamples.currency
        rates.rates["TRY"] = 49.3512
        rates.rates["BAM"] = 1.95583
        rates.rates["IDR"] = 19_254.7
        for english in [false, true] {
            OrbitLanguage.english = english
            @MainActor func face(_ options: [String: String], _ session: SourceSession, amount: String? = nil, finish: Finish = .dusk) -> AnyView {
                let tile = tool(.currencies, options, finish: finish)
                return stage(tile, ConverterFace(tile: tile, data: rates, session: session, amount: amount, open: {}, refresh: {}))
            }
            let fresh = try await session(.currencies, rates), offline = try await session(.currencies, rates, then: .offline), wait = waiting(.currencies)
            let failed = try await session(.currencies, nil, then: .connection), blank = tool(.currencies)
            defer { wait.clear() }
            let example = Tile(Record(kind: .currencies), preview: true, example: true)
            let million = english ? "1,250,000" : "1.250.000"
            try export("money-converter-" + (english ? "en" : "tr"), columns: 5, cell: .init(width: 320, height: 320), [
                ("Example", AnyView(CardExample(tile: example))), ("First start", stage(blank, MoneySource(tile: blank))), ("First load", stage(blank, MoneySource(tile: blank, session: wait))),
                ("No answer", stage(blank, MoneySource(tile: blank, session: failed))), ("Usual", face([:], fresh)),
                ("Offline", face(["query": "USD"], offline)), ("Long names", face(["query": "BAM", "queryTo": "CHF"], fresh)), ("Millions", face(["query": "EUR", "queryTo": "IDR"], fresh, amount: million)),
                ("Not a number", face([:], fresh, amount: "abc")), ("Pearl", face([:], fresh, finish: .pearl))
            ])
        }
    }

    @MainActor func testMarketStates() async throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        // One statement per value keeps the type checker fast.
        let week: [Double?] = (0..<168).map { hour -> Double? in
            let slow: Double = 2400 * sin(Double(hour) / 19), quick: Double = 700 * sin(Double(hour) / 3.7)
            return 60_000 + slow + quick
        }
        let cents: [Double?] = (0..<25).map { hour -> Double? in
            let step = Double(hour % 7)
            return 0.0000121 + step * 0.0000001
        }
        let down = market([101.4, 100.9, 100.2, 99.7, 99.9, 98.6, 98.1], unit: "USD", change: -3.31, previous: 101.46)
        let flat = market([23, 23, 23, 23], unit: "USD", change: 0, previous: 23)
        let bare = market([23, 23.4, nil, 23.1, 23.6], unit: "EUR", change: nil)
        let single = market([23.4], unit: "USD", change: 1.74, previous: 23)
        let huge = market([1_041_000, 1_043_250.5], unit: "TRY", change: 0.21, previous: 1_041_064)
        let long = market(week, unit: "USD", change: 2.4, step: 3600, compared: 143)
        let tiny = market(cents, unit: "USD", change: nil, step: 3600)
        for english in [false, true] {
            OrbitLanguage.english = english
            @MainActor func face(_ kind: Kind, _ code: String, _ data: Reading, then issue: OrbitNetworkError? = nil, chosen: Int? = nil, finish: Finish = .dusk) async throws -> AnyView {
                let tile = tool(kind, ["query": code], finish: finish), line = try await session(kind, data, then: issue)
                return stage(tile, MarketFace(tile: tile, data: data, code: code, session: line, chosen: chosen, open: {}, refresh: {}))
            }
            let blank = tool(.stocks), unknown = try await session(.stocks, nil, then: .empty)
            @MainActor func example(_ kind: Kind) -> AnyView { AnyView(CardExample(tile: Tile(Record(kind: kind), preview: true, example: true))) }
            let faces: [(String, AnyView)] = [
                ("Example", example(.stocks)), ("Example, 24 hours", example(.crypto)), ("First start", stage(blank, MoneySource(tile: blank))), ("Unknown code", stage(blank, MoneySource(tile: blank, session: unknown))),
                ("Down", try await face(.stocks, "EX", down)), ("Unchanged", try await face(.stocks, "EX", flat)), ("No previous close", try await face(.stocks, "EX", bare)), ("One sample", try await face(.stocks, "EX", single)),
                ("Seven days", try await face(.crypto, "BTC-USD", long)), ("Tiny, no change", try await face(.crypto, "EX-USD", tiny)),
                ("Long, refresh failed", try await face(.stocks, "BRK-B.LONGNAME.IS", huge, then: .timeout)), ("Pearl, pointer", try await face(.stocks, "EX", down, chosen: 3, finish: .pearl))
            ]
            try export("money-market-" + (english ? "en" : "tr"), columns: 4, cell: .init(width: 320, height: 320), faces)
        }
    }

    @MainActor func testRevenueStates() async throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let head = "date,currency,amount\n", read = CardSamples.revenueRead
        @MainActor func file(_ rows: String, _ name: String = "Satışlar.csv", _ change: (RevenueSession) -> Void = { _ in }) throws -> RevenueSession {
            let session = RevenueSession(try LocalRevenue.read(head + rows), name: name, loaded: read)
            change(session)
            return session
        }
        let year = (1...12).map { month -> String in
            let date = "2026-" + (month < 10 ? "0" : "") + String(month), sales = 400 + month * 137, refunds = month * 31
            return "\(date)-11,TRY,\(sales)\n\(date)-20,TRY,-\(refunds)"
        }.joined(separator: "\n")
        for english in [false, true] {
            OrbitLanguage.english = english
            let tile = tool(.revenue), pearl = tool(.revenue, finish: .pearl)
            @MainActor func face(_ session: RevenueSession, _ on: Tile? = nil) -> AnyView { stage(on ?? tile, RevenueTile(session: session)) }
            let broken = RevenueSession(), wait = RevenueSession(), again = try file("2026-12-03,TRY,40\n2026-12-20,TRY,60")
            broken.open(URL(fileURLWithPath: "/Sales.csv")) { _ in throw LocalReadError.csv }
            again.load { _ in throw LocalReadError.values }
            try await rest { broken.busy || again.busy }
            wait.open(URL(fileURLWithPath: "/Sales.csv")) { _ in
                Thread.sleep(forTimeInterval: 3)
                throw LocalReadError.values
            }
            defer { wait.close() }
            let example = Tile(Record(kind: .revenue), preview: true, example: true)
            let long = String(repeating: "2026 satış dökümü ", count: 7) + ".csv"
            try export("money-revenue-" + (english ? "en" : "tr"), columns: 4, cell: .init(width: 320, height: 320), [
                ("Example", AnyView(CardExample(tile: example))), ("First start", face(RevenueSession())), ("Reading", face(wait)), ("Not readable", face(broken)),
                ("A year", face(try file(year))), ("Only today", face(try file("2026-12-29,TRY,120\n2026-12-29,TRY,-35") { $0.show(period: 1) })), ("More back than in", face(try file(",TRY,20\n,TRY,-55"))),
                ("No entries", face(try file("2026-03-03,TRY,40") { $0.show(period: 2) })), ("Two currencies, skipped", face(try file("2026-12-03,TRY,40\n2026-12-04,EUR,9\n2026-12-05,TRY,x") { $0.show(currency: "TRY") })),
                ("Second reading failed", face(again)), ("Long", face(try file("2026-12-03,TRY,1.55\n2026-12-09,TRY,-12345680.45", long))), ("Pearl", face(try file("2026-12-03,TRY,40\n2026-12-20,TRY,-15"), pearl))
            ])
        }
    }

    @MainActor func testMoneyPanelStates() async throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let rates = String(decoding: try JSONEncoder().encode(["EUR": 1, "USD": 1.1389, "GBP": 0.8552, "CHF": 0.9284, "TRY": 56.3712]), as: UTF8.self)
        @MainActor func quote(_ code: String, _ unit: String, _ price: Double, _ percent: Double, _ samples: [Double], missing: Bool = false) throws -> String {
            let axis = PersonalStock.Timeline(axis: samples.indices.map(Double.init), runLengths: [samples.count])
            return String(decoding: try JSONEncoder().encode(PersonalStock(code: code, unit: unit, price: price, percent: percent, samples: samples, changeUnavailable: missing ? true : nil, timeline: axis)), as: UTF8.self)
        }
        let fall = [0.82, 0.9, 0.7, 0.74, 0.5, 0.31, 0.36, 0.09]
        for english in [false, true] {
            OrbitLanguage.english = english
            @MainActor func panel(_ id: PanelID, _ options: [String: String], connected: String? = nil, finish: Finish = .dusk, then issue: OrbitNetworkError? = nil) async throws -> AnyView {
                let tile = Tile(id.record(style: finish))
                tile.options = options
                // A price or a rate that arrived just now, so nothing asks for a new one.
                if options["pQuote"] != nil || options["pRates"] != nil { tile.options["pDownload"] = String(Date.now.timeIntervalSince1970) }
                if let connected { tile.options["pSync"] = connected }
                tile.market = MarketSession(tile: tile, network: OrbitNetwork(send: { _ in throw issue ?? .offline }, wait: { _ in }))
                if issue != nil {
                    tile.market.refresh()
                    try await rest { tile.market.loading }
                }
                return AnyView(Card(tile: tile, shadow: false).environment(\.locale, OrbitFormat.current.locale))
            }
            @MainActor func example(_ id: PanelID, _ options: [String: String] = [:]) -> AnyView {
                var row = id.record()
                row.options = options
                return AnyView(CardExample(tile: Tile(row, preview: true, example: true)))
            }
            let money = ["pRates": rates, "pMarketDate": "2026-12-18"], sold = "2026-12-18T19:00:00Z"
            let faces: [(String, AnyView)] = [
                ("Rates, example", example(.currency)), ("Rates, first start", try await panel(.currency, [:])), ("Rates", try await panel(.currency, money, connected: "EUR")),
                ("Rates, lira, failed", try await panel(.currency, money.merging(["pBase": "TRY"]) { $1 }, connected: "EUR", then: .timeout)),
                ("Share, example", example(.stock)), ("Share, first start", try await panel(.stock, ["pCode": "BRK-B.LONGNAME.IS"])), ("Share, no connection", try await panel(.stock, ["pCode": "EX"], then: .offline)),
                ("Down", try await panel(.stock, ["pCode": "EX", "pQuote": try quote("EX", "USD", 98.1, -3.31, fall), "pMarketDate": sold], connected: "EX")),
                ("Unchanged, one sample", try await panel(.stock, ["pCode": "EX", "pQuote": try quote("EX", "USD", 23, 0, [0.5]), "pMarketDate": sold], connected: "EX")),
                ("No previous close, no time", try await panel(.stock, ["pCode": "EX", "pQuote": try quote("EX", "SEK", 23.4, 0, fall, missing: true)], connected: "EX")),
                ("Long, offline", try await panel(.stock, ["pCode": "BRK-B.LONGNAME.IS", "pQuote": try quote("BRK-B.LONGNAME.IS", "TRY", 1_043_250.5, 12.42, fall.reversed()), "pMarketDate": sold], connected: "BRK-B.LONGNAME.IS", then: .offline)),
                ("Glass, saved", try await panel(.stock, ["pCode": "EX", "pQuote": try quote("EX", "USD", 24.2, 5.22, fall.reversed()), "pMarketDate": sold], finish: .liquid))
            ]
            try export("money-panels-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), faces)
        }
    }
}
