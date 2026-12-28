import XCTest
import EventKit
@testable import Desk

final class StudyTests:XCTestCase {
    private let now = Date(timeIntervalSince1970:1_798_449_647)

    func testStoredTasksKeepLocalSubjectsAndIgnoreUnrelatedOptions() throws {
        var record = PanelID.three.record()
        record.options["studyTasks"] = #"{"rows":[{"id":"D509DE99-DB09-4225-A9DD-D5B5C938F885","title":"Review","course":"CS405","listed":true,"start":0}]}"#
        record.options["studyLibrary"] = #"{"courses":[{"code":"Archived"}]}"#
        let tile = Tile(record)
        XCTAssertEqual(tile.studyBoard.today(now).map(\.title), ["Review"])
        XCTAssertEqual(tile.courseSearchTerms, "CS405")
        tile.studyBoard.add("Practice", course:"CS412", now:now)
        tile.studyBoard.add("External", course:"Private", now:now, remoteID:"test-task")
        let saved = try JSONEncoder().encode(tile.record)
        let restored = Tile(try JSONDecoder().decode(Record.self, from:saved))
        XCTAssertEqual(restored.studyBoard, tile.studyBoard)
        XCTAssertEqual(restored.courseSearchTerms, "CS405 CS412")
        XCTAssertEqual(restored.options["studyLibrary"], record.options["studyLibrary"])
    }

    func testO19FourthTaskOrderingAndNextDay() throws {
        var board = StudyBoard()
        for name in ["A","B","C","D"] { board.add(name,course:"CS306",now:now) }
        XCTAssertEqual(board.rows.count,4)
        XCTAssertEqual(board.today(now).map(\.title),["A","B","C"])
        XCTAssertFalse(board.select(board.rows[3].id,now:now))
        let a = board.rows[0].id
        let b = board.rows[1].id
        board.move(b,by:-1,now:now)
        XCTAssertEqual(board.today(now).map(\.title),["B","A","C"])
        for done in [true,true,false,true] {
            try board.setDone(a,done:done,now:now) { _,_ in XCTFail("local operation invoked Reminders") }
            XCTAssertEqual(board.rows.first(where:{$0.id==a})?.finished != nil,done)
        }
        board.snooze(b,now:now)
        XCTAssertEqual(board.today(now).map(\.title),["A","C"])
        XCTAssertTrue(board.select(board.rows[3].id,now:now))
        let tomorrow = try XCTUnwrap(Calendar.autoupdatingCurrent.dateInterval(of:.day,for:now)?.end)
        let restored = try JSONDecoder().decode(StudyBoard.self,from:JSONEncoder().encode(board))
        XCTAssertEqual(Set(restored.today(tomorrow).map(\.title)),Set(["B","C","D"]))
        XCTAssertEqual(restored.rows.count,4)
        XCTAssertEqual(restored.rows.first(where:{$0.id==a})?.finished,now)
    }

    func testO19O26LinkedReminderConflictFailureCancellationAndDuplicates() throws {
        var board = StudyBoard()
        board.add("secret body",course:"",now:now,remoteID:"synthetic")
        board.add("secret body",course:"",now:now,remoteID:"synthetic")
        XCTAssertEqual(board.rows.count,1)
        XCTAssertFalse(String(decoding:try JSONEncoder().encode(board),as:UTF8.self).contains("secret body"))
        let id = board.rows[0].id
        let previous = board
        XCTAssertThrowsError(try board.setDone(id,done:true,now:now) { _,_ in throw StudyIssue.failed })
        XCTAssertEqual(board,previous)
        XCTAssertThrowsError(try board.setDone(id,done:true,now:now) { _,_ in throw CancellationError() })
        XCTAssertEqual(board,previous)
        let snapshot = StudyReminder(id:"synthetic",name:"task",finished:nil,version:now,allowsWrite:true)
        var newer = snapshot
        newer.version = now+1
        XCTAssertThrowsError(try board.setDone(id,done:true,now:now) { _,_ in try snapshot.check(newer) })
        XCTAssertEqual(board,previous)
        var requests = 0
        for _ in 0..<2 {
            try board.setDone(id,done:true,now:now) { _,_ in requests += 1 }
        }
        XCTAssertEqual(requests,1)
        XCTAssertEqual(board.rows[0].finished,now)
    }

    @MainActor func testO16SyntheticPermissionStatuses() {
        XCTAssertNil(StudySession.permission(.fullAccess))
        XCTAssertNotNil(StudySession.permission(.writeOnly))
        XCTAssertNotNil(StudySession.permission(.notDetermined))
        XCTAssertNotEqual(StudySession.permission(.restricted),StudySession.permission(.denied))
    }
}
