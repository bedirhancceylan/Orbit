import XCTest
@testable import Desk

final class InkLimitPresentationTests:XCTestCase {
    func testExpiredAndExhaustedUseTheSameOrderAndResetOnBothFaces() {
        let now=Date(timeIntervalSince1970:1_800_000_000)
        let reading=LimitReading(windows:[.init(minutes:300,remaining:75,reset:now+60),
                                          .init(minutes:10080,remaining:0,reset:now+120)],date:now)
        let expired=reading.presentation(at:now+60)
        guard case .limits(let ink)=reading.ink(at:now+60) else {return XCTFail()}
        XCTAssertEqual(ink.map(\.remaining),expired.map(\.remaining))
        XCTAssertEqual(ink.map(\.renewal),expired.map(\.renewal))
        XCTAssertEqual(ink.map(\.refreshing),expired.map(\.refreshing))
        XCTAssertEqual(ink.map(\.window),[1,0])
        XCTAssertEqual(ink.map(\.remaining),[0,nil])
    }

    func testEveryShareSaysWhoseItIsAndThatItIsLeft() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        let now=Date(timeIntervalSince1970:1_800_000_000)
        let reading=LimitReading(windows:[.init(minutes:300,remaining:68,reset:nil),.init(minutes:10080,remaining:42,reset:nil)],date:now)
        for (choice,words) in [(OrbitLanguageChoice.turkish,["%68 kaldı","%42 kaldı"]),(.english,["68% left","42% left"])] {
            OrbitLanguage.snapshot=OrbitFormat(choice:choice,region:Locale(identifier:choice == .turkish ? "tr_TR":"en_US"))
            for provider in [LimitProvider.codex,.claude] {
                guard case .limits(let rings)=reading.ink(at:now,provider:provider) else {return XCTFail()}
                XCTAssertEqual(rings.map(\.spoken),zip(rings,words).map{provider.name+", "+$0.label+", "+$1})
            }
            XCTAssertNil(LimitWindowDisplay.left(nil))
            XCTAssertNil(LimitWindowDisplay.left(101))
            XCTAssertFalse(InkQuota(label:"",remaining:nil,renewal:nil,refreshing:true).spoken.contains("—"))
        }
        XCTAssertEqual(LimitProvider.codex.name,"Codex")
    }
}
