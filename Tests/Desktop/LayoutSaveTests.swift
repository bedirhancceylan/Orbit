import XCTest
@testable import Desk

/// Only private files under the test runner's temporary directory.
/// The writer counts on its own queue.
private final class Tries:@unchecked Sendable {
    private let lock=NSLock()
    private var number=0
    var count:Int {lock.withLock {number}}
    func add() {lock.withLock {number+=1}}
}

final class LayoutSaveTests:XCTestCase {
    @MainActor private func fixture() throws -> (Desktop,Tile) {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file=LayoutFile(url:dir.appendingPathComponent("layout.json"))
        addTeardownBlock {try? FileManager.default.removeItem(at:dir)}
        let desk=Desktop(file:file)
        desk.restore()
        let tile=Tile(PanelID.timer.record())
        tile.label="A"
        desk.track(tile,restoring:true)
        desk.flush()
        XCTAssertNil(desk.failure)
        return (desk,tile)
    }

    /// A card tells the desk about a change three milliseconds later. On a slow Mac that could fall into
    /// the middle of a save, which then rightly needs a second one.
    @MainActor private func told() async throws {try await Task.sleep(for:.milliseconds(40))}

    @MainActor private func until(_ check:()->Bool) async throws {
        for _ in 0..<500 {
            if check() {return}
            try await Task.sleep(for:.milliseconds(10))
        }
        XCTFail("Writer did not settle")
    }

    @MainActor func testDiskFullKeepsTheLatestChangesForOneRetry() async throws {
        let (desk,tile)=try fixture()
        let file=desk.file,original=try Data(contentsOf:file.url)
        file.inject={_ in throw LayoutFile.Problem.full}
        tile.label="B"
        desk.save()
        try await until {desk.saveIssue == .full}
        file.inject=nil
        let sequence=desk.sequence
        tile.label="C"
        desk.save()
        desk.scheduleSave()
        XCTAssertEqual(sequence,desk.sequence)
        XCTAssertEqual(try Data(contentsOf:file.url),original)
        try await told()
        desk.retrySave()
        let retry=desk.sequence
        desk.retrySave()
        XCTAssertEqual(retry,desk.sequence)
        try await until {!desk.retryingSave}
        XCTAssertNil(desk.failure)
        XCTAssertEqual(try LayoutFile(url:file.url).read().first?.label,"C")
        XCTAssertEqual(try Data(contentsOf:file.backup),original)
    }

    @MainActor func testReturnedAccessSavesEverythingOnceAfterARetry() async throws {
        for problem in [LayoutFile.Problem.readOnly,.unreadable] {
            let (desk,tile)=try fixture()
            let file=desk.file,original=try Data(contentsOf:file.url)
            file.inject={_ in throw problem}
            tile.label="B"
            desk.flush()
            XCTAssertEqual(desk.saveIssue,problem)
            let next=Tile(PanelID.clock.record())
            desk.track(next,restoring:true)
            tile.label="C"
            file.inject=nil
            XCTAssertEqual(try Data(contentsOf:file.url),original)
            try await told()
            desk.retrySave()
            try await until {!desk.retryingSave}
            XCTAssertNil(desk.saveIssue)
            XCTAssertNil(desk.failure)
            let saved=try LayoutFile(url:file.url).read()
            XCTAssertEqual(saved.map(\.id),[tile.id,next.id])
            XCTAssertEqual(saved.first?.label,"C")
            XCTAssertEqual(try Data(contentsOf:file.backup),original)
        }
    }

    @MainActor func testReturnedAccessSavesWithoutAnybodyAsking() async throws {
        let (desk,tile)=try fixture(),file=desk.file
        let tries=Tries()
        file.inject={_ in tries.add();throw LayoutFile.Problem.full}
        desk.retryPause=0.02
        tile.label="B"
        desk.flush()
        XCTAssertEqual(desk.saveIssue,.full)
        try await until {tries.count>2}
        XCTAssertNotNil(desk.failure,"The warning stays while nothing can be saved")
        tile.label="C"
        file.inject=nil
        // A try that had already begun writes "B" first. The newest change follows it right after.
        try await until {(try? LayoutFile(url:file.url).read().first?.label)=="C"}
        try await until {desk.saveIssue==nil && !desk.retryingSave}
        XCTAssertNil(desk.failure)
    }

    /// Another program changed the file while this desk could not save. Its bytes stay.
    @MainActor func testTryingAgainNeverWritesOverAFileThatChangedMeanwhile() async throws {
        let (desk,tile)=try fixture(),file=desk.file
        desk.retryPause=0.05
        file.inject={_ in throw LayoutFile.Problem.readOnly}
        tile.label="B"
        desk.flush()
        XCTAssertEqual(desk.saveIssue,.readOnly)
        var other=try XCTUnwrap(JSONSerialization.jsonObject(with:Data(contentsOf:file.url)) as? [String:Any])
        other["items"]=[]
        let outside=try JSONSerialization.data(withJSONObject:other)
        try outside.write(to:file.url)
        file.inject=nil
        try await until {desk.saveIssue == .conflict}
        try await Task.sleep(for:.milliseconds(200))
        XCTAssertEqual(desk.saveIssue,.conflict)
        XCTAssertEqual(try Data(contentsOf:file.url),outside)
        XCTAssertEqual(tile.label,"B")
    }

    /// Two desks are a question for the person. Time does not answer it.
    @MainActor func testAConflictIsNeverTriedAgainByItself() async throws {
        let (desk,tile)=try fixture(),file=desk.file
        let tries=Tries()
        desk.retryPause=0.02
        file.inject={_ in tries.add();throw LayoutFile.Problem.conflict}
        tile.label="B"
        desk.flush()
        XCTAssertEqual(desk.saveIssue,.conflict)
        try await Task.sleep(for:.milliseconds(200))
        XCTAssertEqual(tries.count,1)
    }

    @MainActor func testAFolderThatWasLockedForAWhileIsWrittenAgain() throws {
        try XCTSkipIf(geteuid()==0,"Permissions do not hold back the root user")
        let (desk,tile)=try fixture()
        let folder=desk.file.url.deletingLastPathComponent().path
        for mode in [0o500,0o000] {
            try FileManager.default.setAttributes([.posixPermissions:mode],ofItemAtPath:folder)
            defer {try? FileManager.default.setAttributes([.posixPermissions:0o700],ofItemAtPath:folder)}
            tile.label="locked \(mode)"
            desk.flush()
            XCTAssertEqual(desk.saveIssue?.canRetry,true)
            try FileManager.default.setAttributes([.posixPermissions:0o700],ofItemAtPath:folder)
            desk.flush()
            XCTAssertNil(desk.saveIssue)
            XCTAssertEqual(try LayoutFile(url:desk.file.url).read().first?.label,"locked \(mode)")
        }
    }

    @MainActor func testPendingRetryCommitsOnlyNewestCompleteStateBeforeClearingWarning() async throws {
        let (desk,tile)=try fixture()
        let file=desk.file
        file.inject={_ in throw LayoutFile.Problem.temporary}
        tile.label="B"
        desk.flush()
        XCTAssertEqual(desk.saveIssue,.temporary)
        let release=DispatchSemaphore(value:0)
        defer {release.signal();release.signal()}
        let staged=DispatchSemaphore(value:0)
        file.inject={step in
            if step == .takeover {
                staged.signal()
                if release.wait(timeout:.now()+10) != .success {throw LayoutFile.Problem.temporary}
            }
        }
        try await told()
        desk.retrySave()
        try await until {staged.wait(timeout:.now()) == .success}
        tile.label="C"
        desk.board.current.name="C"
        desk.scheduleSave()
        release.signal()
        try await until {staged.wait(timeout:.now()) == .success}
        XCTAssertNotNil(desk.failure)
        XCTAssertTrue(desk.retryingSave)
        release.signal()
        try await until {!desk.retryingSave}
        let saved=try XCTUnwrap(LayoutFile(url:file.url).load())
        XCTAssertEqual(saved.items.first?.label,"C")
        XCTAssertEqual(saved.board?.current.title,"C")
        XCTAssertNil(desk.failure)
    }

    @MainActor func testExternalChangeDuringStagingStopsEveryWriteAndKeepsLastGoodBackup() throws {
        let (desk,tile)=try fixture()
        let file=desk.file
        tile.label="B"
        desk.flush()
        let backup=try Data(contentsOf:file.backup)
        let other=LayoutFile(url:file.url)
        var external=try XCTUnwrap(other.load())
        external.items[0].label="D"
        let bytes=try JSONEncoder().encode(external)
        file.inject={step in
            if step == .takeover {try bytes.write(to:file.url,options:.atomic)}
        }
        tile.label="C"
        desk.flush()
        XCTAssertEqual(desk.saveIssue,.conflict)
        let stopped=desk.sequence
        file.inject=nil
        desk.retrySave()
        desk.scheduleSave()
        desk.save()
        desk.flush()
        desk.restore()
        XCTAssertEqual(desk.sequence,stopped)
        XCTAssertTrue(desk.item(tile.id) === tile)
        XCTAssertEqual(tile.label,"C")
        XCTAssertEqual(try Data(contentsOf:file.url),bytes)
        XCTAssertEqual(try Data(contentsOf:file.backup),backup)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.staged.path))
    }

    @MainActor func testQuittingTriesOnceMoreBeforeAsking() throws {
        for problem in [LayoutFile.Problem.full,.temporary,.readOnly] {
            let (desk,tile)=try fixture()
            desk.file.inject={_ in throw problem}
            tile.label="B"
            desk.flush()
            XCTAssertEqual(desk.saveIssue,problem)
            tile.label="C"
            desk.file.inject=nil
            XCTAssertTrue(desk.approveExit {XCTFail("Nothing is lost, so there is nothing to ask");return false})
            XCTAssertNil(desk.saveIssue)
            XCTAssertFalse(desk.discardOnQuit)
            XCTAssertEqual(try LayoutFile(url:desk.file.url).read().first?.label,"C")
        }
    }

    /// Two desks after a change from outside: C on screen, D in the file.
    @MainActor private func conflict() throws -> (Desktop,Tile,Data) {
        let (desk,tile)=try fixture()
        let other=LayoutFile(url:desk.file.url)
        var external=try XCTUnwrap(other.load())
        external.items[0].label="D"
        try other.commit(external)
        tile.label="C"
        desk.flush()
        XCTAssertEqual(desk.saveIssue,.conflict)
        return (desk,tile,try Data(contentsOf:desk.file.url))
    }

    @MainActor func testKeepingTheScreenAfterAConflictLeavesTheOtherDeskAsACopy() throws {
        let (desk,tile,other)=try conflict()
        let old=Data("older".utf8)
        try old.write(to:desk.file.contested)
        desk.keepScreen()
        XCTAssertNil(desk.saveIssue)
        XCTAssertNil(desk.failure)
        XCTAssertTrue(desk.item(tile.id) === tile)
        XCTAssertEqual(try LayoutFile(url:desk.file.url).read().first?.label,"C")
        XCTAssertEqual(try Data(contentsOf:desk.file.contested),old)
        XCTAssertEqual(try Data(contentsOf:URL(fileURLWithPath:desk.file.contested.path+"-2")),other)
        tile.label="E"
        desk.flush()
        XCTAssertNil(desk.saveIssue)
        XCTAssertEqual(try LayoutFile(url:desk.file.url).read().first?.label,"E")
    }

    @MainActor func testTakingTheChangedFileLeavesTheScreenAsACopy() throws {
        let (desk,tile,other)=try conflict()
        XCTAssertNil(desk.openChangedFile())
        XCTAssertNil(desk.saveIssue)
        XCTAssertNil(desk.failure)
        XCTAssertTrue(desk.writable)
        XCTAssertEqual(desk.item(tile.id)?.label,"D")
        XCTAssertEqual(try Data(contentsOf:desk.file.url),other)
        XCTAssertEqual(try LayoutFile.decode(Data(contentsOf:desk.file.contested)).items.first?.label,"C")
        desk.item(tile.id)?.label="F"
        desk.flush()
        XCTAssertEqual(try LayoutFile(url:desk.file.url).read().first?.label,"F")
    }

    @MainActor func testAChoiceThatCannotBeAppliedChangesNothing() throws {
        let (desk,tile,_)=try conflict()
        let broken=Data("{".utf8)
        try broken.write(to:desk.file.url)
        XCTAssertEqual(desk.openChangedFile(),.corrupt)
        XCTAssertEqual(desk.saveIssue,.conflict)
        XCTAssertTrue(desk.item(tile.id) === tile)
        XCTAssertFalse(FileManager.default.fileExists(atPath:desk.file.contested.path))
        desk.file.inject={_ in throw LayoutFile.Problem.full}
        desk.keepScreen()
        XCTAssertEqual(desk.saveIssue,.full)
        XCTAssertEqual(try Data(contentsOf:desk.file.url),broken)
        desk.file.inject=nil
        // The question comes back, because nobody has settled it yet.
        desk.flush()
        XCTAssertEqual(desk.saveIssue,.conflict)
        desk.keepScreen()
        XCTAssertNil(desk.saveIssue)
        XCTAssertEqual(try LayoutFile(url:desk.file.url).read().first?.label,"C")
        XCTAssertEqual(try Data(contentsOf:desk.file.contested),broken)
        XCTAssertFalse(FileManager.default.fileExists(atPath:desk.file.contested.path+"-2"))
    }

    @MainActor func testKeepingTheScreenRestoresADeletedFile() throws {
        let (desk,tile)=try fixture()
        try FileManager.default.removeItem(at:desk.file.url)
        tile.label="B"
        desk.flush()
        XCTAssertEqual(desk.saveIssue,.conflict)
        XCTAssertEqual(desk.openChangedFile(),.unreadable)
        desk.keepScreen()
        XCTAssertNil(desk.saveIssue)
        XCTAssertEqual(try LayoutFile(url:desk.file.url).read().first?.label,"B")
    }

    @MainActor func testExitCancellationDoesNotStopTimerOrDismissDraft() throws {
        let (desk,tile)=try fixture()
        let before=try Data(contentsOf:desk.file.url)
        desk.file.inject={_ in throw LayoutFile.Problem.full}
        let draft=desk.draft(.clock)
        desk.editing=draft
        tile.timer.start(minutes:25,at:.now)
        let run=tile.timer.runID
        XCTAssertFalse(desk.approveExit {false})
        XCTAssertTrue(tile.timer.running)
        XCTAssertEqual(tile.timer.runID,run)
        XCTAssertTrue(desk.editing===draft)
        XCTAssertFalse(desk.quitting)
        XCTAssertNotNil(desk.failure)
        XCTAssertTrue(desk.approveExit {true})
        desk.file.inject=nil
        desk.flush()
        XCTAssertEqual(try Data(contentsOf:desk.file.url),before)
    }
}
