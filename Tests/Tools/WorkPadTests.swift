import AppKit
import XCTest
@testable import Desk

/// The text view of the note card: its looks never change the text and every note
/// keeps its own steps.
final class WorkPadTests: XCTestCase {
    @MainActor private func pad(_ text: String, _ look: WorkPadLook = .init()) -> WorkPadView {
        let view = WorkPadView(frame: NSRect(x: 0, y: 0, width: 288, height: 248))
        view.isRichText = false
        view.allowsUndo = true
        view.look = look
        view.show(text)
        return view
    }
    @MainActor private func points(_ view: WorkPadView, at place: Int) throws -> CGFloat {
        try XCTUnwrap(view.textStorage?.attribute(.font, at: place, effectiveRange: nil) as? NSFont).pointSize
    }

    @MainActor func testLooksNeverChangeTheText() {
        for text in ["", "Şubat\nÇiçek ğüıİ\n", "👩‍👩‍👧 gün\r\nsu\n\n", String(repeating: "a", count: 61) + "\nb", "\n\n"] {
            let view = pad(text)
            XCTAssertEqual(view.string, text)
            for font in WorkPadLook.designs.indices {
                view.look = WorkPadLook(ink: 4, font: font, size: 32, dark: false)
                view.paint(all: true)
                XCTAssertEqual(view.string, text)
            }
        }
    }
    @MainActor func testOnlyAShortFirstLineIsLarge() throws {
        let view = pad("Başlık\nGövde")
        XCTAssertEqual(try points(view, at: 0), 28)
        XCTAssertEqual(try points(view, at: 7), 18)
        view.look = WorkPadLook(size: 32)
        view.paint(all: true)
        XCTAssertEqual(try points(view, at: 0), 36)
        XCTAssertEqual(try points(view, at: 7), 32)
        let long = pad(String(repeating: "a", count: 61) + "\nb")
        XCTAssertEqual(try points(long, at: 0), 18)
    }
    @MainActor func testTheLookFollowsTheWriting() throws {
        let view = pad("Başlık")
        view.setSelectedRange(NSRange(location: 6, length: 0))
        XCTAssertEqual((view.typingAttributes[.font] as? NSFont)?.pointSize, 28)
        view.insertText("\nsu", replacementRange: NSRange(location: 6, length: 0))
        XCTAssertEqual(view.string, "Başlık\nsu")
        XCTAssertEqual(try points(view, at: 7), 18)
        XCTAssertEqual((view.typingAttributes[.font] as? NSFont)?.pointSize, 18)
        // Without the break the second line is part of the headline.
        view.setSelectedRange(NSRange(location: 6, length: 1))
        view.deleteBackward(nil)
        XCTAssertEqual(view.string, "Başlıksu")
        XCTAssertEqual(try points(view, at: 7), 28)
    }
    @MainActor func testUnfinishedLettersOfAnInputMethodStay() {
        let view = pad("a")
        view.setMarkedText("か", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 0))
        XCTAssertTrue(view.hasMarkedText())
        view.paint(all: false)
        XCTAssertTrue(view.hasMarkedText())
        view.unmarkText()
        XCTAssertEqual(view.string, "aか")
    }
    @MainActor func testUndoStaysInsideOneNote() throws {
        let view = pad("Bir")
        view.insertText(" iki", replacementRange: NSRange(location: 3, length: 0))
        XCTAssertEqual(view.string, "Bir iki")
        view.show("Başka not")
        XCTAssertEqual(try XCTUnwrap(view.undoManager).canUndo, false)
        view.undoManager?.undo()
        XCTAssertEqual(view.string, "Başka not")
    }
}
