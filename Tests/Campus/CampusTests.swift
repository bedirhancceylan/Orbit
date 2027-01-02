import XCTest
import EventKit
@testable import Desk

final class CampusTests:XCTestCase {
    private let day = CampusClock.date(2026,12,28)
    private func fixture(_ fields:String, source:String="source") throws -> CampusICS.Snapshot {
        let lines = "BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:abc\n"+fields+"\nEND:VEVENT\nEND:VCALENDAR"
        return try CampusICS.decode(Data(lines.utf8),source:source,defaultZone:CampusClock.istanbul.timeZone)
    }
    func testO16ReadRequiresFullAccess() {
        for denied:EKAuthorizationStatus in [.notDetermined,.denied,.restricted,.writeOnly] {
            XCTAssertFalse(CampusAccess.canRead(denied))
            XCTAssertFalse(CampusAccess.message(denied).isEmpty)
        }
        XCTAssertTrue(CampusAccess.canRead(.fullAccess))
    }
    func testO26SnapshotsDiscardSensitiveContent() throws {
        var agenda = CampusAgenda()
        let snapshot = try fixture("DTSTART:20261228T100000\nSUMMARY:Math https://invalid.invalid/?token=test\nDESCRIPTION:secret\nATTACH:file:///private\nLOCATION:/private")
        try agenda.merge(snapshot,at:day)
        let data = String(decoding:try JSONEncoder().encode(agenda),as:UTF8.self)
        for restricted in ["invalid.invalid","token","secret","/private","abc\n"] {
            XCTAssertFalse(data.contains(restricted))
        }
        XCTAssertEqual(agenda.saved.first?.title,"Math")
        XCTAssertEqual(agenda.saved.first?.room,"")
    }
    func testO18MovedAndCancelledOccurOnceThroughDST() throws {
        var agenda = CampusAgenda()
        let recurring = try fixture("DTSTART;TZID=America/New_York:20260306T090000\nDURATION:PT1H\nRRULE:FREQ=WEEKLY;COUNT=3;BYDAY=FR\nSUMMARY:Math")
        let now = CampusClock.date(2026,3,5)
        try agenda.merge(recurring,at:now)
        try agenda.merge(recurring,at:now)
        XCTAssertEqual(agenda.saved.count,3)
        XCTAssertEqual(agenda.next(at:now).map { CampusClock.clock($0.start) },["17:00","16:00","16:00"])
        let moved = try fixture("RECURRENCE-ID;TZID=America/New_York:20260313T090000\nDTSTART;TZID=America/New_York:20260314T110000\nSUMMARY:Math moved")
        try agenda.merge(moved,at:now)
        try agenda.merge(moved,at:now)
        XCTAssertEqual(agenda.saved.count,3)
        XCTAssertEqual(agenda.next(at:now).map(\.title),["Math","Math moved","Math"])
        let cancelled = try fixture("RECURRENCE-ID;TZID=America/New_York:20260320T090000\nSTATUS:CANCELLED")
        try agenda.merge(cancelled,at:now)
        XCTAssertEqual(agenda.next(at:now).map(\.title),["Math","Math moved"])
        try agenda.merge(fixture("STATUS:CANCELLED"),at:now)
        XCTAssertTrue(agenda.saved.isEmpty)
    }
    func testO18AllDayExclusiveEndAndSameTitleDifferentSources() throws {
        var agenda = CampusAgenda()
        let all = "DTSTART;VALUE=DATE:20261228\nDTEND;VALUE=DATE:20261230\nSUMMARY:Assignment"
        for source in ["one","two"] {
            try agenda.merge(fixture(all,source:source),at:day)
        }
        agenda.saved.append(.init(title:"Assignment",start:day,end:day+3600))
        XCTAssertEqual(agenda.next(at:day).count,3)
        XCTAssertEqual(agenda.next(at:CampusClock.date(2026,12,29,23,59)).count,2)
        XCTAssertTrue(agenda.next(at:CampusClock.date(2026,12,30)).isEmpty)
        agenda.enabled = [.homework]
        XCTAssertEqual(agenda.next(at:day).count,2)
        XCTAssertTrue(agenda.next(at:day).allSatisfy { $0.room.isEmpty && $0.allDay })
    }
    func testO18ExclusionsAndFolding() throws {
        let result = try fixture("DTSTART:20261228T100000Z\nRRULE:FREQ=DAILY;COUNT=3\nEXDATE:20261229T100000Z\nRDATE:20260101T100000Z\nSUMMARY:Compu\n ters")
        XCTAssertEqual(result.events.count,3)
        XCTAssertTrue(result.events.allSatisfy{ $0.title == "Computers" })
        XCTAssertFalse(result.events.contains { CampusRoute.key($0.start) == "2026-12-29" })
    }
    func testO18QuotedParametersKeepTheirSeparators() throws {
        let result = try fixture("DTSTART;TZID=\"Europe/Istanbul\":20261228T100000\nSUMMARY;LANGUAGE=en;ALTREP=\"cid:part1;a\":Math: \"limits\"\nLOCATION;ALTREP=\"https://example.invalid/a;b\":FENS G077")
        XCTAssertEqual(result.events.map(\.title),["Math: \"limits\""])
        XCTAssertEqual(result.events.map(\.room),["FENS G077"])
        XCTAssertEqual(result.events.map(\.start),[CampusClock.date(2026,12,28,10)])
        XCTAssertEqual(try fixture("DTSTART:20261228T100000\nSUMMARY;X-NOTE=\"open:Math").events.map(\.title),["Math"])
    }
    func testO18UnreadableSnapshotAndInvalidZone() {
        for malformed in ["DTSTART:20260230","DTSTART;TZID=NoSuchTown/Invalid:20261228T100000",
                          "DTSTART:20261228T100000\nRRULE:FREQ=HOURLY","DTSTART:20261228T100000\nDTEND:20261228T090000"] {
            XCTAssertThrowsError(try fixture(malformed))
        }
        XCTAssertThrowsError(try CampusICS.decode(Data(repeating:0,count:CampusICS.bytes+1),source:"test"))
    }
    func testO18ConcurrentExamsAndUpdatedTimezone() throws {
        var agenda = CampusAgenda()
        let exam = "DTSTART;TZID=Europe/Istanbul:20261228T090000\nSUMMARY:Exam"
        try agenda.merge(fixture(exam,source:"a"),at:day)
        try agenda.merge(fixture(exam,source:"b"),at:day)
        XCTAssertEqual(agenda.next(at:day).filter { $0.kind == .exam }.count,2)
        try agenda.merge(fixture(exam.replacingOccurrences(of:"Europe/Istanbul",with:"Europe/London"),source:"a"),at:day)
        XCTAssertEqual(agenda.next(at:day).map { CampusClock.clock($0.start) },["09:00","12:00"])
    }
    func testO20LeaveBeforeMidnightForNextDayService() {
        var plan = CampusPlan.example
        plan.custom[0].last = CampusClock.date(2026,12,29)
        plan.custom[0].byDay[3] = [5]
        let now = CampusClock.date(2026,12,28,22,0)
        let trip = plan.window(at:now)
        XCTAssertEqual(trip.state,.waiting)
        XCTAssertEqual(trip.leave,CampusClock.date(2026,12,28,23,52))
        XCTAssertEqual(trip.departures,[CampusClock.date(2026,12,29,0,5)])
        XCTAssertEqual(trip.alertDate,trip.leave)
        plan.custom[0].byDay[2] = []
        XCTAssertEqual(plan.window(at:now),trip)
    }
    func testO20DepartureAtIstanbulTime() {
        let plan = CampusPlan.example
        let current = plan.window(at:CampusPlan.exampleMoment)
        XCTAssertEqual(current.minutes,12)
        XCTAssertEqual(current.alertDate,CampusClock.date(2026,12,28,18,17))
        XCTAssertEqual(current.departures.map(CampusClock.clock),["18:30","19:30"])
        XCTAssertEqual(plan.window(at:CampusClock.date(2026,12,28,18,17)).state,.go)
        let reduced = plan.window(at:CampusClock.date(2026,12,28,18,18))
        XCTAssertEqual(reduced.state,.reduced)
        XCTAssertNil(reduced.alertDate)
        XCTAssertEqual(plan.window(at:CampusClock.date(2026,12,28,18,30)).departures.map(CampusClock.clock),["19:30"])
        XCTAssertEqual(plan.window(at:CampusClock.date(2026,12,28,19,31)).state,.lastPassed)
        XCTAssertEqual(plan.window(at:CampusClock.date(2026,12,29)).state,.expired)
    }
    func testO20ExceptionsTomorrowAndInvalid() {
        var plan = CampusPlan.example
        plan.overrides["sample"] = ["2026-12-28":[]]
        XCTAssertEqual(plan.window(at:day).state,.holiday)
        plan.custom[0].last = CampusClock.date(2026,12,29)
        plan.custom[0].byDay[3] = [430]
        let tomorrow = plan.window(at:day)
        XCTAssertTrue(tomorrow.exception)
        XCTAssertEqual(tomorrow.state,.holiday)
        XCTAssertTrue(tomorrow.departures.isEmpty)
        XCTAssertNil(tomorrow.alertDate)
        XCTAssertEqual(plan.window(at:CampusClock.date(2026,12,29)).departures.first,CampusClock.date(2026,12,29,7,10))
        plan.walk = Int.max
        XCTAssertEqual(plan.window(at:day).state,.invalid)
        XCTAssertNil(plan.window(at:day).alertDate)
        plan.favorite = nil
        XCTAssertEqual(plan.window(at:day).state,.choose)
    }
    func testO20NoStaleOfficialOrWrongDirection() throws {
        XCTAssertEqual(CampusRoute.officialRoutes.count,12)
        XCTAssertEqual(Set(CampusRoute.officialRoutes.map(\.id)).count,12)
        let inbound = CampusPlan(favorite:"metro-in")
        let term = try XCTUnwrap(inbound.current)
        XCTAssertFalse(term.outbound)
        XCTAssertTrue(term.times(day).contains(1435))
        XCTAssertFalse(term.times(CampusClock.date(2026,12,25)).contains(1435))
        XCTAssertEqual(term.times(CampusClock.date(2026,12,26)).first,45)
        let ended = inbound.window(at:CampusClock.date(2026,12,31))
        XCTAssertEqual(ended.state,.expired)
        XCTAssertNil(ended.alertDate)
        XCTAssertTrue(ended.departures.isEmpty)
        XCTAssertEqual(CampusRoute.parse("9:10 21.00, 09:10"),[550,1260])
        XCTAssertNil(CampusRoute.parse("24:00"))
        XCTAssertNil(CampusRoute.parse("-1:20"))
    }
}
