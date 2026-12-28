import XCTest
@testable import Desk

final class MeterTests: XCTestCase {
    func testDeterministicFixtureAlignment() {
        let data = MeterExamples.data
        XCTAssertEqual(data.system.map(\.number), [0.46, 0.22, 0.61, 0.42])
        XCTAssertEqual(data.power.map(\.level), [0.87, 0.72, 0.58])
        XCTAssertEqual(data.power.map(\.charging), [true, false, false])
        XCTAssertEqual(data.disks.map(\.used), [0.58, 0.34])
        XCTAssertEqual(data.cores.count, 12)
        XCTAssertEqual(data.top.map(\.load), [284, 61, 38])
        XCTAssertEqual(data.devices.count, 4)
        XCTAssertEqual(data.ports?.filter { !$0 }.count, 2)
        XCTAssertEqual(data.down.count, data.up.count)
        XCTAssertGreaterThan(data.down.max() ?? 0, data.up.max() ?? 1)
        XCTAssertEqual(data.cpuHistory.count, 60)
        XCTAssertTrue((data.cpuHistory + data.down + data.up).allSatisfy { (0...1).contains($0) })
        XCTAssertEqual(MeterExamples.focusMinutes, 47)
    }

    func testIndependentBoundedCPUHistories() {
        typealias Sample = SystemReadings.Ticks
        func frame(_ step: UInt32) -> [Sample] {
            [.init(user: step, system: step, nice: 0, idle: step * 2),
             .init(user: 0, system: 0, nice: 0, idle: step * 4)]
        }
        var first = MeterSource(), second = MeterSource()
        XCTAssertNil(first.processor(frame(0)).cpu)
        for i in 1...80 { _ = first.processor(frame(UInt32(i))) }
        let snapshot = first.processor(frame(81))
        XCTAssertEqual(snapshot.cpuHistory.count, 60)
        XCTAssertEqual(snapshot.cpu, 0.25)
        XCTAssertEqual(snapshot.cores, [0.5,0])
        XCTAssertTrue(second.processor(frame(81)).cpuHistory.isEmpty)
        XCTAssertEqual(MeterReadings.percent(nil), "–")
    }

    func testNetworkCommonScaleAndBreakAfterSleep() {
        func frame(_ seconds: TimeInterval, _ r: UInt32, _ s: UInt32) -> SystemReadings.Network {
            .init(when: seconds, interfaces: ["en0": .init(received: r, sent: s)])
        }
        var provider = MeterSource()
        XCTAssertTrue(provider.network(frame(1, 0, 0)).up.isEmpty)
        let one = provider.network(frame(2, 1_100_000, 490_000))
        XCTAssertEqual(one.download.number, "1.1")
        XCTAssertEqual(one.download.unit, "MB/s")
        XCTAssertEqual(one.upload.number, "490")
        XCTAssertEqual(one.upload.unit, "KB/s")
        let two = provider.network(frame(3, 3_300_000, 1_040_000))
        XCTAssertEqual(two.down, [0.5,1.0])
        XCTAssertEqual(two.up.last, 0.25)
        XCTAssertTrue(provider.network(frame(60, 3_301_000, 1_040_003)).down.isEmpty)
    }

    func testNoProcessClampingOrUnitMixups() {
        let processes: [SystemReadings.Program] = [14,284,38,61].map { .init(name: "App", cpu: $0, bytes: 0) }
        XCTAssertEqual(MeterSource.busiest(processes).map(\.load), [284,61,38])
        XCTAssertEqual(MeterReadings.capacity(1_340_000_000_000), "1.34 TB")
        XCTAssertEqual(MeterReadings.capacity(412_000_000_000), "412 GB")
        XCTAssertEqual(MeterReadings.Rate.transfer(0).unit, "B/s")
    }
}
