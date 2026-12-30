import XCTest
@testable import Engine

final class SessionRelayTests: XCTestCase {
    private var folder = URL.temporaryDirectory

    override func setUpWithError() throws {
        folder = URL.temporaryDirectory.appendingPathComponent("local.kiyi.desktop.Release." + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    func testAnOfferIsTakenOnceAndLeavesNoFile() throws {
        let session = Data(String(repeating: "s", count: 300).utf8)
        var offer = SessionRelay.Offer(session, in: folder)
        XCTAssertNotNil(offer)
        let pipe = try FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent("session").path)
        XCTAssertNotEqual(pipe[.type] as? FileAttributeType, .typeRegular)
        XCTAssertEqual(pipe[.size] as? Int ?? 0 > 0, false, "The session must not be written to a disk")
        XCTAssertEqual(SessionRelay.collect(from: folder), session)
        XCTAssertNil(SessionRelay.collect(from: folder))
        offer = nil
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
        XCTAssertNil(SessionRelay.collect(from: folder))
        XCTAssertNil(offer)
    }

    func testOnlyASmallSessionInAPrivatePipeCounts() throws {
        XCTAssertNil(SessionRelay.Offer(Data(), in: folder))
        XCTAssertNil(SessionRelay.Offer(Data(count: SessionRelay.limit + 1), in: folder))
        let file = folder.appendingPathComponent("session")
        try Data("planted".utf8).write(to: file)
        XCTAssertNil(SessionRelay.collect(from: folder))
        XCTAssertNil(SessionRelay.Offer(Data("x".utf8), in: folder), "An existing name is never reused")
        try FileManager.default.removeItem(at: file)
        let offer = SessionRelay.Offer(Data("x".utf8), in: folder)
        XCTAssertEqual(chmod(file.path, 0o644), 0)
        XCTAssertNil(SessionRelay.collect(from: folder))
        withExtendedLifetime(offer) {}
    }

    func testOnlyTheFolderOfAnUpdateIsTrusted() {
        let caches = folder.deletingLastPathComponent()
        XCTAssertNotNil(SessionRelay.trusted(folder.path, caches: caches))
        XCTAssertNil(SessionRelay.trusted(folder.path + "/nested", caches: caches))
        XCTAssertNil(SessionRelay.trusted(caches.appendingPathComponent("local.kiyi.desktop.Release.x").path, caches: caches))
        XCTAssertNil(SessionRelay.trusted("/tmp/other/" + folder.lastPathComponent, caches: caches))
    }
}
