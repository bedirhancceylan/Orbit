import XCTest
import EventKit
@testable import Desk

final class CampusAvailabilityTests:XCTestCase {
    private let now=CampusClock.date(2026,12,28,14)
    private let zone=CampusClock.istanbul.timeZone
    private func event(_ id:String,_ values:String) -> String {
        "BEGIN:VEVENT\nUID:\(id)\n\(values)\nEND:VEVENT\n"
    }
    private func read(_ rows:String,source:String="sample") throws -> CampusICS.Snapshot {
        try CampusICS.decode(Data(("BEGIN:VCALENDAR\n"+rows+"END:VCALENDAR").utf8),source:source,defaultZone:zone)
    }
    private func occurrence(_ id:String,_ start:Double,_ finish:Double,_ availability:EKEventAvailability,
                            status:EKEventStatus = .confirmed) -> CampusEvent? {
        CampusEvent.reading(id:id,title:"Meeting",room:"",start:now+start*60,end:now+finish*60,allDay:false,
                           zone:zone,availability:availability,status:status)
    }
    private func pair(_ transparency:String)->String {
        event("a","DTSTART:20261228T140000\nDTEND:20261228T150000\nSUMMARY:Announcement\nTRANSP:"+transparency)
        + event("b","DTSTART:20261228T142700\nDTEND:20261228T145700\nSUMMARY:Meeting")
    }
    func testK01TransparentEventRemainsVisibleWithoutReservingTime() throws {
        let live=[try XCTUnwrap(occurrence("a",0,60,.free)),try XCTUnwrap(occurrence("b",27,57,.busy))]
        for rows in [try read(pair("TRANSPARENT")).events,live] {
            let agenda=CampusAgenda(saved:rows)
            XCTAssertEqual(agenda.visibleEvents(at:now).count,2)
            let plan=GapPlan(at:now,events:rows)
            XCTAssertEqual(plan.capacity,25)
            XCTAssertEqual(plan.busy,[DateInterval(start:now+1620,end:now+3420)])
            XCTAssertEqual(plan.signature.count,1)
            XCTAssertTrue(plan.canStart(25))
            let decoded=try JSONDecoder().decode(CampusAgenda.self,from:JSONEncoder().encode(agenda))
            XCTAssertEqual(decoded.saved.filter(\.shownAsFree).count,1)
        }
        XCTAssertNil(occurrence("cancel",0,60,.busy,status:.canceled))
        let legacy=CampusEvent(title:"Legacy",start:now,end:now+600)
        let restored=try JSONDecoder().decode(CampusEvent.self,from:JSONEncoder().encode(legacy))
        XCTAssertTrue(restored.blocksFocus)
    }

    func testK02NoPositiveFreeSignalMeansBusyAndEndIsExclusive() throws {
        for value in [EKEventAvailability.notSupported,.busy,.tentative,.unavailable] {
            let row=try XCTUnwrap(occurrence("a",0,60,value))
            XCTAssertTrue(row.blocksFocus)
        }
        let short=try XCTUnwrap(occurrence("short",0,0.5,.busy))
        XCTAssertTrue(GapPlan(at:now+29,events:[short]).blocked)
        XCTAssertFalse(GapPlan(at:now+30,events:[short]).blocked)
        for flag in ["OPAQUE","UNKNOWN"] {
            let rows=try read(pair(flag)).events
            let plan=GapPlan(at:now,events:rows)
            XCTAssertTrue(plan.blocked)
            XCTAssertFalse(plan.canStart(5))
            XCTAssertEqual(plan.busy,[DateInterval(start:now,end:now+3600)])
            XCTAssertTrue(GapPlan(at:now+3600,events:rows).canStart(25))
        }
    }

    func testK04ExplicitCategoriesBeatTitlesAndAllDayGuessCannotReleaseTheDay() throws {
        for title in ["Due diligence","Duet rehearsal","Quiz review","finalize","vizesiz","due"] {
            XCTAssertEqual(CampusCategory.guess(title),.lesson)
        }
        for title in ["Final project deadline","Ödev teslimi","SON TESLİM","Quiz assignment due"] {
            XCTAssertEqual(CampusCategory.guess(title),.homework)
        }
        XCTAssertEqual(CampusCategory.guess("Ara sınavı"),.exam)
        let day="DTSTART;VALUE=DATE:20261228\n"
        let snapshot=try read(event("a",day+"SUMMARY:Ödev teslimi\nCATEGORIES:Homework") +
            event("b",day+"SUMMARY:Duet rehearsal") +
            event("c",day+"SUMMARY:Final project deadline") +
            event("d",day+"SUMMARY:Final project deadline\nCATEGORIES:Meeting"))
        var agenda=CampusAgenda(saved:snapshot.events)
        let a=snapshot.events[0],b=snapshot.events[1],c=snapshot.events[2],d=snapshot.events[3]
        XCTAssertEqual(a.deadlineStamp(at:now),orbitText("Bugün · Saat belirtilmedi","Today · No time set"))
        XCTAssertFalse(a.blocksFocus)
        XCTAssertTrue(b.blocksFocus)
        XCTAssertTrue(c.blocksFocus)
        XCTAssertEqual(d.kind,.meeting)
        XCTAssertTrue(agenda.correct(c,to:.homework))
        XCTAssertFalse(agenda.resolved(c).blocksFocus)
        XCTAssertEqual(agenda.saved,snapshot.events)
        let copy=try JSONDecoder().decode(CampusAgenda.self,from:JSONEncoder().encode(agenda))
        XCTAssertFalse(copy.resolved(c).blocksFocus)
        XCTAssertTrue(agenda.correct(agenda.resolved(c),to:nil))
        XCTAssertTrue(agenda.resolved(c).blocksFocus)
    }

    func testK07UnsupportedTasksMixedFilesAndCancellation() throws {
        let todo="BEGIN:VTODO\nUID:ignored\nSUMMARY:Ignored\nEND:VTODO\n"
        let valid=event("d","DTSTART:20261228T140000\nSUMMARY:Meeting")
        let original=try read(valid)
        var agenda=CampusAgenda()
        try agenda.merge(original,at:now)
        let previous=agenda
        XCTAssertThrowsError(try agenda.merge(read(todo),at:now+60)) {error in
            XCTAssertEqual(error as? CampusICS.Failure,.empty)
        }
        XCTAssertEqual(agenda,previous)
        XCTAssertThrowsError(try agenda.merge(read(valid+event("bad","SUMMARY:Invalid")),at:now+60))
        XCTAssertEqual(agenda,previous)
        let mixed=try read(valid+todo+todo)
        XCTAssertEqual(mixed.events.count,1)
        XCTAssertEqual(mixed.skippedTasks,2)
        XCTAssertEqual(CampusICS.notice(imported:1,skipped:2),
                       orbitText("1 etkinlik alındı · 2 görev atlandı","1 event imported · 2 tasks skipped"))
        try agenda.merge(read(event("d","STATUS:CANCELLED")),at:now+120)
        XCTAssertTrue(agenda.saved.isEmpty)
    }

    func testK08FileAndLiveLimitsAndNoRefreshWhenHidden() throws {
        let text=(0..<1500).map{event(String($0),"DTSTART:20261228T140000")}.joined()
        let valid=try read(text)
        XCTAssertEqual(valid.events.count,1500)
        XCTAssertThrowsError(try read(text+event("overflow","DTSTART:20261228T140000"))) {error in
            XCTAssertEqual(error as? CampusICS.Failure,.size)
        }
        XCTAssertThrowsError(try read(event("r","DTSTART:20261228T140000\nRRULE:FREQ=DAILY;COUNT=1501"))) {error in
            XCTAssertEqual(error as? CampusICS.Failure,.size)
        }
        var agenda=CampusAgenda(saved:[CampusEvent(title:"Test",start:now,end:now+600)])
        let before=agenda
        XCTAssertThrowsError(try agenda.merge(valid,at:now))
        XCTAssertEqual(agenda,before)
        XCTAssertFalse(CampusSession.isPartial(count:1999))
        XCTAssertTrue(CampusSession.isPartial(count:2000))
        XCTAssertFalse(CampusSession.canRefresh(preview:true,visible:true,idle:false))
        XCTAssertFalse(CampusSession.canRefresh(preview:false,visible:false,idle:false))
        XCTAssertFalse(CampusSession.canRefresh(preview:false,visible:true,idle:true))
    }
}
