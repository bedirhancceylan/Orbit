import XCTest
@testable import Desk

final class StudyWeekTests:XCTestCase {
    let day=Date(timeIntervalSince1970:1_798_502_400)
    func testSundayIntoMondayResetPreservesOriginalAndCanUndoAcrossLaunch() throws {
        var archive=FocusArchive(timeZone:"GMT")
        let cal=archive.calendar
        let mon=StudyPage.monday(day,in:cal)
        XCTAssertEqual(cal.component(.weekday,from:mon),2)
        let id=UUID(),work=StudySpan(start:mon-900,end:mon+900)
        archive.sessions[id]=FocusEntry(id:id,widget:UUID(),label:"Bio",started:work.start,spans:[work])
        var ledger=StudyLedger(since:mon-86400)
        XCTAssertTrue(ledger.change(day:mon,at:mon+900,calendar:cal,undo:false))
        archive.ledger=ledger
        archive.sessions[id]?.spans.append(.init(start:mon+900,end:mon+1200))
        let raw=archive.sessions
        let encoded=try JSONEncoder().encode(archive)
        var copy=try JSONDecoder().decode(FocusArchive.self,from:encoded)
        XCTAssertTrue(copy.validForStorage)
        let column=StudyPage(mon,at:mon+1200,archive:copy,live:[]).days[0]
        XCTAssertEqual(column.study,300)
        XCTAssertEqual(column.total,300)
        XCTAssertEqual(StudyPage(mon-1,at:mon+1200,archive:copy,live:[]).days[6].study,900)
        XCTAssertTrue(copy.ledger!.change(day:mon,at:mon+1200,calendar:cal,undo:true))
        XCTAssertEqual(StudyPage(mon,at:mon+1200,archive:copy,live:[]).days[0].study,1200)
        XCTAssertEqual(copy.sessions,raw)
    }

    func testUnionOfIntervalsAndRepeatedReset() {
        var archive=FocusArchive(timeZone:"GMT")
        let cal=archive.calendar,mon=StudyPage.monday(day,in:archive.calendar)
        let id=UUID(), s=StudySpan(start:mon,end:mon+5400)
        archive.sessions[id]=FocusEntry(id:id,widget:UUID(),label:"Bio",started:mon,spans:[s])
        let others=[StudySpan(start:mon+3600,end:mon+7200)]
        archive.ledger=StudyLedger(since:mon)
        func first()->StudyColumn {StudyPage(mon,at:mon+7300,archive:archive,live:others).days[0]}
        XCTAssertEqual(first().study,5400)
        XCTAssertEqual(first().total,7200)
        XCTAssertTrue(archive.ledger!.change(day:mon,at:mon+3600,calendar:cal,undo:false))
        XCTAssertEqual(first().total,3600)
        XCTAssertTrue(archive.ledger!.change(day:mon,at:mon+7300,calendar:cal,undo:false))
        XCTAssertEqual(first().total,0)
        XCTAssertEqual(first().study,0)
        XCTAssertTrue(archive.ledger!.change(day:mon,at:mon+7300,calendar:cal,undo:true))
        XCTAssertEqual(first().total,3600)
        XCTAssertFalse(archive.ledger!.change(day:mon+86400,at:mon+7300,calendar:cal,undo:false))
        XCTAssertNil(StudyPage(mon-1,at:mon+7300,archive:archive,live:[]).days.last?.total)
    }

    func testAuxiliaryMidnightAndDaylightSaving() throws {
        var archive=FocusArchive(timeZone:"America/New_York")
        let cal=archive.calendar
        for (month,number,hours) in [(3,8,23),(11,1,25)] {
            let start=try XCTUnwrap(cal.date(from:.init(year:2026,month:month,day:number)))
            let end=try XCTUnwrap(cal.date(byAdding:.day,value:1,to:start))
            var record=StudyLedger(since:start)
            let spans=[StudySpan(start:start-45,end:end+120)]
            record.close(spans,before:end,calendar:cal)
            record.close(spans,before:end,calendar:cal)
            archive.ledger=record
            XCTAssertTrue(archive.validForStorage)
            let last=StudyPage(start,at:end+120,archive:archive,live:[]).days.last!
            XCTAssertEqual(last.total,Double(hours*3600))
            XCTAssertEqual(last.study,0)
        }
    }

    @MainActor func testActualCardResetWhileCounterRunsSurvivesRestartAndWriteFailure() throws {
        let temp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:temp)}
        let file=LayoutFile(url:temp.appendingPathComponent("week.json"))
        XCTAssertNil(try file.load())
        let desk=Desktop(file:file)
        desk.focus.archive.timeZone="GMT"
        desk.hasStarted=true
        let start=desk.focus.archive.calendar.startOfDay(for:day)
        var now=start+3600
        desk.focus.now={now}
        let counter=Tile(PanelID.timer.record())
        counter.timer.start(minutes:25,at:now)
        desk.items=[counter]
        desk.itemsByID[counter.id]=counter
        desk.social.updateCounters([counter],at:now)
        let original=counter.timer
        now+=90
        desk.writable=false
        XCTAssertFalse(desk.changeStudyDay(start,undo:false,expected:nil))
        desk.writable=true
        XCTAssertTrue(desk.changeStudyDay(start,undo:false,expected:nil))
        let marker=now
        let saved=try LayoutFile(url:file.url).load()
        XCTAssertEqual(saved?.focus?.ledger?.cutoffs[start],[marker])
        XCTAssertEqual(counter.timer,original)
        now+=20
        func total()->Double? {
            StudyPage(start,at:now,archive:desk.focus.report(),live:desk.social.counterDay ?? [])
                .days.first{$0.day==start}?.total
        }
        XCTAssertEqual(total(),20)
        XCTAssertFalse(desk.changeStudyDay(start,undo:true,expected:nil))
        file.inject={_ in throw LayoutFile.Problem.full}
        XCTAssertFalse(desk.changeStudyDay(start,undo:true,expected:marker))
        XCTAssertEqual(total(),20)
        file.inject=nil
        XCTAssertTrue(desk.changeStudyDay(start,undo:true,expected:marker))
        XCTAssertEqual(total(),110)
        XCTAssertEqual(counter.timer,original)
        XCTAssertNil(try LayoutFile(url:file.url).load()?.focus?.ledger?.cutoffs[start])
    }
}
