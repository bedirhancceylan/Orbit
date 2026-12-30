import XCTest
@testable import Desk

/// No player and no network. Threads stand in for cards that ask together.
final class PlaybackReaderTests: XCTestCase {
    private func song(_ title: String, album: String = "Album", artist: String = "Artist", source: PersonalMusicSource = .apple,
                      url: URL? = nil, id: String = "1") -> PersonalMusicTrack {
        .init(source: source, title: title, artist: artist, playing: true, elapsed: 3, duration: 200, id: id, album: album, artworkURL: url)
    }
    private final class Count: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        @discardableResult func next() -> Int { lock.withLock { value += 1; return value } }
        var total: Int { lock.withLock { value } }
    }

    func testCardsOfOnePlayerShareOneReading() {
        let reader = PlaybackReader(), count = Count(), track = song("A")
        let began = PlaybackReader.Instant.now
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            let answer = reader.read(.apple, since: began - .milliseconds(20)) { _ in
                count.next()
                Thread.sleep(forTimeInterval: 0.05)
                return .success(track)
            }
            XCTAssertEqual(try? answer.get(), track)
        }
        XCTAssertEqual(count.total, 1)
        _ = reader.read(.spotify, since: began) { _ in count.next(); return .failure(.inactive) }
        XCTAssertEqual(count.total, 2)
        // A look that must be newer than this moment asks again.
        let next = reader.read(.apple, since: .now) { last in
            XCTAssertEqual(last, track)
            return .success(self.song("B"))
        }
        XCTAssertEqual(try? next.get().title, "B")
        // Failures are never handed to a later card.
        for _ in 0..<2 { _ = reader.read(.apple, since: .now) { _ in count.next(); return .failure(.unavailable) } }
        XCTAssertEqual(count.total, 4)
        _ = reader.read(.apple, since: began) { last in count.next(); XCTAssertEqual(last?.title, "B"); return .failure(.stale) }
        XCTAssertEqual(count.total, 5)
        _ = reader.read(.apple, since: .now) { last in XCTAssertNil(last); return .failure(.inactive) }
    }

    func testACommandAlwaysReachesThePlayer() {
        let reader = PlaybackReader(), count = Count()
        for title in ["A", "B", "C"] {
            let answer = reader.read(.spotify, since: nil) { _ in count.next(); return .success(self.song(title, source: .spotify)) }
            XCTAssertEqual(try? answer.get().title, title)
        }
        XCTAssertEqual(count.total, 3)
    }

    func testEveryProblemNamesItsReasonAndOneStep() {
        for issue in [PersonalMusicIssue.inactive, .needsPermission, .denied, .unavailable] {
            for source in PersonalMusicSource.allCases {
                XCTAssertFalse(issue.reason(source).isEmpty)
                XCTAssertFalse(issue.remedy(source).isEmpty)
            }
        }
        XCTAssertTrue(PersonalMusicIssue.unavailable.reason(.apple).contains("Music"))
        XCTAssertNil(PlaybackLink.playing.note)
        XCTAssertFalse(PlaybackLink.reconnecting.moving)
    }

    func testAHeldSongStandsStillAndKeepsItsIdentity() {
        let date = Date(timeIntervalSince1970: 5000)
        for source in PersonalMusicSource.allCases {
            let unit: Double = source == .spotify ? 1000 : 1
            let track = PersonalMusicTrack(source: source, title: "A", artist: "B", playing: true, elapsed: 195, duration: 200 * unit, sampled: date, id: "7", album: "C")
            let held = track.held(at: date + 3)
            XCTAssertEqual(held.identity, track.identity)
            XCTAssertEqual(held.elapsed, 198)
            XCTAssertFalse(held.playing)
            XCTAssertEqual(track.held(at: date + 60).elapsed, 200)
            XCTAssertEqual(held.held(at: date + 60), held)
        }
    }

    func testCoverKeysNeverMixTwoRecords() {
        let first = URL(string: "https://i.scdn.co/image/a")!, second = URL(string: "https://i.scdn.co/image/b")!
        XCTAssertEqual(PlaybackCovers.key(song("A")), PlaybackCovers.key(song("B", id: "2")))
        XCTAssertNotEqual(PlaybackCovers.key(song("A")), PlaybackCovers.key(song("A", album: "Other")))
        XCTAssertNotEqual(PlaybackCovers.key(song("A")), PlaybackCovers.key(song("A", artist: "Other")))
        XCTAssertNotEqual(PlaybackCovers.key(song("A", album: "", id: "1")), PlaybackCovers.key(song("A", album: "", id: "2")))
        XCTAssertNil(PlaybackCovers.key(song("Radio", album: "", id: "")))
        XCTAssertNotEqual(PlaybackCovers.key(song("A", source: .spotify, url: first)), PlaybackCovers.key(song("A", source: .spotify, url: second)))
        XCTAssertNil(PlaybackCovers.key(song("A", source: .spotify)))
    }

    func testTheAlbumNumberComesOnlyFromMusicsOwnAnnouncement() {
        let info: [AnyHashable: Any] = ["Name": "Song", "Album": "Album", "Store URL": "itmss://itunes.com/album?p=1440857781&i=1440857786"]
        XCTAssertEqual(AppleCatalog.hint(info), .init(title: "Song", album: "Album", store: 1_440_857_781))
        for bad in ["itmss://itunes.com/album?i=5", "itmss://itunes.com/album?p=x", "itmss://itunes.com/album?p=-4", "", "itmss://itunes.com/album?p=99999999999999"] {
            XCTAssertNil(AppleCatalog.hint(["Name": "Song", "Store URL": bad]))
        }
        XCTAssertNil(AppleCatalog.hint(nil))
    }

    func testTheCatalogIsAskedForTheAlbumOnly() throws {
        let track = song("Song", album: "Abc (Deluxe Edition)", artist: "Ada & Co")
        let known = AppleCatalog.Hint(title: "Song", album: "Abc (Deluxe Edition)", store: 77)
        XCTAssertEqual(AppleCatalog.request(track, hint: known, country: "tr")?.absoluteString, "https://itunes.apple.com/lookup?id=77&country=TR")
        let search = try XCTUnwrap(AppleCatalog.request(track, hint: .init(title: "Before", album: "Other", store: 5), country: "x"))
        XCTAssertEqual(search.host, "itunes.apple.com")
        XCTAssertEqual(search.path, "/search")
        let items = try XCTUnwrap(URLComponents(url: search, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(items.first { $0.name == "term" }?.value, "Ada & Co Abc")
        XCTAssertFalse(items.contains { $0.name == "country" || $0.value?.contains("Song") == true })
        XCTAssertNil(AppleCatalog.request(song("Radio", album: ""), hint: nil, country: nil))
        XCTAssertNil(AppleCatalog.request(song("A", source: .spotify), hint: nil, country: nil))
    }

    func testOnlyTheSameAlbumGivesItsPicture() throws {
        func row(_ album: String, _ artist: String, _ image: String) -> [String: String] { ["collectionName": album, "artistName": artist, "artworkUrl100": image] }
        func reply(_ rows: [[String: String]]) throws -> Data { try JSONSerialization.data(withJSONObject: ["resultCount": rows.count, "results": rows]) }
        let base = "https://is1-ssl.mzstatic.com/image/thumb/Music/v4/aa/cover.jpg/"
        let track = song("Song", album: "Çağrı (Deluxe)", artist: "İpek")
        let rows = [row("Tribute to Çağrı", "Nobody", base + "100x100bb.jpg"), row("Cagri - Single", "ipek", base + "100x100bb.jpg")]
        XCTAssertEqual(AppleCatalog.picture(try reply(rows), for: track, exact: false)?.absoluteString, base + "600x600bb.jpg")
        XCTAssertNil(AppleCatalog.picture(try reply([rows[0]]), for: track, exact: false))
        XCTAssertNotNil(AppleCatalog.picture(try reply([rows[0]]), for: track, exact: true))
        for bad in ["http://is1-ssl.mzstatic.com/image/thumb/a/100x100bb.jpg", "https://mzstatic.com.example.com/image/thumb/a/100x100bb.jpg",
                    "https://is1-ssl.mzstatic.com/other/100x100bb.jpg", "https://is1-ssl.mzstatic.com/image/thumb/a/100x100bb.jpg?x=1",
                    "https://is1-ssl.mzstatic.com/image/thumb/a/other.png"] {
            XCTAssertNil(AppleCatalog.large(bad), bad)
        }
        XCTAssertNil(AppleCatalog.picture(Data("no".utf8), for: track, exact: true))
    }
}
