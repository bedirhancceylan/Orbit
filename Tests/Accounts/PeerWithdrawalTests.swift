import XCTest
@testable import Desk

/// A withdrawn permission stays withdrawn, whatever the disk does.
@MainActor final class PeerWithdrawalTests:XCTestCase {
    private let fm=FileManager.default

    private func group(_ relay:SyntheticPeers,both:Bool=false) async throws -> (URL,SyntheticPeers.Group) {
        let base=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock {
            for path in [base.path,base.path+".away"] {try? FileManager.default.removeItem(atPath:path)}
        }
        let group=try await relay.pair(in:base),me=group.local
        me.share(true,with:me.people[0].id)
        if both {me.share(true,with:me.people[1].id)}
        me.observe(.study)
        try await relay.wait {
            group.first.people[0].status == .study && (group.second.people[0].status == .study) == both && !me.busy
        }
        return (base,group)
    }
    private func writable(_ vault:OrbitPeerVault,_ flag:Bool) throws {
        try fm.setAttributes([.posixPermissions:flag ? 0o700:0o500],ofItemAtPath:vault.folder.path)
    }
    /// A plain file takes the place of a folder, so nothing below it can change.
    private func away(_ url:URL,_ flag:Bool) throws {
        if flag {
            try fm.moveItem(atPath:url.path,toPath:url.path+".away")
            XCTAssertTrue(fm.createFile(atPath:url.path,contents:nil))
        } else {
            try fm.removeItem(at:url)
            try fm.moveItem(atPath:url.path+".away",toPath:url.path)
        }
    }
    private func restart(_ relay:SyntheticPeers,_ vault:OrbitPeerVault)->OrbitPeerCircle {
        let circle=OrbitPeerCircle(relay:relay,vault:vault,now:{relay.now})
        circle.start()
        return circle
    }
    private func finish(_ circles:OrbitPeerCircle...) async {for circle in circles {await circle.finish()}}

    func testUnsavedWithdrawalIsSentAtOnceAndSurvivesARestart() async throws {
        let relay=SyntheticPeers(),(_,group)=try await group(relay)
        let me=group.local,posted=relay.posted
        try writable(group.vault,false)
        me.share(false,with:me.people[0].id)
        XCTAssertEqual(me.notice,.withheld)
        XCTAssertTrue(me.needsFinish)
        try await relay.wait {group.first.people[0].status == nil && !me.busy}
        for packet in relay.packets.reversed()+relay.packets {relay.deliver(packet)}
        me.observe(.rest)
        me.observe(.study)
        for _ in 0..<300 {
            relay.now.addTimeInterval(1)
            me.tick()
            await Task.yield()
        }
        XCTAssertEqual(relay.posted,posted+1)
        XCTAssertNil(group.first.people[0].status)
        XCTAssertNil(group.second.people[0].status)
        // Orbit ended here. The old file can be read and written again.
        try writable(group.vault,true)
        let later=restart(relay,group.vault)
        XCTAssertEqual(later.people.map(\.sharing),[false,false])
        XCTAssertEqual(later.notice,.restored)
        XCTAssertFalse(group.vault.withheld)
        XCTAssertEqual(try group.vault.load().people.map(\.sharing),[false,false])
        later.observe(.study)
        try await relay.wait {later.connected}
        XCTAssertEqual(relay.posted,posted+1)
        later.share(true,with:later.people[0].id)
        XCTAssertNil(later.notice)
        try await relay.wait {group.first.people[0].status == .study}
        XCTAssertNil(group.second.people[0].status)
        await finish(later,me,group.first,group.second)
    }

    func testOnlyTheRemainingPermissionReturnsOnceSavingWorks() async throws {
        let relay=SyntheticPeers(),(_,group)=try await group(relay,both:true)
        let me=group.local
        try writable(group.vault,false)
        me.share(false,with:me.people[0].id)
        try await relay.wait {group.first.people[0].status == nil && group.second.people[0].status == nil}
        XCTAssertEqual(me.people.map(\.outgoing),[nil,nil])
        try writable(group.vault,true)
        relay.now.addTimeInterval(1)
        me.tick()
        XCTAssertNil(me.notice)
        try await relay.wait {group.second.people[0].status == .study}
        XCTAssertNil(group.first.people[0].status)
        XCTAssertEqual(try group.vault.load().people.map(\.sharing),[false,true])
        XCTAssertFalse(group.vault.withheld)
        await finish(me,group.first,group.second)
    }

    func testMissingFolderIsMarkedBesideIt() async throws {
        let relay=SyntheticPeers(),(_,group)=try await group(relay,both:true)
        let me=group.local
        try away(group.vault.folder,true)
        me.stopSharing()
        XCTAssertEqual(me.notice,.withheld)
        try await relay.wait {group.first.people[0].status == nil && group.second.people[0].status == nil}
        try away(group.vault.folder,false)
        XCTAssertTrue(group.vault.withheld)
        let later=restart(relay,group.vault)
        XCTAssertEqual(later.allowed,0)
        XCTAssertEqual(later.people.count,2)
        XCTAssertFalse(group.vault.withheld)
        await finish(later,me,group.first,group.second)
    }

    func testARefusingDiskIsNamedAndRetriedUntilItWorks() async throws {
        let relay=SyntheticPeers(),(base,group)=try await group(relay)
        let me=group.local
        try away(base,true)
        me.share(false,with:me.people[0].id)
        XCTAssertEqual(me.notice,.exposed)
        try await relay.wait {group.first.people[0].status == nil}
        me.share(true,with:me.people[0].id)
        XCTAssertEqual(me.allowed,0)
        XCTAssertEqual(me.notice,.exposed)
        for _ in 0..<100 {me.tick()}
        try away(base,false)
        // This is what remains, and why the text does not promise more.
        XCTAssertTrue(try group.vault.load().people[0].sharing)
        for _ in 0..<30 {me.tick()}
        XCTAssertNil(me.notice)
        XCTAssertFalse(try group.vault.load().people[0].sharing)
        await finish(me,group.first,group.second)
    }

    func testUnsavedGrantIsNotGivenAndUnsavedRemovalIsNotPermitted() async throws {
        let relay=SyntheticPeers(),(_,group)=try await group(relay)
        let me=group.local
        try writable(group.vault,false)
        me.share(true,with:me.people[1].id)
        XCTAssertEqual(me.people.map(\.sharing),[true,false])
        XCTAssertEqual(me.notice,.paused)
        XCTAssertFalse(group.vault.withheld)
        me.remove(me.people[0].id)
        XCTAssertEqual(me.notice,.withheld)
        try await relay.wait {group.first.people.isEmpty}
        try writable(group.vault,true)
        let later=restart(relay,group.vault)
        XCTAssertEqual(later.people.map(\.sharing),[false,false])
        XCTAssertNil(group.second.people[0].status)
        await finish(later,me,group.first,group.second)
    }
}
