import CoreGraphics
import XCTest
@testable import Desk

final class CatalogFinanceTests:XCTestCase {
    private let tr=OrbitFormat(choice:.turkish)
    private let en=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))

    @MainActor func testCrossRatesAndConverterAgreeBeforeRounding() throws {
        let sample=try XCTUnwrap(SourceExamples.reading(.currencies))
        XCTAssertEqual(sample.sub,"2026-12-18")
        XCTAssertEqual(sample.rates,PersonalSamples.rates)
        let rates=PersonalCurrency.conversions(sample.rates,base:"EUR")
        XCTAssertEqual(rates.map(\.0),["USD","GBP","CHF"])
        XCTAssertEqual(rates.map(\.1),[1.1389,0.8552,0.9284])
        let exact=try XCTUnwrap(sample.converted(FinanceExamples.amount,from:"EUR",to:"USD"))
        XCTAssertEqual(exact,2.84725,accuracy:1e-10)
        XCTAssertEqual(FinanceExamples.unitRate(tr),"1 EUR = 1,1389 USD")
        XCTAssertEqual(FinanceExamples.unitRate(en),"1 EUR = 1.1389 USD")
        XCTAssertEqual(SourceFormatting.number(exact,format:tr,digits:2...2),"2,85")
        XCTAssertEqual(SourceFormatting.number(exact,format:en,digits:2...2),"2.85")
        XCTAssertEqual(en.number(try XCTUnwrap(sample.converted(1,from:"EUR",to:"USD")),digits:2),"1.14")
    }

    func testFictionalStockClosesAtFourAndHasTwoRuns() throws {
        let sample=try XCTUnwrap(SourceExamples.reading(.stocks))
        let quote=try XCTUnwrap(PersonalStock.reading(sample))
        XCTAssertEqual(quote,PersonalSamples.rising)
        XCTAssertEqual(quote.code,"EX")
        XCTAssertEqual(quote.unit,"USD")
        XCTAssertEqual(quote.price,24.20)
        XCTAssertEqual(sample.previousPrice,23)
        XCTAssertEqual(FinanceExamples.stock.personalPrice(tr),"24,20 USD")
        XCTAssertEqual(FinanceExamples.stock.personalPrice(en),"USD 24.20")
        XCTAssertTrue(sample.display(tr).sub.hasSuffix("+%5,22"))
        XCTAssertTrue(sample.display(en).sub.hasSuffix("+5.22%"))
        XCTAssertEqual(sample.marketTime,ISO8601DateFormatter().date(from:"2026-12-18T16:00:00Z"))
        XCTAssertEqual(sample.curveRuns.map(\.count),[6,5])
        let runs=FinanceTrace.runs(quote.samples,in:CGRect(x:0,y:0,width:160,height:90),timeline:quote.timeline)
        XCTAssertEqual(runs.map(\.count),[6,5])
        XCTAssertLessThan(try XCTUnwrap(runs[0].last).x,try XCTUnwrap(runs[1].first).x)
    }

    func testCryptoComparesItsOwnTwentyFourHours() throws {
        let sample=try XCTUnwrap(SourceExamples.reading(.crypto))
        XCTAssertEqual(sample.curve.first,24.0)
        XCTAssertEqual(sample.curve.last,26.4)
        XCTAssertEqual(sample.marketTime,ISO8601DateFormatter().date(from:"2026-12-18T18:00:00Z"))
        let end=try XCTUnwrap(sample.marketTime)
        XCTAssertEqual(end.timeIntervalSince(try XCTUnwrap(sample.comparisonTime)),86400)
        XCTAssertEqual(sample.display(tr).headline,"26,40")
        XCTAssertEqual(sample.display(en).headline,"26.40")
        XCTAssertTrue(sample.display(tr).sub.hasPrefix("EX-USD"))
        XCTAssertTrue(sample.display(tr).sub.hasSuffix("+%10,00"))
        XCTAssertTrue(sample.display(en).sub.hasSuffix("+10.00%"))
        XCTAssertEqual(sample.curveRuns.count,1)
        XCTAssertNotEqual(sample.curve,FinanceExamples.stock.reading.curve)
    }
}
