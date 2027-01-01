import AppKit
import XCTest
@testable import Desk

final class KeyboardMarkTests: XCTestCase {
    func testOnlyAKeyBringsTheMark() {
        XCTAssertTrue(KeyboardMark.shows(true, after: .keyDown))
        // A click, a window that becomes active and a control that takes the focus by itself.
        XCTAssertFalse(KeyboardMark.shows(true, after: .leftMouseDown))
        XCTAssertFalse(KeyboardMark.shows(true, after: .leftMouseUp))
        XCTAssertFalse(KeyboardMark.shows(true, after: .appKitDefined))
        XCTAssertFalse(KeyboardMark.shows(true, after: nil))
        // It goes with the focus, also when a key took it away.
        XCTAssertFalse(KeyboardMark.shows(false, after: .keyDown))
    }
}
