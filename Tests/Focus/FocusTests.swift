import XCTest
import Engine
@testable import Desk

private final class FocusTime {
    var wall = Date(timeIntervalSince1970:1_798_449_647)
    var continuous = 0.0
    var awake = 0.0
    func step(_ n:Double,sleep:Bool = false) {
        wall.addTimeInterval(n)
        continuous += n
        if !sleep { awake += n }
    }
    func service() -> FocusStore {
        let service = FocusStore()
        service.now = { self.wall }
        service.reading = { ClockReading(continuous:self.continuous,awake:self.awake) }
        service.archive.timeZone = "Europe/Istanbul"
        return service
    }
    func tile() -> Tile {
        let t = Tile(PanelID.timer.record())
        t.timer.tone = .silent
        return t
    }
}

final class FocusTests: XCTestCase {
    func testO06ClassicDoubleTapPauseResetAndImmediateCompletion() throws {
        let time = FocusTime(), service = time.service(), t = time.tile()
        var notifications = [UUID](), cancelled = [UUID]()
        t.options["timerNotify"] = "1"
        service.announce = { _,id in notifications.append(id) }
        service.cancelAlert = { cancelled.append($0) }
        service.toggle(t)
        let first = try XCTUnwrap(t.timer.runID)
        service.toggle(t)
        XCTAssertTrue(t.timer.running)
        time.step(1)
        service.update(t,at:time.wall)
        XCTAssertEqual(t.timer.display(at:time.wall),"4:59")
        service.toggle(t)
        time.step(21)
        XCTAssertEqual(t.timer.display(at:time.wall),"4:59")
        service.toggle(t)
        time.step(299)
        service.remove(t); t.reset()
        service.update(t,at:time.wall)
        XCTAssertEqual(cancelled,[first])
        XCTAssertTrue(notifications.isEmpty)
        XCTAssertEqual(t.timer.phase,.ready)
        service.toggle(t)
        let second = try XCTUnwrap(t.timer.runID)
        XCTAssertNotEqual(first,second)
        time.step(300)
        for _ in 0..<5 { service.update(t,at:time.wall) }
        XCTAssertEqual(notifications,[second])
        XCTAssertEqual(t.timer.display(at:time.wall),"0:00")
        XCTAssertEqual(service.archive.completedCount,0)
        t.acknowledge()
        service.credit(t)
        service.credit(t)
        XCTAssertEqual(service.archive.completedCount,1)
        XCTAssertEqual(service.archive.sessions[second]?.seconds,300)
    }

    func testO07ClassicTimersAreExclusiveThroughSleepAndRestore() throws {
        let time = FocusTime(), service = time.service(), a = time.tile(), b = time.tile()
        a.timer.configure(minutes:90); b.timer.configure(minutes:1)
        service.toggle(a); service.toggle(b)
        XCTAssertTrue(a.timer.running)
        XCTAssertEqual(b.timer.phase,.ready)
        a.compact = true
        service.sleep([a,b])
        time.step(63,sleep:true)
        service.update(a,at:time.wall); service.update(b,at:time.wall)
        XCTAssertEqual(b.timer.phase,.ready)
        XCTAssertEqual(a.timer.display(at:time.wall),"88:57")
        let row = try JSONDecoder().decode(Record.self,from:JSONEncoder().encode(a.record))
        let relaunched = Tile(row)
        time.step(60)
        time.service().update(relaunched,at:time.wall,restoring:true)
        XCTAssertEqual(relaunched.timer.display(at:time.wall),"87:57")
        XCTAssertEqual(relaunched.timer.runID,a.timer.runID)
        service.toggle(a)
        service.toggle(b)
        XCTAssertTrue(b.timer.running)
        service.sleep([a,b])
        time.step(63,sleep:true)
        service.update(b,at:time.wall)
        XCTAssertTrue(b.timer.ringing)
        XCTAssertTrue(a.timer.paused)
        b.reset()
    }

    func testO08ActivePauseSleepAndBreak() throws {
        let time = FocusTime(), service = time.service(), t = time.tile()
        service.start(tile:t,label:"CS306",minutes:50)
        let key = try XCTUnwrap(t.timer.runID)
        time.step(720); service.toggle(t)
        time.step(300); service.toggle(t)
        service.sleep([t])
        time.step(600,sleep:true)
        XCTAssertTrue(t.timer.paused)
        service.toggle(t)
        t.label = "CS999"
        time.step(180); service.update(t,at:time.wall)
        XCTAssertEqual(service.archive.totals(through:time.wall),["CS306":900])
        XCTAssertEqual(t.timer.display(at:time.wall),"35:00")
        time.step(2100); service.update(t,at:time.wall)
        XCTAssertEqual(service.archive.sessions[key]?.seconds,3000)
        XCTAssertEqual(service.archive.completedCount,1)
        XCTAssertTrue(t.timer.ringing)
        t.acknowledge(); time.step(60)
        service.toggle(t)
        XCTAssertTrue(t.studyBreak)
        XCTAssertEqual(t.timer.activeDuration,600)
        time.step(600); service.update(t,at:time.wall)
        XCTAssertEqual(service.archive.completedCount,1)
        XCTAssertEqual(service.archive.totals(through:time.wall),["CS306":3000])
    }

    func testO08CrashStopsAtCheckpointAndMissedSleepStopsActiveWork() throws {
        let time = FocusTime(), service = time.service(), t = time.tile()
        service.start(tile:t,label:"Course",minutes:50)
        time.step(110)
        service.update(t,at:time.wall)
        let record = try JSONDecoder().decode(Record.self,from:JSONEncoder().encode(t.record))
        let recovered = time.service()
        recovered.archive = try JSONDecoder().decode(FocusArchive.self,from:JSONEncoder().encode(service.archive))
        time.step(3600)
        let tile = Tile(record)
        recovered.update(tile,at:time.wall,restoring:true)
        XCTAssertTrue(tile.timer.paused)
        XCTAssertEqual(tile.timer.remaining(at:time.wall),2890)
        recovered.toggle(tile)
        time.step(50)
        time.step(600,sleep:true)
        recovered.update(tile,at:time.wall)
        XCTAssertTrue(tile.timer.paused)
        XCTAssertEqual(tile.timer.remaining(at:time.wall),2840)
        XCTAssertEqual(recovered.archive.totals(through:time.wall),["Course":160])
        XCTAssertEqual(recovered.archive.sessions.count,1)
        XCTAssertTrue(recovered.archive.validForStorage)
    }

    func testO08TwoVisibleReportsDoNotMutateCheckpointOrDuplicateTime() throws {
        let time = FocusTime(), service = time.service(), a = time.tile(), b = time.tile()
        service.start(tile:a,label:"A",minutes:25)
        service.start(tile:b,label:"B",minutes:50)
        time.step(6)
        for _ in 0..<2 {
            XCTAssertEqual(service.report().totals(through:time.wall),["A":6])
        }
        XCTAssertTrue(service.archive.totals(through:time.wall).isEmpty)
        time.step(4)
        service.update(a,at:time.wall); service.update(b,at:time.wall)
        time.step(7)
        XCTAssertEqual(service.report().totals(through:time.wall),["A":17])
        XCTAssertEqual(service.archive.totals(through:time.wall),["A":10])
    }

    func testO09MidnightOverlapSingleCompletionCorrectionAndDST() throws {
        var archive = FocusArchive()
        archive.timeZone = "America/New_York"
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-03-08T05:00:00Z"))
        let end = try XCTUnwrap(archive.calendar.date(byAdding:.day,value:1,to:date))
        XCTAssertEqual(end.timeIntervalSince(date),23*3600)
        let session = FocusEntry(id:UUID(),widget:UUID(),label:"A",started:date-300,spans:[.init(start:date-300,end:date+600)])
        XCTAssertTrue(archive.complete(session))
        XCTAssertFalse(archive.complete(session))
        XCTAssertFalse(archive.complete(session))
        XCTAssertEqual(archive.sessions.count,1)
        XCTAssertEqual(archive.totals(through:date+800),["A":600])
        XCTAssertEqual(archive.totals(through:date+800,days:7),["A":900])
        let shared = FocusEntry(id:UUID(),widget:UUID(),label:"B",started:date+300,spans:[.init(start:date+300,end:date+900)])
        XCTAssertTrue(archive.complete(shared))
        XCTAssertEqual(archive.totals(through:date+999),["A":600,"B":300])
        archive.correct(session.id,label:"C",seconds:400)
        XCTAssertEqual(archive.totals(through:date+999),["B":600,"C":100])
        XCTAssertEqual(archive.totals(through:end),[:])
        XCTAssertEqual(archive.completedCount,2)
        XCTAssertTrue(archive.validForStorage)
    }

    func testO09PausedCorrectionKeepsDeadlineAndEmitsOneEvent() throws {
        let time = FocusTime(), service = time.service(), t = time.tile()
        final class Events { var ids:[UUID] = [] }
        let events = Events()
        let token = NotificationCenter.default.addObserver(forName:.orbitFocusCompleted,object:nil,queue:nil) { note in
            if (note.object as? FocusStore) === service, let id = note.userInfo?["id"] as? UUID { events.ids.append(id) }
        }
        defer { NotificationCenter.default.removeObserver(token) }
        service.start(tile:t,label:"A",minutes:1)
        let id = try XCTUnwrap(t.timer.runID)
        time.step(30)
        XCTAssertFalse(service.correct(id,label:"B",seconds:20))
        service.toggle(t)
        XCTAssertFalse(service.correct(id,label:"B",seconds:60))
        XCTAssertTrue(service.correct(id,label:"B",seconds:20))
        XCTAssertEqual(t.timer.remaining(at:time.wall),40)
        time.step(2)
        service.toggle(t)
        time.step(40)
        for _ in 1...3 { service.update(t,at:time.wall) }
        XCTAssertEqual(events.ids,[id])
        XCTAssertEqual(service.archive.totals(through:time.wall),["B":60])
        XCTAssertEqual(service.archive.completedCount,1)
    }
    func testO10WallJumpAndClockSource() throws {
        let time = FocusTime(), service = time.service(), t = time.tile()
        service.toggle(t)
        time.step(4)
        time.wall += 3600
        service.update(t,at:time.wall)
        XCTAssertEqual(t.timer.display(at:time.wall),"4:56")
        time.wall -= 7200
        time.step(2)
        service.update(t,at:time.wall)
        XCTAssertEqual(t.timer.display(at:time.wall),"4:54")
        let restored = try JSONDecoder().decode(Countdown.self,from:JSONEncoder().encode(t.timer))
        XCTAssertEqual(restored.display(at:time.wall),"4:54")
        XCTAssertTrue(restored.validForStorage)
    }
    func testO06NonFiniteOrHostileValuesAndModeReversibility() {
        var c = Countdown()
        c.configure(seconds:0)
        c.configure(seconds:-60)
        c.toggle(at:Date(timeIntervalSince1970:.infinity))
        c.toggle(at:Date(timeIntervalSince1970:.nan))
        XCTAssertEqual(c.phase,.ready)
        XCTAssertEqual(c.duration,300)
        let tile = FocusTime().tile()
        tile.compact = true
        tile.timer.configure(seconds:91)
        tile.setStudyMode(true)
        XCTAssertFalse(tile.compact)
        XCTAssertEqual(tile.timer.duration,3000)
        tile.setStudyMode(false)
        XCTAssertTrue(tile.compact)
        XCTAssertEqual(tile.timer.duration,91)
    }
}
