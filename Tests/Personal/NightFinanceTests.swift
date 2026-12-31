import XCTest
@testable import Desk

final class NightFinanceTests: XCTestCase {
    @MainActor func testFormatUsesTheSelectedLanguage() {
        let tr = OrbitFormat(choice: .turkish), en = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
        XCTAssertEqual(PersonalPrice.steps(222.22, unit: "USD", tr).full, "$222,22")
        XCTAssertEqual(PersonalPrice.steps(211.4, unit: "USD", en).full, "$211.40")
        XCTAssertEqual(PersonalPrice.steps(1_043_250, unit: "TRY", tr).whole, "₺1.043.250")
        XCTAssertEqual(PersonalPrice.steps(99.5, unit: "SEK", tr).full, "99,50 SEK")
        XCTAssertNotEqual(PersonalPrice.steps(0.000001, unit: "USD", en).full, "$0.00")
    }

    @MainActor func testDrawingPreservesTheObservations() {
        let frame = CGRect(x: 5, y: 10, width: 120, height: 60)
        XCTAssertTrue(FinanceTrace.positions([], in: frame).isEmpty)
        XCTAssertEqual(FinanceTrace.positions([0.5], in: frame), [CGPoint(x: 65,y: 40)])
        let points = FinanceTrace.positions([0.5, 0.5, 1, 0], in: frame)
        XCTAssertEqual(points, [CGPoint(x: 5, y: 40), CGPoint(x: 45, y: 40),
                                CGPoint(x: 85, y: 10), CGPoint(x: 125, y: 70)])
        XCTAssertNotEqual(FinanceTone(percent: 0).symbol, FinanceTone(percent: 0.01).symbol)
        XCTAssertNotEqual(FinanceTone(percent: -0.01).symbol, FinanceTone(percent: 0.01).symbol)
    }

    @MainActor func testReferenceRatesStayInTheirOriginalOrder() {
        let rates = PersonalSamples.rates.merging(["TRY": 45]) { current, _ in current }
        for base in PersonalCurrency.currencies {
            let quotes = PersonalCurrency.conversions(rates, base: base)
            XCTAssertEqual(quotes.count, 3)
            XCTAssertFalse(quotes.contains { $0.0 == base })
            for (target, rate) in quotes {
                XCTAssertEqual(rate * (rates[base] ?? 0), rates[target] ?? 0, accuracy: 1e-10)
            }
        }
        XCTAssertEqual(PersonalCurrency.conversions(rates, base: "EUR").map(\.0), ["TRY", "USD", "GBP"])
        XCTAssertEqual(PersonalCurrency.conversions(rates, base: "TRY").map(\.0), ["USD", "EUR", "GBP"])
    }
    func testReferenceFridayDoesNotBecomeSundayWhenDownloaded() throws {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-27T18:45:00Z"))
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT: -8 * 3600))
        let fx = FinanceDates(source: "2026-12-25", downloaded: date, english: true, zone: zone)
        XCTAssertTrue(fx.market.contains("Dec 25, 2026"))
        XCTAssertTrue(fx.received.contains("Dec 27, 2026"))
        let quote = FinanceDates(source: "2026-12-25T22:00:00Z", downloaded: date, english: false, zone: zone)
        XCTAssertTrue(quote.market.contains("14:00"))
        XCTAssertTrue(quote.received.contains("10:45"))
        XCTAssertEqual(FinanceDates(source: nil, downloaded: date, english: false).market, "Veri —")
        XCTAssertEqual(FinanceDates(source: "2026-02-30", downloaded: date, english: true).market, "As of —")
    }

    @MainActor func testMissingChangeIsNotZeroPercent() throws {
        let quote = try XCTUnwrap(PersonalStock.reading(Reading(headline: "15", sub: "EX · EUR · —", symbol: "", curve: [15])))
        XCTAssertEqual(quote.change, "—")
        XCTAssertEqual(quote.samples, [0.5])
        let old = Data(#"{"code":"EX","unit":"EUR","price":15,"percent":0,"samples":[0.5]}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(PersonalStock.self, from: old).changeUnavailable)
    }

    @MainActor func testLiveStockKeepsDatedGapsAndTheLatestQuoteAcrossStorage() throws {
        let payload = Data(#"{"chart":{"result":[{"meta":{"symbol":"EX","currency":"USD","chartPreviousClose":20,"regularMarketPrice":17,"regularMarketTime":2100},"timestamp":[300,600,900,1500,1800],"indicators":{"quote":[{"close":[20,19,null,18,19]}]}}]}}"#.utf8)
        let reading = try Feed.parse(.stocks, input: "EX", payload)
        XCTAssertEqual(reading.curveRuns, [[20,19], [18,19,17]])
        let original = try XCTUnwrap(PersonalStock.reading(reading))
        let quote = try JSONDecoder().decode(PersonalStock.self, from: JSONEncoder().encode(original))
        XCTAssertEqual(quote, original)
        XCTAssertEqual(quote.price, 17)
        XCTAssertEqual(quote.percent, -15, accuracy: 1e-8)
        XCTAssertEqual(MoneyText.change(quote.percent, OrbitFormat(choice: .turkish)), "−%15,00")
        XCTAssertEqual(FinanceTone(percent: quote.percent).symbol, "arrow.down.right")
        let frame = CGRect(x: 5, y: 10, width: 180, height: 60)
        let runs = FinanceTrace.runs(quote.samples, in: frame, timeline: quote.timeline)
        XCTAssertEqual(runs.map(\.count), [2,3])
        XCTAssertEqual(runs.flatMap { $0.map(\.x) }, [5,35,125,155,185])
        XCTAssertEqual(runs.first?.first?.y ?? 0, 15.4, accuracy: 1e-8)
        XCTAssertEqual(runs.last?.last?.y ?? 0, 64.6, accuracy: 1e-8)
    }

    @MainActor func testPartialIntervalAndIsolatedSamplesUseRealPositions() throws {
        let payload = Data(#"{"chart":{"result":[{"meta":{"currency":"EUR","regularMarketTime":1600,"regularMarketPrice":15},"timestamp":[100,400,1300,1500],"indicators":{"quote":[{"close":[11,null,13,14]}]}}]}}"#.utf8)
        let reading = try Feed.parse(.stocks, input: "EX", payload)
        XCTAssertEqual(reading.curveRuns, [[11], [13], [14,15]])
        let quote = try XCTUnwrap(PersonalStock.reading(reading))
        XCTAssertEqual(quote.change, "—")
        let frame = CGRect(x: 0, y: 0, width: 150, height: 60)
        let runs = FinanceTrace.runs(quote.samples, in: frame, timeline: quote.timeline)
        XCTAssertEqual(runs.map(\.count), [1,1,2])
        XCTAssertEqual(runs.flatMap { $0.map(\.x) }, [0,120,140,150])
    }

    @MainActor func testUndatedHolesStayDotsAndMissingChangeCannotComeFromDisplayText() throws {
        let payload = Data(#"{"chart":{"result":[{"meta":{"currency":"EUR"},"indicators":{"quote":[{"close":[12,null,null,11,11]}]}}]}}"#.utf8)
        var reading = try Feed.parse(.stocks, input: "EX", payload)
        reading.sub = "EX · EUR · +77.00%"
        let quote = try XCTUnwrap(PersonalStock.reading(reading))
        XCTAssertEqual(quote.change, "—")
        let frame = CGRect(x: 0, y: 0, width: 80, height: 32)
        let runs = FinanceTrace.runs(quote.samples, in: frame, timeline: quote.timeline)
        XCTAssertEqual(runs.map(\.count), [1,1,1])
        XCTAssertEqual(runs.flatMap { $0.map(\.x) }, [0,60,80])
        reading.marketChange = 0
        let flat = try XCTUnwrap(PersonalStock.reading(reading))
        XCTAssertNil(flat.changeUnavailable)
        XCTAssertEqual(flat.percent, 0)
        XCTAssertNotEqual(flat.change, "—")
    }

    @MainActor func testLegacyQuotesStayDiscreteButPreviewRemainsContinuous() throws {
        let data = Data(#"{"code":"EX","unit":"USD","price":21,"percent":2,"samples":[0.2,0.7,0.4]}"#.utf8)
        let old = try JSONDecoder().decode(PersonalStock.self, from: data)
        XCTAssertNil(old.timeline)
        let frame = CGRect(x: 0, y: 0, width: 80, height: 32)
        XCTAssertEqual(FinanceTrace.runs(old.samples, in: frame, timeline: old.timeline).map(\.count), [1,1,1])
        XCTAssertEqual(FinanceTrace.runs(old.samples, in: frame, timeline: nil, continuous: true).map(\.count), [3])
        let legacy = Reading(headline: "21", sub: "EX · USD · −%2,75", symbol: "", curve: [22,21])
        XCTAssertEqual(PersonalStock.reading(legacy)?.percent, -2.75)
    }

    @MainActor func testOneRealPriceDoesNotInventAnInterval() throws {
        var reading = Reading(headline: "12", sub: "EX · USD · –", symbol: "")
        reading.ticks = [PriceSample(id: 3, segment: 1, price: 12, date: Date(timeIntervalSince1970: 900))]
        let quote = try XCTUnwrap(PersonalStock.reading(reading))
        let frame = CGRect(x: 5, y: 10, width: 120, height: 60)
        XCTAssertEqual(quote.price, 12)
        XCTAssertEqual(quote.change, "—")
        XCTAssertEqual(FinanceTrace.runs(quote.samples, in: frame, timeline: quote.timeline),
                       [[CGPoint(x: 65, y: 40)]])
        reading.curve = [13,12]
        XCTAssertNil(try XCTUnwrap(PersonalStock.reading(reading)).timeline)
        reading.marketChange = .infinity
        XCTAssertNil(PersonalStock.reading(reading))
    }

    @MainActor func testRunValidationCannotBridgeBadMetadataOrSkippedIndices() throws {
        let frame = CGRect(x: 0, y: 0, width: 120, height: 60)
        let values = [0.5,0.5,0.5]
        let invalid: [PersonalStock.Timeline] = [
            .init(axis: [0,3,4], runLengths: nil),
            .init(axis: [0,3,4], runLengths: [2]),
            .init(axis: [0,3,4], runLengths: [2,Int.max]),
            .init(axis: [0,3,4], runLengths: [0,3]),
            .init(axis: [0,3,4], runLengths: [-1,4]),
            .init(axis: [0,0,4], runLengths: [3]),
            .init(axis: [0,4,3], runLengths: [3]),
            .init(axis: [0,.nan,4], runLengths: [3]),
            .init(axis: [0,4], runLengths: [3])
        ]
        for metadata in invalid {
            XCTAssertEqual(FinanceTrace.runs(values, in: frame, timeline: metadata).map(\.count), [1,1,1])
        }
        var reading = Reading(headline: "3", sub: "EX · EUR · –", symbol: "", curve: [1,2,3])
        reading.ticks = [0,3,4].enumerated().map { i, index in
            PriceSample(id: index, segment: 1, price: Double(i+1), date: Date(timeIntervalSince1970: Double(index+1)*300))
        }
        let quote = try XCTUnwrap(PersonalStock.reading(reading))
        XCTAssertEqual(quote.timeline?.runLengths, [1,2])
    }
}
