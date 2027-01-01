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

    /// A reading from yesterday must not look like one from today.
    @MainActor func testAnOldReadingNamesItsDay() throws {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        let zone=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        func at(_ text:String) throws->Date {try XCTUnwrap(ISO8601DateFormatter().date(from:text+"+03:00"))}
        let read=try at("2026-12-28T14:32:00")
        func stamp(_ now:String) throws->String {LimitClock.stamp(read,at:try at(now),zone:zone)}
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        XCTAssertEqual(try stamp("2026-12-28T23:59:59"),"14:32")
        XCTAssertEqual(try stamp("2026-12-29T00:00:00"),"dün 14:32")
        XCTAssertEqual(try stamp("2026-12-29T14:32:00"),"dün 14:32")
        XCTAssertEqual(try stamp("2026-12-30T09:00:00"),"28 Ara 14:32")
        XCTAssertEqual(try stamp("2027-01-02T09:00:00"),"28 Ara 2026 14:32")
        OrbitLanguage.snapshot=OrbitFormat(choice:.english)
        XCTAssertTrue(try stamp("2026-12-29T09:00:00").hasPrefix("yesterday "))
        // The region decides which of the two comes first.
        let words=try stamp("2026-12-30T09:00:00")
        XCTAssertTrue(words.hasPrefix("Dec 28 ") || words.hasPrefix("28 Dec "),words)
        // The help of the rings says the same.
        XCTAssertEqual(LimitClock.age(read,at:read+2*86400),LimitClock.stamp(read,at:read+2*86400))
        XCTAssertEqual(LimitClock.age(read,at:read+12),"12s ago")
    }
}
