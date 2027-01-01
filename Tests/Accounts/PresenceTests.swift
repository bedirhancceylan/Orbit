import XCTest
import Engine
@testable import Desk

private final class PresenceDefaults: UserDefaults {
    override func string(forKey key:String) -> String? {nil}
}

private final class PresenceClock {
    let start:Date
    var offset=0.0
    var now:Date {start+offset}
    init(start:Date) {self.start=start}
}

final class PresenceTests:XCTestCase {
    private let start=Date(timeIntervalSinceReferenceDate:800_000_000)

    @MainActor private func make(_ clock:PresenceClock) throws -> (FocusStore,Community) {
        let focus=FocusStore()
        focus.now={clock.now}
        focus.reading={ClockReading(continuous:clock.offset,awake:clock.offset)}
        focus.announce={ _,_ in XCTFail("Presence tests must not request a notification") }
        focus.cancelAlert={ _ in }
        focus.archive.timeZone="UTC"
        let defaults=try XCTUnwrap(PresenceDefaults(suiteName:UUID().uuidString))
        let model=Community(focus:focus,defaults:defaults,serviceURL:nil)
        return (focus,model)
    }

    @MainActor func testConcurrentCountersPauseResetAndFinishWithoutChangingStudyHistory() throws {
        let clock=PresenceClock(start:start)
        let (focus,model)=try make(clock)
        let timer=Tile(PanelID.timer.record()), stopwatch=Tile(Record(kind:.stopwatch))
        let hourglass=Tile(Record(kind:.hourglass))
        let cards=[timer,stopwatch,hourglass]
        timer.timer.start(minutes:25,at:start)
        let runID=timer.timer.runID
        model.updateCounters(cards,at:start)
        XCTAssertEqual(model.currentCounter?.id,timer.id)
        XCTAssertEqual(model.localState,.study)
        clock.offset=20
        ClockRun(stopwatch.options).toggle(clock.now,options:&stopwatch.options)
        model.updateCounters(cards,at:clock.now)
        clock.offset=60
        timer.timer.toggle(at:clock.now)
        model.updateCounters(cards,at:clock.now)
        XCTAssertEqual(model.localSeconds,60)
        XCTAssertEqual(model.currentCounter?.id,stopwatch.id)
        XCTAssertEqual(model.localState,.study)
        clock.offset=80
        ClockRun(stopwatch.options).toggle(clock.now,options:&stopwatch.options)
        model.updateCounters(cards,at:clock.now)
        XCTAssertEqual(model.localState,.idle)
        XCTAssertEqual(model.localSeconds,80)
        XCTAssertEqual(timer.timer.runID,runID)
        XCTAssertTrue(timer.timer.paused)
        clock.offset=90
        hourglass.timer.start(minutes:1,at:clock.now)
        model.updateCounters(cards,at:clock.now)
        XCTAssertEqual(model.currentCounter?.id,hourglass.id)
        clock.offset=180
        model.updateCounters(cards,at:clock.now)
        XCTAssertEqual(model.localState,.idle)
        XCTAssertEqual(model.localSeconds,140)
        XCTAssertTrue(focus.archive.sessions.isEmpty)
        XCTAssertFalse(model.sharing)
    }

    @MainActor func testStudyFocusOverlapAndBreakPrecedence() throws {
        let clock=PresenceClock(start:start)
        let (focus,model)=try make(clock)
        let timer=Tile(PanelID.timer.record()), study=Tile(PanelID.timer.record())
        let cards=[study,timer]
        study.timer.tone = .silent
        focus.start(tile:study,label:"Only on this Mac",minutes:1)
        model.updateCounters(cards,at:start)
        clock.offset=20
        timer.timer.start(minutes:10,at:clock.now)
        model.updateCounters(cards,at:clock.now)
        clock.offset=55
        XCTAssertEqual(model.localSeconds,55)
        XCTAssertEqual(model.currentCounter?.id,study.id)
        clock.offset=60
        focus.update(study,at:clock.now)
        // A silent finish still presents the visual alarm. Dismiss it before
        // the next user tap starts the break.
        XCTAssertTrue(study.timer.ringing)
        focus.toggle(study)
        XCTAssertEqual(study.timer.phase,.finished)
        clock.offset=61
        focus.toggle(study)
        XCTAssertTrue(study.studyBreak)
        model.updateCounters(cards,at:clock.now)
        XCTAssertEqual(model.localState,.study)
        XCTAssertEqual(model.currentCounter?.id,timer.id)
        clock.offset=85
        timer.timer.reset()
        model.updateCounters(cards,at:clock.now)
        XCTAssertEqual(model.localState,.rest)
        clock.offset=105
        XCTAssertEqual(model.localSeconds,85)
        XCTAssertEqual(focus.summary().today,["Only on this Mac":60])
        let body=CommunityAPI.presence(model.localState,seconds:model.localSeconds)
        XCTAssertEqual(Set(body.keys),["state","seconds","enable"])
        XCTAssertEqual(body["seconds"] as? Int,85)
        XCTAssertEqual(body["state"] as? String,"break")
    }

    @MainActor func testPomodoroWorkBreakPauseAndSkipOnlyCountActualWork() throws {
        let clock=PresenceClock(start:start)
        let (_,model)=try make(clock)
        let pomodoro=Tile(Record(kind:.pomodoro))
        pomodoro.options=["focusSeconds":"10","restSeconds":"5","longSeconds":"7","anchor":String(start.timeIntervalSince1970)]
        model.updateCounters([pomodoro],at:start)
        XCTAssertEqual(model.localState,.study)
        clock.offset=11
        model.updateCounters([pomodoro],at:clock.now)
        XCTAssertEqual(model.localState,.rest)
        XCTAssertEqual(model.localSeconds,10)
        clock.offset=16
        model.updateCounters([pomodoro],at:clock.now)
        XCTAssertEqual(model.localState,.study)
        XCTAssertEqual(model.localSeconds,11)
        clock.offset=19
        pomodoro.options["elapsed"]="25"
        pomodoro.options["anchor"]=String(clock.now.timeIntervalSince1970)
        model.updateCounters([pomodoro],at:clock.now)
        XCTAssertEqual(model.localSeconds,14)
        XCTAssertEqual(model.localState,.rest)
        ClockRun(pomodoro.options).toggle(clock.now,options:&pomodoro.options)
        model.updateCounters([pomodoro],at:clock.now)
        XCTAssertEqual(model.localState,.idle)
        clock.offset=49
        ClockRun.reset(&pomodoro.options)
        model.updateCounters([pomodoro],at:clock.now)
        XCTAssertNil(model.currentCounter)
        XCTAssertEqual(model.localSeconds,14)
    }

    @MainActor func testFrequentTicksSkipTraversalUntilTransitionButWakeAndEditsRescan() throws {
        let clock=PresenceClock(start:start)
        let (_,model)=try make(clock)
        let work=Tile(Record(kind:.pomodoro))
        work.options=["focusSeconds":"20","restSeconds":"15","anchor":String(start.timeIntervalSince1970)]
        var visits=0
        let list=AnySequence<Tile> {
            visits+=1
            return [work].makeIterator()
        }
        model.updateCounters(list,at:start)
        XCTAssertEqual(visits,1)
        for step in 1..<100 {
            clock.offset=Double(step)/5
            model.updateCounters(list,at:clock.now,periodic:true)
            XCTAssertEqual(model.localSeconds,Int(clock.offset))
        }
        XCTAssertEqual(visits,1)
        clock.offset=20
        model.updateCounters(list,at:clock.now,periodic:true)
        XCTAssertEqual(visits,2)
        XCTAssertEqual(model.localState,.rest)
        model.sleep()
        clock.offset=36
        model.updateCounters(list,at:clock.now,periodic:true)
        XCTAssertEqual(visits,2)
        XCTAssertEqual(model.localState,.away)
        model.wake()
        model.updateCounters(list,at:clock.now,periodic:true)
        XCTAssertEqual(visits,3)
        XCTAssertEqual(model.localState,.study)
        clock.offset=45
        ClockRun.reset(&work.options)
        model.updateCounters(list,at:clock.now)
        XCTAssertEqual(visits,4)
        XCTAssertEqual(model.localState,.idle)
        XCTAssertEqual(model.localSeconds,29)
    }

    @MainActor func testSleepWakeAndRestoredSessionSkipInactiveTime() throws {
        let clock=PresenceClock(start:start)
        let (focus,model)=try make(clock)
        let stopwatch=Tile(Record(kind:.stopwatch))
        ClockRun(stopwatch.options).toggle(start,options:&stopwatch.options)
        model.updateCounters([stopwatch],at:start)
        clock.offset=15
        model.sleep()
        XCTAssertEqual(model.localState,.away)
        clock.offset=600
        model.updateCounters([stopwatch],at:clock.now)
        XCTAssertEqual(model.localSeconds,15)
        model.wake()
        model.updateCounters([stopwatch],at:clock.now)
        clock.offset=610
        XCTAssertEqual(model.localSeconds,25)
        let rows=[stopwatch.record]
        let snapshot=LayoutFile.Archive(items:rows,board:OrbitBoard(rows),focus:focus.archive,counterDay:model.counterDay)
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:dir)}
        let file=LayoutFile(url:dir.appendingPathComponent("layout.json"))
        try file.commit(snapshot)
        let restored=try XCTUnwrap(file.load())
        XCTAssertEqual(restored.counterDay,snapshot.counterDay)
        clock.offset=1200
        let (_,second)=try make(clock)
        second.updateCounters([stopwatch],at:clock.now,restoring:true,stored:restored.counterDay)
        XCTAssertEqual(second.localSeconds,25)
        clock.offset=1210
        XCTAssertEqual(second.localSeconds,35)
        XCTAssertFalse(second.sharing)
        XCTAssertEqual(second.localState,.study)
    }

    @MainActor func testLocalMidnightAndPreviewExclusion() throws {
        let clock=PresenceClock(start:Date(timeIntervalSince1970:86400*20000-10))
        let (focus,model)=try make(clock)
        let real=Tile(PanelID.timer.record()), preview=Tile(PanelID.timer.record(),preview:true)
        preview.timer.start(minutes:1,at:clock.now)
        model.updateCounters([preview],at:clock.now)
        XCTAssertEqual(model.localState,.idle)
        real.timer.start(minutes:2,at:clock.now)
        model.updateCounters([preview,real],at:clock.now)
        clock.offset=8
        XCTAssertEqual(model.localSeconds,8)
        clock.offset=22
        model.updateCounters([preview,real],at:clock.now)
        XCTAssertEqual(model.localSeconds,12)
        let yesterday=focus.archive.calendar.startOfDay(for:clock.start)
        XCTAssertEqual(focus.archive.ledger?.other[yesterday],[StudySpan(start:clock.start,end:clock.start+10)])
        let archived=StudyPage(yesterday,at:clock.now,archive:focus.report(),live:model.counterDay ?? [])
        XCTAssertEqual(archived.days.first{$0.day==yesterday}?.total,10)
        XCTAssertEqual(model.counterDay,[StudySpan(start:clock.start+10,end:clock.now)])
        model.updateCounters([preview],at:clock.now)
        XCTAssertEqual(model.localState,.idle)
        clock.offset+=86400
        XCTAssertEqual(model.localSeconds,0)
        XCTAssertNil(model.counterDay)
    }

    @MainActor private func overnightStopwatch() throws -> (Desktop,PresenceClock,Date) {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock {try? FileManager.default.removeItem(at:dir)}
        let file=LayoutFile(url:dir.appendingPathComponent("layout.json"))
        XCTAssertNil(try file.load())
        let desk=Desktop(file:file)
        desk.hasStarted=true
        desk.focus.archive.timeZone="Europe/Istanbul"
        let midnight=try XCTUnwrap(desk.focus.archive.calendar.date(from:.init(year:2026,month:12,day:28)))
        let clock=PresenceClock(start:midnight-600)
        desk.focus.now={clock.now}
        let watch=Tile(Record(kind:.stopwatch))
        ClockRun(watch.options).toggle(clock.now,options:&watch.options)
        desk.track(watch,restoring:false)
        desk.tick()
        XCTAssertEqual(desk.social.currentCounter?.id,watch.id)
        // No more ticks or counter edits between 23:50 and the first save at 00:05.
        clock.offset=900
        return (desk,clock,midnight)
    }

    @MainActor func testRunningStopwatchSurvivesMidnightExitAndRelaunchWithoutATick() throws {
        let (desk,clock,midnight)=try overnightStopwatch()
        let yesterday=desk.focus.archive.calendar.startOfDay(for:clock.start)
        XCTAssertTrue(desk.approveExit(discard:{false}))
        let saved=try XCTUnwrap(LayoutFile(url:desk.file.url).load())
        XCTAssertEqual(saved.focus?.ledger?.other[yesterday],[StudySpan(start:clock.start,end:midnight)])
        XCTAssertEqual(saved.counterDay,[StudySpan(start:midnight,end:clock.now)])
        // Termination flushes again after suspension. The first ten minutes must appear once.
        desk.social.sleep()
        desk.flush()
        XCTAssertNil(desk.saveIssue)
        clock.offset+=120
        let language=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=language}
        let reopened=Desktop(file:LayoutFile(url:desk.file.url))
        reopened.focus.now={clock.now}
        reopened.restore()
        XCTAssertNil(reopened.failure)
        XCTAssertEqual(reopened.social.localState,.study)
        XCTAssertEqual(reopened.focus.archive.ledger?.other[yesterday],saved.focus?.ledger?.other[yesterday])
        func total(_ day:Date)->Double? {
            StudyPage(day,at:clock.now,archive:reopened.focus.report(),live:reopened.social.counterDay ?? [])
                .days.first{$0.day==day}?.total
        }
        XCTAssertEqual(total(yesterday),600)
        XCTAssertEqual(total(midnight),300)
        clock.offset+=30
        XCTAssertEqual(total(midnight),330)
        XCTAssertTrue(reopened.focus.archive.sessions.isEmpty)
    }

    @MainActor func testFirstSaveWhileAsleepClosesYesterdayWithoutCountingSleep() throws {
        let (desk,clock,midnight)=try overnightStopwatch()
        let yesterday=desk.focus.archive.calendar.startOfDay(for:clock.start)
        let suspended=clock.now
        desk.social.sleep()
        clock.offset+=120
        desk.flush()
        let saved=try XCTUnwrap(LayoutFile(url:desk.file.url).load())
        XCTAssertEqual(saved.focus?.ledger?.other[yesterday],[StudySpan(start:clock.start,end:midnight)])
        XCTAssertEqual(saved.counterDay,[StudySpan(start:midnight,end:suspended)])
        XCTAssertEqual(desk.social.localState,.away)
    }

    @MainActor func testResetAsFirstActionAfterMidnightKeepsTheClosedDay() throws {
        for resetToday in [true,false] {
            let (desk,clock,midnight)=try overnightStopwatch()
            let yesterday=desk.focus.archive.calendar.startOfDay(for:clock.start)
            let day=resetToday ? midnight:yesterday
            let cutoff=resetToday ? clock.now:midnight
            XCTAssertTrue(desk.changeStudyDay(day,undo:false,expected:nil))
            let saved=try XCTUnwrap(LayoutFile(url:desk.file.url).load())
            XCTAssertEqual(saved.focus?.ledger?.cutoffs[day],[cutoff])
            XCTAssertEqual(saved.focus?.ledger?.other[yesterday],[StudySpan(start:clock.start,end:midnight)])
            XCTAssertEqual(saved.counterDay,[StudySpan(start:midnight,end:clock.now)])
            XCTAssertEqual(desk.focus.archive.ledger,saved.focus?.ledger)
            XCTAssertTrue(desk.changeStudyDay(day,undo:true,expected:cutoff))
            XCTAssertEqual(desk.focus.archive.ledger?.other[yesterday],saved.focus?.ledger?.other[yesterday])
        }
    }

    func testRejectMalformedIntervalsAndKeepFieldsThroughRetirement() throws {
        let focus=FocusArchive(timeZone:"UTC")
        let rows=[Record(kind:.news)]
        let span=StudySpan(start:start,end:start+60)
        let archive=LayoutFile.Archive(items:rows,board:OrbitBoard(rows),focus:focus,counterDay:[span])
        let data=try JSONEncoder().encode(archive)
        let old=String(decoding:data,as:UTF8.self).replacingOccurrences(of:#""kind":"news""#,with:#""kind":"ai""#)
        let migrated=try LayoutFile.decode(Data(old.utf8))
        XCTAssertTrue(migrated.items.isEmpty)
        XCTAssertEqual(migrated.counterDay,[span])
        for intervals in [[span,span],[StudySpan(start:start,end:start-10)],[StudySpan(start:start,end:start+100000)]] {
            var invalid=archive
            invalid.counterDay=intervals
            XCTAssertThrowsError(try LayoutFile.decode(JSONEncoder().encode(invalid)))
        }
    }
}
