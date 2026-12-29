import XCTest
import CoreGraphics
@testable import Desk

final class ShelfPaletteTests:XCTestCase {
    private func image(_ stripes:[Int?],width:Int=100)throws->CGImage {
        let space=try XCTUnwrap(CGColorSpace(name:CGColorSpace.sRGB))
        let ctx=try XCTUnwrap(CGContext(data:nil,width:width,height:32,bitsPerComponent:8,bytesPerRow:0,
            space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.clear(CGRect(x:0,y:0,width:width,height:32))
        let step=width/stripes.count
        for (i,element) in stripes.enumerated() {
            guard let c=element else{continue}
            func value(_ shift:Int)->CGFloat {CGFloat((c>>shift)&255)/255}
            let color=try XCTUnwrap(CGColor(colorSpace:space,components:[value(16),value(8),value(0),1]))
            ctx.setFillColor(color)
            ctx.fill(CGRect(x:i*step,y:0,width:step,height:32))
        }
        return try XCTUnwrap(ctx.makeImage())
    }
    func testDominantMedoidsAndWeightsAreDeterministic()throws {
        let source=try image([0xff0000,0xff0000,0xff0000,0xff0000,0x00ff00,0x00ff00,0x0000ff,0x0000ff,0xffff00,0x00ffff])
        let colors=try ShelfPalette.colors(in:source)
        XCTAssertEqual(colors.count,5)
        XCTAssertEqual(colors.first?.hex,"#FF0000")
        XCTAssertEqual(colors.first?.weight ?? 0,0.4,accuracy:0.001)
        XCTAssertEqual(colors.reduce(0){$0+$1.weight},1,accuracy:0.001)
        XCTAssertEqual(Set(colors.map(\.hex)),["#FF0000","#00FF00","#0000FF","#FFFF00","#00FFFF"])
        XCTAssertEqual(try ShelfPalette.colors(in:source),colors)
    }
    func testTransparentPixelsAndMonochromeImagesDoNotInventColors()throws {
        let source=try image([nil,nil,nil,0x112233])
        XCTAssertEqual(try ShelfPalette.colors(in:source),[.init(rgb:0x112233,weight:1)])
        XCTAssertThrowsError(try ShelfPalette.colors(in:image([nil])))
        XCTAssertThrowsError(try ShelfPalette.colors(in:image([0x00ffff],width:129)))
        XCTAssertThrowsError(try ShelfPalette.extract(XCTUnwrap(URL(string:"https://example.invalid/photo.jpg"))))
    }
    func testLocalExtractionReturnsSixDigitUppercaseHEXAndPreservesSource()throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:directory)}
        let url=directory.appendingPathComponent("Swatch.png")
        let data=try WorkImageEngine.encode(image([0x0000fa]),type:.png)
        try data.write(to:url)
        let rows=try ShelfPalette.extract(url)
        XCTAssertEqual(rows.map(\.hex),["#0000FA"])
        XCTAssertEqual(try Data(contentsOf:url),data)
    }
}
