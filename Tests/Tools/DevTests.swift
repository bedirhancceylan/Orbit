import XCTest
@testable import Desk

final class DevTests: XCTestCase {
    func testPublicInputs() throws {
        XCTAssertEqual(try DevService.repoName("owner-name/Sample.Code_1"), "owner-name/Sample.Code_1")
        for name in ["x/..", "../name", "a/b/c", "a/b?query", "a/%2E", "company/"] {
            XCTAssertThrowsError(try DevService.repoName(name))
        }
        XCTAssertEqual(try DevService.endpoint("https://example.test/feed").host, "example.test")
        XCTAssertEqual(try DevService.endpoint("https://example.test").absoluteString, "https://example.test/")
        for value in ["http://example.test", "https://sample@example.test", "https://example.test/?a=b",
                      "https://example.test/#here", "file:///tmp/data", "javascript:alert(1)", "https:///path"] {
            XCTAssertThrowsError(try DevService.endpoint(value))
        }
    }

    func testGitHubIssueAndPullFiltering() throws {
        let issueData = Data(#"[{"title":"One","number":3,"user":{"login":"alex"}},{"title":"Two","number":4,"pull_request":{}}]"#.utf8)
        let rows = try DevService.githubEntries(issueData, repo: "demo/repo", pulls: false)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.detail, "#3 · @alex")
        XCTAssertEqual(rows.first?.url?.path, "/demo/repo/issues/3")
        let pullData = Data(#"[{"title":"Update","number":5,"draft":true}]"#.utf8)
        let pulls = try DevService.githubEntries(pullData, repo: "demo/repo", pulls: true)
        XCTAssertEqual(pulls.first?.url?.path, "/demo/repo/pull/5")
        XCTAssertTrue(pulls.first?.detail?.contains("Taslak") == true)
    }

    func testFeedFormatsAndLinks() throws {
        let base = try XCTUnwrap(URL(string: "https://example.test/rss"))
        let rss = Data("""
        <rss><channel><item><title><![CDATA[Tea & coffee]]></title><link>/one</link></item>
        <item><title>Bad link</title><link>javascript:alert(1)</link></item></channel></rss>
        """.utf8)
        let items = try DevFeed.entries(rss, base: base)
        XCTAssertEqual(items.first?.title, "Tea & coffee")
        XCTAssertEqual(items.first?.url?.absoluteString, "https://example.test/one")
        XCTAssertNil(items.last?.url)
        let atom = Data("""
        <feed xmlns="http://www.w3.org/2005/Atom"><entry><title>A &amp; B</title>
        <link rel="self" href="https://example.test/ignored"/><link href="https://example.test/article"/>
        <updated>2026-01-01</updated></entry></feed>
        """.utf8)
        let entry = try DevFeed.entries(atom, base: base).first
        XCTAssertEqual(entry?.title, "A & B")
        XCTAssertEqual(entry?.url?.lastPathComponent, "article")
        XCTAssertEqual(entry?.detail, "2026-01-01")
        XCTAssertThrowsError(try DevFeed.entries(Data("<!DOCTYPE rss><rss/>".utf8), base: base))
        XCTAssertThrowsError(try DevFeed.entries(Data("<html/>".utf8), base: base))
    }
}
