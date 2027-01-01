import XCTest
@testable import Desk

final class WorkPrivateTests:XCTestCase {
    @MainActor func testThePasswordSaysHowLongItIs() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        OrbitLanguage.english=false
        XCTAssertEqual(WorkSecret.count(20),"20 karakter")
        XCTAssertEqual(WorkSecret.label(20),"20 karakter")
        OrbitLanguage.english=true
        XCTAssertEqual(WorkSecret.count(32),"32 characters")
        XCTAssertEqual(WorkSecret.label(32),"32 chars","The whole word was cut off on the card")
        XCTAssertEqual(WorkSecret.lengths,8...32)
    }

    /// A new password lands within 0.28 s, and every length fits in the line that the card has for it.
    func testANewPasswordLandsFromTheFirstLetterToTheLast() {
        for count in [8,20,32] {
            XCTAssertLessThanOrEqual(CGFloat(count)*SecretRow.size(count)*0.62,280.001)
            XCTAssertGreaterThan(SecretRow.size(count),14)
            for run in stride(from:0.0,through:1,by:0.1) {
                let shares=(0..<count).map {SecretRow.share(run,$0,of:count)}
                XCTAssertEqual(shares,shares.sorted(by:>))
            }
            let landed=CardLook.Pace.arrive.rawValue/CardArrival.length+1e-9
            XCTAssertEqual(SecretRow.share(landed,count-1,of:count),1,accuracy:1e-6)
            XCTAssertEqual(SecretRow.share(0,0,of:count),0,accuracy:1e-9)
        }
    }

    @MainActor func testTheClipboardSaysWhetherItListens() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        OrbitLanguage.english=false
        XCTAssertEqual(WorkClipboard.state(active:true,count:3),"İzliyor · 3 metin")
        XCTAssertEqual(WorkClipboard.state(active:false,count:1),"Durduruldu · 1 metin")
        OrbitLanguage.english=true
        XCTAssertEqual(WorkClipboard.state(active:true,count:1),"Recording · 1 text")
        XCTAssertEqual(WorkClipboard.state(active:false,count:20),"Stopped · 20 texts")
    }

    func testClipboardOptInAndTwenty() {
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
        XCTAssertTrue(WorkPrivatePasteboard.blocked.contains("org.nspasteboard.ConcealedType"))
        XCTAssertTrue(WorkPrivatePasteboard.blocked.contains("org.nspasteboard.TransientType"))
    }
    func testStopKeepsTheClipboardListAndForgetLeavesNothing() {
        var store=WorkClipboardHistory()
        store.start(at:1)
        XCTAssertTrue(store.receive("first",at:2,blocked:false))
        XCTAssertTrue(store.receive("second",at:3,blocked:false))
        store.stop()
        XCTAssertFalse(store.active)
        XCTAssertEqual(store.items,["second","first"])
        XCTAssertFalse(store.receive("after",at:4,blocked:false))
        // Copying a row of the stopped list must not start the recording again.
        store.skip(to:5)
        XCTAssertFalse(store.active)
        XCTAssertFalse(store.receive("after",at:6,blocked:false))
        // What was copied in the meantime stays unread.
        store.start(at:6)
        XCTAssertFalse(store.receive("after",at:6,blocked:false))
        XCTAssertTrue(store.receive("third",at:7,blocked:false))
        XCTAssertEqual(store.items,["third","second","first"])
        store.clear(at:8)
        XCTAssertTrue(store.active)
        XCTAssertEqual(store.items,[])
        XCTAssertTrue(store.receive("fourth",at:9,blocked:false))
        for running in [true,false] {
            if !running {store.stop()}
            store.forget()
            XCTAssertFalse(store.active)
            XCTAssertEqual(store.items,[])
            store.start(at:10)
            XCTAssertTrue(store.receive("fifth",at:11,blocked:false))
        }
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
