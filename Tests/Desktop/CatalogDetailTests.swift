import XCTest
@testable import Desk

final class CatalogDetailTests:XCTestCase {
    @MainActor func testCompactPreviewUsesOnlyFinalSquareBounds() {
        let card=CGSize(width:352,height:352)
        for size in [CGSize(width:360,height:450),CGSize(width:640,height:680)] {
            let layout=CatalogPreviewLayout(card:card,available:size,hasCaption:false)
            for kind in [Kind.news,.note,.folder,.pulls,.compare,.calculator] {
                let edge=CatalogDetailSample.compactEdge(.tool(kind),scale:layout.scale)
                if size.width==360 {XCTAssertEqual(edge,216)}
                else {XCTAssertNil(edge)}
            }
            XCTAssertNil(CatalogDetailSample.compactEdge(.tool(.trash),scale:layout.scale))
            XCTAssertNil(CatalogDetailSample.compactEdge(.ink(.timer),scale:layout.scale))
            XCTAssertNil(CatalogDetailSample.compactEdge(.panel(.friends),scale:layout.scale))
        }
    }

    @MainActor func testDetailFixturesOnlyCoverTheReviewedDrafts() throws {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let wide:Set<Kind>=[.appTime,.breathe,.password,.speedTest,.trash,.water]
        let square:Set<Kind>=[.apps,.calculator,.clipboard,.compare,.dropTools,.dropZone,.folder,.git,
            .github,.home,.mirror,.news,.note,.photos,.pulls,.reading,.reminders,.revenue,.shortcut,
            .terminal,.uptime,.web]
        let expected=Set(wide.union(square).map(CatalogEntry.tool)).union([.panel(.friends)])
        let all=desk.catalog("",group:.all)
        let fallback=Set(all.filter {CatalogDetailSample.supports($0)})
        let remaining:[Kind]=[.trash,.appTime,.water,.password,.pulls,.compare,.calculator,.news,.note,.folder]
        XCTAssertEqual(fallback,Set(remaining.map(CatalogEntry.tool)))
        XCTAssertTrue(fallback.allSatisfy {CatalogSummaryGroup($0) == nil})
        let migrated=expected.subtracting(fallback)
        XCTAssertEqual(migrated.count,19)
        XCTAssertTrue(migrated.allSatisfy {CatalogSummaryGroup($0) != nil})
        XCTAssertEqual(expected.count,29)
        for item in expected {
            let draft=item.draft(in:desk)
            XCTAssertTrue(draft.isPreview)
            XCTAssertEqual(CatalogEntry(draft),item)
            let size = item == .panel(.friends) ? CGSize(width:386,height:252)
                : CGSize(width:352,height:wide.contains(draft.kind) ? 176:352)
            XCTAssertEqual(draft.size,size)
            XCTAssertTrue(desk.catalog(item.name,group:.all).contains(item))
            XCTAssertNil(draft.desktop)
            XCTAssertFalse(draft.timer.running)
            XCTAssertTrue(desk.items.isEmpty)
        }
        XCTAssertFalse(CatalogDetailSample.supports(.panel(.clipboard)))
        XCTAssertFalse(CatalogDetailSample.supports(.ink(.tasks)))
    }
}
