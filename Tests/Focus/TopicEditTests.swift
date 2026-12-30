import XCTest
@testable import Desk

final class TopicEditTests:XCTestCase {
    private let start=Date(timeIntervalSince1970:1_798_542_000)
    private func sample(_ start:Date,last:String="Kimya")->(FocusStore,FocusEntry) {
        let store=FocusStore()
        store.archive.timeZone="Europe/Istanbul"
        store.now={start+1620}
        let row=FocusEntry(id:UUID(),widget:UUID(),label:last,started:start,spans:[
            .init(start:start,end:start+600),.init(start:start+600,end:start+900),.init(start:start+1020,end:start+1620)
        ],completed:true,spanTopics:[0:"Fizik",1:"Matematik"])
        store.archive.sessions[row.id]=row
        return (store,row)
    }

    func testOneTopicChangeKeepsIdentityPauseAndCompletion() throws {
        let (store,row)=sample(start)
        XCTAssertEqual(row.historyTopicCount,3)
        XCTAssertEqual(store.day(start),["Fizik":600,"Matematik":300,"Kimya":600])
        _=store.recentTopics()
        let changes=try XCTUnwrap(FocusEntry.Trim(row,to:720))
        var saves=0
        store.onChange={saves+=1}
        XCTAssertFalse(store.rename(row.id,to:"Biyoloji"))
        XCTAssertFalse(store.correct(row.id,label:"Kimya",seconds:720))
        XCTAssertTrue(store.renameInterval(row,index:2,to:"  Biyoloji  "))
        XCTAssertFalse(store.applyTrim(changes),"An outdated confirmation must be rejected.")
        XCTAssertFalse(store.renameInterval(row,index:0,to:"Eski"))
        let saved=try XCTUnwrap(store.archive.sessions[row.id])
        XCTAssertEqual(saved.label,"Biyoloji")
        XCTAssertEqual(saved.spans,row.spans)
        XCTAssertEqual(saved.widget,row.widget)
        XCTAssertEqual(saved.started,row.started)
        XCTAssertEqual(store.summary().week,["Fizik":600,"Matematik":300,"Biyoloji":600])
        XCTAssertEqual(store.day(start),store.summary().week)
        XCTAssertEqual(store.recentTopics(),["Biyoloji","Matematik","Fizik"])
        XCTAssertEqual(store.archive.completedCount,1)
        XCTAssertEqual(saves,1)
        let data=try JSONEncoder().encode(store.archive)
        XCTAssertEqual(try JSONDecoder().decode(FocusArchive.self,from:data),store.archive)
    }

    func testEachRepeatCanBeRenamedAlone() throws {
        for index in [0,1,2] {
            let (store,row)=sample(start,last:"Fizik")
            XCTAssertEqual(row.historyTopicCount,2)
            XCTAssertTrue(store.renameInterval(row,index:index,to:"Biyoloji"))
            let saved=try XCTUnwrap(store.archive.sessions[row.id])
            for i in row.spans.indices {
                XCTAssertEqual(saved.topic(at:i),i==index ? "Biyoloji":row.topic(at:i))
            }
        }
    }

    func testDurationPreviewCannotOverwriteOrExtendHistory() throws {
        let (store,row)=sample(start)
        XCTAssertNil(FocusEntry.Trim(row,to:0))
        XCTAssertNil(FocusEntry.Trim(row,to:1500))
        XCTAssertNil(FocusEntry.Trim(row,to:1600))
        let plan=try XCTUnwrap(FocusEntry.Trim(row,to:720))
        XCTAssertEqual(plan.losses.map(\.id),[1,2])
        XCTAssertEqual(plan.losses.map(\.amount),[180,600])
        XCTAssertEqual(plan.losses.map(\.removed),[false,true])
        XCTAssertEqual(store.archive.sessions[row.id],row)
        XCTAssertTrue(store.applyTrim(plan))
        XCTAssertFalse(store.applyTrim(plan))
        let saved=try XCTUnwrap(store.archive.sessions[row.id])
        XCTAssertEqual(saved.label,"Matematik")
        XCTAssertEqual(saved.spans,[row.spans[0],.init(start:start+600,end:start+720)])
        XCTAssertEqual(store.summary().week,["Fizik":600,"Matematik":120])
        XCTAssertEqual(store.recentTopics(),["Matematik","Fizik"])
        XCTAssertEqual(store.archive.completedCount,1)
        XCTAssertTrue(store.archive.validForStorage)
    }

    func testPauseIsNotFilledAndMidnightDoesNotCreateASecondRun() throws {
        let midnight=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-12-28T21:00:00Z"))
        let (store,row)=sample(midnight-300)
        let plan=try XCTUnwrap(FocusEntry.Trim(row,to:1200))
        XCTAssertTrue(store.applyTrim(plan))
        let saved=try XCTUnwrap(store.archive.sessions[row.id])
        XCTAssertEqual(saved.spans.last?.start,row.spans.last?.start)
        XCTAssertEqual(saved.spans.last?.seconds,300)
        XCTAssertEqual(store.day(midnight-1),["Fizik":300])
        XCTAssertEqual(store.day(midnight),["Fizik":300,"Matematik":300,"Kimya":300])
        XCTAssertEqual(store.entries(on:midnight-1).map(\.id),[row.id])
        XCTAssertEqual(store.entries(on:midnight).map(\.id),[row.id])
        XCTAssertEqual(store.archive.completedCount,1)
    }

    func testInvalidInputAndReachingSingleTopic() throws {
        let (store,row)=sample(start)
        XCTAssertFalse(store.renameInterval(row,index:-1,to:"Dil"))
        XCTAssertFalse(store.renameInterval(row,index:3,to:"Dil"))
        XCTAssertFalse(store.renameInterval(row,index:1,to:"\n "))
        let plan=try XCTUnwrap(FocusEntry.Trim(row,to:600))
        store.now={self.start+300}
        XCTAssertFalse(store.applyTrim(plan))
        XCTAssertEqual(store.archive.sessions[row.id],row)
        store.now={self.start+1620}
        XCTAssertTrue(store.applyTrim(plan))
        let saved=try XCTUnwrap(store.archive.sessions[row.id])
        XCTAssertFalse(saved.hasTopicHistory)
        XCTAssertNil(saved.spanTopics)
        XCTAssertEqual(saved.label,"Fizik")
        XCTAssertTrue(store.rename(row.id,to:"Biyoloji"))
        XCTAssertEqual(store.day(start),["Biyoloji":600])
    }

    func testRenamingFractionalIntervalDoesNotRoundOrMoveBoundaries() throws {
        let (store,initial)=sample(start)
        var row=initial
        row.spans[1].end=row.spans[1].start+61.25
        store.archive.sessions[row.id]=row
        XCTAssertTrue(store.renameInterval(row,index:1,to:"Biyoloji"))
        let edited=try XCTUnwrap(store.archive.sessions[row.id])
        XCTAssertEqual(edited.spans,row.spans)
        XCTAssertEqual(edited.seconds,1261.25)
        XCTAssertEqual(store.day(start)["Biyoloji"],61.25)
        XCTAssertEqual(store.summary().week,["Fizik":600,"Biyoloji":61.25,"Kimya":600])
    }

    func testRunningAndPausedMixedTurnsCannotBeOverwritten() throws {
        var elapsed=0.0
        let store=FocusStore(),tile=Tile(PanelID.timer.record())
        store.now={self.start+elapsed}
        store.reading={ClockReading(continuous:elapsed,awake:elapsed)}
        tile.timer.tone = .silent
        store.start(tile:tile,label:"Fizik",minutes:25)
        let id=try XCTUnwrap(tile.timer.runID)
        elapsed=300
        store.setTopic("Kimya",for:tile)
        elapsed=500
        store.update(tile,at:store.now())
        let running=try XCTUnwrap(store.archive.sessions[id])
        XCTAssertTrue(running.hasTopicHistory)
        XCTAssertFalse(store.renameInterval(running,index:0,to:"Biyoloji"))
        store.toggle(tile)
        XCTAssertTrue(tile.timer.paused)
        let paused=try XCTUnwrap(store.archive.sessions[id])
        XCTAssertFalse(store.applyTrim(try XCTUnwrap(FocusEntry.Trim(paused,to:120))))
        XCTAssertEqual(store.archive.sessions[id],paused)
        XCTAssertEqual(tile.timer.remaining(at:store.now()),1000)
    }
}
