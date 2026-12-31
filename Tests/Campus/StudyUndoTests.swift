import XCTest
@testable import Desk

final class StudyUndoTests:XCTestCase {
    private let now=Date(timeIntervalSince1970:1_798_449_647)

    func testUndoingAnOlderTaskNeverPushesOneOfTheThreeAway() throws {
        var board=StudyBoard()
        for name in ["A","B","C","D"] {board.add(name,course:"",now:now)}
        let a=board.rows[0].id,d=board.rows[3].id
        try board.setDone(a,done:true,now:now) {_,_ in}
        XCTAssertEqual(board.today(now).map(\.title),["A","B","C"],"A finished task keeps its place for the day")
        XCTAssertNil(board.rows.first{$0.id==a && $0.finished==nil})
        let tomorrow=now+86_400
        XCTAssertTrue(board.select(d,now:tomorrow))
        XCTAssertEqual(Set(board.today(tomorrow).map(\.title)),["B","C","D"])
        try board.setDone(a,done:false,now:tomorrow) {_,_ in}
        XCTAssertEqual(Set(board.today(tomorrow).map(\.title)),["B","C","D"])
        XCTAssertEqual(board.rows.count,4)
        XCTAssertNil(board.rows.first{$0.id==a}?.finished)
        // With room again it comes back by hand.
        try board.setDone(d,done:true,now:tomorrow) {_,_ in}
        XCTAssertTrue(board.select(a,now:tomorrow+86_400))
        XCTAssertEqual(Set(board.today(tomorrow+86_400).map(\.title)),["A","B","C"])
    }

    func testUndoOnTheSameDayKeepsTheTask() throws {
        var board=StudyBoard()
        for name in ["A","B","C","D"] {board.add(name,course:"",now:now)}
        let a=board.rows[0].id
        try board.setDone(a,done:true,now:now) {_,_ in}
        try board.setDone(a,done:false,now:now) {_,_ in}
        XCTAssertEqual(board.today(now).map(\.title),["A","B","C"])
    }
}
