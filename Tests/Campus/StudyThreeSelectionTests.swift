import XCTest
@testable import Desk

final class StudyThreeSelectionTests:XCTestCase {
    private let now=CampusClock.date(2026,12,28,14)

    private func sample() -> StudyBoard {
        var board=StudyBoard()
        for _ in 0..<4 {board.add("Sample",course:"CS306",now:now)}
        return board
    }

    func testFourthReplacesOnlyTheSelectedSlotAndKeepsAllRecords() throws {
        var board=sample()
        let original=board,initial=board.today(now),fourth=board.rows[3]
        let choice=try XCTUnwrap(board.replacement(for:fourth.id,now:now))
        XCTAssertEqual(board,original)
        XCTAssertFalse(board.select(fourth.id,now:now))
        XCTAssertEqual(board,original)
        XCTAssertTrue(board.replace(initial[1].id,with:choice,now:now))
        XCTAssertEqual(board.today(now).map(\.id),[initial[0].id,fourth.id,initial[2].id])
        XCTAssertEqual(Set(board.rows.map(\.id)),Set(original.rows.map(\.id)))
        XCTAssertEqual(board.rows.count,4)
        XCTAssertFalse(try XCTUnwrap(board.rows.first{$0.id==initial[1].id}).listed)
        let committed=board
        XCTAssertFalse(board.replace(initial[1].id,with:choice,now:now))
        XCTAssertEqual(board,committed)
        let restored=try JSONDecoder().decode(StudyBoard.self,from:JSONEncoder().encode(board))
        XCTAssertEqual(restored,committed)
    }

    func testPendingChoiceDoesNotOutliveReorderDeletionCompletionOrDayChange() throws {
        let board=sample(),fourth=board.rows[3].id,target=board.rows[0].id
        let choice=try XCTUnwrap(board.replacement(for:fourth,now:now))
        var changed=board
        changed.move(target,by:1,now:now)
        XCTAssertFalse(changed.replace(target,with:choice,now:now))
        changed=board
        changed.rows.removeAll{$0.id==fourth}
        changed.add("Sample",course:"CS306",now:now)
        XCTAssertFalse(changed.replace(target,with:choice,now:now))
        changed=board
        changed.rows[3].finished=now
        XCTAssertFalse(changed.replace(target,with:choice,now:now))
        changed=board
        XCTAssertFalse(changed.replace(target,with:choice,now:now+86400))
        changed.rows.append(board.rows[3])
        XCTAssertNil(changed.replacement(for:fourth,now:now))
        XCTAssertFalse(changed.replace(target,with:choice,now:now))
    }

    @MainActor func testTaskIdentitySurvivesReorderingAndNotesStayWithTheirOwnRow() async throws {
        let card=Tile(PanelID.three.record()),session=card.studySession
        card.studyBoard=sample()
        let board=card.studyBoard,first=board.rows[0],second=board.rows[1],fourth=board.rows[3]
        let timer=Tile(PanelID.timer.record())
        timer.options["inkTaskID"]=first.id.uuidString
        timer.options["inkTaskCardID"]=card.id.uuidString
        XCTAssertNil(session.linkedTask(for:timer))
        XCTAssertEqual(session.focusCandidate(first.id),first)
        timer.timer.start(minutes:25,at:now)
        let run=timer.timer.runID
        XCTAssertEqual(session.linkedTask(for:timer),first)
        XCTAssertTrue(session.keepResumeNote("A",for:first.id,generation:session.resumeGeneration))
        let choice=try XCTUnwrap(board.replacement(for:fourth.id,now:now))
        session.replace(first.id,with:choice,now:now)
        XCTAssertEqual(session.linkedTask(for:timer)?.id,first.id)
        XCTAssertEqual(session.resumeNote(for:first.id),"A")
        XCTAssertNil(session.resumeNote(for:second.id))
        session.edit{$0.move(second.id,by:1,now:now)}
        XCTAssertEqual(session.linkedTask(for:timer)?.id,first.id)
        session.edit{$0.rows.removeAll{$0.id==first.id}}
        XCTAssertNil(session.linkedTask(for:timer))
        XCTAssertNil(session.resumeNote(for:first.id))
        XCTAssertEqual(timer.timer.runID,run)
        XCTAssertTrue(timer.timer.running)
        XCTAssertEqual(card.studyBoard.rows.count,3)
    }

    @MainActor func testInvalidIdentitiesPreviewAndClosedSessionNeverOpenFocus() async throws {
        let tile=Tile(PanelID.three.record()),session=tile.studySession
        tile.studyBoard=sample()
        let local=tile.studyBoard.rows[0]
        tile.studyBoard.add("",course:"",now:now,remoteID:"test")
        let external=try XCTUnwrap(tile.studyBoard.rows.last)
        XCTAssertNil(session.focusCandidate(external.id))
        let timer=Tile(PanelID.timer.record())
        timer.timer.start(minutes:25,at:now)
        timer.options["inkTaskID"]=external.id.uuidString
        XCTAssertNil(session.linkedTask(for:timer))
        timer.options["inkTaskID"]=local.id.uuidString
        timer.options["inkTaskCardID"]=UUID().uuidString
        XCTAssertNil(session.linkedTask(for:timer))
        timer.options["inkTaskCardID"]=tile.id.uuidString
        let preview=Tile(tile.record,preview:true)
        XCTAssertNil(preview.studySession.focusCandidate(local.id))
        tile.studyBoard.rows.append(local)
        XCTAssertNil(session.focusCandidate(local.id))
        XCTAssertNil(session.linkedTask(for:timer))
        tile.studyBoard=sample()
        let valid=tile.studyBoard.rows[0]
        session.shutdown()
        XCTAssertNil(session.focusCandidate(valid.id))
    }
}
