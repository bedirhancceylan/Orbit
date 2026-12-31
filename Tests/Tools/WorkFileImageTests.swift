import XCTest
import CoreGraphics
@testable import Desk

final class WorkFileImageTests:XCTestCase {
    func testDecodingAndNoOverwrite()throws {
        XCTAssertEqual(try WorkImageEngine.safeSize(width:8000,height:6000,side:nil),8000)
        XCTAssertThrowsError(try WorkImageEngine.safeSize(width:8001,height:6000,side:nil))
        XCTAssertEqual(try WorkImageEngine.safeSize(width:8001,height:6000,side:1200),1200)
        XCTAssertThrowsError(try WorkImageEngine.safeSize(width:8001,height:6000,side:8001))
        let file=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:file)}
        let input=Data([1,2,3])
        try input.write(to:file)
        XCTAssertThrowsError(try WorkImageEngine.save(Data([4]),to:file,source:file))
        XCTAssertThrowsError(try WorkImageEngine.save(Data([5]),to:file,source:nil))
        XCTAssertEqual(try Data(contentsOf:file),input)
    }
    /// A full disk stops the writing half way. Neither half a picture nor a
    /// hidden copy may stay in the folder, and the name is free for another try.
    func testAnInterruptedSaveLeavesNothingBehind()throws {
        struct Full:Error {}
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:folder)}
        let file=folder.appendingPathComponent("Orbit.png"),data=Data(repeating:7,count:4096)
        XCTAssertThrowsError(try WorkImageEngine.save(data,to:file,source:nil) {handle,data in
            try handle.write(contentsOf:data.prefix(2048))
            throw Full()
        })
        XCTAssertThrowsError(try WorkImageEngine.save(data,to:file,source:nil) {handle,data in
            try handle.write(contentsOf:data.prefix(2048))
        })
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:folder.path),[])
        try WorkImageEngine.save(data,to:file,source:nil)
        XCTAssertEqual(try Data(contentsOf:file),data)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:folder.path),["Orbit.png"])
    }
    /// The way for a volume without an exclusive rename.
    func testClaimingANameNeverReplacesAFile()throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:folder)}
        let staged=folder.appendingPathComponent(".staged"),target=folder.appendingPathComponent("Orbit.png")
        func claim()->Int32 {
            staged.withUnsafeFileSystemRepresentation {from in
                target.withUnsafeFileSystemRepresentation {to in ShelfPacket.claim(from!,to!)}
            }
        }
        try Data([1]).write(to:staged)
        XCTAssertEqual(claim(),0)
        XCTAssertEqual(try Data(contentsOf:target),Data([1]))
        XCTAssertFalse(FileManager.default.fileExists(atPath:staged.path))
        try Data([2]).write(to:staged)
        XCTAssertEqual(claim(),-1)
        XCTAssertEqual(try Data(contentsOf:target),Data([1]))
        XCTAssertTrue(FileManager.default.fileExists(atPath:staged.path))
    }
    func testOnlyRequestedPDFPageRenders()throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".pdf")
        defer {try? FileManager.default.removeItem(at:url)}
        var box=CGRect(x:0,y:0,width:100,height:100)
        let context=try XCTUnwrap(CGContext(url as CFURL,mediaBox:&box,nil))
        for index in 1...3 {
            context.beginPDFPage(nil)
            context.setFillColor(CGColor(gray:CGFloat(index)/4,alpha:1))
            context.fill(box)
            context.endPDFPage()
        }
        context.closePDF()
        let (third,total)=try WorkImageEngine.renderPDF(url,page:3)
        XCTAssertEqual(total,3)
        XCTAssertEqual(third.width,200)
        let (first,_)=try WorkImageEngine.renderPDF(url,page:1)
        XCTAssertNotEqual(try WorkImageEngine.encode(third,type:.png),try WorkImageEngine.encode(first,type:.png))
        XCTAssertThrowsError(try WorkImageEngine.renderPDF(url,page:4))
    }
}
