import XCTest
@testable import Desk

final class NetworkTrafficTests: XCTestCase {
    private typealias Snapshot = SystemReadings.Network
    private typealias Frame = NetworkTrafficFrame

    private func sample(_ t: Double, _ down: UInt64, _ up: UInt64,
                        name: String = "a", index: UInt32 = 1, uptime: Double? = nil) -> Snapshot {
        .init(when: t, interfaces: [name: .init(inbound: down, outbound: up, index: index)], uptime: uptime)
    }

    func testN01InitialCountersShowNoTraceOrInventedZero() {
        var source = MeterSource()
        let data = source.network(sample(1, 1_000_000, 90_000))
        XCTAssertEqual(data.traffic?.status, .warming)
        XCTAssertNil(data.traffic?.last)
        XCTAssertFalse(data.unavailable)
        XCTAssertNil(data.localAddress)
        XCTAssertTrue(data.down.isEmpty && data.up.isEmpty)
    }

    func testN02ZeroIsMeasuredAndNeverStartsAnAnimationLoop() throws {
        var source = NetworkTrafficSampler()
        _ = source.consume(sample(0, 7, 2))
        for i in 1...32 {
            let frame = source.consume(sample(Double(i), 7, 2))
            let item = try XCTUnwrap(frame.last)
            let shown = NetworkRatePair(item, bits: true)
            XCTAssertEqual(shown.down, .init(number: "0", unit: "Mbps"))
            XCTAssertEqual(shown.up, .init(number: "0", unit: "Mbps"))
            XCTAssertEqual(frame.status, .quiet)
            XCTAssertFalse(frame.hasActivity)
            XCTAssertFalse(InkState.network(frame).moves)
        }
    }

    func testN03SmallPositiveValuesNeverReadAsZero() throws {
        var source = NetworkTrafficSampler()
        _ = source.consume(sample(1, 0, 0))
        var frame = source.consume(sample(2, 1_250, 0))
        let rates = NetworkRatePair(try XCTUnwrap(frame.last), bits: true)
        XCTAssertEqual(rates.down, .init(number: "10", unit: "kbps"))
        XCTAssertEqual(rates.up, .init(number: "0", unit: "kbps"))
        XCTAssertEqual(frame.ceiling, 0.0125, accuracy: 0.000001)
        let plot = CGRect(x: 0, y: 0, width: 280, height: 60)
        let dot = frame.point(try XCTUnwrap(frame.last), incoming: true, edge: frame.now, plot: plot)
        XCTAssertEqual(plot.maxY - dot.y, 48, accuracy: 0.000001)
        frame = source.consume(sample(3, 1_251, 1))
        let tiny = NetworkRatePair(try XCTUnwrap(frame.last), bits: true, english: false)
        XCTAssertEqual(tiny.down, .init(number: "<0,1", unit: "kbps"))
        XCTAssertEqual(tiny.up, .init(number: "<0,1", unit: "kbps"))
    }

    func testN04OneCommonScaleBothDirectionsAndLocalizedUnits() throws {
        var source = NetworkTrafficSampler()
        _ = source.consume(sample(1, 0, 0))
        let frame = source.consume(sample(2, 1_000_000, 250_000))
        let item = try XCTUnwrap(frame.last)
        let ink = NetworkRatePair(item, bits: true)
        XCTAssertEqual(ink.down, .init(number: "8", unit: "Mbps"))
        XCTAssertEqual(ink.up, .init(number: "2", unit: "Mbps"))
        let classicTR = NetworkRatePair(item, bits: false, english: false)
        let classicEN = NetworkRatePair(item, bits: false, english: true)
        XCTAssertEqual(classicTR.down, .init(number: "1", unit: "MB/s"))
        XCTAssertEqual(classicTR.up, .init(number: "0,3", unit: "MB/s"))
        XCTAssertEqual(classicEN.up, .init(number: "0.3", unit: "MB/s"))
        XCTAssertEqual(item.down / frame.ceiling, 4 * item.up / frame.ceiling)
        XCTAssertGreaterThanOrEqual(frame.ceiling, item.down)
        let huge = Frame.Reading(end: 1, span: 1, down: 1.5, up: 0.002)
        let scaled = NetworkRatePair(huge, bits: true, english: true)
        XCTAssertEqual(scaled.down, .init(number: "1.5", unit: "Mbps"))
        XCTAssertEqual(scaled.up, .init(number: "<0.1", unit: "Mbps"))
    }

    func testN05BriefSpikeAndSustainedPeakLeaveExactlyThirtySecondsLater() {
        for active in [1,20] {
            var source = NetworkTrafficSampler()
            var current = source.consume(sample(0, 0, 0))
            for second in 1...(active + 30) {
                let bytes = UInt64(min(active,second)) * 1_000_000
                current = source.consume(sample(Double(second), bytes, 0))
                XCTAssertEqual(current.hasActivity, second < active + 30)
                XCTAssertEqual(current.last?.down, second <= active ? 8 : 0)
                XCTAssertEqual(current.samples.count, min(second, 30))
                XCTAssertTrue(current.samples.allSatisfy { $0.up == 0 })
            }
            XCTAssertTrue(current.samples.allSatisfy { $0.peak == 0 })
            XCTAssertEqual(current.status, .quiet)
        }
    }

    func testN06SleepAdapterChangeResetAndReadFailureBreakTheTrace() {
        var source = NetworkTrafficSampler()
        _ = source.consume(sample(0,0,0,uptime:10))
        XCTAssertEqual(source.consume(sample(1,100,70,uptime:11)).status,.active)
        XCTAssertEqual(source.consume(sample(2,200,90,uptime:11.2)).status,.warming)
        XCTAssertEqual(source.consume(sample(3,210,98,uptime:12.2)).samples.count,2)
        XCTAssertEqual(source.consume(sample(20,2_000_000,200_000)).status,.warming)
        XCTAssertEqual(source.consume(sample(21,0,0)).status,.warming)
        XCTAssertEqual(source.consume(sample(22,999,123,index:2)).status,.warming)
        XCTAssertEqual(source.consume(sample(23,400,300,name:"b")).status,.warming)
        XCTAssertEqual(source.consume(.init(when:24,interfaces:[:])).status,.disconnected)
        XCTAssertEqual(source.consume(.init(when:25,interfaces:[:],failed:true)).status,.unavailable)
        XCTAssertEqual(source.consume(sample(26,50,50)).status,.warming)
        let resumed = source.consume(sample(27,60,65))
        XCTAssertEqual(resumed.last?.down,10.0 / 125_000)
        XCTAssertEqual(resumed.last?.up,15.0 / 125_000)
        XCTAssertEqual(resumed.samples.count,3)
        XCTAssertEqual(source.consume(sample(26,80,90)).status,.warming)
    }

    func testWideCountersAreNotTruncatedAndOrdinaryResetsDoNotWrap() throws {
        let a = sample(100,1,7)
        let b = sample(101,5_000_000_001,17)
        let measured = try XCTUnwrap(b.rate(since:a))
        XCTAssertEqual(measured.down,5_000_000_000)
        XCTAssertEqual(measured.up,10)
        XCTAssertNil(sample(102,1,20).rate(since:b))
        let old = Snapshot(when:1,interfaces:["a":.init(received:10_000,sent:7_000)])
        let new = Snapshot(when:2,interfaces:["a":.init(received:10,sent:12)])
        XCTAssertNil(new.rate(since:old))
        XCTAssertNil(sample(1,12000,9000).rate(since:old))
    }

    @MainActor func testN07PreviewHideWakeAndSharedDemand() {
        let meter = MeterSession { _, _ in .init() }
        let first = UUID(), second = UUID()
        meter.request(first, kind:.network, enabled:true, preview:true)
        XCTAssertFalse(meter.running)
        meter.request(first, kind:.network, enabled:true, preview:false)
        meter.request(second, kind:.network, enabled:true, preview:false)
        XCTAssertTrue(meter.running)
        meter.networkSleep(true)
        XCTAssertFalse(meter.running)
        XCTAssertNil(meter.snapshot)
        meter.networkSleep(true, reason: "lock")
        meter.networkSleep(false)
        XCTAssertFalse(meter.running)
        meter.networkSleep(false, reason: "lock")
        XCTAssertTrue(meter.running)
        meter.request(first, kind:.network, enabled:false, preview:false)
        XCTAssertTrue(meter.running)
        meter.request(second, kind:.network, enabled:false, preview:false)
        XCTAssertFalse(meter.running)
        XCTAssertNil(meter.snapshot)
        meter.networkSleep(false)
        XCTAssertFalse(meter.running)
        XCTAssertFalse(InkState.network(.example).animate(visible:true,reduced:true))
        XCTAssertFalse(InkState.network(.example).animate(visible:false,reduced:false))
    }

    func testN02ToN04CommonUnitBoundaryAndExactHeights() throws {
        let cases: [(Double, String, String, String)] = [
            (0, "0", "0", "Mbps"), (0.00002, "<0.1", "0", "kbps"),
            (0.01, "10", "0", "kbps"), (0.99999, "1000", "0", "kbps"),
            (1, "1", "0", "Mbps"), (8, "8", "0", "Mbps"), (999, "999", "0", "Mbps"), (1200, "1.2", "0", "Gbps"), (10_000, "10", "0", "Gbps")
        ]
        for (speed, received, sent, unit) in cases {
            let pair = NetworkRatePair(.init(end: 0, span: 1, down: speed, up: 0), bits: true, english: true)
            XCTAssertEqual(pair.down, .init(number: received, unit: unit))
            XCTAssertEqual(pair.up, .init(number: sent, unit: unit))
        }
        XCTAssertEqual(NetworkRatePair(nil, bits: true).down, .init(number: "—", unit: ""))
        let frame = Frame.example
        let last = try XCTUnwrap(frame.last)
        let plot = CGRect(x: 0, y: 0, width: 280, height: 60)
        XCTAssertEqual(frame.point(last, incoming: true, edge: 30, plot: plot), .init(x: 280, y: 12))
        XCTAssertEqual(frame.point(last, incoming: false, edge: 30, plot: plot), .init(x: 280, y: 48))
        XCTAssertEqual(frame.summary?.coverage, 30)
    }

    func testN04bOldSpikeCannotPinTheActiveScale() {
        var source = NetworkTrafficSampler()
        _ = source.consume(sample(0, 0, 0))
        var received: UInt64 = 9_375_000 // 75 Mbps
        var frame = source.consume(sample(1, received, 0))
        XCTAssertEqual(frame.ceiling, 100)
        for i in 2...32 {
            received += 1_000_000
            frame = source.consume(sample(Double(i), received, 0))
            XCTAssertEqual(frame.ceiling, i <= 30 ? 100 : 10)
            XCTAssertEqual(frame.summary?.peak.down, i <= 30 ? 75 : 8)
            XCTAssertGreaterThan(frame.scale.fraction(8), 0.5)
            XCTAssertEqual(frame.scale.knee, i <= 30 ? 10 : nil)
        }
        XCTAssertEqual(frame.scale.fraction(8), 0.8, accuracy: 0.000001)
        frame = source.consume(sample(33, received + 9_375_000, 0))
        XCTAssertEqual(frame.ceiling, 100)
        frame = source.consume(.init(when: 63, interfaces: [:]))
        XCTAssertTrue(frame.samples.isEmpty)
        XCTAssertNil(frame.scale.knee)
        XCTAssertNil(frame.last)
    }

    func testN05MeanIncludesOnlyVerifiedSecondsWithRealWeight() throws {
        var source = NetworkTrafficSampler()
        _ = source.consume(sample(0,0,0))
        for i in 1...10 { _ = source.consume(sample(Double(i), UInt64(i)*1_000_000, 0)) }
        for i in 11...19 { _ = source.consume(.init(when: Double(i), interfaces: [:])) }
        for i in 20...29 { _ = source.consume(sample(Double(i),0,0)) }
        let frame = source.consume(sample(30,0,0))
        let summary = try XCTUnwrap(frame.summary)
        XCTAssertEqual(frame.runs.count, 2)
        XCTAssertEqual(summary.coverage, 20)
        XCTAssertEqual(summary.average.down, 4)
        XCTAssertEqual(summary.peak.down, 8)
        XCTAssertEqual(summary.peak.up, 0)
        XCTAssertEqual(summary.average.up, 0)
        let irregular = Frame(samples: [
            .init(end: 1.5, span: 1.5, down: 8, up: 0),
            .init(end: 3.0, span: 1.5, down: 0, up: 4)
        ], now: 31, status: .unavailable)
        XCTAssertEqual(irregular.summary?.coverage, 2)
        XCTAssertEqual(irregular.summary?.average.down, 2)
        XCTAssertEqual(irregular.summary?.average.up, 3)
    }

    func testN06aExactExpiryNoConnectionAcrossMissingPoints() throws {
        var source = NetworkTrafficSampler()
        _ = source.consume(sample(-1,0,0))
        for i in 0...9 { _ = source.consume(sample(Double(i), UInt64(i+1)*1_000_000, 0)) }
        for i in 10...14 {
            let lost = source.consume(.init(when: Double(i), interfaces: [:]))
            XCTAssertEqual(lost.samples.count, 10)
            XCTAssertEqual(lost.status, .disconnected)
            XCTAssertNil(lost.last)
        }
        let warm = source.consume(sample(15,100,0))
        XCTAssertEqual(warm.status, .warming)
        XCTAssertNil(warm.last)
        XCTAssertEqual(warm.summary?.coverage, 10)
        var next = source.consume(sample(16,200,0))
        XCTAssertEqual(next.samples.count, 11)
        XCTAssertEqual(next.runs.map { $0.count }, [10,1])
        XCTAssertEqual(next.runs.first?.last?.end, 9)
        XCTAssertEqual(next.runs.last?.first?.end, 16)
        for i in 17...39 { next = source.consume(sample(Double(i),UInt64(i+1)*100,0)) }
        XCTAssertEqual(next.samples.first?.end, 16)
        XCTAssertEqual(next.runs.count, 1)
    }

    func testN06bWakeRetainsHistoryButNotCountersOrIP() {
        var source = NetworkTrafficSampler()
        _ = source.consume(sample(8,100,0))
        let before = source.consume(sample(9,9_375_100,0))
        var resumed = MeterSource()
        resumed.resumeTraffic(before)
        let first = resumed.network(sample(17,100_000_000,300_000))
        XCTAssertEqual(first.traffic?.status, .warming)
        XCTAssertEqual(first.traffic?.ceiling, 100)
        XCTAssertEqual(first.traffic?.samples.count, 1)
        XCTAssertNil(first.localAddress)
        XCTAssertNil(first.traffic?.last)
        XCTAssertEqual(resumed.network(sample(18,101_000_000,300_000)).traffic?.last?.down, 8)
        resumed.resumeTraffic(before)
        let wake = resumed.network(sample(41,3_000_000_000,900_000))
        XCTAssertTrue(wake.traffic?.samples.isEmpty == true)
        XCTAssertEqual(wake.traffic?.status, .warming)
        XCTAssertEqual(wake.traffic?.ceiling, 10)
    }

    func testN07ValueOnlyAndCounterWidthChanges() {
        guard case .network(let frame) = InkState.network(8,2) else { return XCTFail("missing network frame") }
        XCTAssertFalse(frame.hasHistory)
        XCTAssertNil(frame.summary)
        XCTAssertEqual(frame.last?.down, 8)
        var source = NetworkTrafficSampler()
        _ = source.consume(sample(0,3_900_000_000,100))
        let reset = source.consume(sample(1,300,105))
        XCTAssertNil(reset.last)
        let fallback = Snapshot(when:2,interfaces:["a":.init(received:3_900_000_000,sent:110,index:1)])
        XCTAssertEqual(source.consume(fallback).status, .warming)
        let narrowReset = Snapshot(when:3,interfaces:["a":.init(received:500,sent:120,index:1)])
        XCTAssertEqual(source.consume(narrowReset).status, .warming)
        XCTAssertEqual(source.consume(sample(4,1000,200)).status, .warming)
    }
}

extension NetworkTrafficTests {
    func testN04DetailDoesNotRoundAwayTheScaleOrDirectionalRatio() {
        for en in [false, true] {
            let item = NetworkTrafficFrame.Reading(end: 30, span: 1, down: 10, up: 2)
            let display = NetworkRatePair(item, bits: false, english: en, detail: true)
            XCTAssertEqual(display.down, .init(number: en ? "1.25" : "1,25", unit: "MB/s"))
            XCTAssertEqual(display.up, .init(number: en ? "0.25" : "0,25", unit: "MB/s"))
            let small = NetworkTrafficFrame.Reading(end: 30, span: 1, down: 100, up: 0.0002)
            let detail = NetworkRatePair(small, bits: true, english: en, detail: true)
            XCTAssertEqual(detail.down, .init(number: "100", unit: "Mbps"))
            XCTAssertEqual(detail.up, .init(number: en ? "<0.001" : "<0,001", unit: "Mbps"))
            let face = NetworkRatePair(small, bits: true, english: en)
            XCTAssertEqual(face.down, .init(number: "100", unit: "Mbps"))
            XCTAssertEqual(face.up, .init(number: en ? "<0.1" : "<0,1", unit: "Mbps"))
        }
    }
}

extension NetworkTrafficTests {
    func testDisconnectKeepsMinuteAndSelectorUntilTheLastReadingExpires() {
        var source = NetworkTrafficSampler()
        _ = source.consume(sample(9, 0, 0))
        _ = source.consume(sample(10, 125_000, 0))
        for time in [40.0, 41, 69.9] {
            let frame = source.consume(Snapshot(when: time, interfaces: [:]))
            XCTAssertEqual(frame.status, .disconnected)
            XCTAssertFalse(frame.hasHistory)
            XCTAssertTrue(frame.hasHistoryInEitherWindow)
            let shown = frame.extended
            XCTAssertTrue(shown.hasHistory)
            XCTAssertEqual(shown.summary?.peak.down, 1)
            XCTAssertNil(shown.last)
            XCTAssertNil(shown.revealDuration(live: true, reduced: false))
        }
        let expired = source.consume(Snapshot(when: 70, interfaces: [:]))
        XCTAssertFalse(expired.extended.hasHistory)
        XCTAssertFalse(expired.hasHistoryInEitherWindow)
    }

    func testAMinuteKeepsWhatThirtySecondsHaveDroppedAndMeasuresItself() throws {
        var source = NetworkTrafficSampler(), received: UInt64 = 0
        var frame = source.consume(sample(0, 0, 0))
        for second in 1...75 {
            received += second <= 20 ? 1_250_000 : 125_000
            frame = source.consume(sample(Double(second), received, 0))
        }
        XCTAssertEqual(frame.samples.count, 30)
        XCTAssertEqual(frame.minute.count, 60)
        let long = frame.extended
        XCTAssertEqual(long.window, 60)
        XCTAssertEqual(long.samples.first?.end, 16)
        XCTAssertEqual(try XCTUnwrap(frame.summary).peak.down, 1, accuracy: 0.0001)
        let summary = try XCTUnwrap(long.summary)
        XCTAssertEqual(summary.coverage, 60, accuracy: 0.0001)
        XCTAssertNil(summary.coverageLabel)
        XCTAssertEqual(summary.peak.down, 10, accuracy: 0.0001)
        XCTAssertEqual(summary.average.down, (5 * 10 + 55 * 1) / 60, accuracy: 0.0001)
        // The old transfer stays visible and the present is not flattened.
        XCTAssertGreaterThan(long.scale.fraction(1), 0.5)
        let plot = CGRect(x: 0, y: 0, width: 280, height: 60)
        XCTAssertEqual(long.point(try XCTUnwrap(long.samples.first), incoming: true, edge: 75, plot: plot).x, 280 - 280 * 59 / 60, accuracy: 0.001)
        XCTAssertEqual(long.extended, long)
        frame = source.consume(sample(76, received, 0))
        XCTAssertEqual(frame.status, .quiet)
        XCTAssertEqual(frame.extended.samples.last?.peak, 0)
        var next = NetworkTrafficSampler(keeping: frame)
        XCTAssertEqual(next.consume(sample(77, received, 0)).minute.first?.end, 18)
    }

    func testTheLinkIsNamedWithoutCountingATunnel() {
        XCTAssertNil(NetworkLink(media: []).label)
        XCTAssertEqual(NetworkLink(media: [.wifi]).label, "Wi‑Fi")
        XCTAssertEqual(NetworkLink(media: [.ethernet, .wifi], vpn: true).label, "Ethernet + Wi‑Fi + VPN")
        for name in ["utun4", "ppp0", "ipsec0"] {
            XCTAssertTrue(SystemReadings.Network.isTunnel(name))
            XCTAssertFalse(SystemReadings.Network.isCarrier(name))
        }
        XCTAssertFalse(SystemReadings.Network.isTunnel("en0"))
        XCTAssertNil(NetworkTrafficFace.note(.warming))
        XCTAssertTrue(NetworkTrafficFace.note(.example)?.hasPrefix("Wi‑Fi · ") == true)
        XCTAssertEqual(NetworkMedia.shared.medium("pdp_ip0"), .mobile)
    }

    func testTunnelAndCarrierDoNotDoubleCountTheSameTransfer() throws {
        let names = ["en0", "pdp_ip0", "utun7", "ipsec0", "ppp0", "lo0", "awdl0", "bridge0"]
        XCTAssertEqual(names.filter(Snapshot.isCarrier), ["en0", "pdp_ip0"])
        func counters(_ t: Double, _ volume: UInt64) -> Snapshot {
            let interfaces = ["en0", "utun7"].filter(Snapshot.isCarrier)
            let counts = Snapshot.Counts(inbound: volume, outbound: volume / 2, index: 1)
            return Snapshot(when: t, interfaces: Dictionary(uniqueKeysWithValues: interfaces.map { ($0, counts) }))
        }
        var sampler = NetworkTrafficSampler()
        _ = sampler.consume(counters(1, 1_000))
        let frame = sampler.consume(counters(2, 126_000))
        XCTAssertEqual(frame.last?.down, 1)
        XCTAssertEqual(frame.last?.up, 0.5)
        let still = sampler.consume(counters(3, 126_000))
        XCTAssertEqual(still.status, .quiet)
        XCTAssertEqual(still.last?.down, 0)
        XCTAssertEqual(still.last?.up, 0)
    }
}
