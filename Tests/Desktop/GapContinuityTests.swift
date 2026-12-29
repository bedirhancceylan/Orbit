import XCTest
@testable import Desk

/// The wall and monotonic readings are driven by the same fixture.
final class GapContinuityTests:XCTestCase {
    private final class Clock {
        var elapsed=0.0
        var date:Date {Date(timeIntervalSince1970:1_798_580_340)+elapsed}
    }
    @MainActor private func fixture() throws -> (Desktop,Tile,Clock) {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let file=LayoutFile(url:dir.appendingPathComponent("layout.json"))
        let clock=Clock(),desk=Desktop(file:file)
        let language=OrbitLanguage.snapshot
        desk.restore()
        desk.focus.now={clock.date}
        desk.focus.reading={.init(continuous:clock.elapsed,awake:clock.elapsed)}
        desk.focus.announce={_,_ in}
        desk.focus.cancelAlert={_ in}
        let card=Tile(InkDesign.gap.draft(desk).record)
        card.timer.tone = .silent
        desk.track(card,restoring:true)
        desk.board.current.put(OrbitLocation(card.record))
        desk.flush()
        XCTAssertNil(desk.failure)
        addTeardownBlock { @MainActor in
            desk.hasStarted=false
            desk.focus.remove(card)
            card.timer.reset()
            desk.tick()
            OrbitLanguage.snapshot=language
            try? FileManager.default.removeItem(at:dir)
        }
        return (desk,card,clock)
    }
    @MainActor func testOneGapRunSurvivesPauseEndCancelResumeFinishAndReset() throws {
        let (desk,card,clock)=try fixture()
        let plan=desk.gapPlan(for:card,at:clock.date)
        XCTAssertTrue(desk.startGap(card,minutes:25,at:clock.date,expected:plan))
        let id=try XCTUnwrap(card.timer.runID)
        XCTAssertEqual(card.gapRun?.id,id)
        XCTAssertEqual(card.inkDesign,.gap)
        XCTAssertFalse(desk.startGap(card,minutes:25,at:clock.date))
        clock.elapsed=600
        XCTAssertTrue(desk.pauseGap(card))
        XCTAssertEqual(card.timer.remaining(at:clock.date),900,accuracy:0.001)
        XCTAssertEqual(desk.focus.gapEntry(card)?.seconds,600)
        XCTAssertEqual(card.inkDesign,.gap)
        clock.elapsed+=120
        XCTAssertTrue(desk.resumeGap(card,at:clock.date))
        XCTAssertEqual(card.timer.runID,id)
        XCTAssertEqual(card.timer.remaining(at:clock.date),900,accuracy:0.001)
        clock.elapsed+=10
        let end=try XCTUnwrap(desk.beginEndingGap(card))
        XCTAssertEqual(end.elapsed,610)
        XCTAssertTrue(desk.cancelEndGap(card,request:end))
        XCTAssertFalse(desk.confirmEndGap(card,request:end))
        XCTAssertTrue(card.timer.running)
        clock.elapsed+=890
        desk.tick()
        XCTAssertEqual(card.inkDesign,.gap)
        XCTAssertEqual(card.timer.runID,id)
        XCTAssertTrue(card.timer.ringing || card.timer.phase == .finished)
        if card.timer.ringing {card.acknowledge()}
        XCTAssertEqual(card.inkDesign,.gap)
        desk.flush()
        let archive=try XCTUnwrap(LayoutFile(url:desk.file.url).load())
        XCTAssertEqual(archive.focus?.sessions.count,1)
        XCTAssertEqual(archive.focus?.sessions[id]?.seconds,1500)
        XCTAssertEqual(archive.focus?.completedCount,1)
        XCTAssertEqual(Tile(try XCTUnwrap(archive.items.first)).inkDesign,.gap)
        XCTAssertTrue(desk.resetGap(card))
        XCTAssertNil(card.gapRun)
        XCTAssertEqual(card.inkDesign,.gap)
        XCTAssertEqual(card.timer.phase,.ready)
    }
    @MainActor func testGapIdentityRequiresPersistedFlagsAndNeverTheTranslatedName() throws {
        let (desk,card,clock)=try fixture()
        XCTAssertTrue(desk.startGap(card,minutes:18,at:clock.date))
        clock.elapsed=420
        XCTAssertTrue(desk.pauseGap(card))
        var legacy=card.record
        legacy.options["gapRun"]=nil
        let rebuilt=Tile(legacy)
        XCTAssertEqual(rebuilt.inkDesign,.gap)
        XCTAssertEqual(rebuilt.timer.remaining(at:clock.date),660,accuracy:0.001)
        XCTAssertNil(rebuilt.gapRun)
        legacy.label=InkDesign.gap.name
        legacy.options["orbitGap"]=nil
        XCTAssertEqual(Tile(legacy).inkDesign,.study)
        legacy.options["orbitGap"]="1"
        legacy.options["orbitInk"]=nil
        XCTAssertNil(Tile(legacy).inkDesign)
        let end=try XCTUnwrap(desk.beginEndingGap(card))
        XCTAssertTrue(desk.confirmEndGap(card,request:end))
        XCTAssertFalse(desk.confirmEndGap(card,request:end))
        XCTAssertEqual(desk.focus.archive.sessions[end.id]?.seconds,420)
        XCTAssertEqual(desk.focus.archive.completedCount,1)
    }
    @MainActor func testRemovalFailurePreservesLiveCardAndRetryDoesNotRepeatTime() throws {
        for permanent in [false,true] {
            let (desk,card,clock)=try fixture()
            XCTAssertTrue(desk.startGap(card,minutes:25,at:clock.date))
            let token=try XCTUnwrap(card.timer.runID)
            clock.elapsed=420
            XCTAssertFalse(desk.commitRemoval(card,everywhere:permanent,ending:nil))
            XCTAssertFalse(desk.commitRemoval(card,everywhere:permanent,ending:UUID()))
            desk.tick()
            desk.flush()
            let saved=try Data(contentsOf:desk.file.url)
            desk.file.inject={_ in throw LayoutFile.Problem.full}
            XCTAssertFalse(desk.commitRemoval(card,everywhere:permanent,ending:token))
            XCTAssertEqual(desk.saveIssue,.full)
            XCTAssertEqual(saved,try Data(contentsOf:desk.file.url))
            XCTAssertTrue(desk.item(card.id)===card)
            XCTAssertTrue(desk.current.contains(card.id))
            XCTAssertTrue(card.timer.running)
            XCTAssertEqual(card.gapRun?.id,token)
            desk.file.inject=nil
            clock.elapsed+=3
            desk.flush()
            XCTAssertNil(desk.saveIssue)
            XCTAssertTrue(desk.commitRemoval(card,everywhere:permanent,ending:token))
            XCTAssertFalse(desk.current.contains(card.id))
            XCTAssertFalse(desk.commitRemoval(card,everywhere:permanent,ending:token))
            let result=try XCTUnwrap(LayoutFile(url:desk.file.url).load())
            XCTAssertEqual(result.items.isEmpty,permanent)
            XCTAssertEqual(result.focus?.sessions.count,1)
            XCTAssertEqual(result.focus?.sessions[token]?.seconds,423)
            XCTAssertEqual(result.focus?.completedCount,1)
            XCTAssertEqual(desk.focus.archive.sessions[token],result.focus?.sessions[token])
            if !permanent {XCTAssertEqual(result.items.first?.timer.phase,.finished)}
        }
    }
    @MainActor func testDuplicateStartsUnconnectedWithOnlyPortablePresentation() throws {
        let (desk,tile,clock)=try fixture()
        XCTAssertTrue(desk.startGap(tile,minutes:25,at:clock.date))
        let id=tile.timer.runID
        for key in ["inkTaskID","inkTaskCardID","session","privateNote","timerNotify","access","bookmark","forecastLocation","gapDeparture"] {
            tile.options[key]="private"
        }
        let clone=Tile(tile.duplicateRecord())
        XCTAssertEqual(clone.inkDesign,.gap)
        XCTAssertEqual(tile.timer.runID,id)
        XCTAssertNotEqual(tile.id,clone.id)
        XCTAssertTrue(tile.timer.running)
        XCTAssertEqual(clone.timer.phase,.ready)
        XCTAssertEqual(clone.studyWork,1500)
        XCTAssertTrue(clone.label.isEmpty)
        XCTAssertNil(clone.gapRun)
        XCTAssertFalse(clone.options.values.contains("private"))
        XCTAssertNil(clone.timer.runID)
        XCTAssertFalse(clone.locked)
        XCTAssertEqual(desk.items.count,1)
    }
}
