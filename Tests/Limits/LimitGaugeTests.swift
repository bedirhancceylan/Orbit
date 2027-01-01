import SwiftUI
import XCTest
@testable import Desk

final class LimitGaugeTests: XCTestCase {
    @MainActor func testUnknownOrRefreshingWindowsAreNotEmptyOrFullBars() {
        for value: Double? in [nil, -.infinity, .nan, -0.1, 101] {
            let w = LimitWindowDisplay(id: 0, label: "", remaining: value, renewal: nil)
            XCTAssertNil(LimitGauge.fraction(w))
        }
        let refreshing = LimitWindowDisplay(id: 1, label: "", remaining: 32, renewal: nil, refreshing: true)
        XCTAssertNil(LimitGauge.fraction(refreshing))
    }

    /// Two windows with the same share look the same, wherever they stand.
    @MainActor func testTheColorFollowsTheValueAndNotThePlace() {
        let plain = InkColor.hex(LimitGauge.plain), low = InkColor.hex(CardLook.caution), last = InkColor.hex(CardLook.critical)
        for (value, expected) in [(100.0, plain), (68, plain), (42, plain), (15, plain), (14.9, low), (5, low), (4.9, last), (0, last)] {
            for place in 0..<3 {
                let window = LimitWindowDisplay(id: place, label: "", remaining: value, renewal: nil)
                XCTAssertEqual(LimitGauge.color(LimitGauge.fraction(window)), expected, "\(value) at \(place)")
            }
        }
        XCTAssertEqual(LimitGauge.color(nil), plain)
    }

    @MainActor func testEachPeriodUsesItsOwnReadingAndStopsAtItsOwnReset() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let report = LimitReading(windows: [
            .init(minutes: 300, remaining: 42, reset: now + 120),
            .init(minutes: 10_080, remaining: 0, reset: now + 60)
        ], date: now)
        let current = report.presentation(at: now)
        XCTAssertEqual(current.map(\.id), [1, 0])
        XCTAssertEqual(current.map { LimitGauge.fraction($0) }, [0, 0.42])
        let renewed = report.presentation(at: now + 60)
        XCTAssertEqual(renewed.map(\.id), [0, 1])
        XCTAssertEqual(renewed.map { LimitGauge.fraction($0) }, [0.42, nil])
        XCTAssertTrue(report.presentation(at: now + 120).allSatisfy { LimitGauge.fraction($0) == nil })
    }

    /// A period that runs out turns red where it stands. The eye finds every period where it was.
    func testAnExhaustedPeriodKeepsItsPlace() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        func report(_ session: Double, _ week: Double) -> LimitReading {
            LimitReading(windows: [.init(minutes: 300, remaining: session, reset: now + 120), .init(minutes: 10_080, remaining: week, reset: now + 60)], date: now)
        }
        for values in [(42.0, 0.0), (0, 42), (0, 0), (100, 100)] {
            XCTAssertEqual(report(values.0, values.1).featured(at: now).map(\.id), [0, 1])
            XCTAssertEqual(report(values.0, values.1).featured(at: now).map(\.remaining), [values.0, values.1])
        }
    }

    @MainActor func testTheTimeOfAResetIsASentence() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let soon = LimitWindowDisplay(id: 0, label: "", remaining: 5, renewal: "15 Kas · 03:13", reset: now + 3 * 3600)
        let days = LimitWindowDisplay(id: 0, label: "", remaining: 5, renewal: "17 Kas", reset: now + 2 * 86400 + 61)
        let due = LimitWindowDisplay(id: 0, label: "", remaining: nil, renewal: "Yenileniyor", refreshing: true, reset: now - 1)
        let none = LimitWindowDisplay(id: 0, label: "", remaining: 5, renewal: nil)
        OrbitLanguage.english = false
        XCTAssertEqual([soon, days, due, none].map { LimitClock.renewal($0, at: now) },
                       ["3 sa sonra yenilenir", "2 g sonra yenilenir", "Yenileniyor", "Yenilenme zamanı yok"])
        OrbitLanguage.english = true
        XCTAssertEqual([soon, days, none].map { LimitClock.renewal($0, at: now) },
                       ["Resets in 3 h", "Resets in 2 d", "No reset time"])
    }
}
