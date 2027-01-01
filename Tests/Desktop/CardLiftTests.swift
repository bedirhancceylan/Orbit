import AppKit
import XCTest
@testable import Desk

/// What a hand does with a card on the desk. The picture moves, the place never does.
final class CardLiftTests: XCTestCase {
    /// Where a frame is seen while the picture has another size.
    private func seen(_ frame: CGRect, _ scale: CGFloat, _ part: CGPoint) -> CGRect {
        let point = CGPoint(x: frame.minX + frame.width * part.x, y: frame.minY + frame.height * part.y)
        let way = CardHand.scaled(scale, holding: point, from: frame.origin)
        return CGRect(x: frame.minX + way.m41, y: frame.minY + way.m42, width: frame.width * way.m11, height: frame.height * way.m22)
    }

    func testALargerCardBeginsWhereTheSmallerOneWasAndKeepsItsCorner() throws {
        let old = CGRect(x: 100, y: 100, width: 320, height: 168), size = CGSize(width: 400, height: 210)
        for (origin, part) in [(old.origin, CGPoint(x: 0, y: 0)), (CGPoint(x: 20, y: 58), CGPoint(x: 1, y: 1)), (CGPoint(x: 20, y: 100), CGPoint(x: 1, y: 0))] {
            let new = CGRect(origin: origin, size: size), held = try XCTUnwrap(CardHand.held(from: old, to: new))
            XCTAssertEqual(held.part, part)
            let first = seen(new, held.scale, held.part)
            for (a, b) in [(first.minX, old.minX), (first.minY, old.minY), (first.width, old.width), (first.height, old.height)] { XCTAssertEqual(a, b, accuracy: 0.001) }
            XCTAssertTrue(new.contains(first.insetBy(dx: 0.001, dy: 0.001)), "A window never draws outside of itself.")
        }
    }

    func testAnotherShapeOrASmallerCardDoesNotPretendToGrow() {
        let wide = CGRect(x: 0, y: 0, width: 320, height: 168)
        XCTAssertNil(CardHand.held(from: wide, to: CGRect(x: 0, y: 0, width: 320, height: 320)))
        XCTAssertNil(CardHand.held(from: CGRect(x: 0, y: 0, width: 400, height: 210), to: wide))
        XCTAssertNil(CardHand.held(from: .zero, to: wide))
    }

    @MainActor func testAHeldCardGetsAShadowAndItsPlaceStaysTheSame() throws {
        _ = NSApplication.shared
        guard NSScreen.main != nil else { throw XCTSkip("Mac ekranı gerekli") }
        let moves = CardHand.moves, url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        CardHand.moves = { true }
        defer { CardHand.moves = moves }
        let desk = Desktop(file: LayoutFile(url: url)), panel = DeskPanel(Tile(PanelID.batteries.record(style: .dusk)), desk: desk)
        defer { panel.dispose() }
        let frame = panel.frame, origin = panel.tile.origin, children = panel.childWindows?.count ?? 0
        panel.rise()
        XCTAssertNotNil(panel.lift)
        XCTAssertEqual(panel.childWindows?.count ?? 0, children + 1)
        XCTAssertTrue(panel.childWindows?.allSatisfy { $0.ignoresMouseEvents && !$0.canBecomeKey } == true)
        panel.putDown(settling: true)
        XCTAssertNil(panel.lift)
        XCTAssertEqual(panel.frame, frame)
        XCTAssertEqual(panel.tile.origin, origin)
        // A busy Mac can hold the main thread for longer than the shadow needs to fade.
        let limit = Date.now + 10
        while panel.childWindows?.count ?? 0 != children, Date.now < limit { RunLoop.main.run(until: .now + 0.05) }
        XCTAssertEqual(panel.childWindows?.count ?? 0, children)
    }

    /// The desk forgets a removed card at once. Only its window stays until the picture has left.
    @MainActor func testARemovedCardLeavesAndItsWindowGoes() throws {
        _ = NSApplication.shared
        guard NSScreen.main != nil else { throw XCTSkip("Mac ekranı gerekli") }
        let moves = CardHand.moves, root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        CardHand.moves = { true }
        let desk = Desktop(file: LayoutFile(url: root.appendingPathComponent("layout.json")))
        desk.restore()
        defer {
            CardHand.moves = moves
            desk.panels.values.forEach { $0.dispose() }
            desk.flush()
            try? FileManager.default.removeItem(at: root)
        }
        let tile = Tile(PanelID.batteries.record(style: .dusk)), panel = desk.install(tile)
        desk.flush()
        XCTAssertTrue(desk.commitRemoval(tile, everywhere: false, ending: nil))
        XCTAssertNil(desk.panels[tile.id])
        XCTAssertFalse(desk.current.contains(tile.id))
        XCTAssertTrue(panel.ignoresMouseEvents)
        RunLoop.main.run(until: .now + 0.5)
        XCTAssertFalse(panel.isVisible)
        XCTAssertNil(panel.contentView)
    }

    /// The line takes back the removal that it belongs to and goes as soon as another change has its own step back.
    @MainActor func testTheLineOfARemovedCardBringsItBackAndEndsWithTheNextChange() throws {
        _ = NSApplication.shared
        guard NSScreen.main != nil else { throw XCTSkip("Mac ekranı gerekli") }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let desk = Desktop(file: LayoutFile(url: root.appendingPathComponent("layout.json")))
        desk.restore()
        defer {
            desk.panels.values.forEach { $0.dispose() }
            desk.flush()
            try? FileManager.default.removeItem(at: root)
        }
        let tile = Tile(PanelID.batteries.record(style: .dusk)), place = desk.install(tile).frame
        for taken in [true, false] {
            desk.flush()
            XCTAssertTrue(desk.commitRemoval(tile, everywhere: false, ending: nil))
            ReturnLine.offer(at: place, on: desk)
            XCTAssertNotNil(ReturnLine.shown)
            if taken {
                desk.undoLayout()
                XCTAssertEqual(desk.panels[tile.id]?.frame, place)
            } else {
                desk.rememberLayout()
                XCTAssertNil(desk.panels[tile.id])
            }
            XCTAssertNil(ReturnLine.shown)
        }
    }
}
