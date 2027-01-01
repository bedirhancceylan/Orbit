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

    /// A week needs no seconds. They come back only as minutes, and a minute that has begun still counts.
    func testTheShortSpanNamesTwoUnitsAtMost() {
        let saved=OrbitLanguage.snapshot,now=Date(timeIntervalSince1970:1_800_000_000)
        defer {OrbitLanguage.snapshot=saved}
        for (seconds,turkish,english) in [(602_719.0,"6 g 23 sa","6 d 23 h"),(518_400,"6 g","6 d"),(83_520,"23 sa 12 dk","23 h 12 min"),
                                          (7200,"2 sa","2 h"),(3599,"1 sa","1 h"),(1500.5,"26 dk","26 min"),(1,"1 dk","1 min")] {
            OrbitLanguage.english=false
            XCTAssertEqual(LimitClock.span(until:now+seconds,at:now),turkish)
            OrbitLanguage.english=true
            XCTAssertEqual(LimitClock.span(until:now+seconds,at:now),english)
        }
        XCTAssertNil(LimitClock.span(until:nil,at:now))
        XCTAssertNil(LimitClock.span(until:now,at:now))
    }

    /// A wait of half an hour is not counted in seconds.
    func testAWaitCountsSecondsOnlyInItsLastMinute() {
        let saved=OrbitLanguage.snapshot,now=Date(timeIntervalSince1970:1_800_000_000)
        defer {OrbitLanguage.snapshot=saved}
        for (seconds,turkish,english) in [(11.2,"12 sn sonra tekrar","Retry in 12 s"),(60,"60 sn sonra tekrar","Retry in 60 s"),
                                          (61,"2 dk sonra tekrar","Retry in 2 min"),(1800,"30 dk sonra tekrar","Retry in 30 min"),
                                          (1e12,"1 g sonra tekrar","Retry in 1 d")] {
            OrbitLanguage.english=false
            XCTAssertEqual(LimitClock.retry(now+seconds,at:now),turkish)
            OrbitLanguage.english=true
            XCTAssertEqual(LimitClock.retry(now+seconds,at:now),english)
        }
        XCTAssertEqual(LimitClock.remaining(until:now+2*86400+61,at:now),"2 d 00:01:01")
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
        XCTAssertEqual(LimitClock.age(read,at:read+12),"12 s ago")
    }
}
