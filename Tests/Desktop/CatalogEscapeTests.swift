import AppKit
import XCTest
@testable import Desk

final class CatalogEscapeTests:XCTestCase {
    @MainActor func testRawEscapeClosesOnlyTheDetailAndKeepsTheSearch() throws {
        _ = NSApplication.shared
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let desk=Desktop(file:LayoutFile(url:file))
        let win=CatalogWindow(contentRect:CGRect(x:0,y:0,width:610,height:510),styleMask:.borderless,backing:.buffered,defer:false)
        win.isReleasedWhenClosed=false
        win.owner=desk
        desk.window=win
        defer {desk.window=nil;win.close()}
        desk.query="servis"
        desk.editing=desk.draft(.shuttle)
        let escape=try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:1,
            windowNumber:win.windowNumber,context:nil,characters:"\u{1b}",charactersIgnoringModifiers:"\u{1b}",isARepeat:false,keyCode:53))
        win.sendEvent(escape)
        XCTAssertNil(desk.editing)
        XCTAssertEqual(desk.query,"servis")
        XCTAssertTrue(desk.items.isEmpty)
        XCTAssertTrue(desk.window === win)
    }
}
