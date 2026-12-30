import XCTest
@testable import Desk

final class FocusContinuityTests:XCTestCase {
    private final class Clock {
        let start=CampusClock.date(2026,12,28,9)
        var elapsed:Double=0
        var asleep:Double=0
        var date:Date { start+elapsed+asleep }
        func store() -> FocusStore {
            let store=FocusStore()
            store.now={ self.date }
            store.reading={ .init(continuous:self.elapsed+self.asleep,awake:self.elapsed) }
            store.archive.timeZone="Europe/Istanbul"
            store.announce={ _,_ in }
            return store
        }
        func tile() -> Tile {
            let tile=Tile(PanelID.timer.record())
            tile.timer.tone = .silent
            return tile
        }
    }

    func testTopicSplitPauseAndRejectedFutureCorrectionPreserveOneRun() throws {
        let c=Clock(),store=c.store(),tile=c.tile()
        store.start(tile:tile,label:"A",minutes:20)
        let id=try XCTUnwrap(tile.timer.runID)
        c.elapsed=600
        store.toggle(tile)
        c.elapsed+=300
        store.setTopic("B",for:tile)
        store.toggle(tile)
        c.elapsed+=600
        store.update(tile,at:c.date)
        c.elapsed+=300
        XCTAssertEqual(tile.timer.runID,id)
        XCTAssertEqual(store.summary().today,["A":600,"B":600])
        XCTAssertEqual(store.archive.completedCount,1)
        let entry=try XCTUnwrap(store.archive.sessions[id])
        XCTAssertEqual(entry.spans.map(\.start),[c.start,c.start+900])
        XCTAssertEqual(entry.spans.map(\.end),[c.start+600,c.start+1500])
        XCTAssertFalse(store.correct(id,label:"B",seconds:3300))
        XCTAssertEqual(store.archive.sessions[id],entry)
        let data=try JSONEncoder().encode(store.archive)
        let decoded=try JSONDecoder().decode(FocusArchive.self,from:data)
        XCTAssertTrue(decoded.validForStorage)
        XCTAssertEqual(decoded.totals(through:c.date),["A":600,"B":600])
    }

    func testASecondTopicUsesTheSameInstantWithoutDuplicatingLiveTime() throws {
        let c=Clock(),store=c.store(),tile=c.tile()
        store.start(tile:tile,label:"A",minutes:2)
        let id=try XCTUnwrap(tile.timer.runID)
        c.elapsed=12.5
        store.setTopic("B",for:tile)
        c.elapsed=25
        store.update(tile,at:c.date)
        let spans=try XCTUnwrap(store.archive.sessions[id]?.spans)
        XCTAssertEqual(spans.count,2)
        XCTAssertEqual(spans.first?.end,spans.last?.start)
        c.elapsed=26.125
        XCTAssertEqual(store.summary().today,["A":12.5,"B":13.625])
        XCTAssertEqual(store.report().sessions[id]?.seconds,26.125)
        XCTAssertEqual(store.archive.sessions[id]?.seconds,25)
    }

    func testAllStartsAreExclusiveAndPausingReleasesTheSlot() {
        let c=Clock(),store=c.store(),first=c.tile(),other=c.tile()
        store.start(tile:first,label:"A",minutes:1)
        let unchanged=other.record
        store.start(tile:other,label:"B",minutes:1)
        XCTAssertEqual(other.record,unchanged)
        store.toggle(other)
        XCTAssertEqual(other.record,unchanged)
        let run=first.timer.runID
        c.elapsed=10
        store.toggle(first)
        store.start(tile:other,label:"B",minutes:1)
        c.elapsed+=15
        store.toggle(first)
        XCTAssertTrue(other.timer.running)
        XCTAssertTrue(first.timer.paused)
        XCTAssertEqual(first.timer.remaining(at:c.date),50)
        XCTAssertEqual(first.timer.runID,run)
        XCTAssertEqual(store.archive.sessions.count,2)
    }

    func testBreakSignalRequiresRealRestTimeAndExcludesSleepAndPause() {
        let c=Clock(),store=c.store(),tile=c.tile()
        store.start(tile:tile,label:"A",minutes:1)
        XCTAssertFalse(store.hasRunningStudyBreak)
        c.elapsed=60
        store.update(tile,at:c.date)
        tile.acknowledge()
        store.toggle(tile)
        XCTAssertTrue(store.hasRunningStudyBreak)
        c.elapsed+=2
        store.toggle(tile)
        XCTAssertFalse(store.hasRunningStudyBreak)
        c.elapsed+=3
        store.toggle(tile)
        XCTAssertTrue(store.hasRunningStudyBreak)
        c.asleep=90
        XCTAssertFalse(store.hasRunningStudyBreak)
        store.sleep([tile])
        XCTAssertFalse(store.hasRunningStudyBreak)
        XCTAssertEqual(store.summary().today,["A":60])
    }
}
