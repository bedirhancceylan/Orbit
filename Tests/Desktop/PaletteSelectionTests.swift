import XCTest
import CoreGraphics
@testable import Desk

final class PaletteSelectionTests:XCTestCase {
    func testSelectingAndClosingNeverWriteWithoutAnExplicitCopy() {
        let colors=[ShelfSwatch(rgb:0x168AD3,weight:0.6),ShelfSwatch(rgb:0x061934,weight:0.4)]
        var writes=[String]()
        var choice=ShelfPaletteChoice()
        XCTAssertEqual(choice.current(colors),colors.first)
        choice.select(colors[1])
        XCTAssertEqual(choice.current(colors),colors.last)
        XCTAssertNil(choice.copied)
        XCTAssertTrue(writes.isEmpty)
        choice.copy(colors){writes.append($0);return true}
        XCTAssertEqual(writes,["#061934"])
        XCTAssertEqual(choice.copied,writes.first)
        choice.select(colors[0])
        XCTAssertNil(choice.copied)
        choice.clearFeedback()
        XCTAssertEqual(choice.current(colors),colors.first)
        XCTAssertEqual(writes,["#061934"])
    }

    func testEmptyPaletteOrFailedWriteCannotClaimSuccess() {
        let one=[ShelfSwatch(rgb:0x14231C,weight:1)]
        var choice=ShelfPaletteChoice()
        choice.copy([]){_ in XCTFail("Not a color");return false}
        XCTAssertNil(choice.current([]))
        XCTAssertNil(choice.copied)
        choice.copy(one){_ in true}
        XCTAssertEqual(choice.copied,"#14231C")
        choice.copy(one){_ in false}
        XCTAssertNil(choice.copied)
    }

    func testPreviewAndSwatchesShareOneGeneratedImage()throws {
        let space=try XCTUnwrap(CGColorSpace(name:CGColorSpace.sRGB))
        let context=try XCTUnwrap(CGContext(data:nil,width:80,height:40,bitsPerComponent:8,bytesPerRow:0,
            space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:directory)}
        let file=directory.appendingPathComponent("Split.png")
        context.clear(.init(x:0,y:0,width:80,height:40))
        try WorkImageEngine.encode(XCTUnwrap(context.makeImage()),type:.png).write(to:file)
        XCTAssertThrowsError(try ShelfPalette.preview(file))
        for index in 0..<2 {
            context.setFillColor(try XCTUnwrap(CGColor(colorSpace:space,components:[CGFloat(index),0,CGFloat(1-index),1])))
            context.fill(.init(x:index*40,y:0,width:40,height:40))
        }
        let bytes=try WorkImageEngine.encode(XCTUnwrap(context.makeImage()),type:.png)
        try bytes.write(to:file)
        let preview=try ShelfPalette.preview(file)
        XCTAssertEqual(preview.image.width,80)
        XCTAssertEqual(preview.image.height,40)
        XCTAssertEqual(Set(preview.colors.map(\.hex)),["#0000FF","#FF0000"])
        XCTAssertEqual(try Data(contentsOf:file),bytes)
    }
}
