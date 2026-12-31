import XCTest
import Engine
@testable import Desk

final class TaskLinkTests:XCTestCase {
    /// Behind another window or on a locked screen the tasks may go, the card may not.
    @MainActor func testACoveredOrLockedCardKeepsItsBody() throws {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let tile=Tile(InkDesign.tasks.draft(desk).record)
        tile.studyBoard=StudyBoard(rows:[StudyAction(title:"Problem set")])
        desk.track(tile,restoring:false)
        @MainActor func picture(_ visible:Bool) throws->(body:Bool,words:Bool) {
            let bitmap=try CardSheetTests.image(InkTasks(tile:tile,session:tile.studySession,desk:desk,store:desk.focus,visible:visible),WidgetSize.wide.size)
            var solid=true,bright=false
            for x in stride(from:4,to:316,by:3) {for y in stride(from:30,to:138,by:3) {
                guard let color=bitmap.colorAt(x:x,y:y) else{continue}
                if color.alphaComponent<0.99 {solid=false}
                if color.brightnessComponent>0.7 {bright=true}
            }}
            return (solid,bright)
        }
        for visible in [true,false] {
            let seen=try picture(visible)
            XCTAssertTrue(seen.body,"visible \(visible)")
            XCTAssertTrue(seen.words,"visible \(visible)")
        }
        desk.sessionStatus(Notification(name:.init("com.apple.screenIsLocked")))
        RunLoop.main.run(until:.now+0.05)
        XCTAssertTrue(desk.isDesktopIdle)
        let locked=try picture(true)
        XCTAssertTrue(locked.body)
        XCTAssertFalse(locked.words,"Nobody reads tasks on a locked screen")
    }

    @MainActor func testSameNameCopyStaleRowsAndPauseNeverRetargetTheTimer() throws {
        let path=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let desk=Desktop(file:LayoutFile(url:path))
        let a=StudyAction(title:"Problem set"), b=StudyAction(title:"Problem set")
        let source=Tile(InkDesign.tasks.draft(desk).record)
        let copy=Tile(InkDesign.tasks.draft(desk).record)
        let timer=Tile(InkDesign.study.draft(desk).record)
        source.studyBoard=StudyBoard(rows:[a,b])
        copy.studyBoard=source.studyBoard
        for item in [source,copy,timer] {
            desk.track(item,restoring:false)
            desk.board.current.put(OrbitLocation(item.record))
        }
        defer {timer.reset();desk.tick()}
        let start=Date.now
        var elapsed=0.0
        desk.focus.now={start+elapsed}
        desk.focus.reading={.init(continuous:elapsed,awake:elapsed)}
        desk.focus.announce={_,_ in XCTFail("No alert expected")}
        desk.focus.cancelAlert={_ in}
        let row=try XCTUnwrap(source.studySession.focusCandidate(b.id))
        _=StudyTaskSession(tile:source,row:row,minutes:25)
        XCTAssertTrue(desk.activeTimers.isEmpty)
        XCTAssertTrue(desk.focus.archive.sessions.isEmpty)
        var changed=row
        changed.title="Changed"
        XCTAssertFalse(desk.startInkTask(changed,minutes:25,source:source))
        XCTAssertFalse(desk.startInkTask(row,minutes:25,source:Tile(source.record)))
        XCTAssertTrue(desk.startInkTask(row,minutes:25,source:source))
        XCTAssertTrue(desk.linkedStudyTimer(for:source)===timer)
        XCTAssertNil(desk.linkedStudyTimer(for:copy))
        XCTAssertEqual(source.studySession.linkedTask(for:timer)?.id,b.id)
        XCTAssertFalse(desk.startInkTask(a,minutes:50,source:source))
        elapsed=200
        timer.toggleInstalledTimer()
        XCTAssertTrue(timer.timer.paused)
        XCTAssertTrue(desk.linkedStudyTimer(for:source)===timer)
        source.studyBoard=StudyBoard(rows:[a])
        XCTAssertNil(desk.linkedStudyTimer(for:source))
        XCTAssertTrue(timer.timer.paused)
        XCTAssertNil(source.studyBoard.rows.first?.finished)
        timer.reset()
        XCTAssertNil(timer.options["inkTaskCardID"])
        XCTAssertNil(timer.options["inkTaskID"])
    }

    func testAssignmentKeepsUnknownTimePastDueStateAndPartialSourceDistinct() throws {
        let now=CampusClock.date(2026,12,28,14,0)
        let task=CampusEvent(title:"Project",kind:.homework,start:now-60,end:now+600)
        let agenda=CampusAgenda(saved:[task],calendarID:"demo")
        guard case .upcoming(let row)=agenda.ink(at:now,live:[],permitted:true,index:0,partial:true)
        else {return XCTFail("Missing assignment")}
        XCTAssertTrue(row.partial)
        XCTAssertEqual(row.assignment?.assignmentKey,task.assignmentKey)
        XCTAssertEqual(row.detail,orbitText("Teslim zamanı geçti","Past due"))
        XCTAssertNil(row.position)
        var allDay=task
        allDay.allDay=true
        guard case .upcoming(let day)=CampusAgenda(saved:[allDay]).ink(at:now,live:[],permitted:false,index:0)
        else {return XCTFail("Missing day")}
        XCTAssertEqual(day.stamp,allDay.deadlineStamp(at:now))
        XCTAssertEqual(day.detail,"")
        XCTAssertNil(day.position)
    }
}
