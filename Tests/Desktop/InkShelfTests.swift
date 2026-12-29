import XCTest
@testable import Desk

final class InkShelfTests:XCTestCase {
    func testOnlyAbsoluteLocalFilesAndWebLinksAreAccepted()throws {
        let items=ShelfItems(paths:[],links:[])
        for text in ["file://server/Users/example/a.pdf","file://localhost/","file:///tmp/a%00.pdf",
                     "https://user:pass@example.invalid","data:text/html,private","mailto:name@example.invalid",
                     "custom:open","javascript:alert(1)","file:///tmp/a.pdf?token=test","relative"] {
            XCTAssertNil(ShelfItems.valid(try XCTUnwrap(URL(string:text))),text)
        }
        let url=URL(fileURLWithPath:"/Example/Ödev A.pdf",isDirectory:false)
        let link=try XCTUnwrap(URL(string:"https://example.invalid/study?test=1"))
        XCTAssertEqual(items.additions([url,url,link,url,link]),[url,link])
        XCTAssertEqual(ShelfItems(paths:[url.path],links:[link]).title(at:1),"example.invalid")
        XCTAssertTrue(ShelfItems(paths:[url.path],links:[link]).additions([link,url]).isEmpty)
    }

    func testBatchCapWrapAndSafeThumbnailFallback()throws {
        let list=ShelfItems(paths:[],links:[])
        XCTAssertEqual(list.index(nil,offset:-1),0)
        let urls=(0..<60).map{URL(fileURLWithPath:"/Example/\($0).pdf",isDirectory:false)}
        let added=list.additions(urls)
        XCTAssertEqual(added,Array(urls.prefix(48)))
        let full=ShelfItems(paths:added.map(\.path),links:[])
        XCTAssertTrue(full.additions([urls[59]]).isEmpty)
        XCTAssertEqual(full.index(urls[47],offset:1),0)
        XCTAssertEqual(full.index(urls[0],offset:-1),47)
        XCTAssertFalse(ShelfItems.previewable(try XCTUnwrap(URL(string:"https://example.invalid/test.jpg"))))
        XCTAssertFalse(ShelfItems.previewable(URL(fileURLWithPath:"/Example/notAnImage.command",isDirectory:false)))
    }

    @MainActor func testShelfUsesLocalFilesStoreAndNeverModifiesTheOriginal()throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:directory)}
        let desk=Desktop(file:LayoutFile(url:directory.appendingPathComponent("Layout.json")))
        let source=directory.appendingPathComponent("Example.md")
        let data=Data("Sample".utf8)
        try data.write(to:source)
        let web=try XCTUnwrap(URL(string:"https://example.invalid/study?sample=private"))
        let fresh=InkDesign.shelf.draft(desk)
        XCTAssertTrue(fresh.personalPaths.isEmpty)
        XCTAssertNil(desk.draft(.files).inkDesign)
        let tile=Tile(fresh.record)
        tile.parkPersonal([source,source,web])
        XCTAssertEqual(tile.personalPaths,[source.path])
        XCTAssertEqual(Tile(tile.record).personalPaths,[source.path])
        XCTAssertFalse(tile.options.values.contains{$0.contains("private")})
        tile.unparkShelf(source)
        XCTAssertEqual(tile.personalPaths,[])
        XCTAssertEqual(try Data(contentsOf:source),data)
        XCTAssertTrue(desk.catalog("finder",group:.all).contains(.ink(.shelf)))
        XCTAssertTrue(desk.catalog("",group:.workspace).contains(.ink(.shelf)))
        CatalogEntry.ink(.shelf).toggleFavorite(in:desk)
        XCTAssertTrue(desk.catalog("File Dock",group:.favorites).contains(.ink(.shelf)))
    }
}
