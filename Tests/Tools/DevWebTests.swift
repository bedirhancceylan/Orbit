import XCTest
@testable import Desk

/// The web card without WebKit: what it shows after each answer.
final class DevWebTests: XCTestCase {
    private let noon = Date(timeIntervalSince1970: 1_798_714_800)

    func testPageFromTheFirstLoadToAFailedRefresh() {
        var visit = DevWebVisit()
        XCTAssertEqual(visit.phase, .ready)
        let first = visit.load()
        XCTAssertEqual(visit.phase, .loading)
        // A second press does not start a second request.
        XCTAssertEqual(visit.load(), first)
        visit.appeared(first)
        XCTAssertTrue(visit.shown)
        visit.finished(first, at: noon)
        XCTAssertEqual(visit.phase, .loaded)

        let second = visit.load()
        XCTAssertNotEqual(second, first)
        XCTAssertEqual(visit.phase, .refreshing)
        visit.failed(second, .network(.offline))
        // The stopped load is reported again, without the reason.
        visit.failed(second, .network(.connection))
        XCTAssertEqual(visit.phase, .stale)
        XCTAssertEqual(visit.loaded, noon)
        XCTAssertTrue(visit.shown)
        XCTAssertEqual(visit.problem, .network(.offline))
        // An answer to the first load comes far too late.
        let before = visit
        visit.appeared(first)
        visit.finished(first, at: noon + 60)
        visit.failed(first, .server)
        visit.ended(first)
        XCTAssertEqual(visit, before)
        visit.close()
        XCTAssertEqual(visit, .init())
    }
    func testFailureWithoutAPage() {
        var visit = DevWebVisit()
        let id = visit.load()
        visit.failed(id, .missing)
        XCTAssertEqual(visit.phase, .failed)
        XCTAssertFalse(visit.shown)
        // A page that breaks off in the middle is no page with an old time.
        let next = visit.load()
        visit.finished(next, at: noon)
        let last = visit.load()
        visit.appeared(last)
        visit.failed(last, .network(.timeout))
        XCTAssertEqual(visit.phase, .failed)
        XCTAssertNil(visit.loaded)
    }
    func testRedirectsAndAPageThatEnds() {
        var visit = DevWebVisit()
        let id = visit.load()
        visit.redirected(id, at: noon)
        XCTAssertEqual(visit.problem, .redirect)
        XCTAssertEqual(visit.phase, .failed)
        // The page itself sends on right after it was loaded.
        var quick = DevWebVisit()
        let a = quick.load()
        quick.finished(a, at: noon)
        quick.redirected(a, at: noon + 1)
        XCTAssertEqual(quick.phase, .failed)
        // Much later it is only a jump that the card stops.
        var calm = DevWebVisit()
        let b = calm.load()
        calm.finished(b, at: noon)
        calm.redirected(b, at: noon + 60)
        XCTAssertEqual(calm.phase, .loaded)
        calm.ended(b)
        XCTAssertEqual(calm.problem, .ended)
        XCTAssertEqual(calm.phase, .failed)
    }
    func testAnswersBecomeWords() {
        XCTAssertNil(DevWebProblem.reply(204))
        XCTAssertEqual(DevWebProblem.reply(301), .redirect)
        XCTAssertEqual(DevWebProblem.reply(404), .missing)
        XCTAssertEqual(DevWebProblem.reply(503), .server)
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            for code in [301, 401, 404, 418, 429, 500, 503] {
                let text = DevWebProblem.reply(code)?.text ?? ""
                XCTAssertFalse(text.isEmpty || text.contains("HTTP") || text.contains(String(code)), "\(code)")
            }
        }
    }
    func testAddressesKeepTheRulesOfTheSources() throws {
        XCTAssertEqual(try DevWebAddress.page("HTTPS://Example.ORG:443/Path").absoluteString, "https://example.org/Path")
        XCTAssertEqual(try DevWebAddress.page("https://example.org").absoluteString, "https://example.org/")
        for text in ["http://example.org", "https://example.org/?a=1", "https://example.org/#a", "https://me@example.org", "example.org"] {
            XCTAssertThrowsError(try DevWebAddress.page(text), text)
        }
        XCTAssertEqual(DevWebAddress.path(URL(string: "https://example.org/")!), "")
        XCTAssertEqual(DevWebAddress.path(URL(string: "https://example.org/g%C3%BCn")!), "/gün")
        XCTAssertLessThan(DevWebAddress.path(URL(string: "https://example.org/" + String(repeating: "a", count: 300))!).count, 40)
    }
    /// A card that comes back after a start or a lock waits for a press.
    @MainActor func testAddressAloneLoadsNothing() {
        let tile = Tile(Record(kind: .web, options: ["publicSource": "https://example.org/"]), preview: true)
        XCTAssertEqual(tile.options["publicSource"], "https://example.org/")
        XCTAssertEqual(DevWebVisit().phase, .ready)
        // The address of the catalog example is never recorded.
        let example = Tile(Record(kind: .web), preview: true, example: true)
        XCTAssertNotNil(example.options["publicSource"])
        XCTAssertNil(example.record.options["publicSource"])
    }
}
