import XCTest
@testable import Desk

final class MoonLightTests: XCTestCase {
    private func lit(_ phase: Double) -> Double { 0.5 * (1 - cos(2 * .pi * phase)) }

    func testTheLightOnlyGrowsAndEndsAtThePhaseOfTheDay() {
        for phase in [0.03, 0.25, 0.49, 0.5, 0.51, 0.75, 0.97] {
            let way = (0...20).map { lit(ClockMoonDisk.light(phase, share: Double($0) / 20)) }
            XCTAssertEqual(way[0], 0, accuracy: 1e-9, "It begins without light")
            XCTAssertEqual(way[20], lit(phase), accuracy: 1e-9)
            XCTAssertEqual(way, way.sorted(), "The Moon never becomes full on its way")
            XCTAssertEqual(ClockMoonDisk.light(phase, share: 1), phase, accuracy: 1e-12)
        }
    }

    func testTheLightStaysOnItsSide() {
        for share in [0.1, 0.5, 0.9] {
            XCTAssertLessThan(ClockMoonDisk.light(0.3, share: share), 0.5)
            XCTAssertGreaterThan(ClockMoonDisk.light(0.7, share: share), 0.5)
        }
    }
}
