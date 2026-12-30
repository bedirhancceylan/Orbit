import XCTest
@testable import Desk

final class CatalogDetailTests:XCTestCase {
    @MainActor private func desk()->Desktop {
        Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
    }

    @MainActor func testDetailViewOnlyScalesTheCard() {
        for item in desk().catalog("",group:.all) {
            for size in [CGSize(width:360,height:450),CGSize(width:640,height:680),CGSize(width:1060,height:752)] {
                for caption in [false,true] {
                    let layout=CatalogPreviewLayout(card:item.size,available:size,hasCaption:caption)
                    XCTAssertGreaterThan(layout.scale,0,item.dragKey)
                    XCTAssertLessThanOrEqual(layout.scale,1,item.dragKey)
                    XCTAssertLessThanOrEqual(item.size.width*layout.scale,layout.width,item.dragKey)
                    XCTAssertLessThanOrEqual(item.size.height*layout.scale,size.height,item.dragKey)
                }
            }
        }
    }

    @MainActor func testCatalogShowsTheFootprintOfThePlacedCard() {
        let desk=desk()
        for item in desk.catalog("",group:.all) {
            let draft=item.draft(in:desk)
            XCTAssertTrue(draft.isPreview && draft.showsExample,item.dragKey)
            XCTAssertNil(draft.desktop)
            XCTAssertEqual(CatalogEntry(draft),item)
            XCTAssertEqual(draft.size,item.size,item.dragKey)
            XCTAssertEqual(Tile(draft.record).size,draft.size,item.dragKey)
            let area=CatalogArtwork.footprint(item.size)
            XCTAssertEqual(area.height/area.width,item.size.height/item.size.width,accuracy:0.01,item.dragKey)
            XCTAssertEqual(max(area.width,area.height),CatalogArtwork.width,item.dragKey)
        }
        XCTAssertTrue(desk.items.isEmpty)
    }

    /// Sample notes, files and laps may never turn into the owner's content.
    @MainActor func testExampleContentNeverEntersARecord() {
        let desk=desk()
        var populated=0
        for item in desk.catalog("",group:.all) {
            let draft=item.draft(in:desk)
            populated+=draft.samples.isEmpty ? 0:1
            for (key,value) in draft.samples {
                XCTAssertEqual(draft.options[key],value,item.dragKey)
                XCTAssertNil(draft.record.options[key],item.dragKey)
            }
            let placed=Tile(draft.record)
            XCTAssertTrue(placed.samples.isEmpty,item.dragKey)
            XCTAssertFalse(placed.showsExample)
            XCTAssertTrue(placed.workItems.isEmpty,item.dragKey)
        }
        XCTAssertGreaterThan(populated,8)
    }

    @MainActor func testOwnedContentIsNeverReplacedByAnExample() {
        var row=Record(kind:.note)
        row.options["workItems"]="[\"Kendi notum\"]"
        XCTAssertEqual(Tile(row,preview:true,example:true).workItems,["Kendi notum"])
        // Moving or reviewing a stored card is not an example.
        XCTAssertTrue(Tile(Record(kind:.note),preview:true).workItems.isEmpty)
        // The example of a stored card keeps its face and material only.
        let tile=Tile(row)
        tile.finish = .clear
        let example=tile.example
        XCTAssertEqual(example.finish,.clear)
        XCTAssertNotEqual(example.workItems,["Kendi notum"])
        XCTAssertNotEqual(example.id,tile.id)
    }
}
