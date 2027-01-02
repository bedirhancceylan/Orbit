import AppKit
import XCTest
@testable import Desk

/// A test advances exactly one polling interval at a time. No player,
/// workspace notification, permission check, network or user data is used.
private final class MusicScript: @unchecked Sendable {
    typealias Reply = PersonalMusicEvents.Response
    struct Call {
        let source: PersonalMusicSource
        let command: PersonalMusicCommand
        let ask: Bool
    }
    private let lock = NSLock()
    private var reads = [Call]()
    private var actions = [Double]()
    private var images = [PlaybackIdentity]()
    private var delays = [Duration]()
    private var steps = 0
    let reply: @Sendable (Int, Call) -> Reply
    let onSeek: @Sendable (PlaybackIdentity, Double) -> Reply
    init(seek: @escaping @Sendable (PlaybackIdentity, Double) -> Reply = { _,_ in .failure(.seekRejected) },
         reply: @escaping @Sendable (Int, Call) -> Reply) {
        self.reply = reply
        onSeek = seek
    }
    var calls: [Call] { lock.withLock { reads } }
    var positions: [Double] { lock.withLock { actions } }
    var covers: [PlaybackIdentity] { lock.withLock { images } }
    var waits: [Duration] { lock.withLock { delays } }
    func step() { lock.withLock { steps += 1 } }
    private func wait(_ duration: Duration) async throws {
        lock.withLock { delays.append(duration) }
        while true {
            try Task.checkCancellation()
            if lock.withLock({ if steps == 0 { return false }; steps -= 1; return true }) { return }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
    @MainActor func session(_ tile: Tile, expiry: Duration = .seconds(8), patience: Duration = .seconds(45),
                            alarm: @escaping PersonalMusicSession.Alarm = PersonalMusicSession.alarm) -> PersonalMusicSession {
        PersonalMusicSession(tile: tile, seek: { [self] id, seconds in
            lock.withLock { actions.append(seconds) }
            return onSeek(id, seconds)
        }, artwork: { [self] item in
            lock.withLock { images.append(item.identity) }
            return CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }, expiry: expiry, patience: patience, delay: { [self] duration in try await wait(duration) }, alarm: alarm) { [self] source, command, ask in
            let call = Call(source: source, command: command, ask: ask)
            let number = lock.withLock { reads.append(call); return reads.count }
            return reply(number, call)
        }
    }
    static func track(_ key: String = "A", at elapsed: Double = 12, source: PersonalMusicSource = .apple,
                      sampled: Date = .now) -> Reply {
        .success(.init(source: source, title: key, artist: "Sample", playing: true, elapsed: elapsed,
                       duration: source == .apple ? 200 : 200_000, sampled: sampled, id: key))
    }
}

/// Holds every deadline of a session just before its moment until the test lets it pass.
private final class HeldAlarm: @unchecked Sendable {
    private let lock = NSLock()
    private var list = [ContinuousClock.Instant]()
    private var passed = 0
    var moments: [ContinuousClock.Instant] { lock.withLock { list } }
    func pass() { lock.withLock { passed = list.count } }
    @Sendable func wait(_ moment: ContinuousClock.Instant) async throws {
        let turn = lock.withLock { list.append(moment); return list.count }
        while lock.withLock({ passed < turn }) { try await Task.sleep(for: .milliseconds(5)) }
    }
}

final class MusicRecoveryTests: XCTestCase {
    @MainActor private func until(file: StaticString = #filePath, line: UInt = #line,
                                  _ ready: @MainActor () -> Bool) async throws {
        let stop = ContinuousClock.now + .seconds(4)
        while !ready() && ContinuousClock.now < stop { try await Task.sleep(for: .milliseconds(5)) }
        guard !ready() else { return }
        XCTFail("This did not happen within four seconds", file: file, line: line)
        // What follows would read values that are not there and end the whole run.
        throw CancellationError()
    }

    @MainActor func testSingleMissKeepsLastConfirmedTrackControlsAndCover() async throws {
        let tile = Tile(PanelID.music.record())
        let script = MusicScript { n, _ in n == 2 ? .failure(.unavailable) : MusicScript.track(at: Double(n)) }
        let player = script.session(tile)
        let host = UUID(), second = UUID()
        player.display(host, visible: true)
        player.connect(.apple)
        player.display(second, visible: true)
        try await until { player.cover != nil && script.waits.count == 1 }
        let first = player.track, cover = player.cover
        player.display(second, visible: false)
        script.step()
        try await until { script.waits.count == 2 }
        XCTAssertEqual(player.track, first)
        XCTAssertTrue(player.cover === cover)
        XCTAssertNil(player.issue)
        XCTAssertFalse(player.pending)
        XCTAssertEqual(player.link, .playing)
        XCTAssertEqual(script.waits, [.seconds(3), .milliseconds(250)])
        script.step()
        try await until { player.track?.elapsed == 3 }
        XCTAssertTrue(player.cover === cover)
        XCTAssertEqual(script.covers.count, 1)
        XCTAssertEqual(script.calls.map(\.ask), [true, false, false])
        // A window that covers the card must not empty it.
        player.display(host, visible: false)
        XCTAssertTrue(player.cover === cover)
        XCTAssertEqual(player.track?.elapsed, 3)
        XCTAssertEqual(player.link, .reconnecting)
        XCTAssertEqual(player.shown?.playing, false)
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(script.calls.count, 3)
        player.display(host, visible: true)
        XCTAssertFalse(player.pending)
        try await until { player.track?.elapsed == 4 && player.link == .playing }
        XCTAssertTrue(player.cover === cover)
        player.disconnect()
        XCTAssertNil(player.cover); XCTAssertNil(player.track)
        XCTAssertEqual(player.link, .off)
    }

    /// The cause of "No response" while a song that streams was loading.
    @MainActor func testASongThatLoadsSlowlyIsNeverAnError() async throws {
        let tile = Tile(PanelID.music.record())
        let script = MusicScript { n, _ in n == 1 ? MusicScript.track(at: 199) : n < 9 ? .failure(n % 2 == 0 ? .stale : .unavailable) : MusicScript.track("B", at: 0) }
        let player = script.session(tile)
        player.display(UUID(), visible: true); player.connect(.apple)
        try await until { script.waits.count == 1 }
        for count in 2...8 {
            script.step()
            try await until { script.waits.count == count }
            XCTAssertNil(player.issue)
            XCTAssertNil(player.track); XCTAssertNil(player.cover)
            XCTAssertEqual(player.link, .changing)
        }
        XCTAssertNotNil(player.link.note)
        // Skipping on is possible before the player has named the song.
        player.send(.next)
        try await until { player.track?.title == "B" }
        XCTAssertEqual(script.calls.filter { $0.command == .next }.count, 1)
        XCTAssertEqual(player.link, .playing)
        player.disconnect()
    }

    @MainActor func testAnAnnouncementIsReadAtOnceAndDoesNotTouchTheControls() async throws {
        let tile = Tile(PanelID.music.record())
        let script = MusicScript { n, _ in n == 1 ? MusicScript.track() : MusicScript.track("B", at: 0) }
        let player = script.session(tile)
        player.nudge(.apple)
        XCTAssertTrue(script.calls.isEmpty)
        player.display(UUID(), visible: true); player.connect(.apple)
        try await until { script.waits.count == 1 }
        player.nudge(.spotify)
        XCTAssertEqual(script.calls.count, 1)
        player.nudge(.apple)
        XCTAssertFalse(player.pending)
        XCTAssertEqual(player.track?.title, "A")
        try await until { player.track?.title == "B" }
        XCTAssertEqual(script.calls.map(\.command), [.info, .info])
        XCTAssertEqual(script.calls.map(\.ask), [true, false])
        player.disconnect()
    }

    @MainActor func testAClosedPlayerIsNoticedAtOnceAndComesBack() async throws {
        let tile = Tile(PanelID.music.record())
        let script = MusicScript { n, _ in n == 2 || n == 3 ? .failure(n == 2 ? .inactive : .unavailable) : MusicScript.track() }
        let player = script.session(tile)
        player.display(UUID(), visible: true); player.connect(.apple)
        try await until { script.waits.count == 1 }
        player.closed(.apple)
        XCTAssertEqual(player.issue, .inactive)
        XCTAssertEqual(player.link, .closed)
        XCTAssertNil(player.track)
        try await until { script.waits.count == 2 }
        XCTAssertEqual(player.issue, .inactive)
        // It is open again, but its window is still being built.
        player.nudge(.apple)
        XCTAssertNil(player.issue)
        XCTAssertEqual(player.link, .connecting)
        try await until { script.waits.count == 3 }
        XCTAssertNil(player.issue)
        script.step()
        try await until { player.link == .playing }
        player.disconnect()
    }

    /// Half an hour at three seconds a look, with a bad answer now and then.
    @MainActor func testThirtyMinutesWithHiccupsNeverShowAnError() async throws {
        let tile = Tile(PanelID.music.record())
        let script = MusicScript { n, _ in
            // Up to four misses in a row, and a new song every 60 looks.
            n % 23 < 1 + (n / 23) % 5 && n > 1 ? .failure(n % 60 < 2 ? .stale : .unavailable) : MusicScript.track("Song \(n / 60)", at: Double(n % 60) * 3)
        }
        let player = script.session(tile)
        player.display(UUID(), visible: true); player.connect(.apple)
        var longest = 0, misses = 0
        for n in 1...600 {
            try await until { script.waits.count == n }
            if player.issue != nil { XCTFail("Look \(n) shows \(String(describing: player.issue))"); break }
            misses = script.waits.last == .seconds(3) && player.link == .playing ? 0 : misses + 1
            longest = max(longest, misses)
            XCTAssertTrue(player.track != nil || player.link == .changing, "Look \(n)")
            script.step()
        }
        XCTAssertGreaterThanOrEqual(longest, 4)
        XCTAssertTrue(script.calls.dropFirst().allSatisfy { $0.command == .info && !$0.ask })
        player.disconnect()
    }

    @MainActor func testDeadlineDespiteBlockedPollThenAutomaticRecovery() async throws {
        let tile = Tile(PanelID.music.record())
        let script = MusicScript { n, _ in
            if n == 1 { return MusicScript.track() }
            if n == 2 { return .failure(.unavailable) }
            if n == 3 { return MusicScript.track("Expired", sampled: .now.addingTimeInterval(-25)) }
            return MusicScript.track("B", at: 1)
        }
        let player = script.session(tile, expiry: .milliseconds(500), patience: .milliseconds(1100))
        player.display(UUID(), visible: true); player.connect(.apple)
        try await until { player.cover != nil && script.waits.count == 1 }
        script.step()
        try await until { script.waits.count == 2 }
        // First the song stands still and stays readable.
        try await until { player.link == .reconnecting }
        XCTAssertNil(player.issue)
        XCTAssertEqual(player.track?.title, "A"); XCTAssertNotNil(player.cover)
        XCTAssertEqual(player.track?.playing, true)
        let held = try XCTUnwrap(player.shown)
        XCTAssertFalse(held.playing)
        XCTAssertEqual(held.identity, player.track?.identity)
        XCTAssertEqual(held.fraction(at: .now), held.fraction(at: .now.addingTimeInterval(60)))
        // Only a long silence is a lost player.
        try await until { player.issue == .unavailable }
        XCTAssertEqual(player.link, .lost)
        XCTAssertNil(player.track); XCTAssertNil(player.cover); XCTAssertNil(player.shown)
        player.send(.play)
        XCTAssertFalse(player.pending)
        script.step()
        try await until { script.waits.count == 3 }
        XCTAssertNil(player.track)
        script.step()
        try await until { player.track?.title == "B" && player.cover != nil }
        XCTAssertEqual(player.track?.elapsed, 1)
        XCTAssertNil(player.issue)
        XCTAssertEqual(script.calls.map(\.command), Array(repeating: .info, count: 4))
        player.disconnect()
    }

    /// Eight and forty-five seconds after the last answer, and nothing earlier.
    @MainActor func testBothLimitsOfASilentPlayerAreKeptExactly() async throws {
        // The session holds its card weakly, so the test has to keep it.
        let tile = Tile(PanelID.music.record())
        let script = MusicScript { _, _ in MusicScript.track() }, alarm = HeldAlarm()
        let player = script.session(tile, alarm: alarm.wait)
        func apart(_ a: ContinuousClock.Instant, _ b: ContinuousClock.Instant) -> Double {
            let gap = a.duration(to: b).components
            return Double(gap.seconds) + Double(gap.attoseconds) / 1e18
        }
        let asked = ContinuousClock.now
        player.display(UUID(), visible: true); player.connect(.apple)
        try await until { script.waits.count == 1 && alarm.moments.count == 1 }
        let spent = apart(asked, .now), first = alarm.moments[0]
        XCTAssertEqual(apart(asked, first), 8 + spent / 2, accuracy: spent / 2 + 0.01)
        XCTAssertEqual(player.link, .playing, "Just before the first limit")
        XCTAssertEqual(player.shown?.playing, true)
        // An answer in the last moment moves both limits. The old one no longer counts.
        script.step()
        try await until { script.waits.count == 2 && alarm.moments.count == 2 }
        XCTAssertGreaterThan(alarm.moments[1], first)
        XCTAssertEqual(player.link, .playing)
        alarm.pass()
        try await until { player.link == .reconnecting && alarm.moments.count == 3 }
        XCTAssertEqual(player.shown?.playing, false)
        XCTAssertNotNil(player.track)
        XCTAssertNil(player.issue, "Just before the second limit")
        XCTAssertEqual(apart(alarm.moments[1], alarm.moments[2]), 37, accuracy: 0.2)
        alarm.pass()
        try await until { player.issue == .unavailable }
        XCTAssertEqual(player.link, .lost)
        XCTAssertNil(player.track)
        XCTAssertEqual(script.calls.map(\.command), [.info, .info], "A limit never asks the player again")
        withExtendedLifetime(tile) { player.disconnect() }
    }

    @MainActor func testLateFinalIdentityCheckDoesNotResetTheEntireFreshnessBudget() async throws {
        let tile = Tile(PanelID.music.record())
        let script = MusicScript { _, _ in MusicScript.track(sampled: .now.addingTimeInterval(-7)) }
        let player = script.session(tile)
        player.display(UUID(), visible: true); player.connect(.apple)
        try await until { player.track != nil }
        XCTAssertEqual(player.link, .playing)
        try await until { player.link == .reconnecting }
        XCTAssertNotNil(player.track)
        XCTAssertNil(player.issue)
        XCTAssertEqual(script.calls.count, 1)
        player.disconnect()
    }

    @MainActor func testColdStartBackoffAndNoAutomaticConsentPrompt() async throws {
        let tile = Tile(PanelID.music.record())
        let script = MusicScript { n, _ in n < 7 ? .failure(.unavailable) : MusicScript.track() }
        let player = script.session(tile)
        player.display(UUID(), visible: true); player.connect(.apple)
        for count in 1...6 {
            try await until { script.waits.count == count }
            XCTAssertEqual(player.issue, count < 5 ? nil : .unavailable)
            XCTAssertEqual(player.link, count < 5 ? .connecting : .lost)
            script.step()
        }
        try await until { player.track != nil }
        XCTAssertNil(player.issue)
        XCTAssertEqual(Array(script.waits.prefix(6)),
                       [.milliseconds(250), .milliseconds(750), .milliseconds(1500), .seconds(3), .seconds(6), .seconds(6)])
        XCTAssertEqual(script.calls.filter(\.ask).count, 1)
        player.disconnect()
    }

    @MainActor func testDeniedAccessAndClosedPlayerClearImmediately() async throws {
        for failure in [PersonalMusicIssue.denied, .needsPermission, .inactive] {
            let tile = Tile(PanelID.music.record())
            let script = MusicScript { n, _ in n == 2 ? .failure(failure) : MusicScript.track() }
            let player = script.session(tile)
            player.display(UUID(), visible: true); player.connect(.apple)
            try await until { player.cover != nil && script.waits.count == 1 }
            script.step()
            try await until { player.issue == failure }
            XCTAssertNil(player.track); XCTAssertNil(player.cover)
            player.send(.next)
            XCTAssertFalse(player.pending)
            if failure == .inactive {
                try await until { script.waits.count == 2 }
                XCTAssertEqual(script.waits.last, .seconds(8))
                script.step()
            } else {
                XCTAssertEqual(script.waits.count, 1)
                player.send(.info)
            }
            try await until { player.track != nil }
            XCTAssertEqual(script.calls.count, 3)
            XCTAssertEqual(script.calls.last?.ask, failure != .inactive)
            player.disconnect()
        }
    }

    @MainActor func testCommandsAndSeekAreNeverReplayedAfterTimeout() async throws {
        let tile = Tile(PanelID.music.record())
        let script = MusicScript(seek: { _, _ in .failure(.unavailable) }) { n, call in
            if call.command != .info { return .failure(.unavailable) }
            return MusicScript.track(n >= 5 ? "B" : "A", at: n == 8 ? 50 : 1)
        }
        let player = script.session(tile)
        player.display(UUID(), visible: true); player.connect(.apple)
        try await until { script.waits.count == 1 && player.cover != nil }
        let old = try XCTUnwrap(player.track?.identity)
        for (i, command) in [PersonalMusicCommand.play, .next, .back].enumerated() {
            player.send(command)
            player.send(command)
            try await until { script.waits.count == 2 + 2*i }
            if command == .play {
                XCTAssertEqual(player.track?.identity, old)
                XCTAssertNotNil(player.cover)
            } else {
                XCTAssertNil(player.track)
                XCTAssertNil(player.cover)
            }
            script.step()
            try await until { script.waits.count == 3 + 2*i && player.track != nil }
            XCTAssertFalse(player.pending)
        }
        XCTAssertEqual(script.calls.map(\.command), [.info, .play, .info, .next, .info, .back, .info])
        player.seek(0.25, identity: old)
        XCTAssertFalse(player.pending)
        let id = try XCTUnwrap(player.track?.identity)
        player.seek(0.25, identity: id)
        player.seek(0.25, identity: id)
        try await until { script.waits.count == 8 }
        script.step()
        try await until { player.track?.elapsed == 50 }
        XCTAssertEqual(script.positions, [50])
        XCTAssertEqual(script.calls.last?.command, .info)
        XCTAssertFalse(player.seekRejected)
        player.disconnect()
    }

    @MainActor func testDelayedSeekVerificationRestartsTheTapeAndAllowsAnotherSeek() async throws {
        let tile = Tile(PanelID.music.record())
        // The command still reports the old position. Only the next read
        // sees the requested 42 seconds plus three seconds of playback.
        let script = MusicScript(seek: { _, _ in MusicScript.track(at: 82) }) { n, _ in
            if n == 1 { return MusicScript.track(at: 82) }
            return MusicScript.track(at: 45, sampled: Date().addingTimeInterval(3))
        }
        let player = script.session(tile)
        defer { player.disconnect() }
        player.display(UUID(), visible: true); player.connect(.apple)
        try await until { script.waits.count == 1 }
        var tape = TapeTransport()
        @MainActor func readTape() throws -> Date {
            let track = try XCTUnwrap(player.shown)
            tape.observe(track, pending: player.pending, rejected: player.seekRejected, verifiedSeek: player.verifiedSeek,
                         visible: true, reduced: false, at: track.sampled)
            return track.sampled
        }
        let start = try readTape()
        let id = try XCTUnwrap(tape.track?.identity)
        tape.input(.press(82/200), identity: id, at: start)
        tape.input(.drag(42/200), identity: id, at: start)
        let first = try XCTUnwrap(tape.input(.release(42/200), identity: id, at: start))
        player.seek(first.fraction, identity: first.identity)
        try await until { script.waits.count == 2 }
        let reply = try readTape()
        XCTAssertFalse(player.pending)
        XCTAssertNil(player.verifiedSeek)
        XCTAssertEqual(tape.awaiting, 42)
        XCTAssertEqual(tape.frame.seconds, 42)
        XCTAssertNil(tape.input(.skip(5), identity: id, at: reply))

        script.step()
        try await until { script.waits.count == 3 }
        let verified = try readTape()
        XCTAssertEqual(player.verifiedSeek, 42)
        XCTAssertFalse(player.seekRejected)
        XCTAssertNil(tape.awaiting)
        XCTAssertTrue(tape.needsFrames)
        let later = verified.addingTimeInterval(1)
        tape.step(at: later)
        XCTAssertEqual(try XCTUnwrap(tape.frame.seconds), 46, accuracy: 0.001)
        let second = try XCTUnwrap(tape.input(.skip(5), identity: id, at: later))
        player.seek(second.fraction, identity: second.identity)
        XCTAssertNil(player.verifiedSeek)
        try await until { script.waits.count == 4 }
        XCTAssertEqual(script.positions, [42, 51])

        // The player stayed at 45 instead of taking the second jump.
        script.step()
        try await until { script.waits.count == 5 }
        _ = try readTape()
        XCTAssertTrue(player.seekRejected)
        XCTAssertNil(player.verifiedSeek)
        XCTAssertNil(tape.awaiting)
        XCTAssertEqual(tape.frame.seconds, 45)
        XCTAssertEqual(script.positions, [42, 51])
    }

    @MainActor func testConfirmedTrackChangeClearsOldPositionBeforeNewRead() async throws {
        let tile = Tile(PanelID.music.record())
        let script = MusicScript { n, _ in
            switch n {
            case 1: return MusicScript.track(at: 195)
            case 2: return .failure(.stale)
            default: return MusicScript.track("B", at: 0)
            }
        }
        let player = script.session(tile)
        player.display(UUID(), visible: true); player.connect(.apple)
        try await until { script.waits.count == 1 && player.cover != nil }
        script.step()
        try await until { script.waits.count == 2 }
        XCTAssertNil(player.track); XCTAssertNil(player.cover)
        script.step()
        try await until { player.track?.title == "B" && player.cover != nil }
        XCTAssertEqual(player.track?.elapsed, 0)
        XCTAssertEqual(script.covers.map(\.id), ["A", "B"])
        player.disconnect()
    }

    @MainActor func testSleepLockHiddenAndRestoreDoNotReuseStalePlayback() async throws {
        let tile = Tile(PanelID.music.record())
        let host = UUID()
        let script = MusicScript { n, _ in MusicScript.track("Sample \(n)") }
        let player = script.session(tile)
        player.display(host, visible: true); player.connect(.apple)
        try await until { player.cover != nil }
        player.interrupt(.sleep, paused: true)
        player.interrupt(.display, paused: true)
        XCTAssertEqual(player.track?.title, "Sample 1")
        XCTAssertEqual(player.link, .reconnecting)
        // Someone else may be at the Mac now.
        player.interrupt(.session, paused: true)
        XCTAssertNil(player.track); XCTAssertNil(player.cover)
        player.interrupt(.display, paused: false)
        player.interrupt(.sleep, paused: false)
        player.display(host, visible: true)
        player.send(.info)
        XCTAssertFalse(player.pending)
        player.interrupt(.session, paused: false)
        player.interrupt(.session, paused: false)
        try await until { player.track?.title == "Sample 2" }
        XCTAssertEqual(script.calls.map(\.ask), [true, false])
        player.interrupt(.sleep, paused: true)
        player.display(host, visible: false)
        player.interrupt(.sleep, paused: false)
        XCTAssertFalse(player.pending)
        XCTAssertEqual(script.calls.count, 2)
        XCTAssertEqual(player.link, .reconnecting)
        player.disconnect()
        XCTAssertNil(player.track)
    }

    @MainActor func testLateResultsCannotResurrectAnotherPlayerOrDisconnectedSession() async throws {
        let tile = Tile(PanelID.music.record())
        let release = DispatchSemaphore(value: 0)
        let finished = expectation(description: "stale read returned")
        let script = MusicScript { _, call in
            if call.source == .apple {
                _ = release.wait(timeout: .now() + 3)
                finished.fulfill()
                return MusicScript.track("Late")
            }
            return MusicScript.track("Current", at: 43, source: .spotify)
        }
        let player = script.session(tile)
        player.display(UUID(), visible: true); player.connect(.apple)
        try await until { script.calls.count == 1 }
        player.connect(.spotify, covers: false)
        try await until { player.track?.title == "Current" }
        release.signal()
        await fulfillment(of: [finished], timeout: 3)
        for _ in 0..<3 { await Task.yield() }
        XCTAssertEqual(player.track?.identity.source, .spotify)
        XCTAssertEqual(player.track?.elapsed, 43)
        XCTAssertNil(player.cover)
        player.disconnect()
        script.step()
        try await Task.sleep(for: .milliseconds(15))
        XCTAssertNil(player.track); XCTAssertNil(player.issue)
        XCTAssertEqual(script.calls.count, 2)
        XCTAssertTrue(tile.options.isEmpty)
    }
}
