import XCTest
@testable import Desk

final class LimitClockTests:XCTestCase {
    @MainActor func testTenTicksUseTheSameReadingAndResetAtTheBoundary() throws {
        let start=Date(timeIntervalSince1970:1_800_000_000)
        let report=LimitReading(windows:[.init(minutes:300,remaining:21,reset:start+63),
                                         .init(minutes:10080,remaining:42,reset:start+3600)],date:start)
        for i in 0..<10 {
            let now=start+Double(i)
            guard case .limits(let quotas)=report.ink(at:now) else{return XCTFail("missing quota")}
            XCTAssertEqual(quotas.compactMap{$0.remaining},[21,42])
            XCTAssertEqual(quotas[0].countdown,String(format:"00:%02d:%02d",(63-i)/60,(63-i)%60))
            XCTAssertEqual(quotas[0].age,LimitClock.age(start,at:now))
            XCTAssertEqual(quotas[1].countdown,LimitClock.remaining(until:report.weekly(at:now)?.reset,at:now))
        }
        guard case .limits(let quotas)=report.ink(at:start+63) else{return XCTFail("missing quota")}
        XCTAssertNil(quotas.first?.countdown)
        XCTAssertNil(quotas.first?.remaining)
        XCTAssertEqual(quotas.last?.remaining,42)
        XCTAssertTrue(quotas.first!.refreshing)
    }

    func testRetryAndMissingReset() {
        let now=Date(timeIntervalSince1970:1_800_000_000)
        XCTAssertNil(LimitClock.remaining(until:nil,at:now))
        XCTAssertNil(LimitClock.remaining(until:now-0.1,at:now))
        XCTAssertEqual(LimitClock.remaining(until:now+0.1,at:now),"00:00:01")
        XCTAssertEqual(LimitClock.remaining(until:now+86400,at:now)?.suffix(8),"00:00:00")
        XCTAssertNil(LimitClock.retry(now,at:now))
        XCTAssertTrue(LimitClock.retry(now+12,at:now)?.contains("12")==true)
    }
}
