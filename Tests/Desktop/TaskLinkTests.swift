import XCTest
import Engine
@testable import Desk

final class TaskLinkTests:XCTestCase {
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
}
