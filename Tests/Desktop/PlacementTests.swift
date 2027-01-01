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

    func testLegacyCollisionCannotPushAnIntactNeighborOrStealItsSlot() throws {
        let area=CGRect(x:0,y:0,width:900,height:600)
        var screen=PlacementDisplay(frame:area,usable:area,density:1)
        screen.key=7
        let first=CGRect(x:200,y:150,width:118,height:118)
        let colliding=first.offsetBy(dx:20,dy:0)
        let neighbor=first.offsetBy(dx:124,dy:0)
        var occupied=[CGRect]()
        XCTAssertTrue(PlacementDisplay.reserve(first,on:7,displays:[screen],occupied:&occupied))
        XCTAssertFalse(PlacementDisplay.reserve(colliding,on:7,displays:[screen],occupied:&occupied))
        XCTAssertFalse(PlacementDisplay.reserve(neighbor,on:99,displays:[screen],occupied:&occupied))
        XCTAssertTrue(PlacementDisplay.reserve(neighbor,on:nil,displays:[screen],occupied:&occupied))
        XCTAssertEqual(occupied,[first,neighbor])
        let result=try XCTUnwrap(PlacementDisplay.restore(origin:colliding.origin,spot:nil,size:colliding.size,
                                                          displays:[screen],avoiding:occupied))
        XCTAssertFalse(result.blocked(by:occupied))
        XCTAssertEqual(result.origin,CGPoint(x:220,y:26))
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
            XCTAssertEqual(card.origin,moved)
            XCTAssertNotNil(desk.board.undo)
            desk.setPositionLocked(card,false)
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
            XCTAssertTrue(desk.prepareForDeveloperUpdate())
            try mouse(panel,.leftMouseDown,play)
            XCTAssertFalse(desk.prepareForDeveloperUpdate())
            try mouse(panel,.leftMouseDragged,CGPoint(x:46,y:75))
            XCTAssertEqual(panel.level,.popUpMenu)
            XCTAssertTrue(panel.partOfDrag)
            XCTAssertFalse(desk.prepareForDeveloperUpdate())
            XCTAssertEqual(tile.origin,initial)
            try mouse(panel,.leftMouseDragged,CGPoint(x:130,y:87))
            let release=CGPoint(x:initial.x+135,y:initial.y+130)
            try mouse(panel,.leftMouseUp,panel.convertPoint(fromScreen:release))
            XCTAssertEqual(panel.level,oldLevel)
            XCTAssertTrue(desk.prepareForDeveloperUpdate())
            XCTAssertEqual(tile.origin,CGPoint(x:release.x-play.x,y:release.y-play.y))
            XCTAssertEqual(tile.timer.phase,.ready)
            XCTAssertFalse(panel.hasDrag)
            XCTAssertEqual(desk.items.count,1)
        }
    }

    @MainActor func testReopeningAPanelDoesNotRestartItsArrival() throws {
        try isolated { desk, bounds in
            let previous = EndlessMotion.held
            defer { EndlessMotion.held = previous }
            EndlessMotion.held = .init(media: 100, date: 820_497_600)
            let tile = Tile(Record(kind: .convert, origin: bounds.origin))
            let panel = desk.install(tile)
            panel.contentView?.layoutSubtreeIfNeeded()
            let deadline = Date.now + 1
            while !tile.cardArrival.over(at: 101), Date.now < deadline { RunLoop.main.run(until: .now + 0.01) }
            XCTAssertTrue(tile.cardArrival.over(at: 101), "The first host started the wave on the tile")
            XCTAssertTrue(tile.cardArrival.joins(at: 100.01), "Another part joins the same wave")
            let saved = tile.record
            panel.conceal()
            XCTAssertNil(panel.contentView)
            EndlessMotion.held = .init(media: 100.2, date: 820_497_600.2)
            panel.present()
            XCTAssertNotNil(panel.contentView)
            XCTAssertFalse(tile.cardArrival.joins(at: 100.2), "Even a quick hide and show ends the wave")
            XCTAssertEqual(tile.record, saved)
            let restored = Tile(saved)
            restored.cardArrival.conceal()
            XCTAssertTrue(restored.cardArrival.joins(at: 101), "A fresh tile hidden before its first reading still arrives")
        }
    }

    @MainActor func testQuickStackRoundTripDoesNotRestartArrival() throws {
        try isolated { desk, bounds in
            let previous = EndlessMotion.held
            defer { EndlessMotion.held = previous }
            EndlessMotion.held = .init(media: 100, date: 820_497_600)
            let a = Tile(Record(kind: .convert, origin: bounds.origin, locked: false))
            let b = Tile(Record(kind: .convert, origin: bounds.origin, locked: false))
            for tile in [a, b] { desk.track(tile, restoring: false) }
            desk.board = OrbitBoard([a.record, b.record])
            desk.join(a.id, b.id)
            let first = try XCTUnwrap(desk.panels[a.id])
            XCTAssertNil(desk.panels[b.id])
            XCTAssertTrue(a.cardArrival.joins(at: 100))

            EndlessMotion.held = .init(media: 100.1, date: 820_497_600.1)
            desk.rotate(a.id, by: 1)
            XCTAssertNil(desk.panels[a.id])
            XCTAssertNil(first.contentView)
            XCTAssertTrue(desk.panels[b.id]?.tile === b)
            XCTAssertTrue(b.cardArrival.joins(at: 100.1), "The other card gets its own first arrival")

            EndlessMotion.held = .init(media: 100.2, date: 820_497_600.2)
            desk.reveal(a.id)
            let returned = try XCTUnwrap(desk.panels[a.id])
            XCTAssertNil(desk.panels[b.id])
            XCTAssertTrue(returned !== first && returned.tile === a)
            XCTAssertFalse(a.cardArrival.joins(at: 100.2), "Returning within the original wave must not replay it")
            XCTAssertFalse(b.cardArrival.joins(at: 100.2), "Leaving the stack view ends the second wave too")
        }
    }

    @MainActor func testInterruptedDragRestoresLevelAndIgnoresLateRelease() throws {
        try isolated {desk,bounds in
            let tile=Tile(PanelID.timer.record())
            tile.origin=CGPoint(x:bounds.minX+90,y:bounds.minY+75)
            let panel=desk.install(tile)
            let play=CGPoint(x:42,y:75),initial=panel.frame
            defer {desk.displayRetry?.cancel()}
            let interruptions:[()->Void]=[{desk.interruptPlacement()},{panel.conceal()},{panel.cancelDrag()},{desk.displays()}]
            for interrupt in interruptions {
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

    @MainActor func testPositionLockBlocksDirectAndHiddenStackMovesWithoutTouchingUndo() {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let desk=Desktop(file:LayoutFile(url:url))
        let a=Tile(PanelID.clock.record()),b=Tile(PanelID.clock.record())
        a.origin=CGPoint(x:180,y:72)
        b.origin=CGPoint(x:500,y:72)
        for tile in [a,b] {desk.track(tile,restoring:false)}
        desk.board=OrbitBoard([a.record,b.record])
        let initial=desk.current
        desk.setPositionLocked(a,true)
        XCTAssertFalse(desk.canPlace(a))
        desk.beginPlacement(a)
        desk.pin(a,at:.zero)
        desk.join(a.id,b.id)
        XCTAssertNil(desk.placement)
        XCTAssertNil(desk.board.undo)
        XCTAssertEqual(a.origin,initial.placements[0].origin)
        XCTAssertTrue(desk.canPlace(Tile(a.record,preview:true)))
        desk.setPositionLocked(a,false)
        XCTAssertTrue(desk.board.current.merge(a.id,into:b.id,sizes:[a.id:a.scaled,b.id:b.scaled]))
        a.origin=b.origin
        desk.setPositionLocked(b,true)
        desk.board.undo=initial
        XCTAssertFalse(desk.canPlace(a))
        XCTAssertFalse(desk.canPlace(b))
        desk.beginPlacement(a)
        XCTAssertNil(desk.placement)
        desk.setPositionLocked(b,false)
        XCTAssertTrue(desk.canPlace(a))
        XCTAssertEqual(desk.board.undo,initial)
        XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
    }

    @MainActor func testLockOrDisplayChangeCancelsLatePlacement() throws {
        try isolated {desk,bounds in
            let t=Tile(PanelID.timer.record())
            t.origin=CGPoint(x:bounds.minX+80,y:bounds.minY+80)
            let panel=desk.install(t)
            let initial=panel.frame
            desk.beginPlacement(t)
            let preview=try XCTUnwrap(desk.placement)
            desk.setPositionLocked(t,true)
            preview.end(at:CGPoint(x:bounds.midX,y:bounds.midY))
            XCTAssertFalse(panel.manualMove(bounds.origin))
            XCTAssertEqual(panel.frame,initial)
            XCTAssertNil(desk.board.undo)
            desk.setPositionLocked(t,false)
            desk.beginPlacement(t)
            let second=try XCTUnwrap(desk.placement)
            desk.displays()
            defer {desk.displayRetry?.cancel()}
            XCTAssertNil(desk.placement)
            second.end(at:bounds.origin)
            XCTAssertEqual(t.origin,initial.origin)
            XCTAssertEqual(panel.frame,initial)
            XCTAssertNil(desk.board.undo)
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
