import AppKit
import XCTest
@testable import Desk

final class FinderStabilityTests:XCTestCase {
    @MainActor private func isolated(_ run:(Desktop,CGRect)throws->Void) throws {
        _=NSApplication.shared
        let bounds=try XCTUnwrap(NSScreen.main?.visibleFrame)
        guard bounds.width>=860,bounds.height>=510 else{throw XCTSkip("En az 860 × 510 pt gerekli")}
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let desk=Desktop(file:LayoutFile(url:root.appendingPathComponent("layout.json")))
        desk.restore()
        desk.iconProtection.start(desk,observeFinder:false)
        defer {
            desk.iconProtection.stop()
            desk.items.filter{$0.timer.running}.forEach{$0.reset()}
            desk.tick()
            desk.flush()
            desk.panels.values.forEach{$0.dispose()}
            try? FileManager.default.removeItem(at:root)
        }
        try run(desk,bounds)
    }

    // The same Finder gate, projection and archive used by the desktop can
    // run without a WindowServer. Only the display and icon data are synthetic.
    @MainActor func testHeadlessTenCardsHundredDropsFiftyFilesAndDiskStability() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let desk=Desktop(file:LayoutFile(url:root.appendingPathComponent("layout.json")))
        desk.restore()
        desk.iconProtection.start(desk,observeFinder:false)
        defer {
            desk.iconProtection.stop()
            try? FileManager.default.removeItem(at:root)
        }
        let area=CGRect(x:0,y:0,width:1100,height:620)
        var display=PlacementDisplay(frame:area,usable:area,density:2)
        display.key=4
        let tiles=(0..<10).map { i -> Tile in
            var row=PanelID.timer.record()
            row.scale=0.65
            row.locked=i.isMultiple(of:2)
            row.origin=CGPoint(x:40+250*(i%4),y:40+190*(i/4))
            row.spot=ScreenSpot(screen:4,bounds:area,rect:CGRect(origin:row.origin,size:Tile(row,preview:true).windowSize))
            row.options["note"]="test \(i)"
            row.timer.tone = .silent
            if i==1 {row.timer.start(minutes:90,at:.now)}
            let tile=Tile(row)
            desk.track(tile,restoring:false)
            return tile
        }
        let rows=tiles.map(\.record)
        desk.board=OrbitBoard(rows)
        desk.rememberLayout()
        desk.flush()
        let homes=tiles.map{CGRect(origin:$0.origin,size:$0.windowSize)}
        let board=desk.board,sequence=desk.sequence,original=try Data(contentsOf:desk.file.url)
        XCTAssertNil(desk.preferences.autoMoveWidgets)
        XCTAssertTrue(rows[1].timer.running)
        let watcher=desk.iconProtection
        @MainActor func projections()->[CGRect] {
            tiles.indices.map { i in
                desk.iconProjection(for:tiles[i],frame:homes[i],home:homes[i],display:display,
                                    obstacles:homes.filter{$0 != homes[i]}) ?? homes[i]
            }
        }
        @MainActor func drop(_ boxes:[CGRect],at t:Double) {
            let stale=watcher.observation(at:t)
            watcher.finderDrop()
            watcher.receive(.success(.init(boxes:[],incomplete:false)),from:stale,at:t+0.1)
            watcher.accept(.init(boxes:boxes,incomplete:true),at:t+0.2)
            watcher.accept(.init(boxes:boxes,incomplete:false),at:t+0.4)
            XCTAssertNil(watcher.stableRects)
            watcher.accept(.init(boxes:boxes.reversed(),incomplete:false),at:t+1)
            XCTAssertEqual(watcher.stableRects?.count,boxes.count)
            XCTAssertEqual(projections(),homes)
            XCTAssertEqual(tiles.map(\.record),rows)
            XCTAssertEqual(desk.board,board)
        }
        for i in 0..<100 {
            let home=homes[i%10]
            let icon=CGRect(x:home.maxX-CGFloat(6+i/10),y:home.midY,width:22,height:20)
            drop([icon],at:Double(i)*2)
        }
        let files=(0..<50).map { i -> CGRect in
            let home=homes[i%10]
            return CGRect(x:home.minX+CGFloat(i/10)*20,y:home.minY+10,width:16,height:20)
        }
        drop(files,at:200)
        RunLoop.main.run(until:Date().addingTimeInterval(0.20))
        XCTAssertEqual(desk.sequence,sequence)
        XCTAssertEqual(try Data(contentsOf:desk.file.url),original)
        let reopened=try XCTUnwrap(try LayoutFile(url:desk.file.url).load())
        XCTAssertEqual(reopened.board,board)
        XCTAssertEqual(reopened.items,rows)
        // Positive control: the identical production path must now resolve
        // a real overlap on an unlocked card while ignoring its locked peer.
        let hits=[0,1].map{CGRect(x:homes[$0].maxX-4,y:homes[$0].midY,width:10,height:10)}
        drop(hits,at:202)
        desk.preferences.autoMoveWidgets=true
        var expected=homes
        expected[1]=homes[1].offsetBy(dx:-20,dy:0)
        XCTAssertEqual(projections(),expected)
        XCTAssertEqual(tiles.map(\.record),rows)
    }

    // On 39817e4 a single reply moved this locked window 28 pt to the
    // left. The debounced write then replaced both archive coordinates.
    @MainActor func testFinderMustNotMoveOrPersistPosition() throws {
        try isolated {desk,bounds in
            let tile=Tile(PanelID.timer.record())
            tile.origin=CGPoint(x:bounds.minX+200,y:bounds.minY+170)
            tile.locked=true
            let panel=desk.install(tile)
            desk.flush()
            let initial=panel.frame,spot=tile.spot,sequence=desk.sequence
            let icon=CGRect(x:initial.maxX-12,y:initial.midY-20,width:50,height:40)
            desk.iconProtection.accept(.init(boxes:[icon],incomplete:false))
            RunLoop.main.run(until:Date().addingTimeInterval(0.35))
            let stored=try XCTUnwrap(try desk.file.load())
            XCTAssertEqual(panel.frame,initial)
            XCTAssertEqual(tile.origin,initial.origin)
            XCTAssertEqual(tile.spot,spot)
            XCTAssertEqual(stored.items[0].origin,initial.origin)
            XCTAssertEqual(stored.board?.current.placements.first?.origin,initial.origin)
            XCTAssertEqual(desk.sequence,sequence)
        }
    }

    @MainActor func testTenCardsHundredDropsFiftyFilesAndRelaunch() throws {
        try isolated {desk,area in
            let origin=CGPoint(x:area.minX+44,y:area.minY+45)
            let cards=(0..<10).map { i -> DeskPanel in
                var r=PanelID.timer.record(style:.clear)
                r.scale=0.65;r.followsStyle=false;r.followsScale=false
                r.label="CS \(i)"
                r.options["note"]="entry \(i)"
                r.locked=i.isMultiple(of:2)
                r.origin=CGPoint(x:origin.x+CGFloat(i%4)*222,y:origin.y+CGFloat(i/4)*190)
                r.timer.tone = .silent
                if i==1 {r.timer.start(minutes:90,at:Date())}
                return desk.install(Tile(r))
            }
            desk.rememberLayout()
            desk.flush()
            let expected=cards.map(\.frame)
            let rows=desk.items.map(\.record)
            let board=desk.board
            let sequence=desk.sequence
            XCTAssertEqual(Set(rows.map(\.id)).count,10)
            XCTAssertTrue(rows[1].timer.running)
            let original=try Data(contentsOf:desk.file.url)
            XCTAssertFalse(String(decoding:original,as:UTF8.self).contains("autoMoveWidgets"))
            @MainActor func unchanged(_ step:Int) {
                XCTAssertEqual(cards.map(\.frame),expected,"drop \(step)")
                XCTAssertEqual(desk.items.map(\.record),rows)
                XCTAssertEqual(desk.board,board)
            }
            let watcher=desk.iconProtection
            // Start on top of each card, pass through the gap between rows,
            // then exercise drops, creation, renaming, reordering and deletion.
            for i in 0..<100 {
                let t=Double(i)*3
                let box=expected[i%10]
                let icon=CGRect(x:box.minX+CGFloat(i/10),y:box.midY-15,width:32,height:30)
                let stale=watcher.observation(at:t)
                watcher.finderDrop()
                watcher.accept(.init(boxes:[icon],incomplete:true),at:t+0.1)
                watcher.receive(.success(.init(boxes:[],incomplete:false)),from:stale,at:t+0.2)
                watcher.accept(.init(boxes:[icon],incomplete:false),at:t+0.4)
                watcher.accept(.init(boxes:[icon],incomplete:false),at:t+1)
                XCTAssertEqual(desk.iconConflicts,[rows[i%10].id])
                unchanged(i)
                let gap=CGRect(x:icon.minX,y:origin.y+140,width:32,height:32)
                watcher.accept(.init(boxes:[gap],incomplete:false),at:t+1.5)
                watcher.accept(.init(boxes:[gap],incomplete:false),at:t+2)
                XCTAssertTrue(desk.iconConflicts.isEmpty)
                unchanged(i)
            }
            let files=(0..<50).map{ i in
                CGRect(x:origin.x+CGFloat(i%10)*73,y:origin.y+CGFloat(i/10)*65,width:60,height:58)
            }
            watcher.accept(.init(boxes:files,incomplete:false),at:301)
            watcher.accept(.init(boxes:files.reversed(),incomplete:false),at:302)
            desk.reconcile()
            RunLoop.main.run(until:Date().addingTimeInterval(0.24))
            unchanged(101)
            XCTAssertEqual(sequence,desk.sequence)
            XCTAssertEqual(try Data(contentsOf:desk.file.url),original)
            desk.flush()
            let saved=try XCTUnwrap(try LayoutFile(url:desk.file.url).load())
            XCTAssertEqual(saved.items,rows)
            XCTAssertEqual(saved.board,board)
            desk.loadArchive(saved)
            XCTAssertEqual(desk.items.map(\.record),rows)
            XCTAssertEqual(desk.items.compactMap{desk.panels[$0.id]?.frame},expected)
            // A cold restore has neither the first desktop's panels nor
            // its in-memory Finder cache. Read the actual layout from disk.
            let reopened=Desktop(file:LayoutFile(url:desk.file.url))
            reopened.restore()
            defer {
                reopened.items.filter{$0.timer.running}.forEach{$0.reset()}
                reopened.tick()
                reopened.flush()
                reopened.panels.values.forEach{$0.dispose()}
            }
            XCTAssertEqual(reopened.items.map(\.record),rows)
            XCTAssertEqual(reopened.items.compactMap{reopened.panels[$0.id]?.frame},expected)
            XCTAssertEqual(reopened.snapshot().board,board)
            XCTAssertTrue(reopened.items[1].timer.running)
        }
    }

    @MainActor func testAutomaticMotionIsLocalTemporaryAndStable() throws {
        try isolated {desk,bounds in
            let watcher=desk.iconProtection
            desk.setAutoMoveWidgets(true)
            var time=0.0
            @MainActor func sample(_ boxes:[CGRect],partial:Bool=false) {
                time+=1
                watcher.accept(.init(boxes:boxes,incomplete:partial),at:time)
            }
            @MainActor func add(_ x:CGFloat,locked:Bool=false)->DeskPanel {
                let t=Tile(PanelID.timer.record())
                t.followsScale=false;t.scale=0.65;t.locked=locked
                t.origin=CGPoint(x:bounds.minX+x,y:bounds.minY+180)
                return desk.install(t)
            }
            let a=add(220),b=add(440),c=add(695,locked:true)
            let start=a.frame,other=b.frame,locked=c.frame
            let icon=CGRect(x:start.minX-8,y:start.midY-10,width:16,height:20)
            let box=CGRect(x:locked.minX+5,y:locked.minY+5,width:30,height:30)
            let gap=CGRect(x:other.maxX+1,y:other.minY,width:12,height:12)
            let nearby=[icon,box,gap]
            let preferred=OrbitLocation(a.tile.record)
            desk.rememberLayout()
            let before=desk.board.undo
            desk.flush()
            let sequence=desk.sequence
            sample(nearby,partial:true)
            sample(nearby)
            XCTAssertEqual(a.frame,start)
            sample(nearby.reversed())
            let displaced=a.frame
            XCTAssertNotEqual(displaced,start)
            XCTAssertFalse(displaced.blocked(by:nearby.map{$0.insetBy(dx:-10,dy:-10)}+[other,locked]))
            XCTAssertEqual(b.frame,other) // In the 16 pt margin, no actual overlap.
            XCTAssertEqual(c.frame,locked)
            XCTAssertEqual(desk.iconConflicts,[c.tile.id])
            XCTAssertEqual(desk.sequence,sequence)
            for i in 0..<20 {
                sample(i.isMultiple(of:2) ? nearby:Array(nearby.reversed()))
                desk.reconcile()
                XCTAssertEqual(a.frame,displaced)
                XCTAssertEqual(b.frame,other)
                XCTAssertEqual(c.frame,locked)
            }
            a.tile.finish = .dusk
            a.arrange()
            XCTAssertEqual(a.frame,displaced)
            XCTAssertEqual(a.tile.spot,preferred.spot)
            XCTAssertEqual(desk.board.undo,before)
            desk.flush()
            let saved=try XCTUnwrap(try desk.file.load())
            XCTAssertEqual(saved.items.first?.origin,preferred.origin)
            XCTAssertEqual(saved.board?.current.placements.first?.spot,preferred.spot)
            XCTAssertEqual(saved.preferences?.autoMoveWidgets,true)
            sample([]);sample([])
            XCTAssertEqual(a.frame,displaced)
            sample([])
            XCTAssertEqual(a.frame,start)
            sample([bounds]);sample([bounds])
            XCTAssertTrue(a.canFit && b.canFit && c.canFit)
            XCTAssertEqual([a.frame,b.frame,c.frame],[start,other,locked])
            sample(nearby);sample(nearby)
            XCTAssertEqual(a.frame,displaced)
            let manual=CGPoint(x:bounds.minX+40,y:bounds.minY+8)
            XCTAssertTrue(a.manualMove(manual))
            sample([]);sample([]);sample([])
            XCTAssertEqual(a.frame.origin,manual)
            XCTAssertEqual(a.tile.origin,manual)
            XCTAssertEqual(desk.snapshot().board?.current.placements.first?.origin,manual)
        }
    }

    /// The card reacts after a short debounce. A busy Mac can need longer than
    /// a fixed pause, so wait for the result and assert it afterwards.
    @MainActor private func settle(_ done:()->Bool) {
        let end=Date().addingTimeInterval(3)
        while !done(),Date()<end {RunLoop.main.run(until:Date().addingTimeInterval(0.02))}
    }

    @MainActor func testUnlockAndVisibilityRecheckOnlyConfirmedIcons() throws {
        try isolated {desk,area in
            let t=Tile(PanelID.timer.record())
            t.origin=CGPoint(x:area.minX+235,y:area.minY+180)
            t.locked=true
            let panel=desk.install(t)
            let home=panel.frame
            let hit=FinderIcons.Snapshot(boxes:[CGRect(x:home.maxX-4,y:home.midY,width:8,height:8)],incomplete:false)
            let watcher=desk.iconProtection
            desk.setAutoMoveWidgets(true)
            watcher.accept(hit,at:1);watcher.accept(hit,at:2)
            XCTAssertEqual(panel.frame,home)
            XCTAssertEqual(desk.iconConflicts,[t.id])
            t.locked=false
            let shift=home.offsetBy(dx:-20,dy:0)
            settle {panel.frame==shift}
            XCTAssertEqual(panel.frame,shift)
            t.locked=true
            RunLoop.main.run(until:Date().addingTimeInterval(0.08))
            desk.setAutoMoveWidgets(false)
            XCTAssertEqual(panel.frame,shift)
            t.locked=false
            settle {panel.frame==home}
            XCTAssertEqual(panel.frame,home)
            let old=watcher.observation(at:3)
            desk.toggleVisibility()
            desk.toggleVisibility()
            desk.setAutoMoveWidgets(true)
            watcher.receive(.success(hit),from:old,at:4)
            watcher.accept(hit,at:5)
            XCTAssertEqual(panel.frame,home)
            watcher.accept(hit,at:6)
            XCTAssertEqual(panel.frame,shift)
            XCTAssertEqual(t.origin,home.origin)
            desk.setAutoMoveWidgets(false)
            XCTAssertEqual(desk.iconConflicts,[t.id])
            watcher.accept(.init(boxes:[],incomplete:true),at:7)
            XCTAssertTrue(desk.iconConflicts.isEmpty)
        }
    }

    @MainActor func testExplicitLockPersistsVisiblePositionAndPinCannotTakeIt() throws {
        try isolated {desk,area in
            let t=Tile(PanelID.timer.record())
            t.origin=CGPoint(x:area.minX+220,y:area.minY+180)
            let panel=desk.install(t)
            let home=panel.frame
            let obstacle=FinderIcons.Snapshot(boxes:[CGRect(x:home.maxX-4,y:home.midY,width:8,height:8)],incomplete:false)
            desk.setAutoMoveWidgets(true)
            desk.iconProtection.accept(obstacle,at:1)
            desk.iconProtection.accept(obstacle,at:2)
            let shifted=panel.frame
            XCTAssertNotEqual(home,shifted)
            desk.iconProtection.disable()
            XCTAssertEqual(panel.frame,home)
            desk.iconProtection.enable()
            desk.iconProtection.accept(obstacle,at:3)
            desk.iconProtection.accept(obstacle,at:4)
            XCTAssertEqual(panel.frame,shifted)
            desk.setPositionLocked(t,true)
            XCTAssertEqual(t.origin,shifted.origin)
            XCTAssertFalse(panel.hasIconOffset)
            desk.setAutoMoveWidgets(false)
            desk.pin(Tile(PanelID.timer.record(),preview:true),at:shifted.origin)
            XCTAssertEqual(panel.frame,shifted)
            XCTAssertEqual(desk.panels.count,2)
            XCTAssertFalse(shifted.blocked(by:desk.widgetObstacles(excluding:t)))
            desk.flush()
            let archive=try XCTUnwrap(try desk.file.load())
            desk.loadArchive(archive)
            XCTAssertEqual(desk.panels[t.id]?.frame,shifted)
            XCTAssertTrue(desk.item(t.id)?.locked == true)
        }
    }

    @MainActor func testWakeDiscardsOlderFinderReadAndRetainsPreferences() throws {
        try isolated {desk,bounds in
            let t=Tile(PanelID.timer.record())
            t.origin=CGPoint(x:bounds.minX+170,y:bounds.minY+100)
            let panel=desk.install(t)
            let home=panel.frame
            let saved=OrbitLocation(t.record)
            let hit=FinderIcons.Snapshot(boxes:[CGRect(x:home.minX-5,y:home.midY,width:10,height:10)],incomplete:false)
            desk.setAutoMoveWidgets(true)
            let observer=desk.iconProtection
            observer.accept(hit,at:1)
            let old=observer.observation(at:2)
            desk.sleepNow()
            observer.accept(hit,at:3)
            XCTAssertNil(observer.stableRects)
            desk.resumeCommunity()
            desk.displays()
            observer.receive(.success(hit),from:old,at:4)
            observer.accept(hit,at:5)
            RunLoop.main.run(until:Date().addingTimeInterval(0.42))
            XCTAssertEqual(panel.frame,home)
            observer.accept(hit,at:6)
            XCTAssertEqual(panel.frame,home.offsetBy(dx:21,dy:0))
            XCTAssertEqual(OrbitLocation(t.record),saved)
            XCTAssertEqual(try desk.file.load()?.board?.current.placements,[saved])
        }
    }

    @MainActor func testSharedCardCannotKeepAnOffsetOccupiedInAnotherProfile() throws {
        try isolated {desk,area in
            let a=Tile(PanelID.timer.record()),b=Tile(PanelID.timer.record())
            a.origin=CGPoint(x:area.minX+360,y:area.minY+150)
            b.origin=CGPoint(x:a.origin.x-b.windowSize.width-6,y:a.origin.y)
            let panel=desk.install(a)
            let home=panel.frame
            desk.track(b,restoring:false)
            var profile=OrbitProfile(type:.code)
            profile.initialized=true
            profile.put(OrbitLocation(a.record))
            profile.put(OrbitLocation(b.record))
            desk.board.profiles.append(profile)
            desk.setAutoMoveWidgets(true)
            let hit=FinderIcons.Snapshot(boxes:[CGRect(x:home.maxX-5,y:home.midY,width:10,height:20)],incomplete:false)
            desk.iconProtection.accept(hit,at:1)
            desk.iconProtection.accept(hit,at:2)
            XCTAssertEqual(panel.frame,home.offsetBy(dx:-21,dy:0))
            desk.selectProfile(profile.id)
            let neighbor=try XCTUnwrap(desk.panels[b.id])
            XCTAssertEqual(neighbor.frame.origin,b.origin)
            XCTAssertFalse(panel.frame.blocked(by:[neighbor.frame]))
            XCTAssertFalse(panel.frame.intersects(hit.boxes[0]))
            XCTAssertEqual(a.origin,home.origin)
            XCTAssertEqual(desk.snapshot().board?.current.placements,profile.placements)
        }
    }

    @MainActor func testProfileCoordinatesSurviveSharedCardUndoAndLockedStack() throws {
        try isolated {desk,area in
            let first=desk.current.id
            let timer=Tile(PanelID.timer.record())
            let other=Tile(PanelID.clock.record())
            let home=CGPoint(x:area.minX+145,y:area.minY+95)
            timer.origin=home
            other.origin=CGPoint(x:area.minX+460,y:home.y)
            other.locked=true
            let panel=desk.install(timer)
            desk.install(other)
            let pos=CGPoint(x:area.minX+180,y:area.minY+325)
            var row=timer.record
            row.origin=pos
            row.spot=nil
            var profile=OrbitProfile(type:.code)
            profile.initialized=true
            profile.put(OrbitLocation(row))
            desk.board.profiles.append(profile)
            desk.setAutoMoveWidgets(true)
            let icon=CGRect(x:panel.frame.maxX-5,y:panel.frame.midY,width:10,height:12)
            for time in [1.0,2.0] {
                desk.iconProtection.accept(.init(boxes:[icon],incomplete:false),at:time)
            }
            let offset=CGPoint(x:home.x-21,y:home.y)
            XCTAssertEqual(panel.frame.origin,offset)
            desk.selectProfile(profile.id)
            XCTAssertEqual(timer.origin,pos)
            XCTAssertEqual(panel.frame.origin,pos)
            desk.selectProfile(first)
            XCTAssertEqual(timer.origin,home)
            XCTAssertEqual(panel.frame.origin,offset)
            XCTAssertEqual(desk.board.profiles.last?.placements.first?.origin,pos)
            let lockedHome=other.origin
            desk.join(other.id,timer.id)
            XCTAssertTrue(desk.current.stacks.isEmpty)
            XCTAssertEqual(other.origin,lockedHome)
            other.locked=false
            desk.join(other.id,timer.id)
            other.locked=true
            desk.reveal(timer.id)
            XCTAssertTrue(desk.positionLocked(timer))
            XCTAssertEqual(desk.panels[timer.id]?.frame.origin,home)
            XCTAssertEqual(desk.current.placements.map(\.origin),[home,home])
            desk.selectWidgets([timer.id])
            XCTAssertTrue(desk.selectedWidgets.isEmpty)
            desk.undoLayout()
            XCTAssertEqual(desk.current.stacks.count,1)
            desk.setPositionLocked(other,false)
            desk.undoLayout()
            XCTAssertEqual(desk.panels[timer.id]?.frame.origin,offset)
            XCTAssertEqual(timer.origin,home)
            XCTAssertEqual(desk.current.stacks.count,0)
            desk.flush()
            let archive=try XCTUnwrap(try desk.file.load())
            XCTAssertEqual(archive.board?.current.placements.first?.origin,home)
            XCTAssertEqual(archive.board?.profiles.last?.placements.first?.origin,pos)
        }
    }

    func testDisplayShrinkDockChangeAndDisplayReturnAreMinimumProjections() throws {
        var retina=PlacementDisplay(frame:CGRect(x:-1500,y:0,width:1500,height:900),
                                    usable:CGRect(x:-1500,y:0,width:1500,height:850),density:2)
        retina.key=12
        var main=PlacementDisplay(frame:CGRect(x:0,y:0,width:1280,height:800),
                                  usable:CGRect(x:0,y:60,width:1280,height:715),density:1)
        main.key=13
        let preferred=CGRect(x:-150.5,y:121,width:118,height:118)
        let spot=ScreenSpot(screen:12,bounds:retina.usable,rect:preferred)
        func restored(_ displays:[PlacementDisplay],avoiding:[CGRect]=[])->CGRect? {
            PlacementDisplay.restore(origin:preferred.origin,spot:spot,size:preferred.size,displays:displays,avoiding:avoiding)
        }
        XCTAssertEqual(restored([main,retina]),preferred)
        let fallback=try XCTUnwrap(restored([main]))
        XCTAssertEqual(fallback.origin,CGPoint(x:0,y:121))
        // 124 pt up is closer to the original negative x than 124 pt right.
        XCTAssertEqual(restored([main],avoiding:[fallback])?.origin,CGPoint(x:0,y:245))
        XCTAssertEqual(restored([retina,main]),preferred)
        let dock=PlacementDisplay(frame:retina.frame,usable:retina.usable.insetBy(dx:50,dy:40),density:2)
        XCTAssertEqual(restored([dock])?.origin,CGPoint(x:-168,y:121))
        XCTAssertEqual(restored([retina]),preferred)
        XCTAssertNil(restored([]))
    }

    @MainActor func testMissingDisplayCannotStealAnotherSlotOrChangeSavedSpot() throws {
        try isolated {desk,bounds in
            var missing=PanelID.timer.record()
            missing.locked=true
            missing.origin=CGPoint(x:bounds.minX-80000,y:bounds.minY+120)
            missing.spot=ScreenSpot(screen:UInt32.max,bounds:bounds.offsetBy(dx:-80000,dy:0),
                                    rect:CGRect(origin:missing.origin,size:PanelID.timer.size))
            var fixed=PanelID.timer.record()
            fixed.origin=CGPoint(x:bounds.minX,y:missing.origin.y)
            let rows=[missing,fixed].map{Tile($0).record}
            let legacy=LayoutFile.Archive(items:rows,preferences:Preferences(),board:OrbitBoard(rows),focus:FocusArchive())
            let restored=try LayoutFile.decode(JSONEncoder().encode(legacy))
            desk.loadArchive(restored)
            let projected=try XCTUnwrap(desk.panels[missing.id])
            let other=try XCTUnwrap(desk.panels[fixed.id])
            XCTAssertEqual(other.frame.origin,fixed.origin)
            XCTAssertTrue(bounds.contains(projected.frame))
            XCTAssertFalse(projected.frame.blocked(by:[other.frame]))
            XCTAssertEqual(desk.snapshot().board?.current.placements,rows.map(OrbitLocation.init))
            desk.setPositionLocked(projected.tile,false)
            desk.setAutoMoveWidgets(true)
            let icon=FinderIcons.Snapshot(boxes:[CGRect(x:projected.frame.maxX-5,y:projected.frame.midY,width:10,height:10)],incomplete:false)
            desk.iconProtection.accept(icon,at:1)
            desk.iconProtection.accept(icon,at:2)
            XCTAssertTrue(projected.hasIconOffset)
            desk.setPositionLocked(projected.tile,true)
            XCTAssertEqual(projected.tile.origin,missing.origin)
            XCTAssertEqual(projected.tile.spot,missing.spot)
            desk.preferences.autoMoveWidgets=nil
            desk.iconProtection.configureColumns(true,displays:[bounds])
            desk.reconcile()
            desk.flush()
            let saved=try XCTUnwrap(try desk.file.load())
            XCTAssertEqual(saved.items,rows)
            XCTAssertEqual(saved.board?.current.placements,rows.map(OrbitLocation.init))
            XCTAssertNil(saved.preferences?.autoMoveWidgets)
        }
    }
}
