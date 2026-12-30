import XCTest
@testable import Desk

/// Drives the actual WebSocket decoder with local text and binary events.
/// The service clock has a different epoch from both simulated device clocks.
@MainActor private final class PeerEventStream: OrbitPeerRelay {
    var now = Date(timeIntervalSince1970: 1_700_000_000)
    var second: Int64 = 1_800_000_010
    var omitTimes = false
    var openOverride: String?
    var broken = Set<Int>()
    private var links: [([String], Receiver)] = []
    private var listening = Set<Int>()
    private var cache: [(Packet, String?)] = []
    var attempts: Int { links.count }
    var sent: Int { cache.count }
    var stamp: UInt64 { UInt64(now.timeIntervalSince1970 * 1000) }

    func publish(_ packet: Packet) async throws {
        let time = omitTimes ? nil : String(second)
        cache.append((packet, time))
        for link in listening where links[link].0.contains(packet.topic) {
            send(packet, time: time, on: link)
        }
    }

    func listen(topics: [String], receive: @escaping Receiver) async throws {
        let index = links.count
        links.append((topics, receive))
        listening.insert(index)
        defer { listening.remove(index) }
        open(on: index, time: omitTimes ? nil : (openOverride ?? String(second)))
        for (packet, time) in cache where topics.contains(packet.topic) {
            send(packet, time: time, on: index)
        }
        while !Task.isCancelled {
            if broken.contains(index) { throw OrbitPeerRelayError.disconnected }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    func open(on link: Int, time: String?) {
        let fields = time.map { #","time":\#($0)"# } ?? ""
        let raw = #"{"id":"test","event":"open","topic":"\#(links[link].0.joined(separator: ","))"\#(fields)}"#
        deliver(.string(raw), on: link)
    }

    func send(_ packet: Packet, time: String?, on link: Int = 0) {
        let fields = time.map { #","time":\#($0)"# } ?? ""
        let raw = #"{"event":"message","topic":"\#(packet.topic)","message":"\#(packet.message)"\#(fields)}"#
        deliver(.data(Data(raw.utf8)), on: link)
    }

    private func deliver(_ raw: URLSessionWebSocketTask.Message, on link: Int) {
        let (topics, receive) = links[link]
        guard let event = OrbitPeerHTTPS.parse(raw, topics: topics) else {
            XCTFail("Unexpected rejection of a synthetic event")
            return
        }
        receive(event)
    }
}

@MainActor final class PeerReceptionTests: XCTestCase {
    private typealias Wire = OrbitPeerWire
    private typealias Stream = PeerEventStream

    private func wait(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<500 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("No local transition", file: file, line: line)
        throw Wire.Failure.unavailable
    }

    private func make(_ stream: Stream, issuer: Bool = true) throws -> (OrbitPeerCircle, OrbitPeerRecord, OrbitPeerVault) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let vault = OrbitPeerVault(folder: folder)
        let record = OrbitPeerRecord(id: UUID(), alias: "Test", key: Data(repeating: 9, count: 32), issuer: issuer)
        try vault.save(.init(people: [record]))
        let circle = OrbitPeerCircle(relay: stream, vault: vault, now: { stream.now })
        circle.start()
        return (circle, record, vault)
    }

    func testStudyAndBreakUseOnlyThisServiceOpenAtSevenDeviceOffsets() async throws {
        for skew in [-30, -15, -1, 0, 1, 15, 30] {
            let stream = Stream()
            let (circle, who, vault) = try make(stream)
            try await wait { circle.connected }
            let label = "sender offset \(skew)"
            let channel = who.incoming
            func send(_ kind: Wire.Kind, _ seconds: Int64, _ link: Int) throws {
                stream.now += 1
                let ms = UInt64(Int64(stream.stamp) + Int64(skew) * 1000)
                let packet = try channel.seal(kind, milliseconds: ms)
                stream.send(packet, time: String(stream.second + seconds), on: link)
            }
            for link in 0...1 {
                if link == 1 {
                    circle.sleep()
                    XCTAssertNil(circle.people.first?.status)
                    stream.second += 100
                    circle.observe(.clear)
                    try await wait { circle.connected }
                    // A delayed removal from the discarded socket is inert.
                    try send(.remove, 2, 0)
                    XCTAssertEqual(circle.people.count, 1)
                }
                try send(.rest, -1, link)
                XCTAssertNil(circle.people.first?.status, label)
                try send(.study, 0, link)
                XCTAssertNil(circle.people.first?.status, label)
                try send(.study, 1, link)
                XCTAssertEqual(circle.people.first?.status, .study, label)
                try send(.rest, 1, link)
                XCTAssertEqual(circle.people.first?.status, .rest, label)
                try send(.clear, -1, link)
                XCTAssertNil(circle.people.first?.status, label)
                try send(.study, 2, link)
                XCTAssertEqual(circle.people.first?.status, .study, label)
            }
            circle.sleep()
            let resumed = OrbitPeerCircle(relay: stream, vault: vault, now: { stream.now })
            resumed.start()
            try await wait { resumed.connected }
            XCTAssertNil(resumed.people.first?.status)
            try send(.rest, -1, 2)
            XCTAssertNil(resumed.people.first?.status, label)
            try send(.study, 0, 2)
            XCTAssertNil(resumed.people.first?.status, label)
            try send(.study, 1, 2)
            XCTAssertEqual(resumed.people.first?.status, .study, label)
            XCTAssertEqual(stream.attempts, 3)
            XCTAssertEqual(stream.sent, 0)
            resumed.sleep()
        }
    }

    func testInvalidClocksNeverBecomeCurrentAndCannotBlockCleanup() async throws {
        let stream = Stream()
        let (circle, who, _) = try make(stream)
        try await wait { circle.connected }
        let invalid: [String?] = [nil, "null", "false", "[]", "{}", "-1", "0", "1800000012.5",
                                  #""1800000012""#, "1800000012000", "9223372036854775808",
                                  #"1800000012,"time":1800000011"#, #"1800000012,"t\u0069me":1800000013"#]
        for (index, raw) in invalid.enumerated() {
            let base = stream.stamp + UInt64(index * 4)
            let unknown = try who.incoming.seal(.rest, milliseconds: base)
            stream.send(unknown, time: raw)
            XCTAssertNil(circle.people.first?.status, "case \(index)")
            circle.tick()
            stream.send(unknown, time: "1800000014")
            XCTAssertNil(circle.people.first?.status, "duplicate \(index)")
            let fresh = try who.incoming.seal(.study, milliseconds: base + 1)
            stream.send(fresh, time: "1800000011")
            XCTAssertEqual(circle.people.first?.status, .study)
            stream.send(unknown, time: raw)
            XCTAssertEqual(circle.people.first?.status, .study)
            stream.send(try who.incoming.seal(.clear, milliseconds: base + 2), time: raw)
            XCTAssertNil(circle.people.first?.status)
            stream.send(fresh, time: "1800000020")
            XCTAssertNil(circle.people.first?.status)
            stream.send(try who.incoming.seal(.study, milliseconds: base + 3), time: "1800000011")
            XCTAssertEqual(circle.people.first?.status, .study)
        }
        stream.send(try who.incoming.seal(.remove, milliseconds: stream.stamp + 1000), time: nil)
        XCTAssertTrue(circle.people.isEmpty)
        XCTAssertEqual(circle.issue, .removed)
        XCTAssertEqual(stream.sent, 0)
    }

    func testClockRegressionAndSignedOrderAndLease() async throws {
        let stream = Stream()
        let (circle, who, _) = try make(stream)
        try await wait { circle.connected }
        let base = stream.stamp
        func deliver(_ kind: Wire.Kind, _ ms: UInt64, _ second: Int64) throws {
            stream.send(try who.incoming.seal(kind, milliseconds: ms), time: String(stream.second + second))
        }
        try deliver(.study, base - 300_000, 1)
        try deliver(.study, base + 30_001, 2)
        XCTAssertNil(circle.people.first?.status)
        try deliver(.study, base, 5)
        try deliver(.clear, base - 1, 6)
        try deliver(.remove, base - 2, 7)
        try deliver(.rest, base - 3, -1)
        XCTAssertEqual(circle.people.first?.status, .study)
        try deliver(.rest, base + 1, 4)
        XCTAssertNil(circle.people.first?.status)
        try deliver(.study, base, 6)
        XCTAssertNil(circle.people.first?.status)
        try deliver(.study, base + 2, 6)
        XCTAssertEqual(circle.people.first?.status, .study)
        stream.now += 301
        circle.tick()
        XCTAssertNil(circle.people.first?.status)
        try deliver(.study, base + 2, 307)
        XCTAssertNil(circle.people.first?.status)
        circle.sleep()
    }

    func testDuplicateOrMissingOpenStaysNeutralUntilANewSocket() async throws {
        let stream = Stream()
        stream.omitTimes = true
        let (circle, who, _) = try make(stream)
        try await wait { circle.connected }
        let base = stream.stamp
        stream.send(try who.incoming.seal(.study, milliseconds: base), time: "1800000011")
        XCTAssertNil(circle.people.first?.status)
        stream.open(on: 0, time: "1800000010")
        try await wait { circle.connected }
        stream.send(try who.incoming.seal(.rest, milliseconds: base + 1), time: "1800000012")
        XCTAssertNil(circle.people.first?.status)
        stream.omitTimes = false
        stream.broken.insert(0)
        try await wait { !circle.connected }
        stream.open(on: 0, time: "1800000010")
        try await wait { stream.attempts == 2 && circle.connected }
        stream.send(try who.incoming.seal(.study, milliseconds: base + 2), time: "1800000011", on: 1)
        XCTAssertEqual(circle.people.first?.status, .study)
        stream.send(try who.incoming.seal(.remove, milliseconds: base + 3), time: nil, on: 0)
        XCTAssertEqual(circle.people.first?.status, .study)
        stream.open(on: 0, time: nil)
        XCTAssertEqual(circle.people.first?.status, .study)
        XCTAssertEqual(stream.sent, 0)
        circle.sleep()
    }

    func testListenerOrderSameSecondAndSingleOrdinaryRenewal() async throws {
        for order in ["receiver first", "same second", "sender first", "stopped"] {
            let stream = Stream()
            let (sender, who, _) = try make(stream)
            try await wait { sender.connected }
            let early = order == "receiver first" || order == "same second"
            var reader: OrbitPeerCircle?
            if early {
                reader = try make(stream, issuer: false).0
                try await wait { reader?.connected == true }
                if order == "receiver first" { stream.second += 1 }
            }
            sender.share(true, with: who.id)
            sender.observe(.study)
            try await wait { stream.sent == 1 }
            if !early {
                stream.second += 1
                stream.now += 1
                reader = try make(stream, issuer: false).0
                try await wait { reader?.connected == true }
            }
            let receiver = try XCTUnwrap(reader)
            XCTAssertEqual(receiver.people.first?.status, order == "receiver first" ? .study : nil, order)
            if order == "stopped" {
                sender.observe(.clear)
                try await wait { stream.sent == 2 }
            }
            let advance = early ? 239 : 238
            stream.now += Double(advance)
            stream.second += Int64(advance)
            sender.tick()
            receiver.tick()
            XCTAssertEqual(stream.sent, order == "stopped" ? 2 : 1)
            if order != "receiver first" { XCTAssertNil(receiver.people.first?.status) }
            stream.now += 1
            stream.second += 1
            sender.tick()
            try await wait { stream.sent == 2 }
            XCTAssertEqual(receiver.people.first?.status, order == "stopped" ? nil : .study, order)
            XCTAssertEqual(stream.attempts, 2)
            XCTAssertEqual(stream.sent, 2)
            await sender.finish()
            await receiver.finish()
        }
    }

    func testInvitationApprovalDeclineAndUnpairWithoutServiceSeconds() async throws {
        for accept in [true, false] {
            let stream = Stream()
            stream.omitTimes = true
            let a = OrbitPeerCircle(relay: stream, now: { stream.now })
            let b = OrbitPeerCircle(relay: stream, now: { stream.now })
            XCTAssertTrue(a.invite(alias: "One"))
            XCTAssertTrue(b.join(try XCTUnwrap(a.offer?.ticket), alias: "Two"))
            try await wait { a.offer?.check != nil }
            XCTAssertEqual(a.offer?.check, b.offer?.check)
            if accept {
                a.approve()
                try await wait { a.people.count == 1 && b.people.count == 1 }
                let id = try XCTUnwrap(a.people.first?.id)
                a.share(true, with: id)
                a.observe(.study)
                try await wait { stream.sent == 3 }
                XCTAssertNil(b.people.first?.status)
                a.remove(id)
                try await wait { b.people.isEmpty }
                XCTAssertEqual(b.issue, .removed)
            } else {
                a.cancel()
                try await wait { b.offer == nil }
                XCTAssertEqual(b.issue, .declined)
                XCTAssertTrue(a.people.isEmpty && b.people.isEmpty)
            }
            await a.finish()
            await b.finish()
        }
    }

    func testIgnoredEventsCannotSwitchTopicsOrCreatePackets() {
        let topic = "or1_" + String(repeating: "X", count: 32)
        let text = String(repeating: "A", count: 92)
        for raw in [
            #"{"event":"message","topic":"other","message":"\#(text)","time":1800000020}"#,
            #"{"event":"keepalive","topic":"\#(topic)","time":1800000020}"#,
            #"{"event":"message","topic":"\#(topic)","message":"short","time":1800000020}"#,
            "invalid"
        ] {
            XCTAssertNil(OrbitPeerHTTPS.parse(.string(raw), topics: [topic]))
        }
    }

    func testDisconnectInterleavingAtSevenOffsetsKeepsConsentAndDropsTheOldSocket() async throws {
        var fixtures: [(Stream, OrbitPeerCircle, OrbitPeerRecord, Int)] = []
        for skew in [-30, -15, -1, 0, 1, 15, 30] {
            let stream = Stream()
            let (circle, who, _) = try make(stream)
            circle.share(true, with: who.id)
            fixtures.append((stream, circle, who, skew))
        }
        try await wait { fixtures.allSatisfy { $0.1.connected } }
        for (stream, circle, who, skew) in fixtures {
            let ms = UInt64(Int64(stream.stamp) + Int64(skew) * 1000)
            stream.send(try who.incoming.seal(.study, milliseconds: ms), time: "1800000011")
            XCTAssertEqual(circle.people.first?.status, .study)
            stream.broken.insert(0)
            stream.second += 60
            stream.now += 60
        }
        try await wait { fixtures.allSatisfy { !$0.1.connected } }
        for (stream, circle, who, _) in fixtures {
            XCTAssertNil(circle.people.first?.status)
            XCTAssertEqual(circle.allowed, 1)
            stream.send(try who.incoming.seal(.remove, milliseconds: stream.stamp), time: nil)
            XCTAssertEqual(circle.people.count, 1)
        }
        try await wait { fixtures.allSatisfy { $0.1.connected } }
        for (stream, circle, who, skew) in fixtures {
            func send(_ kind: Wire.Kind, _ time: String?, on link: Int = 1) throws {
                stream.now += 1
                let ms = UInt64(Int64(stream.stamp) + Int64(skew) * 1000)
                stream.send(try who.incoming.seal(kind, milliseconds: ms), time: time, on: link)
            }
            try send(.rest, "1800000069")
            XCTAssertNil(circle.people.first?.status)
            try send(.study, "1800000070")
            XCTAssertNil(circle.people.first?.status)
            try send(.study, nil)
            XCTAssertNil(circle.people.first?.status)
            try send(.study, "1800000071")
            XCTAssertEqual(circle.people.first?.status, .study)
            try send(.clear, nil, on: 0)
            XCTAssertEqual(circle.people.first?.status, .study)
            try send(.clear, nil)
            XCTAssertNil(circle.people.first?.status)
            XCTAssertEqual(circle.allowed, 1)
            XCTAssertEqual(stream.attempts, 2)
            XCTAssertEqual(stream.sent, 0)
            circle.sleep()
        }
    }

    func testMalformedOpenSuppressesActivityButAllowsRemoval() async throws {
        for malformed in ["false", "null", "-1", "1800000010.5", #"1800000010,"time":1800000009"#] {
            let stream = Stream()
            stream.openOverride = malformed
            let (circle, who, _) = try make(stream)
            try await wait { circle.connected }
            stream.send(try who.incoming.seal(.study, milliseconds: stream.stamp), time: "1800000011")
            XCTAssertNil(circle.people.first?.status)
            stream.send(try who.incoming.seal(.remove, milliseconds: stream.stamp + 1), time: "1800000009")
            XCTAssertTrue(circle.people.isEmpty)
            XCTAssertEqual(circle.issue, .removed)
            XCTAssertEqual(stream.attempts, 1)
        }
    }

    func testChangedTopicListClearsVisibleActivityUntilAnotherValidArrival() async throws {
        let stream = Stream()
        let (circle, who, _) = try make(stream)
        try await wait { circle.connected }
        let packet = try who.incoming.seal(.study, milliseconds: stream.stamp)
        stream.send(packet, time: "1800000011")
        XCTAssertEqual(circle.people.first?.status, .study)
        stream.second += 2
        XCTAssertTrue(circle.invite(alias: "Other"))
        XCTAssertNil(circle.people.first?.status)
        try await wait { stream.attempts == 2 && circle.connected }
        stream.send(packet, time: "1800000013", on: 1)
        XCTAssertNil(circle.people.first?.status)
        stream.send(try who.incoming.seal(.rest, milliseconds: stream.stamp + 1), time: "1800000013", on: 1)
        XCTAssertEqual(circle.people.first?.status, .rest)
        circle.sleep()
    }
}
