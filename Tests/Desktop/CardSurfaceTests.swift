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
                let radius=WidgetSize.radius
                XCTAssertEqual(tile.cardRadius,radius,entry.dragKey)
                XCTAssertLessThanOrEqual(radius*scale,min(tile.scaled.width,tile.scaled.height)*0.22,entry.dragKey)
            }
        }
        XCTAssertTrue(desk.items.isEmpty)
    }

    @MainActor func testEveryCardHasOneOfTwoSizesAndTheSameWidth() {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        var used=[WidgetSize:Int]()
        for entry in desk.catalog("",group:.all) {
            let tile=entry.draft(in:desk)
            XCTAssertEqual(tile.size,entry.size,entry.dragKey)
            guard let size=WidgetSize.of(tile.size) else{XCTFail("\(entry.dragKey) \(tile.size)");continue}
            used[size,default:0]+=1
            tile.compact=true
            XCTAssertEqual(tile.size,size.size,entry.dragKey)
        }
        for kind in Kind.allCases {
            XCTAssertNotNil(WidgetSize.of(Tile(Record(kind:kind),preview:true).size),kind.rawValue)
        }
        XCTAssertEqual(used.keys.count,2)
        XCTAssertEqual(WidgetSize.wide.content,CGSize(width:288,height:136))
        XCTAssertEqual(WidgetSize.square.content,CGSize(width:288,height:288))
    }
}
