import XCTest
@testable import Desk

final class PendingTopicTests:XCTestCase {
    private final class Clock {
        var elapsed=0.0
        let start=Date(timeIntervalSince1970:1_798_542_000)
        let tile=Tile(PanelID.timer.record())
        let store=FocusStore()
        init() {
            store.archive.timeZone="Europe/Istanbul"
            store.now={ [unowned self] in self.start+self.elapsed }
            store.reading={ [unowned self] in ClockReading(continuous:self.elapsed,awake:self.elapsed) }
            tile.timer.tone = .silent
            store.start(tile:tile,label:"Fizik",minutes:25)
        }
        func queue() {
            elapsed=600
            store.toggle(tile)
            store.setTopic("Kimya",for:tile)
        }
    }

    func testQueuedTopicDoesNotReplaceRecordedTopicWhenPausedOrResumed() throws {
        let c=Clock(),store=c.store,tile=c.tile
        c.queue()
        let id=try XCTUnwrap(tile.timer.runID)
        let recorded=try XCTUnwrap(store.entries(on:store.now()).first)
        XCTAssertTrue(store.hasPendingTopic(recorded))
        XCTAssertEqual(recorded.recordedTopic,"Fizik")
        XCTAssertEqual(recorded.label,"Kimya")
        XCTAssertEqual(store.day(store.now()),["Fizik":600])
        XCTAssertEqual(store.recentTopics(),["Fizik"])
        XCTAssertFalse(store.rename(id,to:"Biyoloji"))
        XCTAssertFalse(store.correct(id,label:"Biyoloji",seconds:400))
        XCTAssertEqual(tile.studyLabel,"Kimya")
        XCTAssertEqual(tile.timer.remaining(at:store.now()),900)
        XCTAssertEqual(store.archive.sessions[id],recorded)
        c.elapsed=720
        store.toggle(tile)
        XCTAssertTrue(store.active(id))
        XCTAssertTrue(store.hasPendingTopic(recorded))
        XCTAssertFalse(store.rename(id,to:"Biyoloji"))
        c.elapsed=900
        store.update(tile,at:store.now())
        XCTAssertEqual(tile.timer.runID,id)
        XCTAssertEqual(store.day(store.now()),["Fizik":600,"Kimya":180])
        XCTAssertEqual(store.archive.sessions.count,1)
        XCTAssertFalse(store.hasPendingTopic(try XCTUnwrap(store.archive.sessions[id])))
    }

    func testFinishOrResetBeforeResumingOnlyRenamesWorkedTime() throws {
        for finish in [true,false] {
            let c=Clock(),store=c.store,tile=c.tile
            c.queue()
            let id=try XCTUnwrap(tile.timer.runID)
            if finish {store.finishInk(tile)} else {store.remove(tile);tile.reset()}
            let saved=try XCTUnwrap(store.archive.sessions[id])
            XCTAssertEqual(saved.label,"Fizik")
            XCTAssertFalse(store.hasPendingTopic(saved))
            XCTAssertEqual(saved.completed,finish)
            XCTAssertTrue(store.rename(id,to:"Biyoloji"))
            XCTAssertEqual(store.day(store.now()),["Biyoloji":600])
            XCTAssertEqual(store.summary().week,["Biyoloji":600])
            XCTAssertEqual(store.recentTopics(),["Biyoloji"])
            XCTAssertEqual(tile.label,"Kimya")
            XCTAssertEqual(store.archive.sessions[id]?.spans,saved.spans)
        }
    }

    func testCaseVariantsRemainOneGroupAndOnlyThisRunChanges() throws {
        for variant in ["FİZİK","  Fizik   "] {
            let c=Clock(),store=c.store,tile=c.tile
            let unrelated=FocusEntry(id:UUID(),widget:UUID(),label:"Fizik",started:c.start-100,
                                     spans:[.init(start:c.start-100,end:c.start-90)],completed:true)
            store.archive.sessions[unrelated.id]=unrelated
            c.elapsed=300
            store.setTopic(variant,for:tile)
            c.elapsed=600
            store.toggle(tile)
            let id=try XCTUnwrap(tile.timer.runID)
            let saved=try XCTUnwrap(store.archive.sessions[id])
            XCTAssertFalse(saved.hasTopicHistory)
            XCTAssertFalse(store.hasPendingTopic(saved))
            XCTAssertTrue(store.rename(id,to:"Biyoloji"))
            XCTAssertEqual(store.day(store.now()),["Biyoloji":600,"Fizik":10])
            XCTAssertEqual(store.archive.sessions[unrelated.id],unrelated)
            XCTAssertEqual(store.archive.sessions[id]?.spans,saved.spans)
            XCTAssertEqual(tile.studyLabel,"Biyoloji")
        }
    }

    func testOldDetachedRecordAndSimultaneousTimeCorrection() throws {
        let c=Clock(),store=c.store
        c.queue()
        let id=try XCTUnwrap(c.tile.timer.runID)
        let copy=FocusStore()
        copy.now={store.now()}
        copy.restore(store.archive)
        let old=try XCTUnwrap(copy.archive.sessions[id])
        XCTAssertFalse(copy.hasPendingTopic(old))
        XCTAssertEqual(old.recordedTopic,"Fizik")
        XCTAssertTrue(copy.correct(id,label:"Biyoloji",seconds:550))
        XCTAssertEqual(copy.day(copy.now()),["Biyoloji":550])
        XCTAssertEqual(store.day(store.now()),["Fizik":600])
    }
}
