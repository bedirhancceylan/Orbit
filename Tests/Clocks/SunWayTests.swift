import SwiftUI
import XCTest
@testable import Desk

final class SunWayTests: XCTestCase {
    private let room = CGSize(width: 288, height: 88)

    func testTheSunClimbsToNoonAndReachesTheHorizonAtBothEnds() {
        let rise = SunWay.point(0, in: room), noon = SunWay.point(0.5, in: room), set = SunWay.point(1, in: room)
        XCTAssertEqual(rise.y, set.y, accuracy: 1e-9)
        XCTAssertEqual(rise.y, 87, accuracy: 1e-9)
        XCTAssertEqual(noon.x, 144, accuracy: 1e-9)
        // The disc has a radius of seven points and is not cut at the top or at the sides.
        XCTAssertGreaterThanOrEqual(noon.y, 7)
        XCTAssertGreaterThanOrEqual(rise.x, 7)
        XCTAssertLessThanOrEqual(set.x, 281)
        let heights = (0...10).map { SunWay.point(Double($0) / 20, in: room).y }
        XCTAssertEqual(heights, heights.sorted(by: >), "It only climbs until noon")
    }

    func testTheWayBehindTheSunEndsAtTheSun() {
        for place in [0.1, 0.5, 0.93] {
            let end = SunWay.path(to: place, in: room).currentPoint, sun = SunWay.point(place, in: room)
            // SwiftUI Path can store coordinates as Float. Compare both endpoints at the path's precision.
            XCTAssertNotNil(end)
            XCTAssertEqual(Float(end?.x ?? .nan), Float(sun.x))
            XCTAssertEqual(Float(end?.y ?? .nan), Float(sun.y))
        }
    }
}
