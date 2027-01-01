import XCTest
@testable import Desk

final class AppLinkTests: XCTestCase {
    /// Safari stands in the Applications folder as a link. macOS names the place behind it.
    func testAnAppBehindALinkCountsAsRunning() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let real = folder.appendingPathComponent("System/Browser.app"), other = folder.appendingPathComponent("Other.app")
        let link = folder.appendingPathComponent("Browser.app")
        for place in [real, other] { try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true) }
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        XCTAssertEqual(FileList.running([link.path, other.path], open: [real]), [link.path])
        XCTAssertEqual(FileList.running([link.path, other.path], open: [other, real]), [link.path, other.path])
        XCTAssertEqual(FileList.running([link.path], open: []), [])
    }
}
