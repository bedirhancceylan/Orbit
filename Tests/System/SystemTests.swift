import XCTest
@testable import Desk

final class SystemTests: XCTestCase {
    func testTickDeltasIncludeNiceAndWrap() {
        typealias Sample = SystemReadings.Ticks
        let old = Sample(user: .max - 1, system: 10, nice: 5, idle: 100)
        let new = Sample(user: 0, system: 11, nice: 6, idle: 104)
        XCTAssertEqual(new.utilization(since: old), 0.5)
        XCTAssertNil(old.utilization(since: old))
    }

    func testNetworkWrapAndSleep() {
        typealias Sample = SystemReadings.Network
        let before = Sample(when: 10, interfaces: ["en0": .init(received: .max - 1, sent: 100)])
        var after = Sample(when: 12, interfaces: ["en0": .init(received: 2, sent: 110),
                                                  "en9": .init(received: 1_000_000, sent: 0)])
        XCTAssertEqual(after.rate(since: before)?.down, 2)
        XCTAssertEqual(after.rate(since: before)?.up, 5)
        after.when = 25
        XCTAssertNil(after.rate(since: before))
    }

    func testListenersValidateBeforeCreatingURL() {
        let rows = SystemReadings.listeners("""
        p123
        cTest Server
        n*:5173
        n*:5173
        n[::1]:8443
        n203.0.113.7:9999
        n127.0.0.1:70000
        pBAD
        n*:5000
        """)
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows.first?.url?.absoluteString, "http://127.0.0.1:5173/")
        XCTAssertEqual(rows.dropFirst().first?.url?.absoluteString, "https://[::1]:8443/")
        XCTAssertNil(rows.last?.url)
    }

    func testProcessesAndSpeed() {
        let programs = SystemReadings.programs("   7   29.5  86 My Program\nnot a row")
        XCTAssertEqual(programs.first?.name, "My Program")
        XCTAssertEqual(programs.first?.bytes, 86 * 1024)
        XCTAssertEqual(programs.first?.cpu, 29.5)
        let speed = SystemReadings.Speed.parse(#"{"dl_throughput":90000000,"ul_throughput":4500000,"base_rtt":20}"#)
        XCTAssertEqual(speed?.up, 4.5)
        XCTAssertEqual(speed?.down, 90)
        XCTAssertEqual(speed?.latency, 20)
        XCTAssertNil(SystemReadings.Speed.parse("{}"))
    }
}
