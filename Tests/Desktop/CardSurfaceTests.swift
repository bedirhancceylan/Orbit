import XCTest
@testable import Desk

final class CardSurfaceTests:XCTestCase {
    @MainActor func testNewBoardsAreDarkAndSavedStyleWins() throws {
        XCTAssertEqual(Preferences().style,.dusk)
        for panel in PanelID.allCases {
            XCTAssertEqual(panel.record().finish,Preferences().style,panel.name)
        }
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        XCTAssertEqual(desk.defaultStyle,.dusk)
        desk.loadArchive(LayoutFile.Archive(items:[],preferences:nil,board:nil,focus:nil))
        XCTAssertEqual(desk.defaultStyle,.liquid)
        for finish in Finish.allCases {
            let saved=Preferences(style:finish)
            let decoder=JSONDecoder()
            let board=try decoder.decode(Preferences.self,from:JSONEncoder().encode(saved))
            XCTAssertEqual(board.style,finish)
            let tile=Tile(PanelID.clock.record(style:finish),preview:true)
            XCTAssertEqual(tile.record.finish,finish)
        }
    }

    @MainActor func testSharedContinuousContourAtEveryDesktopScale() {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let all=desk.displayedCatalog("",group:.all)
        XCTAssertEqual(all.count,116)
        for entry in all {
            let tile=entry.draft(in:desk)
            for scale in Metrics.scales {
                tile.scale=scale
                let radius=Metrics.radius(tile.size)
                XCTAssertEqual(tile.cardRadius,radius,entry.dragKey)
                XCTAssertLessThanOrEqual(radius*scale,min(tile.scaled.width,tile.scaled.height)*0.22,entry.dragKey)
                XCTAssertEqual(radius,min(36,round(min(tile.size.width,tile.size.height)*3/14)),entry.dragKey)
            }
        }
        XCTAssertTrue(desk.items.isEmpty)
    }
}
