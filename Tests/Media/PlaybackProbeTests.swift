import AppKit
import XCTest
@testable import Desk

/// Descriptors are constructed locally. No Apple Events leave the test process.
final class PlaybackProbeTests: XCTestCase {
    typealias Events = PersonalMusicEvents
    private let first = PlaybackInstance(pid: 8, launchDate: Date(timeIntervalSince1970: 50))
    private let second = PlaybackInstance(pid: 8, launchDate: Date(timeIntervalSince1970: 51))
    private let date = Date(timeIntervalSince1970: 10_000)
    private let image = "https://i.scdn.co/image/" + String(repeating: "ab", count: 20)

    private final class Fields {
        var count = 0
        var identifier: String? = "id-1"
        var title: String? = "Sample"
        var artist = "Artist"
        var duration: Double? = 200_000
        var image: String?
        var position: Double? = 17
        var playing = true
        var stopped = false
        var failure: [String: PersonalMusicIssue] = [:]
        var onRead: ((Int) -> Void)?
        func read(_ key: StaticString, track: Bool) throws -> Events.Descriptor? {
            let name = key.description
            count += 1
            onRead?(count)
            if let failure = failure[name] { throw failure }
            XCTAssertEqual(track, !["pPlS", "pPos"].contains(name))
            switch name {
            case "pPlS": return .init(enumCode: Events.code(stopped ? "kPSS" : playing ? "kPSP" : "kPSp"))
            case "pPos": return position.map { .init(double: $0) }
            case "pPIS", "ID  ": return identifier.map { .init(string: $0) }
            case "pnam": return title.map { .init(string: $0) }
            case "pArt": return .init(string: artist)
            case "pAlb": return .init(string: "Album")
            case "pDur": return duration.map { .init(double: $0) }
            case "aUrl": return image.map { .init(string: $0) }
            default: XCTFail("Unknown field"); return nil
            }
        }
    }

    private func sample(_ values: Fields, _ previous: PersonalMusicTrack? = nil, offset: Double = 0,
                        process: PlaybackInstance? = nil, source: PersonalMusicSource = .spotify) throws -> PersonalMusicTrack {
        values.count = 0
        return try Events.sample(source, instance: process ?? first, previous: previous,
                                 now: { self.date.addingTimeInterval(offset) }, field: values.read)
    }

    func testStableMetadataCutoffAndLivePositionAcrossBothPlayers() throws {
        for player in PersonalMusicSource.allCases {
            let fields = Fields()
            fields.duration = player == .spotify ? 200_000 : 200
            fields.image = image
            let first = try sample(fields, source: player)
            XCTAssertEqual(fields.count, player == .spotify ? 10 : 9)
            XCTAssertEqual(first.duration, 200)
            fields.position = 28
            fields.playing = false
            fields.artist = "Updated"
            let second = try sample(fields, first, offset: 28, source: player)
            XCTAssertEqual(fields.count, 6)
            XCTAssertEqual(second.identity, first.identity)
            XCTAssertEqual(second.elapsed, 28)
            XCTAssertFalse(second.playing)
            XCTAssertEqual(second.artworkURL, first.artworkURL)
            let refresh = try sample(fields, second, offset: 30, source: player)
            XCTAssertEqual(refresh.artist, "Updated")
            XCTAssertEqual(fields.count, player == .spotify ? 10 : 9)
        }
    }

    func testMultilineTitleDoesNotCreateAFakeTrackTransition() throws {
        let fields = Fields()
        fields.title = " Sample\nname "
        let previous = try sample(fields)
        XCTAssertEqual(previous.title, "Sample name")
        XCTAssertEqual(try sample(fields, previous).identity, previous.identity)
        XCTAssertEqual(fields.count, 6)
        fields.failure["pPos"] = .unavailable
        XCTAssertThrowsError(try sample(fields, previous)) { XCTAssertEqual($0 as? PersonalMusicIssue, .unavailable) }
    }

    func testNewIDSameTitleRestartAndAnonymousStreamsNeverReuseMetadata() throws {
        let fields = Fields()
        fields.image = image
        let a = try sample(fields)
        fields.identifier = "id-2"
        fields.duration = nil
        fields.position = nil
        fields.image = nil
        fields.artist = "New artist"
        let b = try sample(fields, a)
        XCTAssertNotEqual(a.identity, b.identity)
        XCTAssertNil(b.duration)
        XCTAssertNil(b.elapsed)
        XCTAssertNil(b.artworkURL)
        XCTAssertEqual(b.artist, "New artist")
        fields.artist = "After restart"
        let c = try sample(fields, b, process: second)
        XCTAssertNotEqual(c.identity, b.identity)
        XCTAssertEqual(c.artist, "After restart")
        fields.identifier = nil
        let d = try sample(fields)
        fields.artist = "Radio"
        XCTAssertEqual(try sample(fields, d).artist, "Radio")
        XCTAssertEqual(fields.count, 10)
    }

    func testTransientFailureOrMissingPositionIsDistinctFromConfirmedChange() throws {
        let fields = Fields()
        let snapshot = try sample(fields)
        fields.failure["pPos"] = .unavailable
        XCTAssertThrowsError(try sample(fields, snapshot)) { XCTAssertEqual($0 as? PersonalMusicIssue, .unavailable) }
        fields.failure.removeAll()
        fields.position = nil
        XCTAssertThrowsError(try sample(fields, snapshot)) { XCTAssertEqual($0 as? PersonalMusicIssue, .unavailable) }
        fields.identifier = "id-2"
        fields.failure["pnam"] = .unavailable
        XCTAssertThrowsError(try sample(fields, snapshot)) { XCTAssertEqual($0 as? PersonalMusicIssue, .stale) }
        fields.failure = ["pArt": .denied]
        XCTAssertThrowsError(try sample(fields, snapshot)) { XCTAssertEqual($0 as? PersonalMusicIssue, .denied) }
        fields.failure = ["aUrl": .needsPermission]
        XCTAssertThrowsError(try sample(fields, snapshot)) { XCTAssertEqual($0 as? PersonalMusicIssue, .needsPermission) }
        fields.failure.removeAll()
        fields.identifier = nil
        fields.title = nil
        fields.playing = false
        XCTAssertThrowsError(try sample(fields, snapshot)) { XCTAssertEqual($0 as? PersonalMusicIssue, .unavailable) }
        fields.stopped = true
        let empty = try sample(fields, snapshot)
        XCTAssertTrue(empty.title.isEmpty)
        XCTAssertNil(empty.elapsed)
        XCTAssertNil(empty.artworkURL)
    }

    func testIdentityMustStillMatchAfterPositionRead() throws {
        let fields = Fields()
        let first = try sample(fields)
        fields.onRead = { [weak fields] count in if count == 5 { fields?.identifier = "different" } }
        XCTAssertThrowsError(try sample(fields, first)) { XCTAssertEqual($0 as? PersonalMusicIssue, .stale) }
        fields.identifier = "id-1"
        fields.onRead = { [weak fields] count in if count == 6 { fields?.title = "different" } }
        XCTAssertThrowsError(try sample(fields, first)) { XCTAssertEqual($0 as? PersonalMusicIssue, .stale) }
    }

    func testIncompleteMetadataRefreshDoesNotDropExistingCoverOrDuration() throws {
        let fields = Fields()
        fields.image = image
        let track = try sample(fields)
        fields.duration = nil
        fields.image = nil
        let refreshed = try sample(fields, track, offset: 31)
        XCTAssertEqual(refreshed.identity, track.identity)
        XCTAssertEqual(refreshed.duration, 200)
        XCTAssertEqual(refreshed.artworkURL, track.artworkURL)
        let cold = try sample(fields, offset: 32)
        XCTAssertNil(cold.duration)
        XCTAssertNil(cold.artworkURL)
    }

    func testDeadConnectionIsNotProofOfPlayerTermination() {
        for status: Int32 in [-609, -600, -1712] {
            XCTAssertEqual(Events.transportIssue(status, terminated: false), .unavailable)
            XCTAssertEqual(Events.transportIssue(status, terminated: true), .inactive)
        }
        XCTAssertEqual(Events.transportIssue(-1743, terminated: false), .denied)
        XCTAssertEqual(Events.transportIssue(-1744, terminated: false), .needsPermission)
    }
}
