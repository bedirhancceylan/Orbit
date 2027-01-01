import XCTest
@testable import Desk

/// The hours, the other pollutants and the season below the index of the air card.
final class AirTrackTests:XCTestCase {
    func testTheWordForTomorrowHasItsPlaceAlone() {
        XCTAssertEqual(AirTrack.ticks(24,midnight:nil),[0,3,6,9,12,15,18,21])
        for midnight in 1..<24 {
            let ticks=AirTrack.ticks(24,midnight:midnight)
            XCTAssertTrue(ticks.allSatisfy {abs($0-midnight)>=3},"\(midnight)")
            XCTAssertGreaterThanOrEqual(ticks.count,6)
        }
        let hours=(0..<24).map {String(format:"%02d:00",($0+10)%24)}
        XCTAssertEqual(AirTrack.midnight(hours),14)
        XCTAssertNil(AirTrack.midnight((0..<24).map {String(format:"%02d:00",$0)}),"The first column is today")
    }

    func testColumnsStayInsideAndUnknownIsNotZero() {
        XCTAssertNil(AirTrack.column(nil,limit:10))
        XCTAssertEqual(AirTrack.column(0,limit:10),1.5)
        XCTAssertEqual(AirTrack.column(0,limit:0),1.5,"A day without dust has no columns")
        XCTAssertEqual(AirTrack.column(10,limit:10),AirTrack.tall)
        XCTAssertEqual(try XCTUnwrap(AirTrack.column(5,limit:10)),AirTrack.tall/2,accuracy:0.001)
        XCTAssertEqual(AirTrack.step*24,ForecastTrack.width,accuracy:0.001,"One column for each hour of a day fills the width")
    }

    func testTheSignStandsBesideTheNameOnlyOnce() {
        for format in [OrbitFormat(choice:.turkish),OrbitFormat(choice:.english)] {
            for substance in PollutantSeries.Substance.allCases {
                XCTAssertFalse(substance.word(format).contains(substance.symbol) && substance != .ultraviolet)
                XCTAssertTrue(substance.name(format).hasPrefix(substance.word(format)))
            }
        }
        XCTAssertEqual(PollutantSeries.Substance.fine.word(OrbitFormat(choice:.turkish)),"İnce toz")
    }
}
