import AppKit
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
        XCTAssertEqual(first().resetUntil,mon+3600,"The card can name the moment")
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

    func testHoursSplitAtMidnightWithoutOverlapsBreaksOrInventedDays() throws {
        var archive=FocusArchive(timeZone:"Europe/Istanbul")
        let cal=archive.calendar
        func at(_ day:Int,_ hour:Int,_ minute:Int=0)->Date {cal.date(from:.init(year:2026,month:12,day:day,hour:hour,minute:minute))!}
        // Two sessions overlap on Thursday, and one crosses midnight before it.
        for (start,end) in [(at(30,23,30),at(31,0,45)),(at(31,14,10),at(31,15,40)),(at(31,14,30),at(31,15))] {
            let id=UUID()
            archive.sessions[id]=FocusEntry(id:id,widget:id,label:"",started:start,spans:[.init(start:start,end:end)],completed:true)
        }
        var ledger=StudyLedger(since:at(30,0))
        ledger.other[at(31,0)]=[.init(start:at(31,15,30),end:at(31,16,20))]
        archive.ledger=ledger
        let now=at(31,18),page=StudyPage(now,at:now,archive:archive,live:[])
        XCTAssertEqual(page.days.map{Int($0.study/60)},[0,0,30,135,0,0,0])
        XCTAssertEqual(page.days[3].total,175*60)
        XCTAssertNil(page.days[1].total)
        XCTAssertEqual(page.week.study,165*60)
        XCTAssertEqual(page.week.average,82.5*60,"Days before the first record are not days without work")
        XCTAssertEqual(page.week.best?.day,at(31,0))
        let hours=StudyPage.hours(of:now,at:now,archive:archive,live:[])
        XCTAssertEqual(hours.count,24)
        XCTAssertEqual([0,14,15,16].map{Int(hours[$0].study/60)},[45,50,40,0])
        XCTAssertEqual([0,14,15,16].map{Int(hours[$0].total!/60)},[45,50,60,20])
        XCTAssertEqual(hours.reduce(0){$0+$1.study},page.days[3].study,accuracy:0.001)
        XCTAssertEqual(hours.filter(\.future).count,5)
        XCTAssertTrue(archive.ledger!.change(day:at(31,0),at:at(31,15),calendar:cal,undo:false))
        XCTAssertEqual(StudyPage.hours(of:now,at:now,archive:archive,live:[]).reduce(0){$0+$1.study},40*60,accuracy:0.001)
        XCTAssertEqual(StudyPage(now,at:now,archive:archive,live:[]).days[2].study,30*60,"A reset reaches one day only")
        let empty=StudyPage(now,at:now,archive:FocusArchive(timeZone:"GMT"),live:[]).week
        XCTAssertNil(empty.average)
        XCTAssertNil(empty.best)
    }

    func testClockChangeDaysHaveEveryHour() throws {
        for (zone,month,number,count) in [("America/New_York",3,8,23),("America/New_York",11,1,25),
                                          ("Africa/Cairo",4,24,23),("Africa/Cairo",10,29,25),("America/Santiago",9,6,23)] {
            var archive=FocusArchive(timeZone:zone)
            let cal=archive.calendar,noon=try XCTUnwrap(cal.date(from:.init(year:2026,month:month,day:number,hour:12)))
            let bounds=try XCTUnwrap(cal.dateInterval(of:.day,for:noon)),start=bounds.start,end=bounds.end,id=UUID()
            archive.sessions[id]=FocusEntry(id:id,widget:id,label:"",started:start-60,spans:[.init(start:start-60,end:end+60)],completed:true)
            let hours=StudyPage.hours(of:start,at:end+600,archive:archive,live:[])
            XCTAssertEqual(hours.count,count)
            XCTAssertEqual(hours.reduce(0){$0+$1.study},end.timeIntervalSince(start),accuracy:0.001)
        }
    }

    /// The week of a day that begins at one o'clock had only days that begin at one. Their resets and
    /// other counters were not found, and the first hour belonged to the day before.
    func testTheWeekOfADayWithoutMidnightKeepsItsDays() throws {
        for (zone,month,number) in [("Africa/Cairo",4,24),("America/Santiago",9,6)] {
            var archive=FocusArchive(timeZone:zone)
            let cal=archive.calendar,now=try XCTUnwrap(cal.date(from:.init(year:2026,month:month,day:number,hour:12)))
            let today=cal.startOfDay(for:now),yesterday=cal.startOfDay(for:today-3600),id=UUID()
            XCTAssertEqual(cal.component(.hour,from:today),1)
            archive.sessions[id]=FocusEntry(id:id,widget:id,label:"",started:yesterday+600,spans:[.init(start:yesterday+600,end:yesterday+1200)],completed:true)
            var ledger=StudyLedger(since:yesterday)
            ledger.other[yesterday]=[.init(start:yesterday+7200,end:yesterday+7500)]
            archive.ledger=ledger
            func page()->StudyPage {StudyPage(now,at:now,archive:archive,live:[])}
            XCTAssertEqual(page().days.map(\.day),page().days.map {cal.startOfDay(for:$0.day)})
            let column=try XCTUnwrap(page().days.first{$0.day==yesterday},zone)
            XCTAssertEqual(column.study,600)
            XCTAssertEqual(column.total,900)
            XCTAssertTrue(ledger.change(day:column.day,at:now,calendar:cal,undo:false))
            archive.ledger=ledger
            XCTAssertTrue(archive.validForStorage)
            XCTAssertEqual(page().days.first{$0.day==yesterday}?.reset,true)
            XCTAssertEqual(page().week.study,0)
        }
    }

    @MainActor func testDailyGoalSurvivesRestartAndOldArchives() throws {
        let temp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:temp)}
        let url=temp.appendingPathComponent("layout.json")
        let desk=Desktop(file:LayoutFile(url:url))
        desk.restore()
        XCTAssertNil(desk.focus.archive.goal)
        XCTAssertFalse(desk.changeStudyGoal(0))
        XCTAssertFalse(desk.changeStudyGoal(1441))
        XCTAssertTrue(desk.changeStudyGoal(120))
        let next=Desktop(file:LayoutFile(url:url))
        next.restore()
        XCTAssertEqual(next.focus.archive.goal,120)
        XCTAssertTrue(next.changeStudyGoal(nil))
        XCTAssertNil(next.focus.archive.goal)
        let old=try JSONDecoder().decode(FocusArchive.self,from:Data(#"{"sessions":[],"pots":[],"timeZone":"GMT"}"#.utf8))
        XCTAssertNil(old.goal)
        XCTAssertTrue(old.validForStorage)
        var broken=old
        broken.goal=0
        XCTAssertFalse(broken.validForStorage)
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

    @MainActor func testFailedUndoCannotTakeBackEarlierResetAfterHistoryUndoesLatest() throws {
        let temp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:temp,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:temp)}
        let file=LayoutFile(url:temp.appendingPathComponent("week.json"))
        XCTAssertNil(try file.load())
        let desk=Desktop(file:file)
        desk.focus.archive.timeZone="GMT"
        desk.hasStarted=true
        let start=StudyPage.monday(day,in:desk.focus.archive.calendar)
        let first=start+3600,second=first+600
        var now=first
        desk.focus.now={now}
        func item()->StudyWeekCard.Request {
            let archive=desk.focus.report()
            let column=StudyPage(start,at:now,archive:archive,live:[]).days[0]
            return .init(column:column,prior:archive.ledger?.cutoffs[start]?.last)
        }
        let id=UUID()
        desk.focus.archive.sessions[id]=FocusEntry(id:id,widget:id,label:"",started:first-300,
                                                   spans:[.init(start:first-300,end:first)],completed:true)
        XCTAssertNil(item().apply(to:desk,undo:false))
        now=second
        desk.focus.archive.sessions[id]?.spans.append(.init(start:first,end:second))
        XCTAssertNil(item().apply(to:desk,undo:false))
        XCTAssertEqual(desk.focus.archive.ledger?.cutoffs[start],[first,second])

        let original=item()
        file.inject={_ in throw LayoutFile.Problem.full}
        let failed=try XCTUnwrap(original.apply(to:desk,undo:true))
        file.inject=nil
        now+=30
        let retry=try XCTUnwrap(failed.retry(on:start,in:desk.focus.report()))
        XCTAssertTrue(retry.undo)
        XCTAssertEqual(retry.request.id,original.id)
        XCTAssertEqual(retry.request.prior,second)
        XCTAssertNil(failed.retry(on:start+86400,in:desk.focus.report()))

        // History undoes the second reset while the card still has the failed action.
        XCTAssertTrue(desk.changeStudyDay(start,undo:true,expected:second))
        XCTAssertNil(failed.retry(on:start,in:desk.focus.report()))
        // Even a press queued before the card redraw must still target the second reset.
        _=retry.request.apply(to:desk,undo:retry.undo)
        XCTAssertEqual(item().column.study,600)
        XCTAssertEqual(desk.focus.archive.ledger?.cutoffs[start],[first])
        XCTAssertEqual(try LayoutFile(url:file.url).load()?.focus?.ledger?.cutoffs[start],[first])
    }

    /// English in the United States showed "21 – Dec 27".
    @MainActor func testAnArrowThatComesToRestHandsTheKeyboardToTheOther() {
        func next(_ spot:StudyWeekCard.Spot?,_ earliest:Bool,_ latest:Bool)->StudyWeekCard.Spot? {
            StudyWeekCard.spot(after:spot,today:false,earliest:earliest,latest:latest)
        }
        // Back to the first week, and forward to this one.
        XCTAssertEqual(next(.back,true,false),.forth)
        XCTAssertEqual(next(.forth,false,true),.back)
        // In between, on the other arrow or elsewhere on the card nothing moves.
        for rest in [(false,false),(true,false),(false,true),(true,true)] {
            XCTAssertNil(next(nil,rest.0,rest.1))
            XCTAssertEqual(next(.goal,rest.0,rest.1),.goal)
            XCTAssertEqual(next(.today,rest.0,rest.1),.today)
            XCTAssertEqual(next(.back,false,rest.1),.back)
            XCTAssertEqual(next(.forth,rest.0,false),.forth)
        }
        // With a single week there is nowhere to go.
        XCTAssertEqual(next(.back,true,true),.back)
        XCTAssertEqual(next(.forth,true,true),.forth)
    }
    @MainActor func testTheWayBackToTodayLeavesTheKeyboardToAControlThatIsAwake() {
        XCTAssertEqual(StudyWeekCard.spot(after:.today,today:true,earliest:false,latest:true),.back)
        // All records lie in this week, so both arrows rest.
        XCTAssertEqual(StudyWeekCard.spot(after:.today,today:true,earliest:true,latest:true),.goal)
        // Somebody went there with the pointer.
        XCTAssertNil(StudyWeekCard.spot(after:nil,today:true,earliest:false,latest:true))
    }
    @MainActor func testOnlyTheKeyboardMarksAnArrow() {
        XCTAssertTrue(StudyWeekCard.marks(.back,already:false,after:.keyDown))
        // The mark goes along, whether the key is still down or not.
        XCTAssertTrue(StudyWeekCard.marks(.forth,already:true,after:.keyUp))
        XCTAssertFalse(StudyWeekCard.marks(.forth,already:false,after:.leftMouseUp))
        XCTAssertFalse(StudyWeekCard.marks(.forth,already:false,after:nil))
        XCTAssertFalse(StudyWeekCard.marks(nil,already:true,after:.keyDown))
    }
    func testAWeekNamesASharedMonthOnceAndOnItsOuterSide() throws {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        func day(_ y:Int,_ m:Int,_ d:Int) throws->Date {try XCTUnwrap(calendar.date(from:.init(year:y,month:m,day:d,hour:12)))}
        let first=try day(2026,12,21),last=try day(2026,12,27),late=try day(2026,12,28),next=try day(2027,1,3)
        for (choice,region,one,two) in [(OrbitLanguageChoice.turkish,"tr_TR","21 – 27 Ara","28 Ara – 3 Oca"),
                                        (.english,"en_US","Dec 21 – 27","Dec 28 – Jan 3"),
                                        (.english,"en_GB","21 – 27 Dec","28 Dec – 3 Jan")] {
            let format=OrbitFormat(choice:choice,region:Locale(identifier:region))
            XCTAssertEqual(StudyWeekCard.span(first,last,format:format,calendar:calendar),one,region)
            XCTAssertEqual(StudyWeekCard.span(late,next,format:format,calendar:calendar),two,region)
        }
    }
}
