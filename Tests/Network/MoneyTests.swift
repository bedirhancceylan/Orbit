import CoreGraphics
import XCTest
@testable import Desk

/// How the money cards write values, choose currencies and place their marks.
final class MoneyTests: XCTestCase {
    private let tr = OrbitFormat(choice: .turkish)
    private let en = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
    private let now = Date(timeIntervalSince1970: 1_798_653_600) // 2026-12-30 18:00 GMT

    // MARK: Text

    func testEveryValueKeepsWhatItSays() {
        XCTAssertEqual(MoneyText.result(2.84725, tr), "2,85")
        XCTAssertEqual(MoneyText.result(2.84725, en), "2.85")
        XCTAssertEqual(MoneyText.result(0.0175, tr), "0,0175")
        XCTAssertEqual(MoneyText.result(0.0175, en), "0.0175")
        XCTAssertEqual(MoneyText.result(48_210_300.25, tr), "48.210.300,25")
        XCTAssertEqual(MoneyText.price(24.2, tr), "24,20")
        XCTAssertEqual(MoneyText.price(1_043_250, en), "1,043,250.00")
        XCTAssertEqual(MoneyText.price(0.0123, en), "0.0123")
        XCTAssertEqual(MoneyText.price(0.00001234, tr), "0,00001234")
        XCTAssertEqual(MoneyText.rate(56.3712, tr), "56,3712")
        XCTAssertEqual(MoneyText.rate(1234.5678, tr), "1.234,57")
        XCTAssertEqual(MoneyText.rate(1.1389, en), "1.1389")
        XCTAssertNotEqual(MoneyText.price(0.000001, en), "0.00")
        XCTAssertEqual(MoneyText.exact(2.84725, tr), "2,84725")
        XCTAssertEqual(MoneyText.price(.nan, tr), "—")
    }
    func testALongValueGivesUpItsDecimalsBeforeItIsWrittenShort() {
        let steps = MoneyText.steps(48_210_300.25, MoneyText.result(48_210_300.25, tr), tr)
        XCTAssertEqual(steps.full, "48.210.300,25")
        XCTAssertEqual(steps.whole, "48.210.300")
        XCTAssertTrue(steps.short.hasPrefix("48,2"), steps.short)
        XCTAssertLessThan(steps.short.count, steps.whole.count)
        XCTAssertTrue(MoneyText.steps(9.9e12, MoneyText.result(9.9e12, en), en).short.hasPrefix("9.9"))
        // A small one has nothing to give up.
        XCTAssertEqual(MoneyText.steps(24.2, "24,20", tr), .init(full: "24,20", whole: "24,20", short: "24,20"))
    }
    func testAmountsStayExactAndUseARealMinus() throws {
        XCTAssertEqual(MoneyText.amount(try XCTUnwrap(Decimal(string: "-12345678.90")), tr), "−12.345.678,90")
        XCTAssertEqual(MoneyText.amount(75, tr), "75")
        XCTAssertEqual(MoneyText.amount(-25, en), "−25")
        XCTAssertEqual(MoneyText.amount(try XCTUnwrap(Decimal(string: "10.5")), en), "10.50")
        let typed = try XCTUnwrap(MoneyText.typed("1.250,5", tr))
        XCTAssertEqual(typed, Decimal(string: "1250.5"))
        XCTAssertEqual(MoneyText.plain(typed, tr), "1250,5")
        XCTAssertEqual(MoneyText.typed("2,", tr), 2)
        XCTAssertNil(MoneyText.typed("", tr))
        XCTAssertNil(MoneyText.typed("abc", tr))
        XCTAssertFalse(MoneyText.isTooLong("1234567890"))
        XCTAssertTrue(MoneyText.isTooLong("12345678901"))
    }
    func testTheChangeAgreesWithItsArrow() {
        XCTAssertEqual(MoneyText.change(-1.22, tr), "−%1,22")
        XCTAssertEqual(MoneyText.change(3.84, en), "+3.84%")
        // Rounded to nothing, so it has neither a sign nor a direction.
        XCTAssertEqual(MoneyText.change(0.001, tr), "%0,00")
        XCTAssertEqual(FinanceTone(percent: MoneyText.shown(0.001)).symbol, "arrow.right")
        XCTAssertEqual(MoneyText.spoken(10, day: true, tr), "son 24 saatte yüzde 10 artış")
        XCTAssertEqual(MoneyText.spoken(10, day: true, en), "up 10 percent in 24 hours")
        XCTAssertEqual(MoneyText.spoken(-1.5, day: false, tr), "önceki kapanışa göre yüzde 1,5 düşüş")
        XCTAssertEqual(MoneyText.spoken(0, day: false, en), "unchanged since the previous close")
    }
    func testTheUnitOfAPair() {
        XCTAssertEqual(MoneyText.unit("BTC-USD"), "USD")
        XCTAssertEqual(MoneyText.unit("EX-USD"), "USD")
        XCTAssertNil(MoneyText.unit("BTC"))
        XCTAssertNil(MoneyText.unit("BTC-"))
    }
    func testAxisLabelsShareTheirDecimalsAndStayDifferent() {
        XCTAssertEqual(MoneyText.axis([24.2, 22.9, 23], tr), ["24,20", "22,90", "23,00"])
        XCTAssertEqual(Set(MoneyText.axis([1.0001, 1.0002], en)).count, 2)
        XCTAssertEqual(MoneyText.axis([5, 5], en), ["5.00", "5.00"])
    }

    // MARK: Currencies

    func testAPairSurvivesUnknownCodesAndTwoTurns() {
        let codes = ["AUD", "CHF", "EUR", "GBP", "TRY", "USD"]
        XCTAssertEqual(MoneyPair([:], codes: codes), MoneyPair(["query": "EUR", "queryTo": "TRY"], codes: codes))
        XCTAssertEqual(MoneyPair(["query": "try"], codes: codes).to, "USD")
        // Shown as EUR, but the stored word stays.
        let odd = ["query": "XYZ", "other": "1"], pair = MoneyPair(odd, codes: codes)
        XCTAssertEqual(pair.from, "EUR")
        XCTAssertEqual(MoneyPair.choose(to: "GBP", odd, codes: codes)["query"], "XYZ")
        XCTAssertEqual(MoneyPair.choose(to: "GBP", odd, codes: codes)["other"], "1")
        let start = ["query": "CHF", "queryTo": "GBP"]
        let once = MoneyPair.turn(start, codes: codes)
        XCTAssertEqual(once, ["query": "GBP", "queryTo": "CHF"])
        XCTAssertEqual(MoneyPair.turn(once, codes: codes), start)
        // The other side's code turns the pair around instead of standing twice.
        XCTAssertEqual(MoneyPair.choose(from: "GBP", start, codes: codes), once)
        XCTAssertEqual(MoneyPair(["query": "USD"], codes: ["EUR", "USD"]).to, "EUR")
        XCTAssertEqual(MoneyPair.entry("EUR", tr), "EUR · Euro")
    }
    func testTwoCurrenciesTurnAroundEachOther() {
        XCTAssertEqual(MoneyPair.shift(3, 3), 0)
        XCTAssertEqual(MoneyPair.shift(2, 3), 1, accuracy: 1e-9)
        XCTAssertEqual(MoneyPair.depth(2.5, 3), 1, accuracy: 1e-9)
        for turn in stride(from: 2.0, through: 3, by: 0.1) {
            // Another turn in the middle of this one exchanges the two lines, and nothing jumps.
            XCTAssertEqual(MoneyPair.shift(turn, 3) + MoneyPair.shift(turn, 4), 1, accuracy: 1e-9)
        }
    }
    @MainActor func testNoChosenCurrencyIsPartOfARequest() {
        XCTAssertEqual(MoneySource.input(.currencies, ["query": "TRY", "queryTo": "USD"]), "EUR")
        XCTAssertEqual(MoneySource.input(.stocks, ["query": "EX"]), "EX")
        XCTAssertEqual(MoneySource.input(.stocks, [:]), "AAPL")
    }

    // MARK: The lower edge

    func testTheReasonStandsBeforeTheMoment() {
        func note(_ state: MoneyNote.State, _ moment: String? = "18 Ara 18:09") -> MoneyNote {
            MoneyNote(state, source: "Yahoo Finance", word: "Fiyat", moment: moment, tr)
        }
        XCTAssertEqual(note(.example).text, "Örnek veri")
        XCTAssertEqual(note(.fresh).text, "Yahoo Finance · Fiyat 18 Ara 18:09")
        XCTAssertEqual(note(.fresh).short, "Fiyat 18 Ara 18:09")
        XCTAssertFalse(note(.fresh).caution)
        XCTAssertEqual(note(.failed).text, "Yenilenemedi · Fiyat 18 Ara 18:09")
        XCTAssertEqual(note(.offline).text, "Çevrimdışı · Fiyat 18 Ara 18:09")
        XCTAssertEqual(note(.old).text, "Eski veri · Fiyat 18 Ara 18:09")
        XCTAssertEqual(note(.saved).text, "Son kayıt · Fiyat 18 Ara 18:09")
        XCTAssertTrue(note(.saved).caution)
        XCTAssertEqual(note(.fresh, nil).text, "Yahoo Finance")
        XCTAssertEqual(note(.failed, nil).short, "Yenilenemedi")
        XCTAssertEqual(MoneyNote(.fresh, source: "Yahoo Finance", word: "Fiyat zamanı yok", moment: "", tr).text, "Yahoo Finance · Fiyat zamanı yok")
        XCTAssertEqual(MoneyNote(.fresh, source: "ECB kuru", word: "ECB kuru", moment: "18 Ara", tr).text, "ECB kuru · 18 Ara")
        XCTAssertEqual(MoneyNote(.old, source: "ECB rate", word: "ECB rate", moment: "Dec 18", help: [nil, "", "x"], en).help, "x")
    }
    func testRatesAreOldOnlyAfterTheNextPublication() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        func at(_ day: Int, _ hour: Int) throws -> Date { try XCTUnwrap(calendar.date(from: .init(year: 2026, month: 12, day: day, hour: hour))) }
        // Friday evening until Monday afternoon nothing new appears.
        XCTAssertFalse(MoneyNote.isOld(.currencies, fetched: try at(18, 18), now: try at(21, 12)))
        XCTAssertTrue(MoneyNote.isOld(.currencies, fetched: try at(18, 18), now: try at(21, 18)))
        XCTAssertTrue(MoneyNote.isOld(.currencies, fetched: try at(18, 12), now: try at(18, 18)))
        XCTAssertFalse(MoneyNote.isOld(.stocks, fetched: try at(18, 12), now: try at(18, 18)))
        XCTAssertTrue(MoneyNote.isOld(.crypto, fetched: try at(18, 12), now: try at(18, 18)))
        XCTAssertFalse(MoneyNote.isOld(.crypto, fetched: nil))
    }

    // MARK: Chart

    private func prices(_ values: [Double?], step: TimeInterval = 300, start: Date? = nil) -> [PriceSample] {
        var segment = 0
        return values.enumerated().compactMap { index, value in
            guard let value else {
                segment += 1
                return nil
            }
            return PriceSample(id: index, segment: segment, price: value, date: (start ?? now).addingTimeInterval(Double(index) * step))
        }
    }
    private func reading(_ samples: [PriceSample], previous: Double? = nil) -> Reading {
        var data = Reading(headline: "", sub: "", symbol: "")
        data.ticks = samples
        data.marketTime = samples.last?.date
        data.previousPrice = previous
        data.marketZone = .gmt
        return data
    }
    func testAGapIsNeitherJoinedNorFilled() {
        let plot = MarketPlot(reading(prices([1, 2, nil, 3, nil, 2, 4])), crypto: false, size: CGSize(width: 200, height: 122))
        XCTAssertEqual(plot.runs.map(\.count), [2, 1, 2])
        XCTAssertEqual(plot.pieces.map(\.points.count), [2, 2])
        XCTAssertEqual(plot.alone.count, 1)
        XCTAssertLessThan(plot.pieces[0].points[1].x, plot.pieces[1].points[0].x)
        XCTAssertTrue(plot.points.allSatisfy { (4...194).contains($0.x) && (6...116).contains($0.y) })
    }
    func testThePreviousCloseWinsOverALabelThatWouldTouchIt() {
        let size = CGSize(width: 200, height: 122)
        let example = MarketPlot(FinanceExamples.stock.reading, crypto: false, size: size).prices(tr)
        // 22,90 lies too close to the previous close of 23,00.
        XCTAssertEqual(example.map(\.text), ["24,20", "23,00"])
        XCTAssertEqual(example.map(\.strong), [false, true])
        let wide = MarketPlot(reading(prices([20, 30]), previous: 25), crypto: false, size: size).prices(tr)
        XCTAssertEqual(wide.map(\.text), ["30,00", "20,00", "25,00"])
        for (a, b) in [(0, 1), (0, 2), (1, 2)] { XCTAssertGreaterThanOrEqual(abs(wide[a].y - wide[b].y), MarketPlot.labelHeight) }
        let flat = MarketPlot(reading(prices([5, 5, 5])), crypto: false, size: size)
        XCTAssertEqual(flat.prices(tr).count, 1)
        XCTAssertEqual(flat.points.map(\.y), [61, 61, 61])
        XCTAssertEqual(MarketPlot(reading(prices([5])), crypto: false, size: size).points, [CGPoint(x: 100, y: 61)])
    }
    func testTimesNameTheDayWhenThereIsMoreThanOne() throws {
        let size = CGSize(width: 200, height: 122), midnight = FinanceExamples.midnight
        func times(_ count: Int, _ step: TimeInterval, _ format: OrbitFormat) -> [String] {
            MarketPlot(reading(prices(Array(repeating: 1, count: count), step: step, start: midnight)), crypto: true, size: size).times(.gmt, format)
        }
        XCTAssertEqual(times(5, 3600, tr), ["00:00", "02:00", "04:00"])
        XCTAssertEqual(times(25, 3600, tr), ["28 Ara 00:00", "29 Ara 00:00"])
        XCTAssertEqual(times(168, 3600, tr), ["28 Ara", "31 Ara", "3 Oca"])
        XCTAssertEqual(times(168, 3600, en).first, "Dec 28")
        XCTAssertEqual(times(1, 3600, tr), ["00:00"])
        XCTAssertEqual(times(2, 60, tr), ["00:00", "00:01"])
        var untimed = reading([PriceSample(id: 0, segment: 0, price: 1, date: nil), PriceSample(id: 1, segment: 0, price: 2, date: nil)])
        untimed.marketTime = nil
        XCTAssertEqual(MarketPlot(untimed, crypto: false, size: size).times(.gmt, tr), [])
    }
    func testOnlyTheLastTwentyFourHoursAreBright() throws {
        let size = CGSize(width: 200, height: 122)
        var data = reading(prices((0..<30).map(Double.init), step: 3600))
        data.marketChange = 5
        data.comparisonTime = data.ticks[5].date
        let plot = MarketPlot(data, crypto: true, size: size)
        XCTAssertEqual(plot.start, 5)
        XCTAssertEqual(plot.pieces.map(\.quiet), [true, false])
        XCTAssertEqual(plot.pieces.map(\.points.count), [6, 25])
        XCTAssertEqual(plot.pieces[0].points.last, plot.pieces[1].points.first)
        data.marketChange = nil
        XCTAssertNil(MarketPlot(data, crypto: true, size: size).start)
        XCTAssertFalse(MarketPlot(data, crypto: true, size: size).pieces.contains(where: \.quiet))
        let example = MarketPlot(FinanceExamples.crypto.reading, crypto: true, size: size)
        XCTAssertEqual(example.start, 0)
        XCTAssertEqual(example.pieces.map(\.quiet), [false])
        XCTAssertNil(example.reference)
    }
    func testTheLineDrawsItselfWithoutAGapAndEndsNow() {
        let plot = MarketPlot(reading(prices([1, 2, nil, nil, 3])), crypto: false, size: CGSize(width: 210, height: 122))
        XCTAssertEqual(plot.tip(0), plot.points[0])
        XCTAssertEqual(plot.tip(0.125), CGPoint(x: 29, y: 88.5))
        XCTAssertNil(plot.tip(0.6), "There is no price above a gap")
        XCTAssertEqual(plot.tip(1), plot.points[2])
        XCTAssertNil(MarketPlot(reading([]), crypto: false, size: CGSize(width: 210, height: 122)).tip(1))
    }
    func testANewLineComesFromTheOldOneWithoutMovingInTime() {
        let size = CGSize(width: 210, height: 122)
        let old = MarketPlot(reading(prices([1, 2, nil, nil, 3])), crypto: false, size: size), new = MarketPlot(reading(prices([3, 1, 2, 2, 1])), crypto: false, size: size)
        let former = new.points.map { old.height(at: $0.x) }
        XCTAssertEqual(former, [116, 61, nil, nil, 6])
        let first = new.coming(from: former, 0), half = new.coming(from: former, 0.5)
        XCTAssertEqual(first.points.map(\.x), new.points.map(\.x))
        XCTAssertEqual(first.points[0].y, old.points[0].y)
        XCTAssertEqual(first.points[2].y, new.points[2].y, "Nothing was there before, so nothing travels")
        XCTAssertEqual(half.points[0].y, (old.points[0].y + new.points[0].y) / 2)
        XCTAssertEqual(new.coming(from: former, 1).points, new.points)
        XCTAssertEqual(new.coming(from: [], 0).points, new.points)
    }
    func testOnlyAPriceAboveAllOthersIsAPeak() {
        func peaks(_ values: [Double?]) -> Bool { MarketPlot(reading(prices(values)), crypto: false, size: CGSize(width: 210, height: 122)).peaks }
        XCTAssertTrue(peaks([1, 2, nil, 1.5, 2.1]))
        XCTAssertFalse(peaks([1, 2, 1.5, 2]))
        XCTAssertFalse(peaks([2, 2]) || peaks([2]) || peaks([]))
    }
    func testTheSmallLineMovesLikeTheLargeOne() {
        let size = CGSize(width: 200, height: 40), runs = [[CGPoint(x: 1, y: 30), CGPoint(x: 51, y: 10)], [CGPoint(x: 101, y: 20)], [CGPoint(x: 151, y: 12), CGPoint(x: 196, y: 4)]]
        let plot = MarketPlot(runs, size: size)
        XCTAssertEqual(plot.points, runs.flatMap { $0 })
        XCTAssertEqual(plot.pieces.map(\.points), [runs[0], runs[2]])
        XCTAssertEqual(plot.alone, runs[1])
        XCTAssertEqual(plot.height(at: 26), 20)
        XCTAssertNil(plot.tip(0.4), "A gap stays a gap while the line draws itself")
        XCTAssertEqual(plot.tip(1), runs[2][1])
        XCTAssertNil(MarketPlot([], size: size).tip(0.5))
    }
    func testAnArrivingNumberKeepsItsWidth() {
        XCTAssertEqual(MoneyText.counted("24,20", 0), "00,00")
        XCTAssertEqual(MoneyText.counted("24,20", 0.5), "12,10")
        XCTAssertEqual(MoneyText.counted("−1.043.250,99", 0.9), "−0.032.140,88")
        for text in ["24,20", "−1.043.250,99", "48,2 Mn", "—"] { XCTAssertEqual(MoneyText.counted(text, 1), text) }
    }
    func testThePointerFindsOnlyMeasuredSamples() {
        let plot = MarketPlot(reading(prices([1, 2, nil, nil, 3])), crypto: false, size: CGSize(width: 210, height: 122))
        XCTAssertEqual(plot.nearest(4), 0)
        XCTAssertEqual(plot.nearest(54), 1)
        XCTAssertNil(plot.nearest(120))
        XCTAssertEqual(plot.nearest(204), 2)
        XCTAssertEqual(plot.step(nil, -1), 2)
        XCTAssertEqual(plot.step(0, -1), 0)
        XCTAssertEqual(plot.step(1, 1), 2)
        XCTAssertTrue(plot.readout(2, unit: "USD", zone: .gmt, tr).hasSuffix(" · 3,00 USD"))
    }
}
