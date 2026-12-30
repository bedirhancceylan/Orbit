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
}
