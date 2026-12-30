import AppKit
import XCTest
@testable import Desk

final class CardInspectorTests:XCTestCase {
    @MainActor func testInspectorPrefersTheFreeSideAndStaysOnTheSourceDisplay() {
        let area=CGRect(x:-1512,y:35,width:1512,height:903)
        let size=CGSize(width:396,height:550)
        for x in [-1500,-1160,-355] {
            let anchor=CGRect(x:x,y:268,width:300,height:150)
            let frame=CardPanel.position(size,anchor:anchor,in:area)
            XCTAssertTrue(area.insetBy(dx:10,dy:10).contains(frame))
            XCTAssertEqual(frame.size,size)
            XCTAssertFalse(frame.intersects(anchor))
            if x == -355 {XCTAssertLessThan(frame.maxX,anchor.minX)}
            else {XCTAssertGreaterThan(frame.minX,anchor.maxX)}
        }
        let narrow=CGRect(x:42,y:-540,width:340,height:480)
        let compact=CardPanel.position(size,anchor:narrow,in:narrow)
        XCTAssertTrue(narrow.contains(compact))
        XCTAssertGreaterThan(compact.height,0)
    }

    @MainActor func testRemovedCardCannotReplaceSearchDraftOrStartADuplicate() {
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let desk=Desktop(file:LayoutFile(url:file))
        let draft=desk.draft(.timer)
        let removed=Tile(draft.record)
        desk.editing=draft
        desk.query="sayaç"
        desk.show(removed)
        desk.duplicate(removed)
        XCTAssertTrue(desk.editing === draft)
        XCTAssertNil(desk.placement)
        XCTAssertNil(desk.hiddenCardID)
        XCTAssertNil(desk.cardPanel)
        XCTAssertEqual(desk.query,"sayaç")
    }
}
