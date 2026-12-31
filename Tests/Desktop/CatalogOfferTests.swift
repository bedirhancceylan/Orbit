import AppKit
import Engine
import SwiftUI
import XCTest
@testable import Desk

final class CatalogOfferTests: XCTestCase {
    private func example(build:Int = 31) throws -> ReleaseOffer {
        let json = #"{"schema":1,"product":"local.kiyi.desktop","build":\#(build),"version":"4.4.0","archive":"Orbit-macOS.zip","byteCount":1,"sha256":"0"}"#
        let release = try JSONDecoder().decode(OrbitRelease.self, from:Data(json.utf8))
        return ReleaseOffer(release:release, manifest:Data())
    }

    func testOnlyTransientBackgroundFailuresKeepThePreviousOffer() throws {
        let state = ReleaseMenuState.available(try example())
        XCTAssertEqual(state.afterCheck(.offline,manual:false).offer?.release.build,31)
        XCTAssertNil(state.afterCheck(.offline,manual:true).offer)
        XCTAssertNil(state.afterCheck(.current,manual:false).offer)
        XCTAssertNil(state.afterCheck(.invalid,manual:false).offer)
        XCTAssertNil(state.afterCheck(.notPublished,manual:false).offer)
        XCTAssertNil(state.afterCheck(.unavailable,manual:false).offer)
        let newer = ReleaseMenuState.available(try example(build:32))
        XCTAssertEqual(state.afterCheck(newer,manual:false).offer?.release.build,32)
        XCTAssertNil(ReleaseMenuState.ready.afterCheck(.offline,manual:false).offer)
    }

    @MainActor func testCatalogDoesNotExposeAnOfferInAnUnconfiguredHost() throws {
        let desk = Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        desk.releaseState = .available(try example())
        XCTAssertNil(desk.catalogOffer)
    }

    /// An update is the way out of a layout that only a newer Orbit can read.
    /// Nothing is written there, so nothing can be lost.
    @MainActor func testAnUnreadableLayoutNeverHoldsBackAnUpdate() throws {
        _ = NSApplication.shared
        for text in ["not a layout", #"{"version":9,"items":[]}"#] {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at:url) }
            let bytes = Data(text.utf8)
            try bytes.write(to:url)
            let desk = Desktop(file:LayoutFile(url:url))
            desk.restore()
            XCTAssertTrue(desk.isReadOnly)
            XCTAssertTrue(desk.canUpdate)
            XCTAssertNil(desk.releaseObstacle)
            XCTAssertEqual(try Data(contentsOf:url),bytes)
        }
        let waiting = Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        XCTAssertFalse(waiting.canUpdate,"Before the first start there is no desk to replace")
        XCTAssertNotNil(waiting.releaseObstacle)
    }

    @MainActor func testCatalogActionInBothLanguagesAndToolbarWidths() throws {
        _ = NSApplication.shared
        let original = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = original }
        let desk = Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let sample = try example()
        for english in [false,true] {
            OrbitLanguage.snapshot = OrbitFormat(choice:english ? .english:.turkish)
            XCTAssertEqual(sample.label,english ? "Update available":"Yeni sürüm mevcut")
            XCTAssertTrue(sample.help.contains(sample.number) && sample.number.contains("31"))
            XCTAssertTrue(sample.help.contains(english ? "restart":"yeniden başlat"))
            for width:CGFloat in [540,723,724,805,806,952] {
                let mini = width < 806
                let area = width - (mini ? 0:201)
                let host = NSHostingController(rootView:Library(desk:desk).toolbar(mini,width:area,offer:sample))
                let measured = host.sizeThatFits(in:CGSize(width:area,height:160))
                XCTAssertLessThanOrEqual(measured.width,area+1)
                XCTAssertLessThanOrEqual(measured.height,116)
                XCTAssertGreaterThanOrEqual(measured.height,65)
            }
        }
    }
}
