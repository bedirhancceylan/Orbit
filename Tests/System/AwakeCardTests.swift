import SwiftUI
import XCTest
@testable import Desk

/// What the stay awake card writes, when its ring moves, and its distance to the edge.
final class AwakeCardTests: XCTestCase {
    private func words(_ seconds: TimeInterval) -> [Int?] {
        let time = MeterCoffee.parts(seconds)
        return [time.hours, time.minutes, time.seconds]
    }
    func testSecondsOnlyCountInTheLastMinute() {
        XCTAssertEqual(words(30 * 60), [0, 30, nil])
        XCTAssertEqual(words(30 * 60 - 1), [0, 30, nil], "A minute that has begun still counts")
        XCTAssertEqual(words(29 * 60), [0, 29, nil])
        XCTAssertEqual(words(60), [0, 1, nil])
        XCTAssertEqual(words(59.4), [0, 1, nil])
        XCTAssertEqual(words(59), [0, 0, 59])
        XCTAssertEqual(words(0.2), [0, 0, 1])
        XCTAssertEqual(words(-5), [0, 0, 0])
        XCTAssertEqual(words(3600), [1, 0, nil])
        XCTAssertEqual(words(3601), [1, 1, nil])
        XCTAssertEqual(words(720 * 60 + 40), [12, 0, nil])
    }

    func testTheRingMovesInStepsThatCanBeSeen() {
        XCTAssertEqual(MeterCoffee.ring(1), 1)
        XCTAssertEqual(MeterCoffee.ring(0), 0)
        XCTAssertEqual(MeterCoffee.ring(1.4), 1)
        XCTAssertGreaterThan(MeterCoffee.ring(0.0001), 0, "It is not empty before the end")
        // Half an hour has 1800 seconds. The ring moves 120 times and not 1800 times.
        let places = Set((0...1800).map { MeterCoffee.ring(1 - Double($0) / 1800) })
        XCTAssertLessThanOrEqual(places.count, 121)
    }

    @MainActor func testTheCupHasItsSteamOnlyInOneOfTwoPictures() throws {
        let plain = try XCTUnwrap(MeterCoffee.cup?.tiffRepresentation), steaming = try XCTUnwrap(MeterCoffee.steaming?.tiffRepresentation)
        XCTAssertNotEqual(plain, steaming)
    }

    @MainActor func testTheCardKeepsItsDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let size = WidgetSize.wide
        for english in [false, true] {
            OrbitLanguage.english = english
            let card = MeterCoffee(tile: Tile(PanelID.caffeine.record(), preview: true), live: false)
                .frame(width: size.sheet.width, height: size.sheet.height).scaleEffect(WidgetSize.sheetZoom)
                .frame(width: size.size.width, height: size.size.height).background(InkColor.hex(CardLook.ground))
            CardMotionTests.check(try CardMotionTests.ink(card), "stay awake \(english)")
        }
    }
}
