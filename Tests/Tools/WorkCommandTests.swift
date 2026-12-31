import XCTest
@testable import Desk

final class WorkCommandTests:XCTestCase {
    func testGitInitialTruncationAndUnknownDelta() {
        let first=WorkStatus("# branch.oid (initial)\n# branch.head main\n? file")
        XCTAssertTrue(first.initial)
        XCTAssertEqual(first.oid,"")
        XCTAssertEqual(first.untracked,1)
        XCTAssertFalse(first.hasDelta)
        let partial=WorkStatus("# branch.head main\n# branch.ab +3 -5\n1 M.",truncated:true)
        XCTAssertTrue(partial.partial)
        XCTAssertTrue(partial.hasDelta)
        XCTAssertEqual(partial.ahead,3)
        XCTAssertEqual(partial.behind,5)
    }
    @MainActor func testExplicitCommandsAndUnknownTrashState() {
        XCTAssertEqual(WorkLocalCommand.allCases.count,9)
        XCTAssertNil(WorkLocalCommand(rawValue:"cal | date"))
        XCTAssertNil(TrashCount.number(ok:false,text:"0"))
        XCTAssertNil(TrashCount.number(ok:true,text:"-1"))
        XCTAssertEqual(TrashCount.number(ok:true,text:"0\n"),0)
        XCTAssertEqual(TrashCount.number(ok:true,text:"12"),12)
    }
}
