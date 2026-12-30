import XCTest
@testable import Desk

final class StudyResumeTests:XCTestCase {
    @MainActor private func sample() -> Tile {
        let tile=Tile(PanelID.three.record())
        for _ in 0..<2 {tile.studyBoard.add("Sample",course:"CS306",now:.now)}
        return tile
    }

    @MainActor func testOnlyOneOfTwoIdenticalTasksGetsANoteAndNoArchiveOrIndexChanges() async throws {
        let tile=sample(),session=tile.studySession
        let first=tile.studyBoard.rows[0],second=tile.studyBoard.rows[1]
        let before=tile.record
        XCTAssertNotEqual(first.id,second.id)
        XCTAssertTrue(session.keepResumeNote("Şekil 2",for:first.id,generation:session.resumeGeneration))
        XCTAssertTrue(session.hasResumePoint(for:first))
        XCTAssertFalse(session.hasResumePoint(for:second))
        XCTAssertEqual(session.resumeNote(for:first.id),"Şekil 2")
        XCTAssertEqual(tile.record,before)
        XCTAssertFalse(tile.courseSearchTerms.contains("Şekil 2"))
        XCTAssertNil(tile.timer.runID)
        let data=try JSONEncoder().encode(tile.record)
        XCTAssertFalse(String(decoding:data,as:UTF8.self).contains("Şekil 2"))
        let reopened=Tile(try JSONDecoder().decode(Record.self,from:data))
        XCTAssertFalse(reopened.studySession.hasResumePoint(for:first))
        var copy=tile.record
        copy.id=UUID()
        let duplicate=Tile(copy)
        XCTAssertFalse(duplicate.studySession.hasResumePoint(for:first))
        let draft=Tile(tile.record,preview:true)
        XCTAssertFalse(draft.studySession.keepResumeNote("A",for:first.id,generation:draft.studySession.resumeGeneration))
        XCTAssertFalse(draft.studySession.hasResumePoint(for:first))
    }

    @MainActor func testReorderingCompletionAndRemovingOneLocalTask() async {
        let tile=sample(),session=tile.studySession
        let first=tile.studyBoard.rows[0],second=tile.studyBoard.rows[1]
        let revision=session.resumeGeneration
        XCTAssertTrue(session.keepResumeNote("A",for:first.id,generation:revision))
        XCTAssertTrue(session.keepResumeNote("B",for:second.id,generation:revision))
        session.edit { $0.move(first.id,by:1,now:.now) }
        XCTAssertEqual(tile.studyBoard.rows[1].id,first.id)
        XCTAssertEqual(session.resumeNote(for:tile.studyBoard.rows[1].id),"A")
        session.mark(first,done:true)
        XCTAssertNotNil(session.resumeRow(first.id)?.finished)
        XCTAssertEqual(session.resumeNote(for:first.id),"A")
        session.edit { $0.rows.removeAll { $0.id==first.id } }
        XCTAssertNil(session.resumeNote(for:first.id))
        XCTAssertEqual(session.resumeNote(for:second.id),"B")
        XCTAssertFalse(session.keepResumeNote("Stale",for:first.id,generation:revision))
        session.edit { $0.add(first.title,course:first.course,now:.now) }
        XCTAssertFalse(session.hasResumePoint(for:tile.studyBoard.rows[1]))
        XCTAssertEqual(session.resumeNote(for:second.id),"B")
    }

    @MainActor func testLockInvalidatesSavedNotesAndOutstandingDrafts() async {
        let tile=sample(),session=tile.studySession
        let first=tile.studyBoard.rows[0],second=tile.studyBoard.rows[1]
        let prior=session.resumeGeneration
        XCTAssertTrue(session.keepResumeNote("A",for:first.id,generation:prior))
        session.clearResumeNotes()
        XCTAssertNil(session.resumeNote(for:first.id))
        XCTAssertFalse(session.keepResumeNote("A",for:first.id,generation:prior))
        XCTAssertFalse(session.keepResumeNote("Uncommitted",for:second.id,generation:prior))
        XCTAssertTrue(session.keepResumeNote("B",for:first.id,generation:session.resumeGeneration))
        session.shutdown()
        XCTAssertFalse(session.hasResumePoint(for:first))
        XCTAssertFalse(session.keepResumeNote("C",for:first.id,generation:session.resumeGeneration))
    }

    @MainActor func testInvalidIdentityAndRemoteRowsCannotReadOrWrite() async {
        let tile=sample(),session=tile.studySession
        let row=tile.studyBoard.rows[0]
        tile.studyBoard.add("",course:"",now:.now,remoteID:"demo")
        let remote=tile.studyBoard.rows[2]
        XCTAssertNil(session.resumeRow(remote.id))
        XCTAssertFalse(session.keepResumeNote("A",for:remote.id,generation:session.resumeGeneration))
        XCTAssertFalse(session.keepResumeNote("A",for:UUID(),generation:session.resumeGeneration))
        XCTAssertTrue(session.keepResumeNote("Local",for:row.id,generation:session.resumeGeneration))
        let stored=tile.options["studyTasks"]
        tile.options["studyTasks"]="{"
        XCTAssertNil(session.resumeNote(for:row.id))
        session.edit { $0.rows=[] }
        XCTAssertEqual(tile.options["studyTasks"],"{")
        tile.options["studyTasks"]=stored
        XCTAssertEqual(session.resumeNote(for:row.id),"Local")
        tile.studyBoard.rows.append(row)
        XCTAssertFalse(session.hasResumePoint(for:row))
        XCTAssertFalse(session.keepResumeNote("B",for:row.id,generation:session.resumeGeneration))
    }

    @MainActor func testExplicitRemovalPreservesTheTaskAndOverlongInputDoesNotEraseNote() async {
        let tile=sample(),session=tile.studySession
        let row=tile.studyBoard.rows[0],before=tile.record
        let revision=session.resumeGeneration
        let limit=String(repeating:"ö",count:StudySession.resumeLimit)
        XCTAssertTrue(session.keepResumeNote(limit,for:row.id,generation:revision))
        XCTAssertFalse(session.keepResumeNote(limit+"a",for:row.id,generation:revision))
        XCTAssertEqual(session.resumeNote(for:row.id),limit)
        XCTAssertTrue(session.keepResumeNote("",for:row.id,generation:revision))
        XCTAssertFalse(session.hasResumePoint(for:row))
        XCTAssertFalse(session.keepResumeNote("Stale",for:row.id,generation:revision))
        XCTAssertEqual(tile.record,before)
    }
}
