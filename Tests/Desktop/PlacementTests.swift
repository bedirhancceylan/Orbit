import AppKit
import XCTest
@testable import Desk

final class PlacementTests:XCTestCase {
    func testNegativeMonitorAndFractionalPointClamping() throws {
        let screen=PlacementDisplay(frame:CGRect(x:-1920,y:-160,width:1920,height:1080),
            usable:CGRect(x:-1920,y:-110,width:1920,height:1000),density:2)
        let size=CGSize(width:386,height:252)
        XCTAssertEqual(screen.origin(for:.init(x:-1919,y:-155),size:size),.init(x:-1920,y:-110))
        XCTAssertEqual(screen.origin(for:.init(x:-2,y:910),size:size),.init(x:-386,y:638))
        let point=try XCTUnwrap(screen.origin(for:.init(x:-803.62,y:440.43),size:size))
        XCTAssertEqual(point,CGPoint(x:-996.5,y:314.5))
        XCTAssertNil(screen.origin(for:.zero,size:CGSize(width:2000,height:600)))
        XCTAssertNil(screen.origin(for:.zero,size:CGSize(width:386,height:1001)))
    }

    @MainActor private func isolated(_ run:(Desktop,CGRect)throws->Void) throws {
        _=NSApplication.shared
        guard let area=NSScreen.main?.visibleFrame,area.width>=670,area.height>=450 else{throw XCTSkip("Mac ekranı gerekli")}
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:false)
        let desk=Desktop(file:LayoutFile(url:root.appendingPathComponent("test.json")))
        desk.restore()
        defer {
            desk.interruptPlacement()
            desk.panels.values.forEach{$0.dispose()}
            desk.closeLibrary()
            desk.flush()
            try? FileManager.default.removeItem(at:root)
        }
        try run(desk,area)
    }

    @MainActor private func mouse(_ panel:NSPanel,_ type:NSEvent.EventType,_ local:CGPoint,
                                  flags:NSEvent.ModifierFlags=[]) throws {
        let e=try XCTUnwrap(NSEvent.mouseEvent(with:type,location:local,modifierFlags:flags,
            timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:panel.windowNumber,
            context:nil,eventNumber:0,clickCount:1,pressure:type == .leftMouseUp ? 0:1))
        panel.sendEvent(e)
    }

    @MainActor func testDesktopDragAndLockDoNotDuplicateStudyCard() throws {
        try isolated{desk,bounds in
            let card=Tile(PanelID.friends.record())
            card.origin=CGPoint(x:bounds.minX+25,y:bounds.minY+35)
            let live=desk.install(card)
            let initial=card.origin
            let center=CGPoint(x:193,y:126)
            try mouse(live,.leftMouseDown,center)
            try mouse(live,.leftMouseDragged,CGPoint(x:195,y:127))
            try mouse(live,.leftMouseUp,center)
            XCTAssertEqual(live.frame.origin,initial)
            try mouse(live,.leftMouseDown,center)
            try mouse(live,.leftMouseDragged,CGPoint(x:307,y:199))
            XCTAssertEqual(card.origin,initial)
            XCTAssertTrue(live.hasDrag)
            try mouse(live,.leftMouseUp,center)
            XCTAssertFalse(live.hasDrag)
            XCTAssertEqual(card.origin,CGPoint(x:initial.x+114,y:initial.y+73))
            let moved=card.origin
            try mouse(live,.leftMouseDown,center)
            try mouse(live,.leftMouseDragged,CGPoint(x:237,y:146))
            live.cancelDrag()
            XCTAssertEqual(live.frame.origin,moved)
            card.locked=true
            try mouse(live,.leftMouseDown,center,flags:.option)
            try mouse(live,.leftMouseDragged,CGPoint(x:260,y:126),flags:.option)
            try mouse(live,.leftMouseUp,CGPoint(x:260,y:126),flags:.option)
            XCTAssertEqual(live.frame.origin,moved)
            XCTAssertEqual(desk.items.count,1)
            desk.flush()
            let saved=try XCTUnwrap(try desk.file.load())
            XCTAssertEqual(saved.board?.current.placements.first?.origin,moved)
            XCTAssertEqual(saved.items.first?.locked,true)
            desk.undoLayout()
            XCTAssertEqual(card.origin,initial)
        }
    }

    @MainActor func testTimerButtonDragCommitsReleaseWithoutActivatingIt() throws {
        try isolated {desk,bounds in
            let tile=Tile(PanelID.timer.record(style:.clear))
            tile.timer.tone = .silent
            tile.origin=CGPoint(x:bounds.minX+35,y:bounds.minY+30)
            let panel=desk.install(tile)
            let play=CGPoint(x:42,y:75),initial=tile.origin
            let oldLevel=panel.level
            try mouse(panel,.leftMouseDown,play)
            try mouse(panel,.leftMouseDragged,CGPoint(x:46,y:75))
            XCTAssertEqual(panel.level,.popUpMenu)
            XCTAssertEqual(tile.origin,initial)
            try mouse(panel,.leftMouseDragged,CGPoint(x:130,y:87))
            let release=CGPoint(x:initial.x+135,y:initial.y+130)
            try mouse(panel,.leftMouseUp,panel.convertPoint(fromScreen:release))
            XCTAssertEqual(panel.level,oldLevel)
            XCTAssertEqual(tile.origin,CGPoint(x:release.x-play.x,y:release.y-play.y))
            XCTAssertEqual(tile.timer.phase,.ready)
            XCTAssertFalse(panel.hasDrag)
            XCTAssertEqual(desk.items.count,1)
        }
    }

    @MainActor func testInterruptedDragRestoresLevelAndIgnoresLateRelease() throws {
        try isolated {desk,bounds in
            let tile=Tile(PanelID.timer.record())
            tile.origin=CGPoint(x:bounds.minX+90,y:bounds.minY+75)
            let panel=desk.install(tile)
            let play=CGPoint(x:42,y:75),initial=panel.frame
            for interrupt in [desk.interruptPlacement,panel.conceal,panel.cancelDrag] {
                try mouse(panel,.leftMouseDown,play)
                try mouse(panel,.leftMouseDragged,CGPoint(x:67,y:84))
                XCTAssertNotEqual(panel.frame,initial)
                interrupt()
                try mouse(panel,.leftMouseUp,play)
                XCTAssertFalse(panel.hasDrag)
                XCTAssertEqual(panel.level,DeskPanel.desktopLevel)
                XCTAssertEqual(panel.frame,initial)
                XCTAssertEqual(tile.timer.phase,.ready)
                panel.present()
            }
        }
    }

    @MainActor func testHiddenMemberGetsOnePlacementAndStackMovesTogether() throws {
        try isolated{desk,bounds in
            let a=Tile(PanelID.friends.record()), b=Tile(PanelID.limits.record())
            a.origin=bounds.origin;b.origin=CGPoint(x:bounds.minX+30,y:bounds.minY+50)
            desk.install(a);desk.install(b)
            desk.join(a.id,b.id)
            desk.reveal(b.id)
            XCTAssertNil(desk.panels[a.id])
            let spot=CGPoint(x:bounds.minX+120,y:bounds.minY+100)
            desk.beginPlacement(a)
            let pending=try XCTUnwrap(desk.placement)
            pending.end(at:spot)
            pending.end(at:.zero)
            XCTAssertNil(desk.placement)
            XCTAssertEqual(desk.current.stacks.first?.selected,a.id)
            XCTAssertEqual(desk.panels.count,1)
            XCTAssertEqual(a.origin,spot)
            XCTAssertEqual(b.origin,spot)
            XCTAssertEqual(desk.items.count,2)
            desk.flush()
            let saved=try XCTUnwrap(try desk.file.load())
            XCTAssertEqual(saved.board?.current.placements.map(\.origin),[spot,spot])
        }
    }

    @MainActor func testReadOnlyAndCancellationDoNotMutateLayout() throws {
        try isolated{desk,_ in
            let sample=desk.draft(.friends)
            desk.writable=false
            desk.beginPlacement(sample)
            XCTAssertNil(desk.placement)
            desk.writable=true
            desk.beginPlacement(sample)
            let preview=try XCTUnwrap(desk.placement)
            desk.beginPlacement(desk.draft(.clock))
            XCTAssertTrue(desk.placement===preview)
            desk.interruptPlacement()
            preview.end(at:.zero)
            XCTAssertNil(desk.placement)
            XCTAssertEqual(desk.items.count,0)
            XCTAssertEqual(desk.current.placements.count,0)
        }
    }
}
