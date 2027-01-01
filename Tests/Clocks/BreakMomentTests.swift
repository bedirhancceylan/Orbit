import XCTest
@testable import Desk

final class BreakMomentTests: XCTestCase {
    func testOnlyABreakThatWasTakenClosesTheRing() {
        var options: [String: String] = [:]
        let start = ClockBreakStart(options)
        ClockBreakStart.take(.eye, at: 1200, &options)
        let once = ClockBreakStart(options)
        ClockBreakStart.take(.both, at: 3000, &options)
        XCTAssertTrue(ClockBreakStart.taken(start, once))
        XCTAssertTrue(ClockBreakStart.taken(once, ClockBreakStart(options)))
        XCTAssertFalse(ClockBreakStart.taken(once, once))
        XCTAssertFalse(ClockBreakStart.taken(once, start), "Starting over is no break")
    }

    func testMinutesAreEnoughAsSoonAsThereIsOne() {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        OrbitLanguage.snapshot = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
        XCTAssertEqual([0, 1, 60, 61, 3000].map { ClockBreakWait.minutes($0) }, ["0 min", "1 min", "1 min", "2 min", "50 min"])
        XCTAssertEqual([0, 42, 60, 119, 660].map { ClockBreath.span($0) }, ["0 s", "42 s", "1 min", "1 min", "11 min"])
    }
}
