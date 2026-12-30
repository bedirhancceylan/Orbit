import XCTest
import CoreGraphics
@testable import Desk

final class ShelfReviewTests:XCTestCase {
    private func temp()->URL {FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)}
    private func pdf(_ count:Int,width:CGFloat=200)throws->Data {
        let data=NSMutableData()
        var box=CGRect(x:0,y:0,width:width,height:300)
        let sink=try XCTUnwrap(CGDataConsumer(data:data))
        let ctx=try XCTUnwrap(CGContext(consumer:sink,mediaBox:&box,nil))
        for index in 0..<count {
            ctx.beginPDFPage(nil)
            ctx.setFillColor(CGColor(gray:CGFloat(index%2)*0.6,alpha:1))
            ctx.fill(box)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return data as Data
    }

    func testOrderRangesSinglePageAndConfirmationAfterEveryChange() throws {
        let folder=temp()
        let inputs=try [3,1,2].enumerated().map {index,count in
            try ShelfPacket.inspect(url:folder.appendingPathComponent("\(index).pdf"),data:pdf(count,width:CGFloat(200+index)))
        }
        let blocked=ShelfPacket.Entry(url:folder.appendingPathComponent("blocked.pdf"),data:Data(),pages:0,thumbnail:nil,issue:.locked)
        var review=ShelfPacket.Review(inputs+[blocked])
        XCTAssertFalse(review.ready)
        XCTAssertEqual(review.excluded.map(\.id),[blocked.id])
        review.acceptExclusions()
        XCTAssertTrue(review.ready)
        review.focus(inputs[1].id)
        XCTAssertNil(review.focused?.lastThumbnail)
        XCTAssertNotNil(inputs[0].lastThumbnail)
        review.move(by:-1)
        XCTAssertFalse(review.ready)
        XCTAssertFalse(review.canMove(by:-1))
        XCTAssertEqual(review.included.map(\.pages),[1,3,2])
        XCTAssertEqual(review.included.map{review.range(for:$0.id)},[1...1,2...4,5...6])
        XCTAssertEqual(review.rows.map(\.id),inputs.map(\.id)+[blocked.id])
        review.acceptExclusions()
        review.toggle(inputs[0].id)
        XCTAssertFalse(review.ready)
        XCTAssertEqual(review.pages,3)
        review.acceptExclusions()
        review.toggle(inputs[1].id)
        review.toggle(inputs[2].id)
        review.acceptExclusions()
        XCTAssertEqual(review.pages,0)
        XCTAssertFalse(review.ready)
    }

    func testSnapshotSurvivesReorderingAndLaterSourceReplacement() throws {
        let base=temp(),fm=FileManager.default
        defer {try? fm.removeItem(at:base)}
        try fm.createDirectory(at:base,withIntermediateDirectories:true)
        let a=base.appendingPathComponent("A.pdf"),b=base.appendingPathComponent("B.pdf")
        let c=base.appendingPathComponent("C.txt")
        try pdf(3,width:220).write(to:a)
        try pdf(1,width:190).write(to:b)
        var review=ShelfPacket.Review(ShelfPacket.scan([a,b,c]))
        XCTAssertEqual(review.excluded.first?.issue,.unsupported)
        let replacement=try pdf(8)
        try replacement.write(to:a,options:.atomic)
        try fm.removeItem(at:b)
        review.focus(b)
        review.move(by:-1)
        review.acceptExclusions()
        XCTAssertTrue(review.ready)
        let result=try ShelfPacket.assemble(review.included)
        let output=try XCTUnwrap(CGPDFDocument(XCTUnwrap(CGDataProvider(data:result as CFData))))
        XCTAssertEqual(output.numberOfPages,4)
        XCTAssertEqual(output.page(at:1)?.getBoxRect(.mediaBox).width,190)
        XCTAssertEqual(output.page(at:2)?.getBoxRect(.mediaBox).width,220)
        XCTAssertEqual(try Data(contentsOf:a),replacement)
    }

    func testBoundariesAreInclusiveAndExcessIsVisible() throws {
        let base=temp()
        func entry(_ index:Int,_ data:Data=Data([1]),_ pages:Int=1)->ShelfPacket.Entry {
            .init(url:base.appendingPathComponent("\(index).pdf"),data:data,pages:pages,thumbnail:nil)
        }
        let count=ShelfPacket.Review((0..<17).map{entry($0)})
        XCTAssertEqual(count.included.count,16)
        XCTAssertEqual(count.excluded.count,1)
        let chunk=Data(count:24*1024*1024)
        let bytes=ShelfPacket.Review((0..<4).map{entry($0,chunk)}+[entry(4)])
        XCTAssertEqual(bytes.included.count,4)
        XCTAssertEqual(bytes.excluded.count,1)
        XCTAssertFalse(ShelfPacket.Review([entry(0,Data(count:chunk.count+1))]).ready)
        XCTAssertTrue(ShelfPacket.Review([entry(0,Data([1]),120)]).ready)
        XCTAssertFalse(ShelfPacket.Review([entry(0,Data([1]),121)]).ready)
        XCTAssertTrue(ShelfMedia.acceptsPixels(width:8000,height:6000))
        XCTAssertFalse(ShelfMedia.acceptsPixels(width:8001,height:6000))
        XCTAssertFalse(ShelfMedia.acceptsPixels(width:Int.max,height:0))
    }

    func testDiskFullAndPartialWriterLeaveNothingBehind() throws {
        let base=temp(),fm=FileManager.default
        defer {try? fm.removeItem(at:base)}
        try fm.createDirectory(at:base,withIntermediateDirectories:true)
        let target=base.appendingPathComponent("New.pdf")
        let bytes=try pdf(1)
        for throwsError in [true,false] {
            XCTAssertThrowsError(try ShelfPacket.writeNew(bytes,to:target,sources:[]) {handle,data in
                try handle.write(contentsOf:data.prefix(10))
                if throwsError {throw CocoaError(.fileWriteOutOfSpace)}
            })
            XCTAssertEqual(try fm.contentsOfDirectory(atPath:base.path),[])
        }
    }

    func testExactDocumentAndPageLimitsWithLocalPDFs() throws {
        let folder=temp()
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:folder)}
        let bytes=try pdf(1)
        let urls=(1...17).map{folder.appendingPathComponent("\($0).pdf")}
        for url in urls {try bytes.write(to:url)}
        let selection=ShelfPacket.Review(ShelfPacket.scan(urls))
        XCTAssertEqual(selection.included.count,16)
        XCTAssertEqual(selection.excluded.map(\.issue),[.tooMany])
        XCTAssertFalse(selection.ready)
        for url in urls {XCTAssertEqual(try Data(contentsOf:url),bytes)}
        let document=try ShelfPacket.inspect(url:urls[0],data:pdf(120))
        XCTAssertEqual(document.pages,120)
        XCTAssertThrowsError(try ShelfPacket.inspect(url:urls[1],data:pdf(121))) {
            XCTAssertEqual($0 as? ShelfMedia.Issue,.tooMany)
        }
    }

    func testCancellationAndDestinationRaceLeaveNoPartialFile()async throws {
        let folder=temp(),fm=FileManager.default
        try fm.createDirectory(at:folder,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:folder)}
        let name=folder.appendingPathComponent("Output.pdf")
        let bytes=try pdf(3)
        let result=await Task.detached {
            try ShelfPacket.writeNew(bytes,to:name,sources:[]) {handle,data in
                try handle.write(contentsOf:data)
                withUnsafeCurrentTask {$0?.cancel()}
            }
        }.result
        if case .success=result {XCTFail("Cancelled output was installed")}
        XCTAssertEqual(try fm.contentsOfDirectory(atPath:folder.path),[])
        let other=try pdf(1,width:314)
        XCTAssertThrowsError(try ShelfPacket.writeNew(bytes,to:name,sources:[]) {handle,data in
            try handle.write(contentsOf:data)
            try other.write(to:name)
        })
        XCTAssertEqual(try fm.contentsOfDirectory(atPath:folder.path),[name.lastPathComponent])
        XCTAssertEqual(try Data(contentsOf:name),other)
    }
}
