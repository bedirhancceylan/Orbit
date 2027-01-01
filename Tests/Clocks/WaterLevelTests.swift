import XCTest
@testable import Desk

final class WaterLevelTests: XCTestCase {
    private let places = (0...20).map { Double($0) / 20 }
    private func highest(_ swing: Double, room: Double) -> Double {
        places.map { abs(WaterLevel.lift($0, swing: swing, room: room)) }.max() ?? 0
    }

    func testTheWaterRestsAtEveryWholeGlass() {
        for glass in 1...12 {
            for place in places {
                XCTAssertEqual(WaterLevel.lift(place, swing: Double(glass), room: 40), WaterLevel.lift(place, swing: 0, room: 40), accuracy: 1e-6)
            }
        }
        XCTAssertEqual(highest(4, room: 40), 2.5, accuracy: 0.01)
    }

    func testOneLargerWavePassesBetweenTwoGlasses() {
        XCTAssertGreaterThan(highest(4.5, room: 40), 8)
        // More water pushes it to the right, less to the left.
        XCTAssertEqual(WaterLevel.lift(0.25, swing: 0, room: 2), WaterLevel.lift(0.35, swing: 0.1, room: 2), accuracy: 1e-6)
        XCTAssertEqual(WaterLevel.lift(0.25, swing: 0, room: 2), WaterLevel.lift(0.15, swing: -0.1, room: 2), accuracy: 1e-6)
    }

    func testAnEmptyAndAFullGlassHaveNoWave() {
        for swing in [0, 0.5, 3.2] { XCTAssertEqual(highest(swing, room: 0), 0, accuracy: 1e-9) }
        XCTAssertLessThanOrEqual(highest(0.5, room: 3), 3)
    }
}
