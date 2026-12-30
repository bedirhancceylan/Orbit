import XCTest
import CoreGraphics
import AppKit
@testable import Desk

final class LensSelectionTests:XCTestCase {
    private func pdf(_ properties:[String:Any]=[:])throws->Data {
        let data=NSMutableData()
        let sink=try XCTUnwrap(CGDataConsumer(data:data))
        var rect=CGRect(x:0,y:0,width:120,height:96)
        let context=try XCTUnwrap(CGContext(consumer:sink,mediaBox:&rect,properties as CFDictionary))
        for _ in 1...8 {
            context.beginPDFPage(nil)
            context.setFillColor(CGColor(gray:0.6,alpha:1))
            context.fill(rect)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    @MainActor func testSelectedWordsOnlyAndPhysicalPageInBothLanguages() throws {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        for english in [false,true] {
            OrbitLanguage.english=english
            let words=english ? "Keep light constant":"Işığı sabit tut"
            let page=LensPage(page:7,count:8,text:"🌙 "+words+"\nAnother line.")
            let range=(page.text as NSString).range(of:words)
            XCTAssertEqual(page.quote(range,isPDF:true),words+(english ? "\nPDF p. 7":"\nPDF s. 7"))
            XCTAssertNil(page.quote(range,isPDF:false))
            XCTAssertNil(page.quote(NSRange(location:0,length:0),isPDF:true))
            XCTAssertNil(page.quote(NSRange(location:NSNotFound,length:4),isPDF:true))
            XCTAssertNil(page.quote(NSRange(location:0,length:Int.max),isPDF:true))
            XCTAssertNil(page.quote(NSRange(location:1,length:1),isPDF:true))
        }
    }

    @MainActor func testExplicitSelectionCommandCannotCopyOldPage() {
        _=NSApplication.shared
        let page=LensPage(page:7,count:8,text:"Keep light constant\nOther words")
        let view=LensSelectionView(frame:.init(x:0,y:0,width:220,height:90))
        var selectedPage=7
        var writes=[String]()
        view.string=page.text
        view.page=page
        view.active={selectedPage==7}
        view.write={writes.append($0);return true}
        view.setSelectedRange(NSRange(location:0,length:19))
        XCTAssertNotNil(view.selectedQuote)
        XCTAssertTrue(writes.isEmpty)
        selectedPage=8
        view.copyWithPage()
        XCTAssertTrue(writes.isEmpty)
        selectedPage=7
        view.copyWithPage()
        XCTAssertEqual(writes,["Keep light constant\n"+orbitText("PDF s. 7","PDF p. 7")])
        view.clearSelection()
        view.copyWithPage()
        XCTAssertEqual(writes.count,1)
        XCTAssertEqual(view.string,"")
    }

    func testProtectedAndOversizeInputsNeverEnterRecognition() throws {
        var calls=0
        let blocked=try pdf([kCGPDFContextOwnerPassword as String:"fixture-owner",
                             kCGPDFContextUserPassword as String:"fixture-user"])
        let restricted=try pdf([kCGPDFContextOwnerPassword as String:"fixture-owner",
                                kCGPDFContextAllowsCopying as String:false])
        for (data,expected) in [(blocked,LensPage.Problem.locked),(restricted,.copyRestricted),
                                (Data(count:LensPage.fileLimit+1),.tooLarge)] {
            XCTAssertThrowsError(try LensPage.readPDF(data,page:7){_ in calls+=1;return ""}) {
                XCTAssertEqual($0 as? LensPage.Problem,expected)
            }
        }
        XCTAssertEqual(calls,0)
    }

    func testTextLimitCheckedBeforeTrimmingAndOCRIsLocalToOnePage() throws {
        let text=String(repeating:"ı",count:LensPage.textLimit/2)
        XCTAssertEqual(try LensPage.checked(text),text)
        XCTAssertThrowsError(try LensPage.checked(text+" ")){
            XCTAssertEqual($0 as? LensPage.Problem,.longText)
        }
        let data=try pdf()
        var calls=0
        let page=try LensPage.readPDF(data,page:7){_ in calls+=1;return "  Fixture  "}
        XCTAssertEqual(calls,1)
        XCTAssertEqual(page.page,7)
        XCTAssertEqual(page.count,8)
        XCTAssertEqual(page.text,"Fixture")
        XCTAssertNotNil(page.thumbnail)
        XCTAssertThrowsError(try LensPage.readPDF(data,page:9){_ in calls+=1;return ""})
        XCTAssertEqual(calls,1)
    }
}
