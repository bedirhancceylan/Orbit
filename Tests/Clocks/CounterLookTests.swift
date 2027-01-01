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
}
