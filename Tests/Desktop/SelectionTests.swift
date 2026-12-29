import AppKit
import XCTest
@testable import Desk

final class SelectionTests:XCTestCase {
    @MainActor func testDesktopEventSourcesAndForegroundWindows() {
        let base=CGWindowLevelForKey(.desktopWindow),icons=CGWindowLevelForKey(.desktopIconWindow)
        XCTAssertTrue(DesktopMarquee.desktopHit(owner:"com.apple.finder",level:icons))
        XCTAssertTrue(DesktopMarquee.desktopHit(owner:"com.apple.WindowManager",level:base-1))
        XCTAssertTrue(DesktopMarquee.desktopHit(owner:"com.apple.wallpaper.agent",level:base-2))
        XCTAssertFalse(DesktopMarquee.desktopHit(owner:"com.apple.finder",level:0))
        XCTAssertFalse(DesktopMarquee.desktopHit(owner:"com.apple.dock",level:CGWindowLevelForKey(.dockWindow)))
        XCTAssertFalse(DesktopMarquee.desktopHit(owner:"local.kiyi.desktop",level:icons+1))
    }
    @MainActor func testMissingIconPermissionProtectsBothScreenEdges() throws {
        let screens=[CGRect(x:0,y:48,width:3440,height:1360),CGRect(x:-1280,y:0,width:1280,height:740)]
        let reserved=IconProtection.edgeColumns(screens)
        XCTAssertEqual(reserved.count,4)
        for s in screens {
            let solver=FreePlacement(in:s,size:CGSize(width:352,height:352),avoiding:reserved)
            let left=try XCTUnwrap(solver.nearest(to:s.origin))
            let right=try XCTUnwrap(solver.nearest(to:CGPoint(x:s.maxX,y:s.maxY)))
            XCTAssertEqual(left.x,s.minX+142)
            XCTAssertEqual(right.x+352,s.maxX-142)
        }
    }

    @MainActor func testBatteryOnLeftFolderWithIndependentColumnReservation() throws {
        _=NSApplication.shared
        let area=try XCTUnwrap(NSScreen.main?.visibleFrame)
        guard area.width>=720,area.height>=510 else{throw XCTSkip("Mac ekranı gerekli")}
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:false)
        let desk=Desktop(file:LayoutFile(url:root.appendingPathComponent("layout.json")))
        defer {
            desk.interruptPlacement()
            desk.panels.values.forEach{$0.dispose()}
            desk.flush()
            try? FileManager.default.removeItem(at:root)
        }
        let blocked=CGPoint(x:area.minX+48,y:area.maxY-294)
        var row=PanelID.batteries.record(style:.dusk)
        row.origin=blocked
        desk.protectDesktopColumns=true
        var prefs=Preferences()
        prefs.avoidDesktopIcons=false
        desk.loadArchive(LayoutFile.Archive(items:[row],preferences:prefs,board:OrbitBoard([row])))
        let panel=try XCTUnwrap(desk.panels[row.id])
        // Fallback columns constrain a new gesture, never a saved location.
        XCTAssertEqual(panel.frame.origin,blocked)
        XCTAssertEqual(panel.tile.origin,blocked)
        XCTAssertEqual(panel.frame.minY,blocked.y)
        for icons in [[],[CGRect(x:area.midX,y:area.midY,width:80,height:90)],[]] {
            desk.iconProtection.apply(icons)
            panel.manualMove(blocked)
            XCTAssertEqual(panel.frame.minX,area.minX+142)
            XCTAssertEqual(desk.iconProtection.rects.count,icons.count+2)
            desk.beginPlacement(panel.tile)
            let preview=try XCTUnwrap(desk.placement)
            preview.follow(CGPoint(x:blocked.x+126,y:blocked.y+59))
            XCTAssertEqual(preview.frame.minX,area.minX+142)
            preview.end(at:nil)
        }
    }
}
