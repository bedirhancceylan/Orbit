import XCTest
@testable import Desk

/// One device's clock stood 400 days ahead and is right again.
@MainActor final class PeerClockTests:XCTestCase {
    private let far:TimeInterval=400*86_400

    private func group(_ relay:SyntheticPeers) async throws -> SyntheticPeers.Group {
        let base=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock {try? FileManager.default.removeItem(at:base)}
        return try await relay.pair(in:base)
    }
    private func finish(_ circles:OrbitPeerCircle...) async {for circle in circles {await circle.finish()}}

    func testSenderSpeaksAgainAtOnceAndOldPacketsStayDead() async throws {
        let relay=SyntheticPeers(),group=try await group(relay),me=group.local
        relay.ahead[0]=far
        me.share(true,with:me.people[0].id)
        me.observe(.study)
        try await relay.wait {relay.posted == 1 && !me.busy}
        XCTAssertNil(group.first.people[0].status)
        relay.ahead[0]=0
        relay.now.addTimeInterval(1)
        me.tick()
        XCTAssertNil(me.people[0].lastSent)
        try await relay.wait {group.first.people[0].status == .study && me.people[0].lastSent == relay.now}
        XCTAssertNil(me.issue)
        relay.now.addTimeInterval(1)
        me.observe(.clear)
        try await relay.wait {group.first.people[0].status == nil && !me.busy}
        for packet in relay.packets.reversed()+relay.packets {relay.deliver(packet)}
        XCTAssertNil(group.first.people[0].status)
        XCTAssertNil(group.second.people[0].status)
        relay.now.addTimeInterval(1)
        me.remove(me.people[0].id)
        try await relay.wait {group.first.people.isEmpty}
        await finish(me,group.first,group.second)
    }

    func testPairsSavedWithAFarTimeWorkAfterARestart() async throws {
        let relay=SyntheticPeers(),group=try await group(relay)
        await finish(group.local)
        var saved=try group.vault.load()
        let later=relay.now+far
        saved.sent=UInt64(later.timeIntervalSince1970*1000)
        saved.attempts=Array(repeating:later,count:5)
        saved.retryAfter=later+900
        saved.people[0].sharing=true
        saved.people[0].received=saved.sent
        try group.vault.save(saved)
        let me=OrbitPeerCircle(relay:relay,vault:group.vault,now:{relay.now})
        me.start()
        try await relay.wait {me.connected}
        group.first.share(true,with:group.first.people[0].id)
        relay.now.addTimeInterval(1)
        group.first.observe(.rest)
        try await relay.wait {me.people[0].status == .rest}
        me.observe(.study)
        relay.now.addTimeInterval(890)
        me.tick()
        XCTAssertTrue(me.people[0].lastSent == nil,"A service limit keeps its length")
        relay.now.addTimeInterval(10)
        me.observe(.rest)
        me.tick()
        try await relay.wait {group.first.people[0].status == .rest}
        XCTAssertEqual(try group.vault.load().attempts.count,6)
        XCTAssertNil(group.second.people[0].status)
        await finish(me,group.first,group.second)
    }

    func testReceiverThatWasAheadTooHearsNewMessagesOnly() async throws {
        let relay=SyntheticPeers(),group=try await group(relay),me=group.local
        relay.ahead=[far,far,far]
        me.share(true,with:me.people[0].id)
        me.observe(.study)
        try await relay.wait {group.first.people[0].status == .study}
        relay.ahead=[0,0,0]
        for circle in [me,group.first,group.second] {circle.tick()}
        relay.now.addTimeInterval(1)
        me.observe(.rest)
        try await relay.wait {group.first.people[0].status == .rest && !me.busy}
        relay.deliver(relay.packets[0])
        XCTAssertEqual(group.first.people[0].status,.rest)
        XCTAssertNil(group.second.people[0].status)
        await finish(me,group.first,group.second)
    }

    func testAWithdrawalWaitingSinceThenIsSealedAgain() async throws {
        let relay=SyntheticPeers(),group=try await group(relay),me=group.local
        relay.ahead[0]=far
        relay.publishError=OrbitPeerRelayError.disconnected
        me.remove(me.people[0].id)
        try await relay.wait {me.issue == .disconnected}
        XCTAssertTrue(me.invite(alias:"Mert"))
        relay.publishError=nil
        relay.ahead[0]=0
        me.tick()
        XCTAssertNil(me.offer)
        for _ in 0..<300 {
            relay.now.addTimeInterval(1)
            me.tick()
        }
        try await relay.wait {group.first.people.isEmpty}
        XCTAssertEqual(group.second.people.count,1)
        await finish(me,group.first,group.second)
    }

    func testAFailedAttemptDoesNotWaitForTheFarDay() async throws {
        let relay=SyntheticPeers(),group=try await group(relay),me=group.local
        relay.ahead[0]=far
        relay.publishError=OrbitPeerRelayError.disconnected
        me.share(true,with:me.people[0].id)
        me.observe(.study)
        try await relay.wait {me.issue == .disconnected}
        relay.publishError=nil
        relay.ahead[0]=0
        for _ in 0..<301 {
            relay.now.addTimeInterval(1)
            me.tick()
        }
        try await relay.wait {group.first.people[0].status == .study}
        XCTAssertNil(group.second.people[0].status)
        await finish(me,group.first,group.second)
    }

    func testAnOrdinaryLeadKeepsItsOrder() {
        let now=Date(timeIntervalSince1970:1_800_000_000)
        var state=OrbitPeerStorage()
        state.sent=1_800_000_029_000
        state.attempts=[now+29]
        state.retryAfter=now+900
        state.settle(at:now)
        XCTAssertEqual(state.sent,1_800_000_029_000)
        XCTAssertEqual(state.attempts,[now+29])
        XCTAssertEqual(state.retryAfter,now+900)
    }
}
