import XCTest
@testable import Desk

/// A control that goes away by its own press leaves the keyboard to one that is there.
@MainActor final class KeyboardPassTests: XCTestCase {
    private let undo = WorkNotice.undo("Kaldırıldı") {}, done = WorkNotice.done("Tamam")

    func testTheMenuAndTheWayBackTakeTurns() {
        XCTAssertEqual(WorkHeaderSpot.controls.next(undo), .notice)
        XCTAssertEqual(WorkHeaderSpot.notice.next(nil), .controls)
        // Words without a button hold it until they go.
        XCTAssertEqual(WorkHeaderSpot.controls.next(done), .notice)
        XCTAssertNil(WorkHeaderSpot.notice.next(done))
        // Both are still there.
        XCTAssertNil(WorkHeaderSpot.controls.next(nil))
        XCTAssertNil(WorkHeaderSpot.notice.next(undo))
    }
    /// The keyboard is handed to the button, so a message that waits for it to leave would cover the controls for good.
    func testAMessageLeavesEvenIfTheKeyboardStaysOnIt() {
        XCTAssertEqual(undo.stay(pointer: false, keyboard: false), 6)
        XCTAssertEqual(undo.stay(pointer: false, keyboard: true), 60)
        XCTAssertNil(undo.stay(pointer: true, keyboard: false), "Somebody reaches for it")
        XCTAssertNil(undo.stay(pointer: true, keyboard: true))
    }
    func testTheStopwatchKeepsTheKeyboardOverItsReset() {
        XCTAssertEqual(ClockSpot.reset.stopwatch(canReset: false, undo), .undo)
        XCTAssertEqual(ClockSpot.reset.stopwatch(canReset: false, nil), .start)
        XCTAssertEqual(ClockSpot.undo.stopwatch(canReset: true, nil), .start)
        XCTAssertNil(ClockSpot.reset.stopwatch(canReset: true, nil))
        XCTAssertNil(ClockSpot.undo.stopwatch(canReset: false, undo))
        XCTAssertNil(ClockSpot.start.stopwatch(canReset: false, undo))
    }
    func testACityThatLeavesHandsOnTheKeyboard() {
        XCTAssertEqual(ClockSpot.city("Roma").world(["Paris"], undo), .undo)
        XCTAssertEqual(ClockSpot.city("Roma").world([], nil), .add)
        XCTAssertEqual(ClockSpot.undo.world(["Paris", "Roma"], nil), .add)
        XCTAssertNil(ClockSpot.city("Paris").world(["Paris"], undo))
        XCTAssertNil(ClockSpot.undo.world(["Paris"], undo))
    }
    func testTheWayBackTakesTheKeyboardOnlyFromTheEntryThatHadIt() {
        let tile = Tile(Record(kind: .dropZone)), list = FileList(tile, room: ShelfBoards.perPage)
        tile.workItems = ["/a", "/b", "/c"]
        list.remove("/a")
        XCTAssertEqual(list.notice?.keyboard, false, "Taken off with the pointer")
        list.keyboard = "/c"
        list.remove("/b")
        XCTAssertEqual(list.notice?.keyboard, false, "The keyboard is on another one and stays there")
        list.remove("/c")
        XCTAssertEqual(list.notice?.keyboard, true)
        XCTAssertEqual(list.notice?.button, orbitText("Geri al", "Undo"))
        // It came back and leaves again, this time with the pointer.
        list.notice?.action()
        list.remove("/c")
        XCTAssertEqual(list.notice?.keyboard, false)
    }
}
