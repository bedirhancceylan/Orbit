import SwiftUI
import XCTest
@testable import Desk

/// The cards that count: where their ink begins and what their rare moments wait for.
final class CounterLookTests: XCTestCase {
    private static let now = Date(timeIntervalSince1970: 1_798_609_140)

    @MainActor private func clock(_ kind: Kind, _ options: [String: String] = [:]) -> some View {
        let tile = Tile(Record(kind: kind), preview: true)
        tile.options = options
        return ClockTile(tile: tile, instant: Self.now).padding(WidgetSize.inset).background(InkColor.hex(CardLook.ground))
    }
    @MainActor private func inBothLanguages(_ check: (String) throws -> Void) rethrows {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            try check(english ? "en" : "tr")
        }
    }

    /// Before the start, while it runs, and with more laps than the list can show.
    @MainActor func testTheStopwatchKeepsItsDistanceToTheEdge() throws {
        let running = String(Self.now.timeIntervalSince1970), size = WidgetSize.square.size
        try inBothLanguages { language in
            for (name, options) in [("ready", [:]), ("running", ["elapsed": "83.46", "anchor": running]),
                                    ("laps", ["elapsed": "200.51", "anchor": running, "laps": "34.24,78.95,117.85,150.87,192.07"])] {
                CardMotionTests.check(try CardMotionTests.ink(clock(.stopwatch, options), size), "stopwatch \(name) \(language)", size)
            }
        }
    }

    // MARK: Pomodoro

    @MainActor func testThePomodoroKeepsItsDistanceToTheEdge() throws {
        try inBothLanguages { language in
            for (name, seconds) in [("ready", "0"), ("break", "1560"), ("long break", "7000")] {
                CardMotionTests.check(try CardMotionTests.ink(clock(.pomodoro, ["elapsed": seconds])), "pomodoro \(name) \(language)")
            }
        }
    }
    /// The check belongs to a focus that ran to its end. A phase that was skipped and a break get none.
    func testOnlyACompletedFocusClosesItsRing() {
        typealias Moment = PhaseDial.Moment
        XCTAssertTrue(Moment.completed(.init(step: 0, left: 0.4), .init(step: 1, left: 299.9)))
        XCTAssertTrue(Moment.completed(.init(step: 6, left: 1), .init(step: 7, left: 900)), "The last one before the long break")
        XCTAssertFalse(Moment.completed(.init(step: 0, left: 900), .init(step: 1, left: 300)), "Skipped")
        XCTAssertFalse(Moment.completed(.init(step: 1, left: 0.4), .init(step: 2, left: 1500)), "A break")
        XCTAssertFalse(Moment.completed(.init(step: 0, left: 0.4), .init(step: 3, left: 1500)), "The Mac slept")
        XCTAssertFalse(Moment.completed(.init(step: 1, left: 200), .init(step: 1, left: 199)))
    }

    /// Ten seconds before the end the digits answer once in every second and are at rest in between.
    func testTheLastTenSecondsBeatOnceEach() {
        XCTAssertEqual([1500, 11, 0].map { SecondBeat.count($0) }, [0, 0, 0])
        let beats = (1...10).reversed().map { SecondBeat.count(Double($0)) }
        XCTAssertEqual(beats, (1...10).map(Double.init))
        for beat in beats {
            XCTAssertEqual(SecondBeat.size(beat), 1, accuracy: 1e-9)
            XCTAssertEqual(SecondBeat.size(beat - 0.5), 1.06, accuracy: 1e-9)
        }
    }
}
