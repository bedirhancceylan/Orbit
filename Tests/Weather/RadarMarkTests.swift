import XCTest
@testable import Desk

final class RadarMarkTests: XCTestCase {
    func testTheBarsOfTheHourFillTheRowWithEqualGaps() {
        for count in 1...13 {
            let bars = (0..<count).map { RadarFace.bar($0, of: count) }
            XCTAssertEqual(bars[0].x, 0)
            XCTAssertEqual(bars[count - 1].x + bars[count - 1].width, 288, accuracy: 1e-6, "The last one ends at the edge")
            for (left, right) in zip(bars, bars.dropFirst()) {
                XCTAssertEqual(right.x - left.x - left.width, 4, accuracy: 1e-6)
                XCTAssertEqual(left.width, right.width)
            }
        }
    }
}
