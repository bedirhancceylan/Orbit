import AppKit
import CryptoKit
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
        XCTAssertEqual(state.title,"Yeni sürüm mevcut · 4.4.1 (16)")
        XCTAssertTrue(state.isOffer)
        OrbitLanguage.snapshot = OrbitFormat(choice:.english)
        XCTAssertEqual(state.title,"Update available · 4.4.1 (16)")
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
        // A running or paused counter is saved with its end time and goes on.
        let start = Date(), end = start + 1500
        timer.timer.start(minutes:25,at:start)
        XCTAssertTrue(desk.allowReleaseHandoff())
        XCTAssertNotEqual(try Data(contentsOf:file.url),baseline)
        let saved = try XCTUnwrap(try LayoutFile(url:file.url).read().first)
        XCTAssertEqual(saved.timer.runID,timer.timer.runID)
        XCTAssertEqual(saved.timer.remaining(at:end - 60),60,accuracy:0.5)
        timer.timer.toggle(at:start + 300)
        XCTAssertTrue(desk.allowReleaseHandoff())
        XCTAssertEqual(try LayoutFile(url:file.url).read().first?.timer.remaining(at:end) ?? 0,1200,accuracy:0.5)
        timer.timer.start(minutes:1,at:start - 120)
        timer.timer.update(at:start)
        XCTAssertTrue(timer.timer.ringing)
        XCTAssertFalse(desk.allowReleaseHandoff(),"A ringing alarm would go silent")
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

extension PublicUpdateTests {
    private func manifest(_ build:Int,_ key:Curve25519.Signing.PrivateKey) throws -> Data {
        let json = #"{"schema":1,"product":"local.kiyi.desktop","build":"#+String(build)+#","version":"4.4.0","archive":"Orbit-macOS.zip","byteCount":9,"sha256":""#+String(repeating:"a",count:64)+#""}"#
        let payload = Data(json.utf8)
        return try JSONEncoder().encode(["payload":payload,"signature":try key.signature(for:payload)])
    }

    func testAClickInstallsTheNewestReleaseAndNotTheOneOnScreen() async throws {
        let key = Curve25519.Signing.PrivateKey(), pin = key.publicKey.rawRepresentation.base64EncodedString()
        func offer(_ build:Int) throws -> ReleaseOffer {
            let bytes = try manifest(build,key)
            return ReleaseOffer(release:try OrbitRelease.checked(bytes,pin:pin,installed:100),manifest:bytes)
        }
        let shown = try offer(109), latest = try manifest(115,key), older = try manifest(105,key)
        let forged = try manifest(120,Curve25519.Signing.PrivateKey())
        var build = await Desktop.newest(shown,pin:pin,build:100,fetch:{latest}).release.build
        XCTAssertEqual(build,115)
        build = await Desktop.newest(shown,pin:pin,build:100,fetch:{older}).release.build
        XCTAssertEqual(build,109)
        build = await Desktop.newest(shown,pin:pin,build:100,fetch:{forged}).release.build
        XCTAssertEqual(build,109,"Only the pinned key can name a newer release")
        build = await Desktop.newest(shown,pin:pin,build:100,fetch:{throw URLError(.notConnectedToInternet)}).release.build
        XCTAssertEqual(build,109)
    }

    func testTheNextLaunchSaysOnceHowTheUpdateWent() throws {
        let name = "Orbit.Receipt." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:name))
        defer { defaults.removePersistentDomain(forName:name) }
        XCTAssertNil(ReleaseReceipt.take(defaults))
        ReleaseReceipt(from:109,to:115).save(defaults)
        let receipt = try XCTUnwrap(ReleaseReceipt.take(defaults))
        XCTAssertNil(ReleaseReceipt.take(defaults))
        XCTAssertTrue(receipt.succeeded(115))
        XCTAssertTrue(receipt.succeeded(116))
        XCTAssertFalse(receipt.succeeded(109))
        XCTAssertTrue(receipt.text(version:"4.4.0",installed:115).contains("4.4.0 (115)"))
        XCTAssertNotEqual(receipt.text(version:"4.4.0",installed:109),receipt.text(version:"4.4.0",installed:115))
        // The reason is said once, and only after an update that did not happen.
        defaults.set("refused",forKey:ReleaseReceipt.reasonKey)
        let reason = ReleaseReceipt.reason(defaults)
        XCTAssertTrue(receipt.text(version:"4.4.0",installed:109,reason:reason).contains(ReleaseReceipt.refused))
        XCTAssertFalse(receipt.text(version:"4.4.0",installed:115,reason:reason).contains(ReleaseReceipt.refused))
        XCTAssertEqual(ReleaseReceipt.reason(defaults),"")
        // Older versions leave nothing behind, so the new one notices by itself.
        XCTAssertTrue(ReleaseReceipt.arrived(126,newcomer:false,defaults))
        XCTAssertFalse(ReleaseReceipt.arrived(126,newcomer:false,defaults),"Only once")
        XCTAssertTrue(ReleaseReceipt.arrived(127,newcomer:false,defaults))
        XCTAssertFalse(ReleaseReceipt.arrived(126,newcomer:false,defaults),"Somebody went back on purpose")
        defaults.removeObject(forKey:ReleaseReceipt.lastKey)
        XCTAssertFalse(ReleaseReceipt.arrived(126,newcomer:true,defaults),"A first installation is no update")
        XCTAssertEqual(ReleaseOffer.number("4.4.126",126),"4.4.126")
        XCTAssertEqual(ReleaseOffer.number("4.4.0",125),"4.4.0 (125)")
        for broken in [[115,109],[0,5],[7]] {
            defaults.set(broken,forKey:ReleaseReceipt.key)
            XCTAssertNil(ReleaseReceipt.take(defaults))
        }
    }

    func testLaterLastsOneDayEvenIfTheClockIsSetBack() throws {
        let name = "Orbit.Pause." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:name))
        defer { defaults.removePersistentDomain(forName:name) }
        let now = Date(timeIntervalSinceReferenceDate:820_000_000)
        XCTAssertFalse(ReleasePause.active(defaults,now:now))
        ReleasePause.start(defaults,now:now)
        XCTAssertTrue(ReleasePause.active(defaults,now:now))
        XCTAssertTrue(ReleasePause.active(defaults,now:now+ReleasePause.length-1))
        XCTAssertFalse(ReleasePause.active(defaults,now:now+ReleasePause.length))
        XCTAssertFalse(ReleasePause.active(defaults,now:now-60))
        ReleasePause.end(defaults)
        XCTAssertFalse(ReleasePause.active(defaults,now:now))
    }

    func testTheNoticeWaitsForAPauseAFocusSessionAndOpenWork() {
        XCTAssertTrue(Desktop.offersRelease(paused:false,focused:false,busy:false,visible:false))
        XCTAssertFalse(Desktop.offersRelease(paused:true,focused:false,busy:false,visible:false))
        XCTAssertFalse(Desktop.offersRelease(paused:false,focused:true,busy:false,visible:false))
        XCTAssertFalse(Desktop.offersRelease(paused:false,focused:false,busy:true,visible:false))
        XCTAssertFalse(Desktop.offersRelease(paused:false,focused:false,busy:false,visible:true))
    }

    func testNewsComesFromTheReleasePageAsPlainLines() throws {
        let included = ReleaseNews.included
        XCTAssertGreaterThan(included.count,4)
        XCTAssertEqual(Set(included).count,included.count)
        XCTAssertEqual(ReleaseNews.text.split(separator:"\n").count,included.count,"Every line needs both languages")
        let page = "### Yenilikler\r\n- Bir\r\n- İki\r\n\r\n### What’s new\r\n- One\r\n- Two\r\n\r\n**Full Changelog**: https://example.com\r\n"
        XCTAssertEqual(ReleaseNews.published(page),[.init(turkish:"Bir",english:"One"),.init(turkish:"İki",english:"Two")])
        XCTAssertEqual(ReleaseNews.published("### Yenilikler\n- Bir\n### What’s new\n"),[])
        XCTAssertEqual(ReleaseNews.published("**Full Changelog**: https://example.com"),[])
        let data = try JSONSerialization.data(withJSONObject:["tag_name":"orbit-mac-120","body":page])
        XCTAssertEqual(ReleaseNews.page(data).count,2)
        XCTAssertEqual(ReleaseNews.page(Data("[]".utf8)),[])
        XCTAssertEqual(ReleaseNews.since(included[2].english,in:included),Array(included[..<2]))
        XCTAssertEqual(ReleaseNews.since(included[0].english,in:included),[])
        XCTAssertEqual(ReleaseNews.since(nil,in:included),[])
        XCTAssertEqual(ReleaseNews.since("unknown",in:included),[])
    }

    @MainActor func testTheCatalogNamesTheRunningDownload() {
        let desk = Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        XCTAssertNil(desk.releaseActivity)
        desk.releaseState = .downloading
        XCTAssertNotNil(desk.releaseActivity)
        desk.releaseProgress = 0.426
        XCTAssertTrue(desk.releaseActivity?.contains("42") == true)
        desk.releaseState = .installing
        XCTAssertEqual(desk.releaseActivity,ReleaseMenuState.installing.title)
        desk.releaseState = .current
        XCTAssertNil(desk.releaseActivity)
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

private final class LockedShares: @unchecked Sendable {
    private let lock = NSLock()
    private var list: [Double] = []
    var values: [Double] { lock.withLock { list } }
    @Sendable func add(_ share:Double) { lock.withLock { list.append(share) } }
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
        let seen = LockedShares(), config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ReleaseResponse.self]
        _ = try await ReleaseDownload.fetch(.latest,configuration:config,progress:seen.add)
        XCTAssertFalse(seen.values.isEmpty)
        XCTAssertTrue(seen.values.allSatisfy{(0...1).contains($0)})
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
