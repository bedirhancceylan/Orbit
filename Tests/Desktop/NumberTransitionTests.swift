import SwiftUI
import XCTest
@testable import Desk

final class NumberTransitionTests: XCTestCase {
    /// The numeric transition of the system keeps a picture of every size that it draws, so
    /// the memory of a desk that stays open for days grows with each change of a number.
    func testNoViewUsesTheNumericTransitionOfTheSystem() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThan(files.count, 100)
        for file in files {
            XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains(".numericText"), file.lastPathComponent + " should use .number")
        }
    }

    /// A reading arrives between two ticks of the card. Its numbers stay in sight.
    @MainActor func testAReadingThatIsNewerThanTheClockOfTheCardIsShown() {
        let tick = Date(timeIntervalSince1970: 1_798_609_140), arrived = tick + 0.9
        let reading = LimitReading(windows: [.init(minutes: 300, remaining: 61, reset: tick + 9000),
                                             .init(minutes: 10080, remaining: 91, reset: tick + 260_000)], date: arrived)
        for moment in [tick, tick + 1, tick + 60] {
            XCTAssertEqual(reading.weekly(at: moment)?.remaining, 91)
            XCTAssertEqual(reading.session(at: moment)?.remaining, 61)
            let data = LimitRingData(weekly: reading.weekly(at: moment), session: reading.session(at: moment), measured: arrived)
            XCTAssertTrue(data.current(at: moment))
            let rings = PairedLimits(providers: [.codex, .claude], data: [.codex: data, .claude: data], live: false, select: { _ in }, date: moment).rings
            XCTAssertEqual(rings.map(\.level), [0.91, 0.91], "The water does not fall and rise again")
            XCTAssertNotEqual(LimitClock.age(arrived, at: moment), "—")
        }
        // The clock of the Mac was set back. Nobody knows how old the reading is.
        XCTAssertNil(reading.weekly(at: tick - 60)?.remaining)
        XCTAssertEqual(LimitClock.age(arrived, at: tick - 60), "—")
    }
}
