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

    /// One scale for the whole desk, or the columns have different widths.
    @MainActor func testTheGeneralScaleReachesEveryKindOfCard() {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        for entry in desk.catalog("",group:.all) {
            let placed=Tile(entry.draft(in:desk).record)
            XCTAssertTrue(placed.followsScale,entry.dragKey)
            XCTAssertTrue(placed.followsStyle,entry.dragKey)
        }
        // A tool from a layout of build 130, one with a scale of its own, and a main card.
        let old=Tile(Record(kind:.calculator,scale:1)),own=Tile(Record(kind:.note,scale:1.25)),main=Tile(PanelID.clock.record())
        XCTAssertFalse(old.followsScale)
        var other=OrbitProfile(type:.study)
        for tile in [old,own,main] {
            desk.items.append(tile)
            desk.itemsByID[tile.id]=tile
            desk.board.current.put(OrbitLocation(tile.record))
            other.put(OrbitLocation(tile.record))
        }
        other.scale=1.25
        desk.board.profiles.append(other)
        desk.board.undo=desk.board.current
        desk.changeDefaults {desk.preferences.scale=1.5}
        XCTAssertEqual(desk.board.undo?.placements.map(\.followsScale),[true,false,true],"Undo brings no tool back that stays behind for good")
        XCTAssertEqual([old,own,main].map(\.scale),[1.5,1.25,1.5])
        XCTAssertEqual(desk.board.profiles.last?.placements.map(\.followsScale),[false,true,true])
        desk.changeDefaults {desk.preferences.scale=0.75}
        XCTAssertEqual([old,own,main].map(\.scale),[0.75,1.25,0.75])
        // The general value passes the one that a card chose. The card keeps its own.
        desk.changeDefaults {desk.preferences.scale=1.25}
        desk.changeDefaults {desk.preferences.scale=1}
        XCTAssertEqual([old,own,main].map(\.scale),[1,1.25,1])
    }

    /// Starter cards that do not fit at the general scale are placed smaller. They wait for another scale.
    @MainActor func testAnotherStyleChangesNoSize() {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        desk.preferences.scale=1.5
        let small=Tile(PanelID.clock.record(scale:1)),whole=Tile(PanelID.timer.record(scale:1.5))
        var other=OrbitProfile(type:.study)
        for tile in [small,whole] {
            desk.items.append(tile)
            desk.itemsByID[tile.id]=tile
            desk.board.current.put(OrbitLocation(tile.record))
            other.put(OrbitLocation(tile.record))
        }
        desk.board.profiles.append(other)
        XCTAssertTrue(small.followsScale)
        desk.changeDefaults {desk.preferences.style = .clear}
        XCTAssertEqual([small,whole].map(\.finish),[.clear,.clear])
        XCTAssertEqual([small,whole].map(\.scale),[1,1.5])
        XCTAssertEqual(desk.board.profiles.last?.placements.map(\.scale),[1,1.5])
        desk.changeDefaults {desk.board.current.style = .liquid}
        XCTAssertEqual([small,whole].map(\.scale),[1,1.5])
        // Somebody who asks for another scale means every card that follows it.
        desk.changeDefaults {desk.preferences.scale=1.25}
        XCTAssertEqual([small,whole].map(\.scale),[1.25,1.25])
        XCTAssertEqual(desk.board.profiles.last?.placements.map(\.scale),[1.25,1.25])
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
