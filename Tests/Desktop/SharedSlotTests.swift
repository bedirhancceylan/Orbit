import XCTest
@testable import Desk

final class SharedSlotTests: XCTestCase {
    private func utc(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text + "Z")!
    }

    private func pair(_ first: String, _ second: String, _ a: Range<Int>, _ b: Range<Int>) -> OverlapPair {
        pair(first, second, (a.lowerBound, a.upperBound), (b.lowerBound, b.upperBound))
    }

    private func pair(_ first: String, _ second: String, _ a: (Int,Int), _ b: (Int,Int)) -> OverlapPair {
        OverlapPair(["overlap.a": first, "overlap.a.from": String(a.0), "overlap.a.until": String(a.1),
                     "overlap.b": second, "overlap.b.from": String(b.0), "overlap.b.until": String(b.1)])
    }

    func testExactFitAndNoRoundingBackIntoPast() throws {
        let now = utc("2026-12-25T14:00:00")
        let day = OverlapDay(pair: pair("UTC", "Europe/London", 840..<870, 840..<1080), at: now)
        XCTAssertEqual(day.firstSlot(length: 30, now: now), DateInterval(start: now, duration: 1800))
        XCTAssertNil(day.firstSlot(length: 60, now: now))
        XCTAssertNil(day.firstSlot(length: 30, now: now+60))
        XCTAssertNil(day.firstSlot(length: 30, now: now+0.1))
        XCTAssertEqual(day.firstSlot(length: 15, now: now+0.1)?.start, now+60)
        XCTAssertNil(day.firstSlot(length: 10, now: now))
        XCTAssertNil(day.firstSlot(length: 30, now: day.bounds.end))
    }

    func testNextNeverWrapsAndTomorrowRequiresAnExplicitAction() throws {
        let now = utc("2026-12-25T14:00:00")
        var cursor = OverlapCursor(pair: pair("UTC", "Europe/London", 840..<900, 840..<1080), date: now)
        XCTAssertEqual(cursor.length, 30)
        cursor.find(length: 30, now: now)
        XCTAssertEqual(cursor.selectedSlot?.start, now)
        XCTAssertEqual(cursor.copyText?.split(separator: "\n").count, 2)
        cursor.find(length: 30, now: now, next: true)
        XCTAssertEqual(cursor.selectedSlot?.start, now+1800)
        cursor.find(length: 30, now: now, next: true)
        XCTAssertNil(cursor.selectedSlot)
        XCTAssertNil(cursor.copyText)
        XCTAssertTrue(cursor.noSlot)
        XCTAssertTrue(cursor.day.contains(now))
        cursor.tomorrow(now: now)
        XCTAssertEqual(cursor.selectedSlot?.start, now+86400)
        XCTAssertFalse(cursor.noSlot)
        cursor.update(pair("UTC", "Europe/Berlin", 840..<900, 840..<1080))
        XCTAssertNil(cursor.selectedSlot)
        XCTAssertFalse(cursor.noSlot)
    }

    func testOvernightShiftEndsAtRealMidnightAndRetainsBothCalendarDates() throws {
        let now = utc("2026-12-31T23:00:00")
        let cities = pair("UTC", "Europe/London", (1320,120), (1320,120))
        let day = OverlapDay(pair: cities, at: now)
        let selected = try XCTUnwrap(day.firstSlot(length: 60, now: now))
        XCTAssertEqual(selected.end, day.bounds.end)
        XCTAssertEqual(selected.duration, 3600)
        XCTAssertTrue(cities.copied(selected).contains("2026"))
        XCTAssertTrue(cities.copied(selected).contains("2027"))
        XCTAssertNil(day.firstSlot(length: 60, now: now+60))
    }

    func testKathmanduQuarterHourAndRegionalFormats() throws {
        let now = utc("2026-12-25T03:00:00")
        let cities = pair("Asia/Kathmandu", "Asia/Kolkata", 540..<780, 540..<780)
        let day = OverlapDay(pair: cities, at: now)
        let span = try XCTUnwrap(day.firstSlot(length: 15, now: now))
        let tr = OrbitFormat(choice: .turkish, region: Locale(identifier: "tr_TR"))
        let us = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
        let uk = OrbitFormat(choice: .english, region: Locale(identifier: "en_GB"))
        XCTAssertEqual(span.start, utc("2026-12-25T03:30:00"))
        XCTAssertEqual(cities.left.time(span.start, format: tr), "09:15")
        XCTAssertEqual(cities.left.time(span.start, format: us), "9:15 AM")
        XCTAssertEqual(cities.left.time(span.start, format: uk), "09:15")
        XCTAssertEqual(cities.right.time(span.end, format: us), "9:15 AM")
        XCTAssertEqual(cities.left.timeRange(span, format: us), "9:15–9:30 AM")
        XCTAssertEqual(cities.left.timeRange(span, format: uk), "09:15–09:30")
        let crossesNoon = DateInterval(start: utc("2026-12-25T06:00:00"), duration: 1800)
        XCTAssertEqual(cities.left.timeRange(crossesNoon, format: us), "11:45 AM–12:15 PM")
        XCTAssertTrue(cities.copied(span).contains("UTC+05:45"))
        XCTAssertTrue(cities.copied(span).contains("UTC+05:30"))
    }

    func testSpringForwardElapsesOneActualHour() throws {
        let now = utc("2026-03-08T06:30:00")
        let cities = pair("America/New_York", "UTC", 90..<225, 360..<540)
        let day = OverlapDay(pair: cities, at: now)
        let span = try XCTUnwrap(day.firstSlot(length: 60, now: now))
        XCTAssertEqual(cities.left.localMinute(span.start), 90)
        XCTAssertEqual(cities.left.localMinute(span.end), 210)
        XCTAssertEqual(span.duration, 3600)
        XCTAssertTrue(cities.left.needsOffsets(span))
        XCTAssertTrue(cities.copied(span).contains("UTC−05:00"))
        XCTAssertTrue(cities.copied(span).contains("UTC−04:00"))
    }

    func testRepeatedHourIsSearchableTwiceEvenInTheSecondCity() throws {
        let now = utc("2026-11-01T05:00:00")
        let cities = pair("UTC", "America/New_York", 300..<450, 60..<90)
        let day = OverlapDay(pair: cities, at: now)
        let first = try XCTUnwrap(day.firstSlot(length: 30, now: now))
        let second = try XCTUnwrap(day.firstSlot(length: 30, now: now, after: first.end))
        XCTAssertEqual(second.start.timeIntervalSince(first.start), 3600)
        XCTAssertEqual(cities.right.localMinute(first.start), cities.right.localMinute(second.start))
        XCTAssertTrue(cities.right.needsOffsets(first))
        XCTAssertTrue(cities.right.needsOffsets(second))
        XCTAssertTrue(cities.copied(first).contains("UTC−04:00"))
        XCTAssertTrue(cities.copied(second).contains("UTC−05:00"))
        XCTAssertNil(day.firstSlot(length: 60, now: now))
    }

    func testHalfHourFallBackIsDisambiguated() throws {
        let city = try XCTUnwrap(OverlapCity("Australia/Lord_Howe"))
        let first = utc("2026-04-04T14:45:00")
        let second = first+1800
        XCTAssertEqual(city.localMinute(first), city.localMinute(second))
        XCTAssertNotEqual(city.offset(first), city.offset(second))
        XCTAssertTrue(city.repeated(first))
        XCTAssertTrue(city.repeated(second))
        XCTAssertFalse(city.repeated(second+1800))
    }
}
