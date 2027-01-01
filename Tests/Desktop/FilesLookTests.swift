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

    /// 20 points to the letters and the plates. A list ends where its texts end, so its lower side only keeps more.
    @MainActor private func check<V: View>(_ card: V, _ name: String, exact: [String] = ["left", "right", "top", "bottom"]) throws {
        // Low enough for a plate, which is only one step lighter than the card.
        let size = WidgetSize.wide.size, ink = try CardInk.bounds(card, size, over: 0.09)
        for (side, distance) in [("left", ink.minX), ("right", size.width - ink.maxX), ("top", ink.minY), ("bottom", size.height - ink.maxY)] {
            if exact.contains(side) { XCTAssertEqual(distance, CardLook.inset, accuracy: 2.5, name + " " + side) }
            else { XCTAssertGreaterThanOrEqual(distance, CardLook.inset - 2.5, name + " " + side) }
        }
    }
    @MainActor func testTheFilesKeepTheirDistanceToTheEdge() throws {
        try eachLanguage { try check(panel(.files), "files \($0)") }
    }
    @MainActor func testTheClipboardKeepsItsDistanceToTheEdge() throws {
        try eachLanguage { try check(panel(.clipboard), "clipboard \($0)", exact: ["left", "right", "top"]) }
    }
    @MainActor func testTheDockKeepsItsDistanceToTheEdge() throws {
        try eachLanguage { try check(InkShelfFace.sample, "dock \($0)") }
    }
    @MainActor func testTheLensKeepsItsDistanceToTheEdge() throws {
        try eachLanguage { try check(InkLens(live: false, sample: true), "lens \($0)", exact: ["right", "bottom"]) }
    }
    @MainActor func testTheLensHasTheSameLeftEdgeOnTheDesktopAndInTheCatalog() throws {
        try eachLanguage { language in
            let desktop = try CardInk.bounds(InkLens(live: true), over: 0.09)
            XCTAssertEqual(desktop.minX, CardLook.inset, accuracy: 2.5, "lens desktop \(language) left")
            for active in [false, true] {
                let catalog = InkSurface(state: .lens).environment(\.inkShowcaseActive, active)
                let preview = try CardInk.bounds(catalog, over: 0.09)
                XCTAssertEqual(preview.minX, desktop.minX, "lens \(language) left, active \(active)")
            }
        }
    }
    func testTheLastPageHoldsANewFile() {
        for count in 1...9 { XCTAssertTrue(PersonalFilePage(items: count, selected: count).range.contains(count - 1)) }
    }

    // MARK: Reading list

    func testOnlyALinkThatWasReadGetsALine() {
        for way in stride(from: -1.0, through: 1, by: 0.05) {
            let read = ReadingStep.look(way, read: true), other = ReadingStep.look(way, read: false)
            XCTAssertEqual(other.strike, 0, "A link that only steps aside was not read")
            XCTAssertTrue((0...1).contains(read.strike) && (0...1).contains(read.opacity) && (0...1).contains(other.opacity))
        }
        XCTAssertEqual(ReadingStep.look(0, read: true).opacity, 1)
        XCTAssertEqual(ReadingStep.look(0, read: true).strike, 0)
        XCTAssertEqual(ReadingStep.look(0.35, read: true).strike, 1, accuracy: 1e-9)
        XCTAssertGreaterThan(ReadingStep.look(0.35, read: true).opacity, 0.7, "The line is complete while the words can still be read")
        XCTAssertEqual(ReadingStep.look(1, read: true).opacity, 0)
        XCTAssertEqual(ReadingStep.look(1, read: false).opacity, 0)
    }
    /// Two titles on top of each other cannot be read.
    func testTheNextLinkComesWhenTheLastOneHasGone() {
        for step in stride(from: 0.0, through: 1, by: 0.02) {
            let next = ReadingStep.look(step - 1, read: false).opacity
            XCTAssertLessThan(min(next, ReadingStep.look(step, read: true).opacity), 0.35)
            XCTAssertLessThan(min(next, ReadingStep.look(step, read: false).opacity), 0.35)
        }
        XCTAssertEqual(ReadingStep.look(-1, read: false).opacity, 0)
        XCTAssertEqual(ReadingStep.look(-1, read: false).shift, 14)
        XCTAssertEqual(ReadingStep.look(-1e-12, read: false).shift, 0, accuracy: 1e-6)
    }

    // MARK: Trash

    func testOnlyAnEmptiedTrashGetsTheCheck() {
        XCTAssertTrue(TrashCount.emptied(12, 0))
        XCTAssertFalse(TrashCount.emptied(nil, 0), "A first count did not see anything go")
        XCTAssertFalse(TrashCount.emptied(0, 0) || TrashCount.emptied(12, 3) || TrashCount.emptied(12, nil) || TrashCount.emptied(nil, nil))
    }
    @MainActor func testTheTrashKeepsItsDistanceToTheEdge() throws {
        try eachLanguage { language in
            for items in [0, 12, 480] {
                try check(WorkTrash(count: TrashCount(items: items, date: .now)).padding(WidgetSize.inset), "trash \(items) \(language)", exact: ["top", "bottom"])
            }
        }
    }
}
