import XCTest
@testable import Desk

final class WorkPrivateTests:XCTestCase {
    func testClipboardOptInTwentyAndStop() {
        var store=WorkClipboardHistory()
        XCTAssertFalse(store.receive("before",at:1,blocked:false))
        store.start(at:2)
        XCTAssertFalse(store.receive("old",at:2,blocked:false))
        for i in 1...21 {XCTAssertTrue(store.receive("text \(i)",at:2+i,blocked:false))}
        XCTAssertEqual(store.items.count,20)
        XCTAssertEqual(store.items.first,"text 21")
        XCTAssertEqual(store.items.last,"text 2")
        XCTAssertFalse(store.receive("concealed",at:24,blocked:true))
        XCTAssertFalse(store.receive(String(repeating:"x",count:65537),at:25,blocked:false))
        XCTAssertTrue(store.receive("text 3",at:26,blocked:false))
        XCTAssertEqual(store.items.count,20)
        XCTAssertEqual(store.items.first,"text 3")
        store.stop()
        XCTAssertFalse(store.active)
        XCTAssertEqual(store.items,[])
        XCTAssertFalse(store.receive("after",at:27,blocked:false))
        XCTAssertTrue(WorkPrivatePasteboard.blocked.contains("org.nspasteboard.ConcealedType"))
        XCTAssertTrue(WorkPrivatePasteboard.blocked.contains("org.nspasteboard.TransientType"))
    }
    @MainActor func testAPasswordSaysWhetherItWasCopied() {
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        OrbitLanguage.english=false
        XCTAssertEqual([nil,true,false].map {WorkSecret.copyTitle($0)},["Kopyala","Kopyalandı","Kopyalanamadı"])
        OrbitLanguage.english=true
        XCTAssertEqual([nil,true,false].map {WorkSecret.copyTitle($0)},["Copy","Copied","Couldn’t copy"])
    }
    func testComparisonGroupsAndLimits() throws {
        XCTAssertEqual(WorkDiff.changes(try XCTUnwrap(WorkDiff.compare("a  b","a b",words:true))),[])
        XCTAssertEqual(WorkDiff.changes(try XCTUnwrap(WorkDiff.compare("a  b","a b",words:false))),[0])
        XCTAssertEqual(WorkDiff.changes(try XCTUnwrap(WorkDiff.compare("a\nb\nc","A\nb\nC",words:false))),[0,3])
        XCTAssertEqual(WorkDiff.changes(try XCTUnwrap(WorkDiff.compare("","a\nb",words:false))),[0])
        XCTAssertNil(WorkDiff.compare(String(repeating:"x",count:131_073),"",words:false))
        XCTAssertNil(WorkDiff.compare(String(repeating:"x\n",count:1601),"",words:false))
    }
}
