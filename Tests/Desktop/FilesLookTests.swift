import SwiftUI
import XCTest
@testable import Desk

/// Where the ink of the cards for files and texts begins, and where their motions lead.
final class FilesLookTests: XCTestCase {
    @MainActor private func eachLanguage(_ draw: (String) throws -> Void) rethrows {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            try draw(english ? "en" : "tr")
        }
    }
    /// A card that is drawn on the sheet of the panels, in the size that it has on the desktop.
    @MainActor private func panel(_ id: PanelID, _ change: (Tile) -> Void = { _ in }) -> some View {
        let tile = Tile(id.record(style: .dusk), preview: true)
        change(tile)
        return PersonalFace(tile: tile, id: id).frame(width: id.room.width, height: id.room.height)
            .scaleEffect(WidgetSize.width / id.room.width).frame(width: WidgetSize.width, height: WidgetSize.wide.height)
            .background(InkColor.hex(CardLook.ground))
    }

    @MainActor func testTheFilesKeepTheirDistanceToTheEdge() throws {
        try eachLanguage { CardMotionTests.check(try CardMotionTests.ink(panel(.files)), "files \($0)") }
    }
    /// A list ends where its texts end, so only its other three sides are fixed.
    @MainActor private func checkList(_ ink: CGRect, _ name: String, _ size: CGSize = WidgetSize.wide.size, inset: CGFloat = CardLook.inset) {
        for (side, distance) in [("left", ink.minX), ("right", size.width - ink.maxX), ("top", ink.minY)] {
            XCTAssertEqual(distance, inset, accuracy: 2, name + " " + side)
        }
        XCTAssertGreaterThanOrEqual(size.height - ink.maxY, inset - 2, name + " bottom")
    }
    @MainActor func testTheClipboardKeepsItsDistanceToTheEdge() throws {
        try eachLanguage { checkList(try CardMotionTests.ink(panel(.clipboard)), "clipboard \($0)") }
    }
    func testTheLastPageHoldsANewFile() {
        for count in 1...9 { XCTAssertTrue(PersonalFilePage(items: count, selected: count).range.contains(count - 1)) }
    }
}
