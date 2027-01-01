import SwiftUI
import XCTest
@testable import Desk

/// The round scale of the speed test, and where the ink of its card begins.
final class SpeedDialTests: XCTestCase {
    func testEveryLongMarkIsTenTimesTheOneBefore() {
        let places: [(Double, Double)] = [(0, 0), (0.4, 0), (1, 0), (10, 1.0 / 3), (100, 2.0 / 3), (1000, 1), (9400, 1), (.nan, 0), (-3, 0)]
        for (speed, share) in places { XCTAssertEqual(SpeedScale.share(speed), share, accuracy: 1e-9, "\(speed)") }
        XCTAssertEqual(SpeedScale.degrees(0), -135)
        XCTAssertEqual(SpeedScale.degrees(1), 135)
        XCTAssertEqual(SpeedScale.steps, 3 * SpeedScale.decade)
    }

    @MainActor func testTheMarksLightUpOneAfterTheOther() {
        func marks(_ share: Double, run: Double = 1) -> Int {
            var count = 0
            SpeedTicks(share: share, run: run).path(in: CGRect(x: 0, y: 0, width: 100, height: 100)).forEach { if case .move = $0 { count += 1 } }
            return count
        }
        XCTAssertEqual(marks(1), SpeedScale.steps + 1)
        XCTAssertEqual(marks(0), 1, "A result below the first mark still lights it")
        XCTAssertEqual(marks(1, run: 0), 0)
        XCTAssertLessThan(marks(1, run: 0.2), marks(1, run: 0.4))
        XCTAssertLessThan(marks(SpeedScale.share(20)), marks(SpeedScale.share(80)))
        // A spring may shoot over its goal. The marks end with the scale.
        XCTAssertEqual(marks(1.05), SpeedScale.steps + 1)
    }

    @MainActor func testEveryStateKeepsItsDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let states: [(String, MeterSpeedSession.State)] = [
            ("ready", .ready), ("question", .confirming), ("measuring", .measuring), ("stopped", .stopped), ("failed", .failed),
            ("result", .complete(CardSamples.speed, Date(timeIntervalSince1970: 1_798_609_140)))
        ]
        for english in [false, true] {
            OrbitLanguage.english = english
            for (name, state) in states {
                let size = WidgetSize.wide.content
                let card = SensorSpeedFace(state: state).frame(width: size.width, height: size.height).padding(WidgetSize.inset)
                    .background(InkColor.hex(CardLook.ground)).environment(\.colorScheme, .dark)
                CardMotionTests.check(try CardMotionTests.ink(card), "speed \(name) \(english)")
            }
        }
    }
}
