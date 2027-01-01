import XCTest
@testable import Desk

/// Relative, synthetic components only. No access to files, panels, or a desktop session.
final class PersonalFileCaptionTests: XCTestCase {
    func testMatchingPDFsUseOnlyTheirImmediateFolders() {
        let labels = PersonalFileCaption.captions(for: [
            "Dersler/Fizik/Özet.pdf", "Dersler/Kimya/Özet.pdf", "Dersler/Kimya/Özet.md"
        ])
        XCTAssertEqual(labels.map(\.name), ["Özet.pdf", "Özet.pdf", "Özet.md"])
        XCTAssertEqual(labels.map(\.folder), ["Fizik", "Kimya", nil])
        XCTAssertEqual(labels.map(\.spoken), ["Özet.pdf · Fizik", "Özet.pdf · Kimya", "Özet.md"])
    }

    func testCollisionAcrossPagesDisappearsAfterRemoval() {
        var paths = ["A/Notes.pdf", "A/Map.jpg", "B/List.md", "B/Notes.pdf"]
        let labels = PersonalFileCaption.captions(for: paths)
        XCTAssertEqual(labels.map(\.spoken), ["Notes.pdf · A", "Map.jpg", "List.md", "Notes.pdf · B"])
        paths.remove(at: 0)
        XCTAssertEqual(PersonalFileCaption.captions(for: paths).map(\.spoken), ["Map.jpg", "List.md", "Notes.pdf"])
    }

    func testRepeatedFolderNamesDoNotRevealAncestors() {
        let labels = PersonalFileCaption.captions(for: ["A/Notes/Lab.pdf", "B/Notes/Lab.pdf"])
        XCTAssertEqual(labels.map(\.spoken), ["Lab.pdf · Notes · 1", "Lab.pdf · Notes · 2"])
    }

    func testNarrowRowKeepsFullSpokenNames() {
        let name = "Dönem sonu laboratuvar değerlendirmesi.pdf"
        let page = PersonalFilePage(items: 3, selected: 0)
        let row = page.layout(receiving: true, reduced: false)
        XCTAssertEqual(row.width, 280.0 / 3, accuracy: 0.01)
        XCTAssertFalse(row.slot)
        let labels = PersonalFileCaption.captions(for: ["Fizik/" + name, "Kimya/" + name, "Notlar/Liste.md"])
        XCTAssertEqual(labels[1].spoken, name + " · Kimya")
    }

    func testDropSlotOnlyOpensOnThePartialLastPageAndClosesOnCancel() {
        let page = PersonalFilePage(items: 5, selected: 1)
        XCTAssertEqual(page.range, 3..<5)
        XCTAssertTrue(page.layout(receiving: true, reduced: false).slot)
        XCTAssertEqual(page.layout(receiving: true, reduced: false).width, 280.0 / 3, accuracy: 0.01)
        XCTAssertFalse(page.layout(receiving: false, reduced: false).slot)
        XCTAssertEqual(page.layout(receiving: false, reduced: false).width, 140)
        XCTAssertFalse(page.layout(receiving: true, reduced: true).slot)
        XCTAssertEqual(page.layout(receiving: true, reduced: true).width, 140)
        XCTAssertFalse(PersonalFilePage(items: 0, selected: 0).layout(receiving: true, reduced: false).slot)
        XCTAssertFalse(PersonalFilePage(items: 5, selected: 0).layout(receiving: true, reduced: false).slot)
        XCTAssertEqual(page.next(-1), 0)
        XCTAssertEqual(page.range, 3..<5)
    }
}
