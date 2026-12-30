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
}
