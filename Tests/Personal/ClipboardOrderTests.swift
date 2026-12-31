import XCTest
@testable import Desk

final class ClipboardOrderTests: XCTestCase {
    @MainActor func testOnlyTheTwoNewestTextsAfterTheConsentAreShown() {
        var version = 7, text: String? = "Before the consent", types = ["public.utf8-plain-text"]
        let tile = Tile(PanelID.clipboard.record())
        let session = ClipboardSession(tile: tile, input: .init(version: { version }, types: { types }, read: { text }))
        func copy(_ next: String?, _ kind: String = "public.utf8-plain-text") {
            version += 1
            text = next
            types = [kind]
            session.receive()
        }
        session.attach(UUID())
        session.receive()
        XCTAssertTrue(session.entries.isEmpty)
        session.confirm()
        session.receive()
        XCTAssertTrue(session.entries.isEmpty, "The text from before is never read")
        copy("One")
        copy("Two")
        copy("Three")
        XCTAssertEqual(session.entries, ["Three", "Two"])
        copy("A password", "org.nspasteboard.ConcealedType")
        XCTAssertEqual(session.entries, ["Three", "Two"])
        copy("Two")
        XCTAssertEqual(session.entries, ["Two", "Three"], "A repeated text moves up and is not shown twice")
        session.stop()
        XCTAssertTrue(session.entries.isEmpty)
        XCTAssertFalse(tile.trackingClipboard)
        copy("While stopped")
        session.confirm()
        session.receive()
        XCTAssertTrue(session.entries.isEmpty)
        copy("Four")
        XCTAssertEqual(session.entries, ["Four"])
        session.stop()
    }
}
