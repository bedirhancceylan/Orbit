import XCTest
@testable import Desk

final class InkGapTests:XCTestCase {
    private let now=Date(timeIntervalSinceReferenceDate:820000000)
    private func event(_ start:Double,_ end:Double)->CampusEvent {
        CampusEvent(title:"Not shared",start:now+start*60,end:now+end*60)
    }
    private func model()->Desktop {
        Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
    }
    private func install(_ design:InkDesign,in desk:Desktop)->Tile {
        let tile=Tile(design.draft(desk).record)
        desk.track(tile,restoring:false)
        desk.board.current.put(OrbitLocation(tile.record))
        return tile
    }

    func testOverlapsMergeAndOccupiedIntervalsNeverStart() {
        let plan=GapPlan(at:now,events:[event(92,110),event(5,34),event(-15,14),event(34,49),event(3,6)])
        XCTAssertEqual(plan.busy.count,2)
        XCTAssertEqual(plan.slot?.start,now+49*60)
        XCTAssertEqual(plan.slot?.end,now+90*60)
        XCTAssertEqual(plan.minutes(90),41)
        XCTAssertFalse(plan.canStart(25))
        XCTAssertNil(GapPlan(at:now,events:[event(-1,239)]).slot)
        XCTAssertNil(GapPlan(at:now,events:[event(1,236),event(241,270)]).slot)
    }

    func testDeadlineLeadBoundaryAndInactiveSources() {
        let exact=GapPlan(at:now,events:[event(7,7)])
        XCTAssertTrue(exact.canStart(5))
        XCTAssertFalse(exact.canStart(6))
        XCTAssertEqual(exact.minutes(0),5)
        let missed=GapPlan(at:now+0.1,events:[event(7,7)])
        XCTAssertEqual(missed.slot?.start,now+8*60)
        XCTAssertFalse(missed.canStart(5))
        let free=GapPlan(at:now,events:[],source:.free)
        XCTAssertEqual(free.minutes(999),150)
        XCTAssertFalse(free.canStart(-1))
        XCTAssertTrue(free.canStart(91))
        XCTAssertFalse(free.canStart(151))
        for source in [GapPlan.Source.unavailable,.loading] {
            let plan=GapPlan(at:now,events:[],source:source)
            XCTAssertNil(plan.slot)
            XCTAssertFalse(plan.canStart(25))
        }
    }

    func testExtendedWindowStillHonoursPlansAndTheTwoMinuteLead() throws {
        let agenda=GapPlan(at:now,events:[event(145,161),event(199,209)])
        XCTAssertEqual(agenda.capacity,143)
        XCTAssertTrue(agenda.canStart(143))
        XCTAssertFalse(agenda.canStart(144))
        XCTAssertEqual(agenda.busy.count,2)
        XCTAssertEqual(GapPlan(at:now,events:[event(152,168)]).capacity,150)
        XCTAssertEqual(GapPlan(at:now,events:[],departure:now+149*60).capacity,149)
        let last=GapPlan(at:now,events:[event(-1,235)])
        XCTAssertEqual(last.fullMinutes,5)
        XCTAssertFalse(last.canStart(5))
        XCTAssertEqual(try XCTUnwrap(last.slot).end,now+14400)
        XCTAssertNil(GapPlan(at:now,events:[event(-1,235),event(241,250)]).slot)
    }

    func testIntervalsAreBoundedAndNeverIntersectEvents()throws {
        for i in 0..<200 {
            let events=(0..<8).map{ j -> CampusEvent in
                let start=Double((i*7+j*31)%290-27)
                return event(start,start+Double((i*11+j*5)%18))
            }
            let plan=GapPlan(at:now,events:events)
            if let slot=plan.slot {
                XCTAssertGreaterThanOrEqual(slot.start,now)
                XCTAssertGreaterThanOrEqual(slot.duration,300)
                XCTAssertLessThanOrEqual(slot.end,now+14400)
                XCTAssertTrue(events.allSatisfy{max($0.end,$0.start+60)<=slot.start || $0.start>=slot.end+120})
            } else {XCTAssertEqual(plan.capacity,0)}
        }
    }

    @MainActor func testProfileScopeUnreadableAndChangedCalendarPreventLaunch() {
        let desk=model()
        let card=install(.gap,in:desk),agenda=install(.upcoming,in:desk)
        XCTAssertEqual(desk.gapPlan(for:card,at:now).source,.free)
        agenda.campusAgenda.saved=[event(39,90)]
        XCTAssertEqual(desk.gapPlan(for:card,at:now).capacity,37)
        agenda.campusAgenda.saved.append(event(15,24))
        XCTAssertFalse(desk.startGap(card,minutes:25,at:now))
        XCTAssertEqual(desk.gapPlan(for:card,at:now).capacity,13)
        agenda.campusAgenda.enabled=[]
        XCTAssertEqual(desk.gapPlan(for:card,at:now).source,.free)
        agenda.options["campusAgenda"]="corrupt"
        XCTAssertEqual(desk.gapPlan(for:card,at:now).source,.unavailable)
        XCTAssertFalse(desk.startGap(card,minutes:5,at:now))
        card.options["gapLocalOnly"]="1"
        XCTAssertEqual(desk.gapPlan(for:card,at:now).source,.free)
        XCTAssertTrue(desk.focus.archive.sessions.isEmpty)
    }

    @MainActor func testNovaKeepsGapIdentityAndSearchAliases() {
        let desk=model(),card=install(.gap,in:desk)
        let entry=CatalogEntry.ink(.gap)
        XCTAssertEqual(InkDesign.gap.names.0,"Nova")
        XCTAssertEqual(InkDesign.gap.names.1,"Nova")
        XCTAssertEqual(entry.dragKey,"ink.gap")
        desk.board.inkFavorites=["gap"]
        XCTAssertEqual(desk.catalog("Nova",group:.favorites),[entry])
        for query in ["Nova","Boşluğum","boslugum","Focus Window"] {
            XCTAssertTrue(desk.catalog(query,group:.all).contains(entry),query)
            XCTAssertTrue(card.catalogMatches(CatalogQuery(query,placed:true)),query)
        }
    }

    @MainActor func testNovaPreservesSavedLabelsAndFocusHistory()throws {
        for label in ["Fizik raporu","Boşluğum","Focus Window"] {
            let desk=model(),card=install(.gap,in:desk)
            defer {card.reset();desk.tick()}
            card.label=label
            let restored=Tile(card.record)
            XCTAssertEqual(restored.inkDesign,.gap)
            XCTAssertEqual(restored.modeTitle,"Nova")
            XCTAssertEqual(restored.label,label)
            XCTAssertTrue(desk.startGap(card,minutes:25))
            let run=try XCTUnwrap(card.timer.runID)
            let elapsed=desk.focus.reading()
            desk.focus.reading={.init(continuous:elapsed.continuous+1,awake:elapsed.awake+1)}
            card.handleInkTimer(.toggle)
            card.handleInkTimer(.finish)
            card.handleInkTimer(.toggle)
            XCTAssertEqual(Tile(card.record).label,label)
            XCTAssertEqual(desk.focus.archive.sessions[run]?.label,label)
        }
    }

    @MainActor func testActualFocusAndRestoreDoNotStealAnotherTimer()throws {
        let desk=model(),card=install(.gap,in:desk)
        let other=install(.gap,in:desk)
        XCTAssertNil(desk.studyCard)
        XCTAssertTrue(desk.catalog("",group:.study).contains(.ink(.gap)))
        XCTAssertEqual(InkDesign.study.draft(desk).inkDesign,.study)
        XCTAssertEqual(InkDesign.timer.draft(desk).inkDesign,.timer)
        XCTAssertFalse(desk.startGap(InkDesign.gap.draft(desk),minutes:25))
        desk.writable=false
        XCTAssertFalse(desk.startGap(card,minutes:25))
        desk.writable=true
        defer {card.reset();other.reset();desk.tick()}
        XCTAssertTrue(desk.startGap(card,minutes:17))
        let run=try XCTUnwrap(card.timer.runID)
        XCTAssertEqual(card.timer.activeDuration,1020)
        XCTAssertEqual(Tile(card.record).inkDesign,.gap)
        XCTAssertEqual(desk.focus.archive.sessions[run]?.label,InkDesign.gap.name)
        XCTAssertFalse(desk.startGap(other,minutes:25))
        let elapsed=desk.focus.reading()
        desk.focus.reading={.init(continuous:elapsed.continuous+1,awake:elapsed.awake+1)}
        card.handleInkTimer(.toggle)
        XCTAssertTrue(card.timer.paused)
        XCTAssertTrue(desk.startGap(other,minutes:25))
        XCTAssertFalse(desk.resumeGapWithoutPlan(card))
        XCTAssertTrue(other.timer.running)
        XCTAssertEqual(card.timer.runID,run)
        card.handleInkTimer(.finish)
        XCTAssertEqual(card.timer.phase,.finished)
        card.handleInkTimer(.toggle)
        XCTAssertEqual(card.timer.phase,.ready)
        XCTAssertEqual(card.inkDesign,.gap)
    }
}
