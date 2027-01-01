import SwiftUI
import XCTest
@testable import Desk

/// Where the marks and the hands of the clock cards stand, on their way and at the end of it.
final class ClockLookTests: XCTestCase {
    // MARK: Clock

    func testTheHandsTravelFromTwelveToTheTime() {
        // 21:20:30
        let time = Double(21 * 3600 + 20 * 60 + 30)
        for (index, hand) in [ClockHand.hour, .minute, .second].enumerated() {
            func turn(_ run: Double) -> Double { DialArms.turn(hand, time, run: run, index) }
            XCTAssertEqual(turn(0), 0)
            let way = stride(from: 0.0, through: 1, by: 0.05).map(turn)
            XCTAssertEqual(way, way.sorted(), "They only turn to the right")
            XCTAssertLessThan(turn(1), 1, "Nobody turns more than once")
        }
        XCTAssertEqual(DialArms.turn(.hour, time, run: 1, 0), (9 + 20.5 / 60) / 12, accuracy: 1e-9)
        XCTAssertEqual(DialArms.turn(.minute, time, run: 1, 1), 20.5 / 60, accuracy: 1e-9)
        XCTAssertEqual(DialArms.turn(.second, time, run: 1, 2), 0.5, accuracy: 1e-9)
    }

    func testTheMarkOfTheDayStaysOnItsLine() {
        XCTAssertEqual(ClockDayLine.place(0, run: 1, in: 140), 4)
        XCTAssertEqual(ClockDayLine.place(1, run: 1, in: 140), 136)
        XCTAssertEqual(ClockDayLine.place(0.5, run: 1, in: 140), 70)
        XCTAssertEqual(ClockDayLine.place(0.5, run: 0, in: 140), 4, "It comes from midnight")
        // A spring may shoot over its goal.
        XCTAssertEqual(ClockDayLine.place(1.03, run: 1, in: 140), 136)
    }

    func testTheSecondsAreTheSmallPartOfTheTime() {
        XCTAssertEqual(ClockFigure.parts("10:46:05").main, "10:46")
        XCTAssertEqual(ClockFigure.parts("10:46:05").seconds, "05")
        XCTAssertEqual(ClockFigure.parts("9:59").main, "9:59")
        XCTAssertNil(ClockFigure.parts("9:59").seconds)
        // What stands beside the time takes room from it.
        XCTAssertGreaterThan(ClockFigure.size(dial: true, seconds: false, twelveHour: false), ClockFigure.size(dial: true, seconds: true, twelveHour: false))
        XCTAssertGreaterThan(ClockFigure.size(dial: true, seconds: true, twelveHour: false), ClockFigure.size(dial: true, seconds: true, twelveHour: true))
        XCTAssertGreaterThan(ClockFigure.size(dial: false, seconds: true, twelveHour: true), ClockFigure.size(dial: true, seconds: false, twelveHour: false))
    }

    // MARK: Flip

    func testOnlyTheNextNumberFalls() {
        for (old, new) in [("08", "09"), ("59", "00"), ("23", "00"), ("12", "1"), ("9", "10")] { XCTAssertTrue(ClockFlap.follows(old, new), old + " " + new) }
        // A clock that was set, another time zone, and the same number again.
        for (old, new) in [("08", "11"), ("09", "08"), ("40", "00"), ("17", "17"), ("", "08")] { XCTAssertFalse(ClockFlap.follows(old, new), old + " " + new) }
    }

    func testTheShadowOfAFlapGoesDownWithIt() {
        let falls = stride(from: 0.0, to: 1, by: 0.05).map { FlapTurn.shade($0) }
        let upper = falls.map { $0.upper }, lower = falls.map { $0.lower }
        XCTAssertEqual(upper, upper.sorted(by: >), "The new number comes out of the shadow")
        XCTAssertEqual(lower, lower.sorted(), "The old one goes under it")
        XCTAssertEqual(lower[0], 0)
        // Nothing is left of it at rest.
        XCTAssertEqual(FlapTurn.shade(1).upper, 0)
        XCTAssertEqual(FlapTurn.shade(1).lower, 0)
    }

    // MARK: Words

    /// The words light up as they are said. TEN stands in two rows, once for the minutes and once for the hour.
    func testTheWordsLightUpInTheOrderOfTheSentence() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "GMT"))
        let midnight = Date(timeIntervalSince1970: 1_798_761_600)
        for english in [false, true] {
            for minute in stride(from: 0, to: 1440, by: 5) {
                let clock = WordReading(at: midnight + Double(minute * 60), english: english, calendar: calendar)
                XCTAssertEqual(clock.order.map { $0.drop { $0 != " " }.dropFirst() }.joined(separator: " "), clock.phrase)
                XCTAssertEqual(Set(clock.order).count, clock.order.count)
            }
        }
        // 10:10
        let ten = WordReading(at: midnight + 36_600, english: true, calendar: calendar)
        XCTAssertEqual(ten.order.filter { $0.hasSuffix(" TEN") }, ["1 TEN", "7 TEN"])
    }

    // MARK: Day

    func testTheArcOfTheDayFollowsItsNumber() {
        XCTAssertEqual(ClockDayArc.share(0.25, run: 1), 0.25)
        XCTAssertEqual(ClockDayArc.share(0.25, run: 0), 0)
        for run in stride(from: 0.0, through: 1, by: 0.1) { XCTAssertLessThanOrEqual(ClockDayArc.share(1, run: run), CardArrival.share(run), "The number leads") }
        // A spring may shoot over its goal.
        XCTAssertEqual(ClockDayArc.share(1.02, run: 1), 1)
        XCTAssertEqual(ClockDayArc.share(-0.02, run: 1), 0)
    }

    // MARK: World

    /// One scale for all towns: the mark of a town that is three hours ahead stands an eighth of the line further.
    func testTheTownsShareOneScale() throws {
        let zones = try ["Europe/London", "Europe/Istanbul", "America/New_York"].map { try XCTUnwrap(TimeZone(identifier: $0)) }
        let noon = Date(timeIntervalSince1970: 1_798_804_800) // 1 January 2027, 12:00 in London
        let places = zones.map { ClockZones.passed(noon + 59, in: $0) }
        XCTAssertEqual(places[0], 0.5, accuracy: 1e-9, "Seconds do not move the mark")
        XCTAssertEqual(places[1] - places[0], 3.0 / 24, accuracy: 1e-9)
        XCTAssertEqual(places[0] - places[2], 5.0 / 24, accuracy: 1e-9)
        // The night in which the clocks go forward has 23 hours. Noon is the eleventh of them.
        let short = Date(timeIntervalSince1970: 1_806_231_600) // 28 March 2027, 11:00 GMT
        XCTAssertEqual(ClockZones.passed(short, in: zones[0]), 11.0 / 23, accuracy: 1e-9)
    }
}
