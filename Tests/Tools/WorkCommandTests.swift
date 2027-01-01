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
    /// Only what asks for attention is said: no zero, no conflict that is not there.
    @MainActor func testTheGitCardSaysOnlyWhatIsThere() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        func status(_ delta:String?,_ lines:String="",partial:Bool=false)->WorkStatus {
            WorkStatus("# branch.head main\n"+(delta.map {"# branch.ab "+$0+"\n"} ?? "")+lines,truncated:partial)
        }
        OrbitLanguage.english=false
        XCTAssertNil(status(nil).distance)
        XCTAssertEqual([status("+0 -0"),status("+2 -0"),status("+0 -3"),status("+12 -148")].map(\.distance),["aynı","2 önde","3 geride","12 önde, 148 geride"])
        XCTAssertNil(status(nil,"1 M. a").trouble)
        XCTAssertEqual(status(nil,"u UU a\nu UU b").trouble,"2 dosyada çakışma")
        XCTAssertEqual(status(nil,"u UU a",partial:true).trouble,"Çakışma var")
        OrbitLanguage.english=true
        XCTAssertEqual(status("+2 -3").distance,"2 ahead, 3 behind")
        XCTAssertEqual(status("+0 -0").distance,"in sync")
        XCTAssertEqual(status(nil,"u UU a").trouble,"Conflict in 1 file")
        XCTAssertTrue(status("+2 -0").clean)
        XCTAssertFalse(status(nil,"? a").clean)
        XCTAssertFalse(status(nil,"",partial:true).clean,"A cut off list is never called clean")
    }

    func testACommitShowsItsWordsBeforeItsShortName() {
        XCTAssertEqual(WorkCommit("4f2a91c Harita kontrastı ").mark,"4f2a91c")
        XCTAssertEqual(WorkCommit("4f2a91c Harita kontrastı").subject,"Harita kontrastı")
        XCTAssertEqual(WorkCommit("4f2a91c").subject,"")
        XCTAssertEqual(WorkCommit("").mark,"")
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
