import XCTest
import Engine
@testable import Desk

final class InkTests:XCTestCase {
    private func store()->LayoutFile {
        LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".json"))
    }
    @MainActor func testA01PlanIsAtomicAndOnlyAddsMissingDesigns() throws {
        let file=store(),desk=Desktop(file:file)
        let area=CGRect(x:0,y:0,width:1100,height:620)
        let baseline=desk.board
        let preview=try XCTUnwrap(desk.planInkWork(in:area,avoiding:[]))
        XCTAssertEqual(preview.compactMap(\.inkDesign),InkDesign.work)
        XCTAssertEqual(Set(preview.map(\.id)).count,4)
        XCTAssertNil(desk.planInkWork(in:area,avoiding:[CGRect(x:0,y:0,width:800,height:500)]))
        XCTAssertTrue(desk.items.isEmpty)
        XCTAssertEqual(desk.board,baseline)
        XCTAssertNil(try file.load())
        var boxes=[CGRect]()
        for tile in preview {
            let box=CGRect(origin:tile.origin,size:tile.windowSize)
            XCTAssertTrue(area.contains(box))
            XCTAssertFalse(boxes.contains(where:{$0.intersects(box)}))
            boxes.append(box)
            desk.track(tile,restoring:false)
            desk.board.current.put(OrbitLocation(tile.record))
        }
        XCTAssertTrue(try XCTUnwrap(desk.planInkWork(in:area,avoiding:boxes)).isEmpty)
        XCTAssertEqual(desk.items.count,4)
        XCTAssertTrue(desk.activeTimers.isEmpty)
        XCTAssertTrue(desk.focus.archive.sessions.isEmpty)
        XCTAssertTrue(preview[0].studyBoard.rows.isEmpty)
        XCTAssertTrue(preview[2].campusAgenda.saved.isEmpty)
        XCTAssertEqual(preview[1].studyWork,1500)
    }
    @MainActor func testA02A03TaskTopicAndDoubleStartAcrossPause() throws {
        let desk=Desktop(file:store()),row=StudyAction(title:"Rapor",course:"Fizik")
        XCTAssertEqual(row.focusLabel,"Fizik")
        XCTAssertEqual(StudyAction(title:"Rapor").focusLabel,"Rapor")
        XCTAssertNotEqual(StudyAction(title:"private",remoteID:"id").focusLabel,"private")
        let draft=InkDesign.study.draft(desk)
        draft.handleInkTimer(.toggle)
        XCTAssertFalse(draft.timer.running)
        let tile=Tile(draft.record)
        desk.track(tile,restoring:false)
        desk.board.current.put(OrbitLocation(tile.record))
        defer {tile.reset();desk.tick()}
        for minutes in [25,50] {
            XCTAssertTrue(desk.startInkTask(row,minutes:minutes))
            let id=try XCTUnwrap(tile.timer.runID)
            XCTAssertFalse(desk.startInkTask(row,minutes:minutes))
            XCTAssertEqual(tile.timer.activeDuration,minutes*60)
            XCTAssertEqual(desk.focus.archive.sessions[id]?.label,"Fizik")
            XCTAssertEqual(tile.options["inkTaskID"],row.id.uuidString)
            let base=desk.focus.reading()
            desk.focus.reading={ClockReading(continuous:base.continuous+1,awake:base.awake+1)}
            tile.handleInkTimer(.toggle)
            XCTAssertTrue(tile.timer.paused)
            // Paused cards keep their own task. New work uses another idle card.
            let alternate=Tile(InkDesign.study.draft(desk).record)
            desk.track(alternate,restoring:false)
            desk.board.current.put(OrbitLocation(alternate.record))
            XCTAssertTrue(desk.startInkTask(.init(title:"Other"),minutes:25))
            XCTAssertTrue(alternate.timer.running)
            XCTAssertEqual(tile.timer.runID,id)
            XCTAssertTrue(tile.timer.paused)
            alternate.reset()
            desk.board.current.remove(alternate.id)
            tile.reset()
            XCTAssertNil(tile.options["inkTaskID"])
        }
    }
    @MainActor func testA04RealClockPauseResetAndRestAreNotWork() throws {
        let desk=Desktop(file:store()),tile=Tile(InkDesign.study.draft(desk).record)
        let start=Date.now
        var elapsed=0.0
        desk.focus.reading={.init(continuous:elapsed,awake:elapsed)}
        desk.focus.now={start+elapsed}
        tile.desktop=desk
        tile.handleInkTimer(.toggle)
        elapsed=600
        tile.handleInkTimer(.toggle)
        elapsed=720
        if case let .timer(left,total,running,_,_,_,canSet)=tile.inkTimerState(at:start+elapsed) {
            XCTAssertFalse(running || canSet)
            XCTAssertEqual(1-left/total,0.4,accuracy:0.0001)
            XCTAssertEqual(left,900)
        } else {XCTFail()}
        tile.handleInkTimer(.toggle)
        elapsed=1020
        XCTAssertEqual(tile.timer.remaining(at:start+elapsed),600,accuracy:0.001)
        tile.handleInkTimer(.reset)
        XCTAssertEqual(desk.focus.archive.sessions.count,1)
        XCTAssertEqual(desk.focus.archive.sessions.values.first?.seconds,900)
        let file=store()
        try file.commit(.init(items:[tile.record],preferences:nil,board:OrbitBoard([tile.record]),focus:desk.focus.archive))
        XCTAssertEqual(try file.load()?.focus?.sessions.values.first?.seconds,900)
        elapsed+=5
        tile.handleInkTimer(.minutes(50))
        tile.handleInkTimer(.toggle)
        elapsed+=25
        tile.handleInkTimer(.shortBreak)
        XCTAssertTrue(tile.studyBreak)
        XCTAssertEqual(tile.timer.activeDuration,300)
        elapsed+=50
        tile.reset()
        XCTAssertEqual(desk.focus.archive.sessions.values.reduce(0){$0+$1.seconds},925,accuracy:0.001)
    }
    func testA05UnionMidnightAndGaps() {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=TimeZone(identifier:"Europe/Istanbul")!
        let midnight=cal.startOfDay(for:.now),now=midnight+7200
        let work=StudySpan(start:now-600,end:now),full=StudySpan(start:now-1800,end:now)
        let day=InkDay(at:now,calendar:cal,study:[work,work],all:[full,work])
        XCTAssertEqual(day.seconds,600)
        XCTAssertEqual(day.counters,1800)
        let split=StudySpan(start:midnight-300,end:midnight+300)
        let parts=InkDay(at:now,calendar:cal,study:[split,work],all:[])
        XCTAssertEqual(parts.spans.count,2)
        XCTAssertEqual(parts.seconds,900)
        XCTAssertEqual(parts.spans.first?.seconds,300)
        XCTAssertEqual(InkDay(at:midnight-1,calendar:cal,study:[split],all:[]).seconds,299)
    }
    func testA06AllDayExpiredDeniedAndLocalFallback() {
        let now=CampusClock.date(2026,12,28,14,0)
        let item=CampusEvent(title:"Fizik",start:now+1800,end:now+3600,timeZone:"Europe/Istanbul")
        var agenda=CampusAgenda(saved:[item],calendarID:"test")
        let live=CampusEvent(title:"Private",start:now+10,end:now+30)
        if case .upcoming(let data)=agenda.ink(at:now,live:[live],permitted:false,index:0) {
            XCTAssertEqual(data.title,"Fizik")
            XCTAssertEqual(data.stamp,"14:30")
            XCTAssertEqual(data.position,0.5)
            XCTAssertTrue(data.denied)
        } else {XCTFail()}
        if case .upcoming(let data)=agenda.ink(at:now,live:[live],permitted:true,index:0) {
            XCTAssertEqual(data.title,"Private")
        } else {XCTFail()}
        agenda.saved[0].allDay=true
        if case .upcoming(let data)=agenda.ink(at:now,live:[],permitted:false,index:0) {
            XCTAssertNil(data.position)
        } else {XCTFail()}
        agenda.calendarID=nil
        if case .empty(_,let expired,_)=agenda.ink(at:now+5000,live:[],permitted:false,index:0),
           case .empty(_,let empty,_)=CampusAgenda().ink(at:now,live:[],permitted:false,index:0) {
            XCTAssertNotEqual(expired,empty)
            XCTAssertEqual(agenda.saved.count,1)
        } else {XCTFail()}
    }
    @MainActor func testA07MotionAndMissingReadings() {
        for design in InkDesign.allCases {
            XCTAssertFalse(design.sample.animate(visible:false,reduced:false))
            XCTAssertFalse(design.sample.animate(visible:true,reduced:true))
            XCTAssertFalse(InkState.empty(design,"",action:nil).moves)
        }
        XCTAssertTrue(InkDesign.music.sample.animate(visible:true,reduced:false))
        XCTAssertFalse(InkState.music("","",playing:false,position:nil,canSeek:false).moves)
        XCTAssertFalse(InkState.rain(["00:00"],[0],selected:0).moves)
        XCTAssertFalse(InkState.network(0,0).moves)
        XCTAssertFalse(InkState.battery(1,charging:true,plugged:true).moves)
        for design in [InkDesign.battery,.cpu,.network] {
            if case .empty=MeterReadings().ink(design) {} else {XCTFail()}
        }
        XCTAssertGreaterThanOrEqual(InkSurface.bloomRect(0).width/146*136*0.33*0.7,95)
    }
    @MainActor func testA08FavoriteIdentityAndReaddThroughTwoReopens() throws {
        let file=store(),desk=Desktop(file:file)
        desk.board.favorites=[.timer,.clock]
        desk.board.toolFavorites=[.clock]
        let classic=desk.draft(.timer)
        classic.locked=true
        classic.scale=1.4
        let rows=[classic.record]+InkDesign.allCases.map{$0.draft(desk).record}
        desk.board.current.placements=rows.map(OrbitLocation.init)
        for design in InkDesign.allCases {
            let entry=CatalogEntry.ink(design)
            XCTAssertFalse(entry.isFavorite(desk.board))
            entry.toggleFavorite(in:desk)
            XCTAssertTrue(entry.isFavorite(desk.board))
            XCTAssertFalse(entry.matches(classic))
        }
        XCTAssertEqual(desk.catalog("Ders Odak",group:.all).first,.ink(.study))
        XCTAssertEqual(desk.catalog("Study Focus",group:.favorites).first,.ink(.study))
        try file.commit(.init(items:rows,preferences:nil,board:desk.board,focus:desk.focus.archive))
        for _ in 0..<2 {
            let archive=try XCTUnwrap(file.load())
            desk.board=try XCTUnwrap(archive.board)
            XCTAssertEqual(desk.board.favorites,[.timer,.clock])
            XCTAssertEqual(desk.board.toolFavorites,[.clock])
            XCTAssertEqual(archive.items.map(\.id),rows.map(\.id))
            XCTAssertEqual(archive.items.first?.scale,1.4)
            XCTAssertEqual(archive.items.first?.locked,true)
            XCTAssertNil(Tile(archive.items[0]).inkDesign)
            XCTAssertEqual(archive.items.compactMap{Tile($0).inkDesign},InkDesign.allCases)
            for kind in InkDesign.allCases {
                let entry=try XCTUnwrap(desk.catalog(kind.name,group:.favorites).first(where:{$0 == .ink(kind)}))
                let added=Tile(entry.draft(in:desk,group:.favorites).record)
                XCTAssertEqual(added.inkDesign,kind)
                XCTAssertEqual(added.size,kind == .today ? CGSize(width:320,height:320):InkDesign.size)
                XCTAssertEqual(added.size,entry.size)
                XCTAssertFalse(rows.contains{$0.id==added.id})
            }
            try file.commit(archive)
        }
        CatalogEntry.ink(.study).toggleFavorite(in:desk)
        XCTAssertTrue(CatalogEntry.ink(.timer).isFavorite(desk.board))
        XCTAssertTrue(CatalogEntry.panel(.timer).isFavorite(desk.board))
    }
}

extension InkTests {
    @MainActor func testReadOnlyDoesNotChangeAnyFavorites() {
        let desk=Desktop(file:store())
        desk.board.favorites=[.clock]
        desk.board.inkFavorites=["timer"]
        desk.writable=false
        let original=desk.board
        for entry in desk.catalog("",group:.all) {entry.toggleFavorite(in:desk)}
        XCTAssertEqual(desk.board,original)
    }
}

extension InkTests {
    @MainActor func testSecondaryDesignsRemainSearchableAndRestorable() {
        let desk=Desktop(file:store())
        XCTAssertEqual(CatalogEntry.secondary.count,17)
        let groups=OrbitTab.allCases.filter{![.all,.favorites,.desktop].contains($0)}
        let defaults=Set(groups.flatMap{desk.displayedCatalog("",group:$0)})
        let expanded=Set(groups.flatMap{desk.displayedCatalog("",group:$0,expanded:true)})
        XCTAssertEqual(expanded,defaults)
        XCTAssertTrue(CatalogEntry.secondary.isSubset(of:defaults))
        XCTAssertEqual(expanded,Set(desk.displayedCatalog("",group:.all)))
        for entry in CatalogEntry.secondary {
            entry.toggleFavorite(in:desk)
            XCTAssertTrue(desk.displayedCatalog("",group:.favorites).contains(entry))
            XCTAssertTrue(desk.displayedCatalog(entry.name,group:.all).contains(entry))
            XCTAssertTrue(entry.matches(Tile(entry.draft(in:desk).record)))
        }
    }
}
