import XCTest
@testable import Desk

@MainActor final class PeerReconnectTests:XCTestCase {
    func testOnlyOneFreshObservationForUnattendedStopwatch() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let name="Reconnect."+UUID().uuidString
        let defaults=try XCTUnwrap(UserDefaults(suiteName:name))
        defer {defaults.removePersistentDomain(forName:name);try? FileManager.default.removeItem(at:root)}
        let relay=SyntheticPeers()
        let group=try await relay.pair(in:root)
        let circle=group.local
        let desk=Desktop(file:LayoutFile(url:root.appendingPathComponent("layout.json")))
        desk.focus.now={relay.now}
        desk.social=Community(focus:desk.focus,defaults:defaults,serviceURL:nil,circle:circle)
        circle.share(true,with:circle.people[0].id)
        let tile=Tile(Record(kind:.stopwatch))
        desk.track(tile,restoring:false)
        desk.board.current.put(OrbitLocation(tile.record))
        ClockRun(tile.options).toggle(relay.now,options:&tile.options)
        desk.tick()
        try await relay.wait {group.first.people[0].status == .study}
        let before=relay.posted
        let sample=try XCTUnwrap(circle.resampleCounters)
        var count=0
        circle.resampleCounters={count+=1;sample()}
        relay.listenError=OrbitPeerRelayError.disconnected
        try await relay.wait {!circle.connected && !group.first.connected}
        relay.now.addTimeInterval(15)
        relay.listenError=nil
        try await relay.wait {circle.connected && group.first.connected && relay.posted>before}
        XCTAssertEqual(count,1)
        XCTAssertEqual(relay.posted,before+1)
        XCTAssertEqual(circle.people[0].outgoing,.study)
        XCTAssertNil(group.second.people[0].status)
        XCTAssertFalse(circle.needsSample)
        // A subscriber joining later has no replay on this test relay.
        // A normal renewal must reach it without a second reconnection sample.
        relay.now.addTimeInterval(241)
        circle.tick()
        try await relay.wait {group.first.people[0].status == .study && relay.posted==before+2}
        XCTAssertEqual(count,1)
        XCTAssertNil(group.second.people[0].status)
        await circle.finish()
        await group.first.finish()
        await group.second.finish()
    }
}
