import XCTest
import CoreGraphics
import UniformTypeIdentifiers
@testable import Desk

final class ShelfPacketTests:XCTestCase {
    private let imageURL=URL(fileURLWithPath:"/Example/Atlas.png",isDirectory:false)
    private let pdfURL=URL(fileURLWithPath:"/Example/Journal.pdf",isDirectory:false)
    private func imageData()throws->Data {
        let ctx=try XCTUnwrap(CGContext(data:nil,width:180,height:240,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red:1,green:0,blue:0,alpha:1))
        ctx.fill(CGRect(x:0,y:0,width:180,height:240))
        return try WorkImageEngine.encode(XCTUnwrap(ctx.makeImage()),type:.png)
    }
    private func pdfData(count:Int=2,protected:Bool=false)throws->Data {
        let bytes=NSMutableData()
        let sink=try XCTUnwrap(CGDataConsumer(data:bytes))
        var rect=CGRect(x:0,y:0,width:300,height:200)
        let info:[String:Any]=protected ? [kCGPDFContextOwnerPassword as String:"fixture-owner",kCGPDFContextUserPassword as String:"fixture-user"] : [:]
        let ctx=try XCTUnwrap(CGContext(consumer:sink,mediaBox:&rect,info as CFDictionary))
        for _ in 0..<count {
            ctx.beginPDFPage(nil)
            ctx.setFillColor(CGColor(red:0,green:1,blue:0,alpha:1))
            ctx.fill(rect)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return bytes as Data
    }
    func testOrderPageCountsAndImageScale()throws {
        let cover=try ShelfPacket.inspect(url:imageURL,data:imageData())
        let doc=try ShelfPacket.inspect(url:pdfURL,data:pdfData())
        XCTAssertEqual(doc.pages,2)
        XCTAssertEqual(cover.pages,1)
        XCTAssertNotNil(cover.thumbnail)
        XCTAssertNotNil(doc.thumbnail)
        let output=try ShelfPacket.assemble([doc,cover,doc])
        let pdf=try XCTUnwrap(CGPDFDocument(XCTUnwrap(CGDataProvider(data:output as CFData))))
        XCTAssertEqual(pdf.numberOfPages,5)
        let widths=(1...pdf.numberOfPages).compactMap{pdf.page(at:$0)?.getBoxRect(.mediaBox).width}
        XCTAssertEqual(widths,[300,300,90,300,300])
    }
    func testEncryptedOversizeAndInvalidFilesDoNotProducePackets()throws {
        XCTAssertThrowsError(try ShelfPacket.inspect(url:pdfURL,data:pdfData(protected:true))) {error in
            XCTAssertEqual(error as? ShelfMedia.Issue,.locked)
        }
        XCTAssertThrowsError(try ShelfPacket.inspect(url:pdfURL,data:pdfData(count:121)))
        XCTAssertThrowsError(try ShelfPacket.inspect(url:imageURL,data:Data("not an image".utf8)))
        XCTAssertThrowsError(try ShelfPacket.assemble([]))
        let doc=try ShelfPacket.inspect(url:pdfURL,data:pdfData(count:31))
        XCTAssertThrowsError(try ShelfPacket.assemble(Array(repeating:doc,count:4)))
        XCTAssertThrowsError(try ShelfPacket.assemble(Array(repeating:doc,count:17)))
        XCTAssertFalse(ShelfPacket.supports(try XCTUnwrap(URL(string:"https://example.invalid/image.png"))))
    }
    func testSnapshotIsLocalAndAtomicSaveNeverReplacesSourcesOrOtherFiles()throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:directory)}
        let first=directory.appendingPathComponent("Cover.png"),second=directory.appendingPathComponent("Text.pdf")
        let output=directory.appendingPathComponent("Packet.pdf")
        let symlink=directory.appendingPathComponent("Alias.pdf")
        let pdf=try pdfData()
        try imageData().write(to:first)
        try pdf.write(to:second)
        try FileManager.default.createSymbolicLink(at:symlink,withDestinationURL:second)
        XCTAssertThrowsError(try ShelfMedia.read(symlink))
        XCTAssertThrowsError(try ShelfMedia.read(first,limit:8))
        let rows=ShelfPacket.scan([first,second])
        XCTAssertEqual(rows.map(\.pages),[1,2])
        let bytes=try ShelfPacket.assemble(rows)
        XCTAssertThrowsError(try ShelfPacket.writeNew(bytes,to:second,sources:[first,second]))
        XCTAssertThrowsError(try ShelfPacket.writeNew(bytes,to:symlink,sources:[first,second]))
        XCTAssertEqual(try Data(contentsOf:second),pdf)
        try ShelfPacket.writeNew(bytes,to:output,sources:[first,second])
        XCTAssertThrowsError(try ShelfPacket.writeNew(pdf,to:output,sources:[first,second]))
        XCTAssertEqual(try Data(contentsOf:output),bytes)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:directory.path).count,4)
    }
}
