import XCTest
@testable import Desk

@MainActor final class PeerSharingTests:XCTestCase {
    private func directory()->URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    func testIncomingDoesNotGrantPermissionAndStopAllIsPersistent() async throws {
        let base=directory(),relay=SyntheticPeers()
        defer {try? FileManager.default.removeItem(at:base)}
        let group=try await relay.pair(in:base)
        let me=group.local,other=group.second
        XCTAssertEqual(me.allowed,0)
        me.observe(.study)
        XCTAssertEqual(relay.posted,0)
        me.share(true,with:me.people[0].id)
        other.share(true,with:other.people[0].id)
        other.observe(.rest)
        try await relay.wait {group.first.people[0].status == .study && me.people[1].status == .rest}
        XCTAssertEqual(me.people.map(\.sharing),[true,false])
        XCTAssertEqual(me.people.map(\.outgoing),[.study,nil])
        XCTAssertNil(other.people[0].status)
        XCTAssertEqual(me.allowed,1)
        XCTAssertEqual(me.people[0].lastSent,relay.now)
        XCTAssertNil(me.people[1].lastSent)
        let language=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=language}
        for english in [false,true] {
            OrbitLanguage.english=english
            XCTAssertEqual(me.permissionSummary,english ? "1 person allowed":"1 kişiye izin verdin")
        }
        me.share(true,with:me.people[1].id)
        try await relay.wait {other.people[0].status == .study}
        XCTAssertEqual(me.permissionSummary,"2 people allowed")
        let before=relay.posted
        me.stopSharing()
        me.stopSharing()
        XCTAssertEqual(me.allowed,0)
        XCTAssertEqual(me.permissionSummary,"Sharing off")
        XCTAssertEqual(me.people[1].status,.rest)
        try await relay.wait {group.first.people[0].status == nil && other.people[0].status == nil}
        XCTAssertEqual(relay.posted,before+2)
        XCTAssertEqual(try group.vault.load().people.map(\.sharing),[false,false])
        let restored=OrbitPeerCircle(relay:relay,vault:group.vault,now:{relay.now})
        restored.start()
        restored.observe(.study)
        XCTAssertEqual(restored.allowed,0)
        XCTAssertEqual(restored.people.map(\.lastSent),[nil,nil])
        XCTAssertEqual(relay.posted,before+2)
        relay.now.addTimeInterval(300)
        me.tick()
        XCTAssertNil(me.people[1].status)
        await other.finish()
        await me.finish()
        await restored.finish()
        await group.first.finish()
    }

    func testFailureDoesNotReplaceLastSuccessfulTimeOrClearConsent() async throws {
        let base=directory(),relay=SyntheticPeers()
        defer {try? FileManager.default.removeItem(at:base)}
        let group=try await relay.pair(in:base)
        let me=group.local
        me.share(true,with:me.people[0].id)
        XCTAssertNil(me.people[0].lastSent)
        me.observe(.study)
        try await relay.wait {me.people[0].lastSent != nil}
        let sent=relay.now
        relay.now.addTimeInterval(5)
        relay.publishError=OrbitPeerRelayError.disconnected
        me.observe(.rest)
        try await relay.wait {me.people[0].failed}
        XCTAssertEqual(me.people[0].lastSent,sent)
        XCTAssertFalse(me.offline)
        XCTAssertEqual(me.allowed,1)
        relay.publishError=nil
        relay.now.addTimeInterval(9)
        me.tick()
        try await relay.wait {!me.people[0].failed && me.people[0].lastSent == relay.now}
        relay.listenError=URLError(.notConnectedToInternet)
        try await relay.wait {me.offline && !me.connected}
        XCTAssertNil(me.people[0].outgoing)
        XCTAssertTrue(me.needsSample)
        XCTAssertEqual(me.allowed,1)
        me.sleep()
        XCTAssertNil(me.people[0].lastSent)
        XCTAssertTrue(me.people[0].sharing)
        me.stopSharing()
        XCTAssertFalse(me.people[0].sharing)
        XCTAssertFalse(try group.vault.load().people[0].sharing)
        await group.first.finish()
        await group.second.finish()
        await me.finish()
    }

    func testLateCompletionCannotRestoreStatusAfterRevocation() async throws {
        let base=directory(),relay=SyntheticPeers()
        defer {try? FileManager.default.removeItem(at:base)}
        let group=try await relay.pair(in:base)
        let me=group.local
        relay.delayed=true
        me.share(true,with:me.people[0].id)
        me.observe(.study)
        try await relay.wait {relay.held != nil}
        me.stopSharing()
        relay.delayed=false
        relay.held?.resume()
        relay.held=nil
        try await relay.wait {!me.busy}
        XCTAssertEqual(relay.posted,2)
        XCTAssertNil(group.first.people[0].status)
        XCTAssertNil(me.people[0].lastSent)
        XCTAssertNil(me.people[0].outgoing)
        relay.now.addTimeInterval(241)
        me.observe(.rest)
        me.tick()
        XCTAssertEqual(relay.posted,2)
        await group.first.finish()
        await group.second.finish()
        await me.finish()
    }
}
