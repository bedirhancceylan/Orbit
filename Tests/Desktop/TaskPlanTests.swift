import XCTest
import Engine
@testable import Desk

final class TaskPlanTests:XCTestCase {
    @MainActor private final class Session {
        let desk:Desktop
        let source:Tile
        let timer:Tile
        let row=StudyAction(title:"Exercise", course:"Physics")
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var elapsed=0.0
        init(_ work:Int,_ rest:Int) {
            desk=Desktop(file:LayoutFile(url:folder))
            source=Tile(InkDesign.tasks.draft(desk).record)
            timer=Tile(InkDesign.study.draft(desk).record)
            timer.timer.tone = .silent
            timer.configureStudy(work:work,rest:rest)
            source.studyBoard=StudyBoard(rows:[row])
            let start=Date.now
            desk.focus.now={ [weak self] in start+(self?.elapsed ?? 0) }
            desk.focus.reading={ [weak self] in
                let seconds=self?.elapsed ?? 0
                return .init(continuous:seconds,awake:seconds)
            }
            desk.focus.announce={_,_ in}
            desk.focus.cancelAlert={_ in}
            for item in [source,timer] {
                desk.track(item,restoring:false)
                desk.board.current.put(OrbitLocation(item.record))
            }
        }
        func stop() {
            timer.reset()
            desk.tick()
        }
    }

    @MainActor func testSavedNinetyHasFifteenMinuteBreak() throws {
        let s=Session(5400,900)
        defer {s.stop()}
        XCTAssertTrue(s.desk.startInkTask(s.row,minutes:nil,source:s.source))
        XCTAssertEqual(s.timer.timer.activeDuration,5400)
        XCTAssertEqual(s.timer.studyRest,900)
        s.elapsed=5401
        s.desk.focus.update(s.timer,at:s.desk.focus.now())
        if s.timer.timer.ringing {s.timer.acknowledge()}
        s.desk.focus.toggle(s.timer)
        XCTAssertTrue(s.timer.studyBreak)
        XCTAssertEqual(s.timer.timer.activeDuration,900)
    }

    @MainActor func testSavedSubminutePlanKeepsBothValues() throws {
        let s=Session(1530,450)
        defer {s.stop()}
        XCTAssertTrue(s.desk.startInkTask(s.row,minutes:nil,source:s.source))
        XCTAssertEqual(s.timer.timer.activeDuration,1530)
        XCTAssertEqual(s.timer.studyWork,1530)
        XCTAssertEqual(s.timer.studyRest,450)
        XCTAssertEqual(s.desk.activeTimers.count,1)
        XCTAssertEqual(s.desk.focus.archive.sessions.count,1)
        XCTAssertTrue(s.desk.linkedStudyTimer(for:s.source)===s.timer)
        XCTAssertEqual(s.timer.options["inkTaskID"],s.row.id.uuidString)
    }

    @MainActor func testOneOffDoesNotOverwriteSavedPlan() throws {
        let s=Session(1530,450)
        defer {s.stop()}
        XCTAssertTrue(s.desk.startInkTask(s.row,minutes:25,source:s.source))
        XCTAssertEqual(s.timer.timer.activeDuration,1500)
        s.elapsed=15
        s.timer.reset()
        XCTAssertEqual(s.timer.studyWork,1530)
        XCTAssertEqual(s.timer.studyRest,450)
        XCTAssertTrue(s.desk.startInkTask(s.row,minutes:nil,source:s.source))
        XCTAssertEqual(s.timer.timer.activeDuration,1530)
    }
}

extension TaskPlanTests {
    func testStablePlanRowsUseBothDurationsAndNeverDuplicateTheSavedPair() {
        for saved in TaskStudyPlan.presets+[.init(work:1530,rest:450),.init(work:1500,rest:450)] {
            let choices=saved.choices
            XCTAssertEqual(choices.first,saved)
            XCTAssertEqual(choices.count,TaskStudyPlan.presets.contains(saved) ? 3:4)
            XCTAssertEqual(Set(choices).count,choices.count)
            for minutes in [25,50,90] {
                let chosen=TaskStudyPlan.resolve(minutes,saved:saved)
                XCTAssertTrue(choices.contains(where:{$0==chosen}))
                XCTAssertEqual(saved.choices,choices)
            }
        }
        XCTAssertEqual(TaskStudyPlan.duration(1530),"25:30")
        XCTAssertEqual(TaskStudyPlan.duration(450),"7:30")
    }

    @MainActor func testOneOffAppliesToOneWorkAndOneBreakAcrossPauseAndRestore() throws {
        let s=Session(1530,450)
        defer {s.stop()}
        let selected=TaskStudyPlan(work:5400,rest:900)
        XCTAssertTrue(s.desk.startInkTask(s.row,plan:selected,source:s.source))
        let id=try XCTUnwrap(s.timer.timer.runID)
        XCTAssertEqual(s.timer.studyWork,1530)
        XCTAssertEqual(s.timer.studyRest,450)
        XCTAssertEqual(s.timer.timer.activeDuration,5400)
        XCTAssertFalse(s.desk.startInkTask(s.row,plan:selected,source:s.source))
        s.elapsed=100
        s.desk.focus.toggle(s.timer)
        XCTAssertTrue(s.timer.timer.paused)
        XCTAssertEqual(s.timer.timer.runID,id)
        let copy=try JSONDecoder().decode(Record.self,from:JSONEncoder().encode(s.timer.record))
        let restored=Tile(copy)
        XCTAssertEqual(restored.taskPlanOverride,selected)
        XCTAssertEqual(restored.timer.runID,id)
        XCTAssertEqual(restored.savedTaskPlan,.init(work:1530,rest:450))
        XCTAssertNil(Tile(s.timer.duplicateRecord()).taskPlanOverride)
        s.elapsed=101
        s.desk.focus.toggle(s.timer)
        XCTAssertEqual(s.timer.timer.runID,id)
        s.elapsed=5402
        s.desk.focus.update(s.timer,at:s.desk.focus.now())
        if s.timer.timer.ringing {s.timer.acknowledge()}
        s.desk.focus.toggle(s.timer)
        XCTAssertTrue(s.timer.studyBreak)
        XCTAssertEqual(s.timer.timer.activeDuration,900)
        XCTAssertEqual(s.desk.focus.archive.sessions.count,1)
        XCTAssertEqual(s.desk.focus.archive.sessions[id]?.seconds,5400)
        s.elapsed=6303
        s.desk.focus.update(s.timer,at:s.desk.focus.now())
        if s.timer.timer.ringing {s.timer.acknowledge()}
        s.desk.focus.toggle(s.timer)
        XCTAssertFalse(s.timer.studyBreak)
        XCTAssertNil(s.timer.taskPlanOverride)
        XCTAssertNil(s.timer.options["inkTaskID"])
        XCTAssertEqual(s.timer.timer.activeDuration,1530)
        XCTAssertEqual(s.timer.studyRest,450)
    }

    @MainActor func testChoiceDraftAndRejectedTaskDoNotChangePlanOrStartWork() throws {
        let s=Session(1530,450)
        defer {s.stop()}
        let before=s.timer.record
        _=StudyTaskSession(tile:s.source,row:s.row)
        _=StudyTaskSession(tile:s.source,row:s.row,minutes:25)
        var stale=s.row
        stale.title="Changed"
        XCTAssertFalse(s.desk.startInkTask(stale,plan:.standard,source:s.source))
        XCTAssertFalse(s.desk.startInkTask(s.row,plan:.init(work:0,rest:5),source:s.source))
        XCTAssertFalse(s.desk.startInkTask(s.row,plan:.init(work:1,rest:86401),source:s.source))
        XCTAssertEqual(s.timer.record,before)
        XCTAssertTrue(s.desk.focus.archive.sessions.isEmpty)
    }

    @MainActor func testSavedSecondsAtRangeLimitsAndNoPlanDefault() throws {
        for pair in [TaskStudyPlan(work:1,rest:59),.init(work:86400,rest:86399)] {
            let s=Session(pair.work,pair.rest)
            defer {s.stop()}
            XCTAssertTrue(s.desk.startInkTask(s.row,minutes:nil,source:s.source))
            XCTAssertEqual(s.timer.timer.activeDuration,pair.work)
            XCTAssertEqual(s.timer.studyRest,pair.rest)
        }
        let s=Session(3000,600)
        defer {s.stop()}
        s.timer.options["studyWork"]=nil
        s.timer.options["studyRest"]=nil
        XCTAssertTrue(s.desk.startInkTask(s.row,minutes:nil,source:s.source))
        XCTAssertEqual(s.timer.timer.activeDuration,1500)
        XCTAssertEqual(s.timer.studyRest,300)
    }

    @MainActor func testExplicitShortBreakStillMeansFiveMinutes() {
        let s=Session(1530,450)
        defer {s.stop()}
        XCTAssertTrue(s.desk.startInkTask(s.row,minutes:90,source:s.source))
        s.elapsed=30
        s.timer.handleInkTimer(.shortBreak)
        XCTAssertTrue(s.timer.studyBreak)
        XCTAssertEqual(s.timer.timer.activeDuration,300)
        XCTAssertEqual(s.timer.savedTaskPlan,.init(work:1530,rest:450))
        XCTAssertNil(s.timer.taskPlanOverride)
    }
}

extension TaskPlanTests {
    @MainActor func testFinishedOneOffReopensTheSameTaskWithSavedSeconds() throws {
        let s=Session(1530,450)
        defer {s.stop()}
        XCTAssertTrue(s.desk.startInkTask(s.row,plan:.standard,source:s.source))
        let first=try XCTUnwrap(s.timer.timer.runID)
        s.elapsed=1501
        s.desk.focus.update(s.timer,at:s.desk.focus.now())
        if s.timer.timer.ringing {s.timer.acknowledge()}
        XCTAssertEqual(s.desk.focus.archive.sessions[first]?.seconds,1500)
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)
        XCTAssertEqual(s.timer.savedTaskPlan,.init(work:1530,rest:450))
        XCTAssertTrue(s.desk.startInkTask(s.row,minutes:nil,source:s.source))
        XCTAssertNotEqual(s.timer.timer.runID,first)
        XCTAssertEqual(s.timer.timer.activeDuration,1530)
        XCTAssertNil(s.timer.taskPlanOverride)
        XCTAssertEqual(s.desk.focus.archive.completedCount,1)
        XCTAssertEqual(s.desk.activeTimers.count,1)
        XCTAssertTrue(s.desk.linkedStudyTimer(for:s.source)===s.timer)
        XCTAssertEqual(s.timer.options["inkTaskID"],s.row.id.uuidString)
    }
}
