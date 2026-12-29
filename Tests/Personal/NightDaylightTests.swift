import XCTest
@testable import Desk

final class NightDaylightTests: XCTestCase {
    private func pair(_ start: String, _ end: String, zone: String = "Europe/Istanbul",
                      english: Bool = false, twelve: Bool = false) throws -> OrbitDaylightEvents {
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let interval = DateInterval(start: try XCTUnwrap(format.date(from: start)), end: try XCTUnwrap(format.date(from: end)))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        return try XCTUnwrap(OrbitDaylightEvents(interval, calendar: cal, english: english, twelve: twelve))
    }

    func testR1004ExamplesUseDisplayedCrossings() throws {
        let a = try pair("2026-12-28T08:27:57.540+03:00","2026-12-28T17:42:19.500+03:00")
        let b = try pair("2026-12-29T08:28:12.518+03:00","2026-12-29T17:42:59.697+03:00")
        let c = try pair("2026-12-31T08:28:35.964+03:00","2026-12-31T17:44:25.634+03:00")
        let d = try pair("2027-01-01T08:28:44.409+03:00","2027-01-01T17:45:11.294+03:00")
        XCTAssertEqual([a,b,c,d].map(\.sunrise),["08:28","08:28","08:29","08:29"])
        XCTAssertEqual([a,b,c,d].map(\.sunset),["17:42","17:43","17:44","17:45"])
        XCTAssertEqual([a,b,c,d].map(\.minutes),[554,555,555,556])
        XCTAssertEqual(a.durationText,"9 sa 14 dk")
        XCTAssertNil(a.offsets)
        XCTAssertEqual(b.change(from: a),"+1 dk")
        XCTAssertEqual(a.change(from: b),"−1 dk")
        XCTAssertEqual(c.change(from: b),"Aynı")
        XCTAssertNil(c.change(from: nil))
    }

    func testTieAndMidnight() throws {
        let result = try pair("2026-12-31T12:00:29.999Z","2026-12-31T23:59:30.000Z",zone:"UTC",english:true,twelve:true)
        XCTAssertEqual(result.sunrise,"12:00 PM")
        XCTAssertEqual(result.sunset,"12:00 AM next day")
        XCTAssertEqual(result.durationText,"12 h 0 min")
        XCTAssertEqual(result.change(from:result),"Unchanged")
        XCTAssertEqual(OrbitDaylightEvents.roundedMinute(Date(timeIntervalSinceReferenceDate:-30)),Date(timeIntervalSinceReferenceDate:0))
    }

    func testDSTTransitionIsMeasuredInRealMinutes() throws {
        let spring = try pair("2026-03-08T06:30:00.000Z","2026-03-08T07:30:00.000Z",zone:"America/New_York")
        let fall = try pair("2026-11-01T05:30:00.000Z","2026-11-01T06:30:00.000Z",zone:"America/New_York")
        XCTAssertEqual(spring.sunrise,"01:30")
        XCTAssertEqual(spring.sunset,"03:30")
        XCTAssertEqual(fall.sunrise,fall.sunset)
        XCTAssertEqual(spring.minutes,60)
        XCTAssertEqual(fall.minutes,60)
        XCTAssertEqual(spring.offsets,"UTC−05:00 → UTC−04:00")
        XCTAssertEqual(fall.offsets,"UTC−04:00 → UTC−05:00")
    }

    func testMissingCrossingHasNoDuration() {
        let cal = Calendar(identifier: .gregorian)
        XCTAssertNil(OrbitDaylightEvents(nil, calendar: cal, english: false, twelve: false))
        XCTAssertNil(OrbitDaylightEvents(DateInterval(start: .distantPast,duration: 0), calendar: cal, english: true, twelve: true))
    }
}
