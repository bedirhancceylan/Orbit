import XCTest
import Combine
import Engine
@testable import Desk

private final class PeerClock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    func advance(_ seconds: Double) { now = now + seconds }
}

@MainActor private final class PeerTestRelay: OrbitPeerRelay {
    private var subscribers: [UUID: ([String], Receiver)] = [:]
    private(set) var packets: [Packet] = []
    private var second: Int64 = 1_800_000_000
    private var times: [String: Int64] = [:]
    private(set) var live = Set<String>()
    var failed = false
    var publishOnlyFailure = false
    var limit = false
    var attempts = 0
    var subscriptions: Int { subscribers.count }
    var holdListener: ((Int) -> Bool)?
    func publish(_ packet: Packet) async throws {
        attempts += 1
        if failed || publishOnlyFailure { throw OrbitPeerRelayError.disconnected }
        if limit { throw OrbitPeerRelayError.limited(120) }
        packets.append(packet)
        second += 1
        times[packet.message] = second
        if subscribers.values.contains(where: { $0.0.contains(packet.topic) }) {
            live.insert(packet.message)
        }
        replay(packet)
    }
    func replay(_ packet: Packet) {
        for (topics, receive) in subscribers.values where topics.contains(packet.topic) {
            receive(.message(packet, time: times[packet.message]))
        }
    }
    func listen(topics: [String], receive: @escaping Receiver) async throws {
        if failed { throw OrbitPeerRelayError.disconnected }
        while holdListener?(topics.count) == true {
            try await Task.sleep(for: .milliseconds(10))
        }
        let id = UUID()
        subscribers[id] = (topics, receive)
        defer { subscribers[id] = nil }
        second += 1
        receive(.open(time: second))
        for packet in packets where topics.contains(packet.topic) {
            receive(.message(packet, time: times[packet.message]))
        }
        while !Task.isCancelled {
            try await Task.sleep(for: .milliseconds(20))
            if failed { throw OrbitPeerRelayError.disconnected }
        }
    }
}

final class OrbitPeerTests: XCTestCase {
    typealias Wire = OrbitPeerWire

    @MainActor private func eventually(seconds: Double = 3, _ check: () -> Bool, file: StaticString = #filePath,
                                       line: UInt = #line) async throws {
        let deadline = Date() + seconds
        while !check() {
            guard Date() < deadline else {
                XCTFail("Condition did not converge", file: file, line: line)
                throw Wire.Failure.unavailable
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @MainActor private func pair(_ a: OrbitPeerCircle, _ b: OrbitPeerCircle) async throws {
        XCTAssertTrue(a.invite(alias: "Defne"))
        let ticket = try XCTUnwrap(a.offer?.ticket)
        XCTAssertTrue(b.join(ticket, alias: "Ada"))
        try await eventually { a.offer?.check != nil }
        XCTAssertEqual(a.offer?.check, b.offer?.check)
        XCTAssertTrue(a.people.isEmpty && b.people.isEmpty)
        a.approve()
        try await eventually { a.connected && b.connected && a.people.count == 1 && b.people.count == 1 }
        XCTAssertEqual(a.people[0].alias, "Defne")
        XCTAssertEqual(b.people[0].alias, "Ada")
        XCTAssertFalse(a.people[0].sharing)
        XCTAssertFalse(b.people[0].sharing)
    }

    func testFreshAgreementCanonicalEncodingDirectionalEncryptionAndStaleRejection() throws {
        let now = PeerClock().now
        let a = Wire.Invitation(now: now)
        let b = try Wire.Invitation(text: a.text, now: now)
        let paired = try a.accept(b.publicKey)
        XCTAssertEqual(paired, b.shared)
        XCTAssertEqual(Wire.check(paired).count, 6)
        let ab = Wire.Channel(paired, .ab), ba = Wire.Channel(paired, .ba)
        XCTAssertNotEqual(ab.topic, ba.topic)
        XCTAssertThrowsError(try Wire.Invitation(text: a.text + "=", now: now))
        XCTAssertThrowsError(try Wire.Invitation(text: a.text, now: now + 601))
        XCTAssertThrowsError(try a.accept(Data(count: 32)))
        let ms = UInt64(now.timeIntervalSince1970 * 1_000)
        let packet = try ab.seal(.study, milliseconds: ms)
        XCTAssertEqual(packet.message.count, 92)
        XCTAssertEqual(packet.topic.count, 36)
        XCTAssertNotEqual(packet.message, try ab.seal(.study, milliseconds: ms).message)
        XCTAssertEqual(ab.open(packet, now: now + 299)?.kind, .study)
        XCTAssertNil(ab.open(packet, now: now + 300))
        XCTAssertNil(ab.open(packet, now: now - 31))
        XCTAssertNil(ba.open(.init(topic: ba.topic, message: packet.message), now: now))
        let edited = (packet.message.first == "A" ? "B" : "A") + packet.message.dropFirst()
        XCTAssertNil(ab.open(.init(topic: ab.topic, message: edited), now: now))
        XCTAssertThrowsError(try ab.seal(.study, milliseconds: ms, applicant: b.publicKey))
    }

    @MainActor func testDeclineCancelAndExpiryNeverRevealActivities() async throws {
        let clock = PeerClock(), relay = PeerTestRelay()
        let a = OrbitPeerCircle(relay: relay, now: { clock.now })
        let b = OrbitPeerCircle(relay: relay, now: { clock.now })
        a.start(); b.start()
        a.observe(.study); b.observe(.rest)
        XCTAssertEqual(relay.subscriptions, 0)
        XCTAssertFalse(a.invite(alias: "\n "))
        XCTAssertTrue(a.invite(alias: "B"))
        XCTAssertTrue(b.join(try XCTUnwrap(a.offer?.ticket), alias: "A"))
        try await eventually { a.offer?.check != nil }
        XCTAssertEqual(relay.packets.count, 1)
        a.cancel()
        try await eventually { b.offer == nil }
        XCTAssertEqual(b.issue, .declined)
        XCTAssertTrue(a.people.isEmpty && b.people.isEmpty)
        XCTAssertTrue(a.invite(alias: "B"))
        XCTAssertTrue(b.join(try XCTUnwrap(a.offer?.ticket), alias: "A"))
        try await eventually { a.offer?.check != nil }
        b.cancel()
        try await eventually { a.offer == nil }
        XCTAssertTrue(a.invite(alias: "B"))
        let expired = try XCTUnwrap(a.offer?.ticket)
        clock.advance(601)
        a.tick()
        XCTAssertNil(a.offer)
        XCTAssertEqual(a.issue, .expired)
        XCTAssertFalse(b.join(expired, alias: "A"))
        XCTAssertTrue(a.people.isEmpty && b.people.isEmpty)
    }

    @MainActor func testSharingIsPerPersonNoNamesReplayHeartbeatExpiryAndReset() async throws {
        let clock = PeerClock(), relay = PeerTestRelay()
        let a = OrbitPeerCircle(relay: relay, now: { clock.now })
        let b = OrbitPeerCircle(relay: relay, now: { clock.now })
        a.observe(.study)
        try await pair(a, b)
        XCTAssertEqual(relay.packets.count, 2)
        XCTAssertNil(b.people[0].status)
        let id = a.people[0].id
        a.share(true, with: id)
        try await eventually { b.people.first?.status == .study }
        let work = try XCTUnwrap(relay.packets.last)
        XCTAssertEqual(work.message.count, 92)
        XCTAssertEqual(relay.packets.count, 3)
        clock.advance(239)
        a.tick()
        XCTAssertEqual(relay.packets.count, 3)
        clock.advance(1)
        a.tick()
        try await eventually { relay.packets.count == 4 }
        clock.advance(1)
        a.observe(.rest)
        try await eventually { b.people.first?.status == .rest }
        relay.replay(work)
        XCTAssertEqual(b.people.first?.status, .rest)
        a.share(false, with: id)
        try await eventually { b.people.first?.status == nil }
        relay.replay(try XCTUnwrap(relay.packets.dropLast().last))
        XCTAssertNil(b.people.first?.status)
        clock.advance(1)
        b.share(true, with: b.people[0].id)
        b.observe(.study)
        try await eventually { a.people.first?.status == .study }
        clock.advance(301)
        a.tick()
        XCTAssertNil(a.people.first?.status)
        a.reset()
        try await eventually { a.people.isEmpty && b.people.isEmpty }
        XCTAssertEqual(b.issue, .removed)
    }

    @MainActor func testCounterIntegrationAndLegacyIsolation() async throws {
        let clock = PeerClock(), relay = PeerTestRelay()
        let a = OrbitPeerCircle(relay: relay, now: { clock.now })
        let b = OrbitPeerCircle(relay: relay, now: { clock.now })
        try await pair(a, b)
        let focus = FocusStore()
        focus.now = { clock.now }
        focus.reading = { ClockReading(continuous: 0, awake: 0) }
        focus.announce = { _, _ in XCTFail("Notification requested") }
        focus.cancelAlert = { _ in }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let model = Community(focus: focus, defaults: defaults, serviceURL: nil, circle: a)
        a.share(true, with: a.people[0].id)
        for tile in [Tile(PanelID.timer.record()), Tile(Record(kind: .hourglass))] {
            tile.timer.start(minutes: 25, at: clock.now)
            model.updateCounters([tile], at: clock.now)
            try await eventually { b.people.first?.status == .study }
            tile.timer.toggle(at: clock.now + 1)
            model.updateCounters([tile], at: clock.now + 1)
            try await eventually { b.people.first?.status == nil }
            clock.advance(2)
        }
        let watch = Tile(Record(kind: .stopwatch))
        ClockRun(watch.options).toggle(clock.now, options: &watch.options)
        model.updateCounters([watch], at: clock.now)
        try await eventually { b.people.first?.status == .study }
        model.sleep()
        try await eventually { b.people.first?.status == nil }
        model.wake()
        XCTAssertNil(b.people.first?.status)
        model.updateCounters([watch], at: clock.now)
        try await eventually { b.people.first?.status == .study }
        let pom = Tile(Record(kind: .pomodoro))
        pom.options = ["focusSeconds": "10", "restSeconds": "5", "anchor": String(clock.now.timeIntervalSince1970)]
        model.updateCounters([pom], at: clock.now)
        clock.advance(11)
        model.updateCounters([pom], at: clock.now, periodic: true)
        try await eventually { b.people.first?.status == .rest }
        let study = Tile(PanelID.timer.record())
        study.timer.tone = .silent
        focus.start(tile: study, label: "Private example", minutes: 1)
        model.updateCounters([study, pom], at: clock.now)
        try await eventually { b.people.first?.status == .study }
        XCTAssertFalse(model.authenticated)
        XCTAssertNil(model.origin)
        XCTAssertFalse(model.sharing)
        await model.finish()
        try await eventually { b.people.first?.status == nil }
        XCTAssertTrue(relay.packets.allSatisfy { $0.message.count == 92 && $0.topic.count == 36 })
    }

    @MainActor func testOfflineLeaseAndLimitedBackoff() async throws {
        let clock = PeerClock(), relay = PeerTestRelay()
        let a = OrbitPeerCircle(relay: relay, now: { clock.now })
        let b = OrbitPeerCircle(relay: relay, now: { clock.now })
        try await pair(a, b)
        a.share(true, with: a.people[0].id)
        a.observe(.study)
        try await eventually { b.people.first?.status == .study }
        relay.limit = true
        a.observe(.rest)
        try await eventually { a.issue == .limited }
        let attempts = relay.attempts
        a.observe(.clear)
        try await eventually { !a.busy }
        XCTAssertEqual(relay.attempts, attempts)
        relay.failed = true
        try await eventually { !b.connected && b.people.first?.status == nil }
        clock.advance(301)
        b.tick()
        XCTAssertNil(b.people.first?.status)
    }

    func testRollingBudgetAndPriorityReserve() {
        let clock = PeerClock()
        var state = OrbitPeerStorage()
        for _ in 0..<212 { XCTAssertTrue(state.reserve(at: clock.now, priority: false)) }
        XCTAssertFalse(state.reserve(at: clock.now, priority: false))
        for _ in 0..<8 { XCTAssertTrue(state.reserve(at: clock.now, priority: true)) }
        XCTAssertFalse(state.reserve(at: clock.now, priority: true))
        clock.advance(86_400)
        XCTAssertTrue(state.reserve(at: clock.now, priority: false))
        XCTAssertEqual(state.attempts.count, 1)
    }

    @MainActor func testPrivateVaultAndFreshRestartWaitForRenewal() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let vault = OrbitPeerVault(folder: root.appendingPathComponent("protected"))
        defer { try? fm.removeItem(at: root) }
        let clock = PeerClock(), relay = PeerTestRelay()
        let a = OrbitPeerCircle(relay: relay, now: { clock.now })
        let b = OrbitPeerCircle(relay: relay, vault: vault, now: { clock.now })
        b.start()
        XCTAssertFalse(fm.fileExists(atPath: vault.folder.path))
        try await pair(a, b)
        let record = try vault.load()
        XCTAssertEqual(record.people.count, 1)
        XCTAssertEqual(record.people.first?.alias, "Ada")
        let files = try fm.contentsOfDirectory(at: vault.folder, includingPropertiesForKeys: nil)
        let file = try XCTUnwrap(files.first)
        XCTAssertEqual(try fm.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int, 0o600)
        XCTAssertEqual(try fm.attributesOfItem(atPath: vault.folder.path)[.posixPermissions] as? Int, 0o700)
        b.sleep()
        a.observe(.study)
        a.share(true, with: a.people[0].id)
        try await eventually { !a.busy }
        let resumed = OrbitPeerCircle(relay: relay, vault: vault, now: { clock.now })
        resumed.start()
        try await eventually { resumed.connected }
        XCTAssertNil(resumed.people.first?.status)
        clock.advance(240)
        a.tick()
        try await eventually { resumed.people.first?.status == .study }
        resumed.reset()
        try await eventually { a.people.isEmpty }
        XCTAssertTrue(try vault.load().people.isEmpty)
        try fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        XCTAssertThrowsError(try vault.load())
        XCTAssertThrowsError(try vault.save(.init()))
    }

    @MainActor private func group(_ clock: PeerClock, relay: PeerTestRelay) async throws
        -> (OrbitPeerCircle, [OrbitPeerCircle]) {
        let source = OrbitPeerCircle(relay: relay, now: { clock.now })
        var friends = [OrbitPeerCircle]()
        for index in 1...3 {
            let target = OrbitPeerCircle(relay: relay, now: { clock.now })
            XCTAssertTrue(source.invite(alias: "Example \(index)"))
            XCTAssertTrue(target.join(try XCTUnwrap(source.offer?.ticket), alias: "Example"))
            try await eventually { source.offer?.check != nil }
            source.approve()
            try await eventually { target.connected && target.people.count == 1 && source.connected }
            source.share(true, with: source.people[index-1].id)
            friends.append(target)
        }
        source.observe(.study)
        try await eventually { friends.allSatisfy { $0.people.first?.status == .study } }
        return (source, friends)
    }

    @MainActor func testConfirmedOutageHoldsThreePeersAndRestoresOnlyLatest() async throws {
        try await recoverThreePeers(listenersFirst:nil)
    }

    @MainActor func testAllListenersPresentBeforeFirstPostStillNeedRenewal() async throws {
        try await recoverThreePeers(listenersFirst:true)
    }

    @MainActor func testAllListenersLateStayNeutralUntilRenewal() async throws {
        try await recoverThreePeers(listenersFirst:false)
    }

    @MainActor private func recoverThreePeers(listenersFirst:Bool?) async throws {
        let clock = PeerClock(), relay = PeerTestRelay()
        let (a, friends) = try await group(clock, relay: relay)
        let before = relay.attempts
        relay.failed = true
        try await eventually { !a.connected && friends.allSatisfy { !$0.connected } }
        // A brief flash of the previous study state would be a failure
        // even if the final label were correct.
        var seenStudy=false
        let observations=friends.map { peer in
            peer.$people.sink { people in
                if people.first?.status == .study {seenStudy=true}
            }
        }
        defer { observations.forEach { $0.cancel() } }
        if let listenersFirst {
            // This fixture has one sender with three subscribed topics and
            // three receivers with one each. Gate events, not wall time.
            relay.holdListener={ [weak relay] topics in
                guard let relay else {return false}
                if listenersFirst {return topics==3 && relay.subscriptions<3}
                return topics==1 && relay.attempts<before+3
            }
        }
        for minute in 1...60 {
            clock.advance(60)
            a.observe(minute.isMultiple(of: 2) ? .study : .rest)
            a.tick()
            await Task.yield()
        }
        a.observe(.clear)
        a.observe(.rest)
        XCTAssertEqual(relay.attempts, before)
        relay.failed = false
        try await eventually(seconds: 6) {
            a.connected && !a.busy && friends.allSatisfy { $0.connected } && relay.attempts == before + 3
        }
        // Each peer reconnects with independent jitter. Only receivers already
        // listening at publish time can show the first fresh announcement.
        let delivered = relay.packets.suffix(3).filter { relay.live.contains($0.message) }.count
        if let listenersFirst {XCTAssertEqual(delivered,listenersFirst ? 3:0)}
        XCTAssertEqual(friends.filter { $0.people.first?.status == .rest }.count, delivered)
        XCTAssertFalse(friends.contains { $0.people.first?.status == .study })
        clock.advance(239)
        a.tick()
        XCTAssertEqual(relay.attempts, before + 3)
        clock.advance(1)
        a.tick()
        // All listeners may already have received the original rest state.
        // Wait for the renewal itself before checking the exact attempt count.
        try await eventually {
            relay.attempts == before + 6 && !a.busy && friends.allSatisfy { $0.people.first?.status == .rest }
        }
        XCTAssertEqual(relay.attempts, before + 6)
        XCTAssertFalse(seenStudy)
    }

    @MainActor func testOfflinePauseAndShareOffClearBeforeLeaseExpires() async throws {
        let clock = PeerClock(), relay = PeerTestRelay()
        let (a, friends) = try await group(clock, relay: relay)
        let before = relay.attempts
        relay.failed = true
        try await eventually { !a.connected && friends.allSatisfy { !$0.connected } }
        clock.advance(15)
        a.share(false, with: a.people[0].id)
        a.observe(.clear)
        clock.advance(60)
        a.tick()
        XCTAssertEqual(relay.attempts, before)
        relay.failed = false
        try await eventually(seconds: 6) {
            a.connected && friends.allSatisfy { $0.connected && $0.people.first?.status == nil } &&
                relay.attempts == before + 3
        }
        a.observe(.rest)
        try await eventually { friends.dropFirst().allSatisfy { $0.people.first?.status == .rest } }
        XCTAssertNil(friends.first?.people.first?.status)
        XCTAssertEqual(relay.attempts, before + 5)
    }

    @MainActor func testPublishOnlyFailureUsesOneBackoffAcrossAllPeers() async throws {
        let clock = PeerClock(), relay = PeerTestRelay()
        let (a, friends) = try await group(clock, relay: relay)
        relay.publishOnlyFailure = true
        let before = relay.attempts
        a.observe(.rest)
        try await eventually { relay.attempts > before }
        for _ in 1...360 {
            clock.advance(10)
            a.tick()
            await Task.yield()
        }
        XCTAssertGreaterThan(relay.attempts - before, 1)
        XCTAssertLessThanOrEqual(relay.attempts - before, 18)
        XCTAssertTrue(a.connected)
        let delivered = relay.packets.count
        relay.publishOnlyFailure = false
        a.observe(.clear)
        clock.advance(46)
        a.tick()
        try await eventually { friends.allSatisfy { $0.people.first?.status == nil } && relay.packets.count == delivered + 3 }
    }


    @MainActor func testClearWaitsForRetryAfterButNeverOutlivesItsLease() async throws {
        let clock = PeerClock(), relay = PeerTestRelay()
        let a = OrbitPeerCircle(relay: relay, now: { clock.now })
        let b = OrbitPeerCircle(relay: relay, now: { clock.now })
        try await pair(a,b)
        a.share(true, with:a.people[0].id)
        for wait in [120.0, 301.0] {
            a.observe(.study)
            try await eventually { b.people.first?.status == .study }
            relay.limit = true
            a.observe(.clear)
            try await eventually { a.issue == .limited }
            relay.limit = false
            let attempts = relay.attempts
            clock.advance(119)
            a.tick()
            XCTAssertEqual(relay.attempts, attempts)
            clock.advance(wait - 119)
            a.tick()
            b.tick()
            try await eventually { b.people.first?.status == nil && !a.busy }
            XCTAssertEqual(relay.attempts, attempts + (wait < 300 ? 1 : 0))
        }
    }

}
