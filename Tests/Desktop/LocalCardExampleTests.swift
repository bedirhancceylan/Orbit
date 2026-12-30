import XCTest
@testable import Desk

final class LocalCardExampleTests:XCTestCase {
    @MainActor func testExamplesPreserveTheDesktopRendererAndFootprint() {
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let desk=Desktop(file:LayoutFile(url:file))
        let entries:[CatalogEntry]=[.tool(.music),.panel(.music),.ink(.music),.ink(.network),
                                    .tool(.network),.panel(.network),.tool(.temperature),
                                    .ink(.today),.ink(.limits),.ink(.gap),.panel(.day)]
        for entry in entries {
            let draft=entry.draft(in:desk)
            XCTAssertTrue(entry.hasCardExample)
            XCTAssertTrue(draft.isPreview)
            XCTAssertNil(draft.desktop)
            XCTAssertEqual(entry,CatalogEntry(draft))
            XCTAssertEqual(entry.size,draft.size)
            XCTAssertEqual(draft.size,Tile(draft.record).size)
            XCTAssertEqual(entry.exampleHeight,draft.size.height == draft.size.width ? 320:168)
        }
        XCTAssertEqual(CatalogEntry.tool(.music).size,CGSize(width:320,height:168))
        XCTAssertEqual(CatalogEntry.ink(.today).size,CGSize(width:320,height:320))
        XCTAssertTrue(desk.items.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
    }
}
