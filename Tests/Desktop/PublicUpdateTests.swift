import AppKit
import Engine
import XCTest
@testable import Desk

final class PublicUpdateTests: XCTestCase {
    @MainActor func testReleaseMenuTracksLanguageWithoutChangingVersion() throws {
        let original = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = original }
        let json = #"{"schema":1,"product":"local.kiyi.desktop","build":16,"version":"4.4.1","archive":"Orbit-macOS.zip","byteCount":1,"sha256":"0"}"#
        let sample = try JSONDecoder().decode(OrbitRelease.self, from:Data(json.utf8))
        let state = ReleaseMenuState.available(ReleaseOffer(release:sample,manifest:Data()))
        OrbitLanguage.snapshot = OrbitFormat(choice:.turkish)
        XCTAssertEqual(state.title,"Yeni sürüm mevcut · 4.4.1")
        XCTAssertTrue(state.isOffer)
        OrbitLanguage.snapshot = OrbitFormat(choice:.english)
        XCTAssertEqual(state.title,"Update available · 4.4.1")
        XCTAssertFalse(state.busy)
        XCTAssertTrue(ReleaseMenuState.checking.busy)
        XCTAssertTrue(ReleaseMenuState.downloading.busy)
        XCTAssertTrue(ReleaseMenuState.installing.busy)
        XCTAssertFalse(ReleaseMenuState.unavailable.isOffer)
    }

    @MainActor func testReleaseHandoffRechecksLiveStateAndPreservesEdits() throws {
        _ = NSApplication.shared
        let originalMenu = NSApp.mainMenu
        defer { NSApp.mainMenu = originalMenu }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let file = LayoutFile(url:dir.appendingPathComponent("layout.json"))
        let desk = Desktop(file:file)
        desk.restore()
        let timer = Tile(PanelID.timer.record())
        desk.track(timer,restoring:true)
        desk.releaseState = .installing
        XCTAssertTrue(desk.allowReleaseHandoff())
        let baseline = try Data(contentsOf:file.url)
        timer.timer.start(minutes:25,at:Date())
        XCTAssertFalse(desk.allowReleaseHandoff())
        timer.timer.toggle(at:Date())
        XCTAssertFalse(desk.allowReleaseHandoff())
        XCTAssertEqual(try Data(contentsOf:file.url),baseline)
        timer.timer.reset()
        desk.editing = desk.draft(.clock)
        XCTAssertFalse(desk.allowReleaseHandoff())
        desk.editing = nil
        XCTAssertTrue(desk.allowReleaseHandoff())
        file.inject = { _ in throw LayoutFile.Problem.full }
        timer.label = "draft"
        XCTAssertFalse(desk.allowReleaseHandoff())
        XCTAssertNotEqual(try LayoutFile(url:file.url).read().first?.label, "draft")
        desk.releaseState = .ready
        XCTAssertTrue(desk.allowReleaseHandoff())
    }
}

/// URLProtocol fixtures never resolve a host or open a socket.
private class ReleaseResponse: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    var status: Int { 200 }
    var chunks: [Data] { [Data("abc".utf8),Data("def".utf8)] }
    override func startLoading() {
        guard let url = request.url, url == OrbitRelease.Asset.latest.url,
              request.value(forHTTPHeaderField:"Authorization") == nil,
              request.value(forHTTPHeaderField:"Cookie") == nil,
              let response = HTTPURLResponse(url:url,statusCode:status,httpVersion:nil,headerFields:nil) else {
            client?.urlProtocol(self,didFailWithError:URLError(.badURL))
            return
        }
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        for data in chunks { client?.urlProtocol(self,didLoad:data) }
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private final class NoPublishedBuild: ReleaseResponse, @unchecked Sendable {
    override var status: Int { 404 }
}

private final class OversizedFeed: ReleaseResponse, @unchecked Sendable {
    override var chunks: [Data] { [Data(repeating:0,count:OrbitRelease.manifestLimit),Data([0])] }
}

extension PublicUpdateTests {
    func testReleaseTransportUsesOnlySyntheticResponses() async throws {
        func load(_ fixture: URLProtocol.Type) async throws -> Data {
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [fixture]
            return try await ReleaseDownload.fetch(.latest,configuration:config)
        }
        let data = try await load(ReleaseResponse.self)
        XCTAssertEqual(data,Data("abcdef".utf8))
        do {
            _ = try await load(NoPublishedBuild.self)
            XCTFail("404 must not be interpreted as a manifest")
        } catch OrbitRelease.Problem.missing {}
        do {
            _ = try await load(OversizedFeed.self)
            XCTFail("Unbounded chunked responses must stop at the feed limit")
        } catch OrbitRelease.Problem.invalid {}
    }
}
