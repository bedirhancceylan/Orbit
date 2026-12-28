import XCTest
@testable import Desk

final class ToolFavoriteTests:XCTestCase {
    private func store() throws -> LayoutFile {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        addTeardownBlock {try FileManager.default.removeItem(at:dir)}
        return LayoutFile(url:dir.appendingPathComponent("layout.json"))
    }

    @MainActor func testEditingToolStarsDoesNotTogglePanelsOrInstallWidgets() throws {
        let desk=Desktop(file:try store())
        desk.board.favorites=[.clock,.timer,.limits]
        desk.toggleToolFavorite(.clock)
        desk.toggleToolFavorite(.hourglass)
        desk.toggleToolFavorite(.timer)
        desk.toggleToolFavorite(.aiLimits)
        XCTAssertEqual(desk.board.toolFavorites,[.clock,.hourglass])
        XCTAssertEqual(desk.board.favorites,[.clock,.timer,.limits])
        desk.writable=false
        desk.toggleToolFavorite(.clock)
        XCTAssertEqual(desk.board.toolFavorites,[.clock,.hourglass])
        desk.writable=true
        desk.toggleToolFavorite(.hourglass)
        desk.toggleToolFavorite(.clock)
        XCTAssertNil(desk.board.toolFavorites)
        XCTAssertTrue(desk.items.isEmpty)
        XCTAssertTrue(desk.board.pinned.isEmpty)
        XCTAssertEqual(desk.board.favorites,[.clock,.timer,.limits])
    }

    func testToolAndPanelFavoritesSurviveSaveAndRemoval() throws {
        let file=try store()
        let rows=[PanelID.timer.record()]
        var board=OrbitBoard(rows)
        board.favorites=[.timer,.limits,.friends]
        board.toolFavorites=[.timer,.aiLimits,.stopwatch,.folder,.pomodoro]
        XCTAssertEqual(board.toolFavorites,[.stopwatch,.folder,.pomodoro])
        try file.commit(.init(items:rows,board:board,focus:FocusArchive()))
        let reader=LayoutFile(url:file.url)
        var saved=try XCTUnwrap(reader.load())
        XCTAssertEqual(saved.board,board)
        XCTAssertEqual(saved.items.map(\.id),rows.map(\.id))
        saved.board?.toolFavorites=[]
        XCTAssertNil(saved.board?.toolFavorites)
        try reader.commit(saved)
        let updated=try XCTUnwrap(reader.load())
        XCTAssertEqual(updated.board?.favorites,board.favorites)
        XCTAssertNil(updated.board?.toolFavorites)
        XCTAssertFalse(String(decoding:try Data(contentsOf:file.url),as:UTF8.self).contains("toolFavorites"))
    }

    func testExistingJSONWithoutToolFavoritesAndReservedKeys() throws {
        var original=OrbitBoard()
        original.favorites=[.desk,.limits]
        let bytes=try JSONEncoder().encode(LayoutFile.Archive(items:[],board:original,focus:FocusArchive()))
        var json=try XCTUnwrap(JSONSerialization.jsonObject(with:bytes) as? [String:Any])
        var board=try XCTUnwrap(json["board"] as? [String:Any])
        XCTAssertNil(board["toolFavorites"])
        XCTAssertEqual(try LayoutFile.decode(bytes).board,original)
        let fixtures:[[String]]=[[],["timer","aiLimits"],["timer","aiLimits","clock","clock"]]
        for names in fixtures {
            board["toolFavorites"]=names
            json["board"]=board
            let updated=try LayoutFile.decode(JSONSerialization.data(withJSONObject:json))
            XCTAssertEqual(updated.board?.favorites,original.favorites)
            XCTAssertEqual(updated.board?.toolFavorites,names.contains("clock") ? Set([Kind.clock]):nil)
            XCTAssertNil(updated.quarantine)
        }
    }
}
