import XCTest
@testable import Desk

final class OrbitSharingTests: XCTestCase {
    func testO22FiniteGraphsWithAbsentSingleFlatAndInvalidValues() throws {
        let size = CGSize(width:90,height:40)
        XCTAssertEqual(Spark.points([],in:size,margin:2),[])
        XCTAssertEqual(Spark.points([.nan,.infinity],in:size,margin:2),[])
        XCTAssertEqual(Spark.points([0.5],in:size,margin:2),[CGPoint(x:45,y:20)])
        let points = Spark.points([0.5,0.5,0.5],in:size,margin:2)
        XCTAssertEqual(points.map(\.x),[2,45,88])
        XCTAssertTrue(points.allSatisfy { $0.y == 20 })
        XCTAssertEqual(MeterReadings.Rate.transfer(.nan).number,"–")
        XCTAssertNil(MeterSource.volume(.init(id:URL(fileURLWithPath:"/fixture"),name:"Example",free:0,total:0,readOnly:true)))
        XCTAssertNil(MeterSource.level("Bluetooth"))
        XCTAssertNil(MeterSource.level("USB · %nan"))
        XCTAssertNil(MeterSource.level("USB · %200"))
        XCTAssertEqual(MeterSource.level("Bluetooth · %0"),0)
        XCTAssertEqual(MeterSource.level("USB · %75"),0.75)

        var source = MeterSource()
        _ = source.network(.init(when:1,interfaces:["x":.init(received:0,sent:0)]))
        XCTAssertFalse(source.network(.init(when:2,interfaces:["x":.init(received:50,sent:40)])).up.isEmpty)
        let disconnected = source.network(.init(when:3,interfaces:[:]))
        XCTAssertTrue(disconnected.down.isEmpty)
        XCTAssertEqual(disconnected.upload.number,"–")
    }

    @MainActor func testO23PreviewAndDisabledNeverUseSensitiveSources() async {
        let tile = Tile(PanelID.clipboard.record(),preview:true)
        let probe = ClipboardSession(tile:tile,input:.init(
            version:{ XCTFail("Preview inspected clipboard"); return 0 },
            types:{ XCTFail("Preview inspected types"); return [] },
            read:{ XCTFail("Preview read clipboard"); return nil }))
        let client = UUID()
        probe.attach(client)
        probe.confirm()
        probe.receive()
        XCTAssertFalse(probe.active)
        XCTAssertFalse(tile.trackingClipboard)
        let meter = MeterSession { _,_ in XCTFail("Sample polled sensor"); return .init() }
        for id in PanelID.allCases {
            meter.request(client,kind:id,enabled:true,preview:true)
            XCTAssertFalse(meter.running)
            meter.request(client,kind:id,enabled:false,preview:false)
            XCTAssertFalse(meter.running)
        }
        let wake = tile.wakeSession
        wake.attach(client,live:true,example:true,preview:true)
        XCTAssertNil(wake.end)
        XCTAssertNil(tile.musicSession.track)
        XCTAssertTrue(tile.options.isEmpty)
    }

    @MainActor func testO23ClipboardOnlyAfterConsentWithTwoHostsAndFiltering() async {
        let tile = Tile(PanelID.clipboard.record())
        var touches = 0, reads = 0, count = 1
        var types = ["public.utf8-plain-text"]
        let clipboard = ClipboardSession(tile:tile,input:.init(
            version:{ touches += 1; return count },
            types:{ types },read:{ reads += 1; return "fixture-\(count)" }))
        let hub = UUID(), desktop = UUID()
        clipboard.attach(desktop)
        clipboard.attach(hub)
        clipboard.receive()
        XCTAssertEqual(touches,0)
        clipboard.confirm()
        clipboard.confirm()
        clipboard.receive()
        XCTAssertEqual(reads,0)
        count += 1
        types.append("org.nspasteboard.ConcealedType")
        clipboard.receive()
        XCTAssertEqual(reads,0)
        types.removeLast()
        for _ in 1...3 {
            count += 1
            clipboard.receive()
            clipboard.receive()
        }
        XCTAssertEqual(reads,3)
        XCTAssertEqual(clipboard.entries,["fixture-5","fixture-4"])
        XCTAssertTrue(tile.options.isEmpty)
        clipboard.detach(hub)
        XCTAssertTrue(clipboard.active)
        clipboard.detach(desktop)
        XCTAssertFalse(tile.trackingClipboard)
        XCTAssertTrue(clipboard.entries.isEmpty)
        count += 1
        clipboard.receive()
        XCTAssertEqual(reads,3)
    }

    @MainActor func testSharedPlayerAndWakeStopOnlyWithLastHost() async {
        let hub = UUID(), desktop = UUID()
        let tile = Tile(PanelID.music.record())
        XCTAssertTrue(tile.musicSession === tile.musicSession)
        let wake = tile.wakeSession
        wake.attach(desktop,live:false,example:true,preview:false)
        let end = wake.end
        XCTAssertNotNil(end)
        wake.attach(hub,live:false,example:true,preview:false)
        wake.detach(hub)
        XCTAssertEqual(end,wake.end)
        wake.detach(desktop)
        XCTAssertNil(wake.end)
    }

    @MainActor func testTwoHostsShareOneSyntheticSampler() async throws {
        let hub = UUID(), desktop = UUID()
        let first = expectation(description:"One sample")
        first.assertForOverFulfill = true
        let session = MeterSession { _,_ in
            first.fulfill()
            return MeterExamples.data
        }
        session.request(desktop,kind:.batteries,enabled:true,preview:false)
        session.request(hub,kind:.batteries,enabled:true,preview:false)
        await fulfillment(of:[first],timeout:2)
        // The sample is on its way to the main thread. A busy Mac needs more than a moment.
        for _ in 0..<200 where session.snapshot == nil {try await Task.sleep(for:.milliseconds(10))}
        XCTAssertEqual(session.snapshot?.power.count,3)
        session.request(hub,kind:.batteries,enabled:false,preview:false)
        XCTAssertTrue(session.running)
        session.request(desktop,kind:.batteries,enabled:false,preview:false)
        XCTAssertFalse(session.running)
        XCTAssertNil(session.snapshot)
    }
}
