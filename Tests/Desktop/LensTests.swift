import XCTest
import SwiftUI
import PDFKit
@testable import Desk

final class LensTests:XCTestCase {
    /// The line goes down the page and comes back to where it began, so no round starts with a jump.
    func testTheLineStaysOnThePage() {
        let way=(0...40).map {LensScanStage.place(Double($0)/40)}
        XCTAssertEqual(way[0],0.06,accuracy:1e-9)
        XCTAssertEqual(way[20],0.94,accuracy:1e-9)
        XCTAssertEqual(way[40],way[0],accuracy:1e-9)
        XCTAssertTrue(way.allSatisfy {$0>=0.06-1e-9 && $0<=0.94+1e-9})
    }

    @MainActor func testTheLensKeepsItsDistanceToTheEdge() throws {
        let ink=try CardMotionTests.ink(InkLens(live:false,sample:true).background(InkColor.hex(CardLook.ground)))
        XCTAssertEqual(ink.minX,CardLook.inset,accuracy:2)
        XCTAssertEqual(WidgetSize.wide.size.height-ink.maxY,CardLook.inset,accuracy:2)
    }

    @MainActor func testIdentityAndSearch() throws {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:dir)}
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        let desk=Desktop(file:LayoutFile(url:dir.appendingPathComponent("Layout.json")))
        let lens=InkDesign.lens.draft(desk)
        XCTAssertEqual(lens.inkDesign,.lens)
        XCTAssertEqual(Tile(lens.record).inkDesign,.lens)
        XCTAssertEqual(InkDesign.shelf.draft(desk).inkDesign,.shelf)
        XCTAssertNil(desk.draft(.files).inkDesign)
        XCTAssertTrue(desk.catalog("OCR",group:.all).contains(.ink(.lens)))
        XCTAssertTrue(desk.catalog("",group:.workspace).contains(.ink(.lens)))
        XCTAssertTrue(lens.personalPaths.isEmpty)
    }

    func testNeverFetchRemoteSourcesOrReadEmptyFiles()throws{
        XCTAssertThrowsError(try LensPage.read(XCTUnwrap(URL(string:"https://example.invalid/image.png")),page:1))
        XCTAssertThrowsError(try LensPage.read(XCTUnwrap(URL(string:"file://server/image.png")),page:1))
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".png")
        defer{try? FileManager.default.removeItem(at:file)}
        try Data().write(to:file)
        XCTAssertThrowsError(try LensPage.read(file,page:1))
        let handle=try FileHandle(forWritingTo:file)
        try handle.truncate(atOffset:65*1024*1024);try handle.close()
        XCTAssertThrowsError(try LensPage.read(file,page:1)){error in
            XCTAssertEqual(error as? LensPage.Problem,.tooLarge)
        }
    }

    @MainActor func testImageRecognitionAndPageNavigation() async throws{
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:dir)}
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        let image=dir.appendingPathComponent("Title.png")
        let pdf=dir.appendingPathComponent("Notes.pdf")
        let size=CGSize(width:960,height:300)
        let art=ImageRenderer(content:Text(verbatim:"ORBIT STUDIO 2048").font(.system(size:72,weight:.bold))
            .foregroundStyle(.black).frame(width:size.width,height:size.height).background(Color.white))
        let png=try WorkImageEngine.encode(XCTUnwrap(art.cgImage),type:.png)
        try png.write(to:image)
        let page=try await Task.detached { try LensPage.read(image,page:1) }.value
        XCTAssertTrue(page.text.uppercased().contains("ORBIT"))
        XCTAssertTrue(page.text.contains("2048"))
        XCTAssertGreaterThanOrEqual(page.words,2)
        XCTAssertThrowsError(try LensPage.read(image,page:2))
        var rect=CGRect(origin:.zero,size:size)
        let context=try XCTUnwrap(CGContext(pdf as CFURL,mediaBox:&rect,nil))
        for label in ["First section","Orbit second page"] {
            context.beginPDFPage(nil)
            let text=NSAttributedString(string:label,attributes:[.font:NSFont.systemFont(ofSize:35)])
            context.textPosition=CGPoint(x:30,y:140)
            CTLineDraw(CTLineCreateWithAttributedString(text),context)
            context.endPDFPage()
        }
        context.closePDF()
        let before=try Data(contentsOf:pdf)
        let second=try LensPage.read(pdf,page:2)
        XCTAssertEqual(second.count,2)
        XCTAssertEqual(second.text,"Orbit second page")
        XCTAssertEqual(second.words,3)
        XCTAssertEqual(try LensPage.read(pdf,page:1).text,"First section")
        XCTAssertThrowsError(try LensPage.read(pdf,page:3))
        XCTAssertEqual(before,try Data(contentsOf:pdf))
    }
}
