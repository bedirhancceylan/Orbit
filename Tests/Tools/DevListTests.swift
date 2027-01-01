import XCTest
@testable import Desk

/// The state, the words and the room of the news, repository and pull request cards.
final class DevListTests: XCTestCase {
    private let stamp = Date(timeIntervalSince1970: 1_798_700_000)
    private let turkish = OrbitFormat(choice: .turkish, region: Locale(identifier: "tr_TR"))
    private let english = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
    private var previous = OrbitLanguage.snapshot

    override func setUp() {
        super.setUp()
        previous = OrbitLanguage.snapshot
        OrbitLanguage.snapshot = turkish
    }
    override func tearDown() {
        OrbitLanguage.snapshot = previous
        super.tearDown()
    }

    private func page(_ ids: [Int64], repo: DevService.Repo? = nil, full: Bool = false) -> DevService.Result {
        var result = DevService.Result()
        result.entries = ids.map { DevEntry(title: "Title \($0)", stableID: $0, number: Int($0)) }
        result.repo = repo
        result.pageFull = full
        return result
    }
    private func repo(_ stars: Int = 7) -> DevService.Repo { .init(stargazers_count: stars, forks_count: 1, default_branch: "main") }
    private func finish(_ state: inout DevListState, _ response: DevService.Result?, _ error: OrbitNetworkError? = nil, after seconds: Double = 0) throws {
        state.finish(try XCTUnwrap(state.session.id), response: response, error: error.map { .init(cause: $0) }, date: stamp + seconds)
    }

    func testAFailedRefreshKeepsTheListAndItsTime() throws {
        var state = DevListState(.pulls)
        XCTAssertEqual(state.phase, .setup)
        state.start("demo/sample")
        // The first request is still the setup, there is nothing to show yet.
        XCTAssertEqual(state.phase, .setup)
        XCTAssertTrue(state.busy)
        try finish(&state, page([1, 2], full: true))
        XCTAssertEqual(state.phase, .open)
        XCTAssertFalse(state.stale)
        state.refresh()
        var broken = DevService.Result()
        broken.listError = .init(cause: .offline)
        try finish(&state, broken, after: 60)
        XCTAssertEqual(state.entries.count, 2)
        XCTAssertEqual(state.session.result?.pageFull, true)
        XCTAssertEqual(state.read, stamp)
        XCTAssertTrue(state.stale)
        XCTAssertTrue(state.age().failed)
        XCTAssertTrue(state.age().offline)
        XCTAssertNotNil(state.age().reason)
        XCTAssertTrue(state.session.comparison.added.isEmpty)
        // An example never warns.
        XCTAssertFalse(state.age(example: true).caution(stamp + 9_000_000))
    }

    func testMarksOfNewRowsEndWithAnOldList() throws {
        var state = DevListState(.pulls)
        state.start("demo/sample")
        try finish(&state, page([1, 2]))
        state.refresh()
        try finish(&state, page([2, 3]))
        XCTAssertEqual(state.session.comparison.added, [3])
        state.refresh()
        var broken = DevService.Result()
        broken.listError = .init(cause: .timeout)
        try finish(&state, broken)
        XCTAssertEqual(state.entries.map(\.stableID), [2, 3])
        XCTAssertTrue(state.session.comparison.added.isEmpty)
    }

    func testTheTwoPartsOfARepositoryFailOnTheirOwn() throws {
        var state = DevListState(.github)
        state.start("demo/sample")
        try finish(&state, page([1], repo: repo()))
        state.refresh()
        var half = page([1, 2])
        half.metadataError = .init(cause: .limited)
        try finish(&state, half, after: 60)
        XCTAssertEqual(state.repo?.stargazers_count, 7)
        XCTAssertEqual(state.entries.count, 2)
        // The older of the two parts tells the time.
        XCTAssertEqual(state.read, stamp)
        XCTAssertEqual(state.problems.map(\.part), [.summary])
        XCTAssertTrue(state.age().reason?.hasPrefix("Özet") == true)
        state.refresh()
        half = page([], repo: repo(8))
        half.listError = .init(cause: .connection)
        try finish(&state, half, after: 120)
        XCTAssertEqual(state.repo?.stargazers_count, 8)
        XCTAssertEqual(state.entries.count, 2)
        XCTAssertEqual(state.read, stamp + 60)
        XCTAssertEqual(state.problems.map(\.part), [.list])
        state.refresh()
        half.repo = nil
        half.metadataError = .init(cause: .offline)
        half.listError = .init(cause: .offline)
        try finish(&state, half, after: 180)
        // One reason for both is said once.
        XCTAssertEqual(state.problems.map(\.part), [.whole])
        XCTAssertTrue(state.age().offline)
        XCTAssertEqual(state.phase, .open)
    }

    func testAPartThatNeverCameIsNotANumber() throws {
        var state = DevListState(.github)
        state.start("demo/sample")
        var half = page([], repo: repo())
        half.listError = .init(cause: .timeout)
        try finish(&state, half)
        XCTAssertEqual(state.phase, .open)
        XCTAssertFalse(state.listed)
        XCTAssertEqual(state.read, stamp)
        // Nothing on the card is older than the last try.
        XCTAssertFalse(state.stale)
    }

    func testTheReasonStaysWhileTheNextTryRuns() throws {
        var state = DevListState(.news)
        state.start("https://example.org/feed")
        try finish(&state, nil, .offline)
        XCTAssertEqual(state.phase, .failed)
        state.refresh()
        XCTAssertTrue(state.busy)
        XCTAssertEqual(state.phase, .failed)
        let old = try XCTUnwrap(state.session.id)
        try finish(&state, page([]))
        XCTAssertEqual(state.phase, .empty)
        state.stop()
        XCTAssertEqual(state.phase, .setup)
        // An answer that arrives after the card was closed changes nothing.
        state.finish(old, response: page([1]), error: nil, date: stamp)
        XCTAssertEqual(state.phase, .setup)
    }

    func testAFullPageCountsBeforePullRequestsAreTakenOut() throws {
        func answer(_ count: Int) -> Data {
            let rows = (1...count).map { #"{"title":"T\#($0)","number":\#($0)"# + ($0.isMultiple(of: 3) ? #","pull_request":{}}"# : "}") }
            return Data(("[" + rows.joined(separator: ",") + "]").utf8)
        }
        let full = try DevService.githubPage(answer(30), repo: "demo/repo", pulls: false)
        XCTAssertTrue(full.full)
        XCTAssertEqual(full.entries.count, 20)
        XCTAssertFalse(try DevService.githubPage(answer(29), repo: "demo/repo", pulls: false).full)
        XCTAssertEqual(DevListText.count(20, full: true), "20+")
        XCTAssertEqual(DevListText.count(3, full: false), "3")
    }

    func testAPageOfPullRequestsIsNoRepositoryWithoutIssues() throws {
        let rows = (1...30).map { #"{"title":"T","number":\#($0),"pull_request":{}}"# }
        let page = try DevService.githubPage(Data(("[" + rows.joined(separator: ",") + "]").utf8), repo: "demo/repo", pulls: false)
        XCTAssertTrue(page.entries.isEmpty)
        XCTAssertEqual(DevListText.none(full: page.full), "İlk 30 kayıtta issue yok")
        XCTAssertEqual(DevListText.none(full: false), "Açık issue yok")
    }

    func testPullRequestsAreCountedByState() {
        func tally(_ ready: Int, _ drafts: Int, fresh: Set<Int64> = [], full: Bool = false) -> DevListTally {
            let entries = (0..<ready + drafts).map { DevEntry(title: "T", stableID: Int64($0 + 1), draft: $0 >= ready) }
            return DevListTally(entries, fresh: fresh, full: full)
        }
        XCTAssertEqual(tally(2, 1).detail, "2 hazır · 1 taslak")
        XCTAssertEqual(tally(0, 2).detail, "2 taslak")
        XCTAssertEqual(tally(24, 6, full: true).total, "30+")
        XCTAssertEqual(tally(24, 6, full: true).detail, "İlk 30: 24 hazır · 6 taslak")
        XCTAssertEqual(tally(2, 1, fresh: [3, 99]).spoken, "3 açık PR, 2 hazır, 1 taslak, 1 yeni")
        XCTAssertNil(tally(2, 1).added)
        OrbitLanguage.snapshot = english
        XCTAssertEqual(tally(1, 0).name, "open PR")
        XCTAssertEqual(tally(1, 2).detail, "1 ready · 2 drafts")
        XCTAssertEqual(tally(1, 1).detail, "1 ready · 1 draft")
    }

    func testDaysOfHeadlines() {
        func day(_ days: Double, _ format: OrbitFormat) -> String { DevListText.day(stamp + days * 86_400, now: stamp, format: format, zone: .gmt) }
        XCTAssertEqual([0, -1, -4].map { day($0, turkish) }, ["Bugün", "Dün", "27 Ara"])
        XCTAssertEqual([0, -1, -4].map { day($0, english) }, ["Today", "Yesterday", "Dec 27"])
        XCTAssertEqual(day(-365, turkish), "31 Ara 2025")
        // A date that is still to come is a mistake of the feed, not an appointment.
        XCTAssertEqual(day(1, turkish), "1 Oca 2027")
    }

    func testNumbersOfARepository() {
        XCTAssertEqual(DevListText.stars(1_245_318, format: turkish), "1.245.318 yıldız")
        XCTAssertEqual(DevListText.stars(1, format: english), "1 star")
        XCTAssertEqual(DevListText.forks(16, format: turkish), "16 fork")
        XCTAssertEqual(DevListText.forks(1, format: english), "1 fork")
        XCTAssertEqual(DevListText.forks(12_300, format: english), "12K forks")
        XCTAssertEqual(DevListText.forks(12_300, exact: true, format: english), "12,300 forks")
    }

    func testNamesOfASource() {
        let atlas = DevListName(.github, source: "studio/atlas", feed: nil)
        XCTAssertEqual([atlas.title, atlas.origin, atlas.full], ["atlas", "studio", "studio/atlas"])
        let feed = DevListName(.news, source: "https://example.org/feed", feed: "Kampüs Bülteni")
        XCTAssertEqual([feed.title, feed.origin], ["Kampüs Bülteni", "example.org"])
        // A feed without a name goes by its host, said once.
        let bare = DevListName(.news, source: "https://example.org/feed", feed: nil)
        XCTAssertEqual([bare.title, bare.origin], ["example.org", nil])
    }

    func testReasonsAreSentencesWithoutNumbersOfTheProtocol() {
        let causes: [OrbitNetworkError] = [.offline, .timeout, .connection, .denied, .empty, .malformed, .tooLarge, .limited, .server(503), .status(404), .status(301)]
        for format in [turkish, english] {
            OrbitLanguage.snapshot = format
            for kind in [Kind.news, .github, .pulls] {
                for cause in causes {
                    let text = DevFailure(cause: cause).sentence(kind, now: stamp, format: format)
                    XCTAssertFalse(text.contains("HTTP"), text)
                    XCTAssertTrue(text.hasSuffix("."), text)
                }
            }
        }
        OrbitLanguage.snapshot = turkish
        XCTAssertEqual(DevFailure(cause: .empty).sentence(.github), "Depo bulunamadı veya herkese açık değil.")
        XCTAssertNotEqual(DevFailure(cause: .empty).sentence(.news), DevFailure(cause: .empty).sentence(.github))
        let limit = DevFailure(cause: .limited, retry: stamp + 60)
        let time = turkish.time(stamp + 60)
        XCTAssertEqual(limit.sentence(.pulls, now: stamp, format: turkish), "GitHub sınırı doldu. \(time) sonrasında yeniden dene.")
        XCTAssertTrue(DevFailure(cause: .empty).wrongAddress)
        XCTAssertFalse(DevFailure(cause: .offline).wrongAddress)
    }

    func testRowsEndWholeAtTheLowerEdge() {
        for count in [1, 2, 3, 4, 30, 40] {
            let news = DevListLayout.news(count), pulls = DevListLayout.pulls(count), issues = DevListLayout.repository(count)
            XCTAssertEqual(news.rows, min(3, count - 1))
            XCTAssertEqual(pulls.rows, min(3, count))
            for layout in [news, pulls, issues] {
                XCTAssertEqual(layout.list, layout.row * CGFloat(layout.rows))
                XCTAssertEqual(DevListLayout.above + layout.top + layout.seam + layout.list, DevListLayout.room)
                XCTAssertGreaterThanOrEqual(layout.top, 48)
            }
        }
        XCTAssertEqual(DevListLayout.repository(3).top, 48)
        XCTAssertEqual(DevListLayout.pulls(3).top, 68)
        XCTAssertEqual(DevListLayout.repository(0).rows, 0)
    }

    func testTheBranchStartsAndEndsAtAStation() {
        XCTAssertTrue(DevListLayout.branch(0, of: 1) == (false, false))
        XCTAssertTrue(DevListLayout.branch(0, of: 3) == (false, true))
        XCTAssertTrue(DevListLayout.branch(1, of: 3) == (true, true))
        XCTAssertTrue(DevListLayout.branch(2, of: 3) == (true, false))
    }

    func testAFeedCanRepeatAnEntry() {
        let twice = DevEntry(title: "Same"), rows = DevListRow.all([twice, twice])
        XCTAssertEqual(rows.map(\.place), [0, 1])
        XCTAssertEqual(Set(rows.map(\.id)).count, 2)
    }

    /// A row that keeps its name travels to its new place instead of changing its words.
    func testANewEntryPushesTheOthersDown() {
        let link = URL(string: "https://example.org/"), first = DevEntry(title: "One", url: link), second = DevEntry(title: "Two", url: link)
        let old = DevListRow.all([first, second]), new = DevListRow.all([DevEntry(title: "Three", url: link), first, second])
        XCTAssertEqual(new.dropFirst().map(\.id), old.map(\.id))
        XCTAssertFalse(old.map(\.id).contains(new[0].id))
        // A pull request with another title or without its draft mark is still the same one.
        let draft = DevListRow.all([DevEntry(title: "Week view", stableID: 48, draft: true)]), ready = DevListRow.all([DevEntry(title: "Week view, two columns", stableID: 48)])
        XCTAssertEqual(draft.map(\.id), ready.map(\.id))
    }

    func testTheExamplesAreCompleteLists() {
        XCTAssertEqual(DevListLayout.news(CardSamples.source(.news).result?.entries.count ?? 0).rows, 3)
        for kind in [Kind.news, .github, .pulls] {
            let state = DevListState(kind, example: CardSamples.source(kind))
            XCTAssertEqual(state.phase, .open)
            XCTAssertEqual(state.age(example: true).text(), "Örnek veri")
        }
    }
}
