import AppKit
import SwiftUI
import XCTest
@testable import Desk

/// The stars wait until somebody can see the sky. Examples and pictures show all of them at once.
@MainActor final class StarArrivalTests: XCTestCase {
    /// Pixels that are nearly white. Only the brighter stars have them, the sky behind never does.
    private func lit(live: Bool, seen: Bool) throws -> Int {
        let sky = StarCard(tile: Tile(Record(kind: .stars)), live: false, visible: seen).environment(\.cardIsLive, live)
        let image = try CardSheetTests.image(sky, CGSize(width: StarField.size.width, height: StarField.size.height), scale: 2, settle: 0.6)
        let bytes = try XCTUnwrap(image.bitmapData)
        var count = 0
        for y in 0..<image.pixelsHigh {
            let row = bytes + y * image.bytesPerRow
            for x in 0..<image.pixelsWide where min(row[x * 4], row[x * 4 + 1], row[x * 4 + 2]) > 150 { count += 1 }
        }
        return count
    }

    func testTheStarsComeOutWhenTheSkyIsSeen() throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "With less motion the whole card only fades in")
        let all = try lit(live: false, seen: false)
        XCTAssertGreaterThan(all, 40, "The seven bright stars alone are more")
        XCTAssertEqual(try lit(live: true, seen: false), 0, "Nobody sees the sky yet")
        let seen = try lit(live: true, seen: true)
        XCTAssertEqual(Double(seen), Double(all), accuracy: Double(all) * 0.02)
    }
}
