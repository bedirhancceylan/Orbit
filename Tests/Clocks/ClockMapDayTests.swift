import XCTest
@testable import Desk

final class ClockMapDayTests:XCTestCase {
    @MainActor func testMapShowsFullCivilDateAndRelativeDayAcrossMidnight() throws {
        let prior=OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot=prior }
        let instant=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-12-30T02:39:00Z"))
        let istanbul=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        let newYork=try XCTUnwrap(TimeZone(identifier:"America/New_York"))
        let london=try XCTUnwrap(TimeZone(identifier:"Europe/London"))
        for english in [false,true] {
            OrbitLanguage.snapshot=OrbitFormat(choice:english ? .english:.turkish)
            let earlier=ClockMapDay(at:instant,in:newYork,relativeTo:istanbul)
            XCTAssertEqual(earlier.badge,english ? "Yesterday":"Dün")
            XCTAssertEqual(earlier.difference,-1)
            XCTAssertTrue(earlier.fullDate.contains("29"))
            XCTAssertTrue(earlier.fullDate.contains("2026"))
            XCTAssertTrue(earlier.fullDate.contains(english ? "Tuesday":"Salı"))
            let later=ClockMapDay(at:instant,in:istanbul,relativeTo:newYork)
            XCTAssertEqual(later.badge,english ? "Tomorrow":"Yarın")
            XCTAssertTrue(later.fullDate.contains("30"))
            XCTAssertNil(ClockMapDay(at:instant,in:london,relativeTo:istanbul).badge)
            let sameDay=instant.addingTimeInterval(9*3600)
            XCTAssertNil(ClockMapDay(at:sameDay,in:newYork,relativeTo:istanbul).badge)
        }
    }

    func testCivilDatesAcrossTheInternationalDateLineAndDST() throws {
        let east=try XCTUnwrap(TimeZone(secondsFromGMT:14*3600))
        let west=try XCTUnwrap(TimeZone(secondsFromGMT:-12*3600))
        let noon=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-12-31T11:00:00Z"))
        XCTAssertEqual(ClockMapDay(at:noon,in:east,relativeTo:west).difference,2)
        XCTAssertEqual(ClockMapDay(at:noon,in:west,relativeTo:east).difference,-2)
        let newYork=try XCTUnwrap(TimeZone(identifier:"America/New_York"))
        let summer=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-06-30T04:30:00Z"))
        let winter=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-12-30T04:30:00Z"))
        XCTAssertNil(ClockMapDay(at:summer,in:newYork,relativeTo:.gmt).badge)
        XCTAssertEqual(ClockMapDay(at:winter,in:newYork,relativeTo:.gmt).difference,-1)
    }

    /// Rows of dots once ran across the oceans wherever a corner of a coast lay on a row.
    func testTheOceansStayEmpty() {
        let land = Set(ClockEarth.land.map { [$0.0,$0.1] })
        for sea in [[32,-40],[20,-40],[8,-32],[-16,-20],[-16,-120],[20,-152],[-32,-120],[8,60]] {
            XCTAssertFalse(land.contains(sea),"\(sea)")
        }
        for shore in [[40,32],[52,12],[40,-100],[-24,132],[-12,-60],[8,20],[36,136]] {
            XCTAssertTrue(land.contains(shore),"\(shore)")
        }
    }
}
