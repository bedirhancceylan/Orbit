import SwiftUI
import XCTest
@testable import Desk

/// The year as a picture of its days: what it counts, where the days stand and how they fill.
final class YearLookTests: XCTestCase {
    private func calendar(_ firstWeekday: Int) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Istanbul"))
        calendar.firstWeekday = firstWeekday
        return calendar
    }
    private func reading(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, firstWeekday: Int = 2) throws -> YearReading {
        let calendar = try calendar(firstWeekday)
        return try XCTUnwrap(YearReading(try XCTUnwrap(calendar.date(from: .init(year: year, month: month, day: day, hour: hour, minute: 59))), calendar: calendar))
    }

    func testTheDaysThatAreLeftChangeAtMidnight() throws {
        XCTAssertEqual(try reading(2027, 1, 1, 0).left, 364)
        XCTAssertEqual(try reading(2027, 1, 1, 23).left, 364)
        XCTAssertEqual(try reading(2027, 1, 2, 0).left, 363)
        XCTAssertEqual(try reading(2027, 12, 30).left, 1)
        XCTAssertEqual(try reading(2027, 12, 31, 23).left, 0)
        XCTAssertEqual(try reading(2028, 1, 1).left, 365, "A leap year has one more")
        XCTAssertEqual(try reading(2028, 2, 29).today, 60)
    }

    /// A column is a week of this Mac, and every day has a place of its own inside the picture.
    func testEveryDayHasItsPlace() throws {
        // 1 January 2027 is a Friday.
        XCTAssertEqual(try reading(2027, 5, 5).lead, 4)
        XCTAssertEqual(try reading(2027, 5, 5, firstWeekday: 1).lead, 5)
        // A leap year that begins on the last day of a week touches 54 weeks.
        XCTAssertEqual(try reading(2028, 5, 5, firstWeekday: 1).weeks, 54)
        for year in 2024...2052 {
            for first in [1, 2, 7] {
                let reading = try reading(year, 7, 1, firstWeekday: first), places = (0..<reading.days).map { reading.place($0, dot: 3.5, in: 280) }
                XCTAssertEqual(Set(places.map { "\($0.x) \($0.y)" }).count, reading.days)
                XCTAssertEqual(places.first?.x ?? 0, 1.75, accuracy: 1e-6, "The first week touches the left edge")
                XCTAssertEqual(places.last?.x ?? 0, 278.25, accuracy: 1e-6, "The last one touches the right edge")
                XCTAssertGreaterThanOrEqual(places.map { $0.y }.min() ?? 0, 1.75)
                XCTAssertLessThanOrEqual(places.map { $0.y }.max() ?? 99, 34.25)
                XCTAssertGreaterThan(reading.pitch(3.5, in: 280), 4.5, "The dots do not touch")
            }
        }
    }

    func testTheDaysFillOnceAndTodayBreathesAtTheEnd() {
        let runs = stride(from: 0.0, through: 1, by: 0.05).map { $0 }
        let filled = runs.map { YearDots.filled(180, run: $0) }
        XCTAssertEqual(filled, filled.sorted())
        XCTAssertEqual(filled.first, 0)
        XCTAssertEqual(YearDots.filled(180, run: 1), 180)
        XCTAssertEqual(YearDots.filled(0, run: 1), 0, "The first of January")
        XCTAssertTrue(zip(runs, filled).allSatisfy { Double($1) <= 180 * CardArrival.share($0) + 0.5 }, "The number leads")
        for rest in [(0.0, 0.0), (1, 0), (1, 1), (1, 7)] { XCTAssertEqual(YearDots.breath(run: rest.0, rest.1), 1, accuracy: 1e-9) }
        XCTAssertGreaterThan(runs.map { YearDots.breath(run: $0, 0) }.max() ?? 0, 1.5)
        XCTAssertEqual(YearDots.breath(run: 1, 3.5), 1.8, accuracy: 1e-9, "Half way through the breath of a new day")
    }

    /// The first and the last day, and the longest percentages in between.
    @MainActor func testTheYearKeepsItsDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            for (name, stamp) in [("first day", 1_798_797_600.0), ("summer", 1_815_000_000), ("last day", 1_830_250_000)] {
                let tile = Tile(Record(kind: .year), preview: true)
                let card = ClockTile(tile: tile, instant: Date(timeIntervalSince1970: stamp)).padding(WidgetSize.inset).background(InkColor.hex(CardLook.ground))
                CardMotionTests.check(try CardMotionTests.ink(card), "year \(name) \(english ? "en" : "tr")")
            }
        }
    }
}
