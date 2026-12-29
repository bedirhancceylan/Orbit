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
}
