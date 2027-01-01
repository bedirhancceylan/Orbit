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
}
