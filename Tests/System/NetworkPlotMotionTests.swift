import SwiftUI
import XCTest
@testable import Desk

final class NetworkPlotMotionTests: XCTestCase {
    private typealias Frame = NetworkTrafficFrame
    private let plot = CGRect(x: 0, y: 0, width: 280, height: 60)

    private func between(_ first: Frame, _ second: Frame, at fraction: Double) -> NetworkPlotMotion {
        var initial = NetworkPlotMotion(first)
        var change = NetworkPlotMotion(second).vector - initial.vector
        change.scale(by: fraction)
        initial.vector += change
        return initial
    }

    func testScaleChangeCannotCollapseTheLiveTipBeforeTheNewPeak() {
        let a = Frame.Reading(end: 1, span: 1, down: 8, up: 2)
        let b = Frame.Reading(end: 2, span: 1, down: 75, up: 25)
        let first = Frame(samples: [a], now: 1, status: .active, ceiling: 10)
        let second = Frame(samples: [a,b], now: 2, status: .active, ceiling: 100)
        for step in 0...60 {
            let t = Double(step) / 60
            let motion = between(first, second, at: t)
            let cursor = second.historyEdge
            let old = motion.point(a, incoming: true, frame: second, cursor: cursor, plot: plot)
            let down = motion.point(b, incoming: true, frame: second, cursor: cursor, plot: plot)
            let up = motion.point(b, incoming: false, frame: second, cursor: cursor, plot: plot)
            XCTAssertEqual(plot.maxY - old.y, 48 - 43.2*t, accuracy: 0.000001)
            XCTAssertEqual(plot.maxY - down.y, 48 - 3*t, accuracy: 0.000001)
            XCTAssertEqual(plot.maxY - up.y, 12 + 3*t, accuracy: 0.000001)
            XCTAssertEqual(down.x, plot.maxX, accuracy: 0.000001)
        }
        XCTAssertEqual(second.summary?.average.down, 41.5)
        XCTAssertEqual(second.summary?.peak.up, 25)
    }

    func testDropToZeroStaysOnTheSustainedScaleWithoutRebound() {
        let a = Frame.Reading(end: 8, span: 1, down: 75, up: 0)
        let b = Frame.Reading(end: 9, span: 1, down: 0, up: 0)
        let first = Frame(samples: [a], now: 8, status: .active, ceiling: 100)
        let second = Frame(samples: [a,b], now: 9, status: .quiet, ceiling: 100)
        for step in 0...60 {
            let t = Double(step) / 60
            let motion = between(first, second, at: t)
            let cursor = second.historyEdge
            let down = motion.point(b, incoming: true, frame: second, cursor: cursor, plot: plot)
            let up = motion.point(b, incoming: false, frame: second, cursor: cursor, plot: plot)
            XCTAssertEqual(plot.maxY - down.y, 45*(1-t), accuracy: 0.000001)
            XCTAssertEqual(up.y, plot.maxY)
        }
    }

    func testReconnectCannotInterpolateAcrossMissingSamples() {
        let a = Frame.Reading(end: 9, span: 1, down: 8, up: 2)
        let b = Frame.Reading(end: 16, span: 1, down: 0.01, up: 0)
        let first = Frame(samples: [a], now: 9, status: .active)
        let second = Frame(samples: [a,b], now: 16, status: .active, ceiling: 10)
        XCTAssertNil(second.historyEdge.previous)
        let motion = between(first, second, at: 0)
        let point = motion.point(b, incoming: true, frame: second, cursor: second.historyEdge, plot: plot)
        XCTAssertEqual(plot.maxY - point.y, 0.06, accuracy: 0.000001)
        XCTAssertEqual(second.runs.map(\.count), [1, 1])
    }

    func testQuietSectionsShareOneBoundaryWithTrafficAndNeverCrossAGap() {
        let times: [Double] = [1,2,3,4,5,6,7,8,12,13,14,15,16]
        let samples: [Frame.Reading] = times.map { time in
            Frame.Reading(end: time, span: 1, down: time == 7 ? 8.0 : 0.0,
                          up: (time == 4 || time == 14) ? 1.0 : 0.0)
        }
        let frame = Frame(samples: samples, now: 16, status: .quiet)
        XCTAssertEqual(frame.runs.map { $0.map(\.end) },
                       [[1,2,3], [3,4,5], [5,6], [6,7,8], [12,13], [13,14,15], [15,16]])
    }
}

extension NetworkPlotMotionTests {
    func testMeasuredKilobitsUseThePlotInAllThreeLayoutsAndSixLanguageChanges() throws {
        typealias Snapshot = SystemReadings.Network
        func sample(_ t: Double, _ down: UInt64, _ up: UInt64) -> Snapshot {
            Snapshot(when: t, interfaces: ["en0": .init(inbound: down, outbound: up, index: 1)])
        }
        var sampler = NetworkTrafficSampler()
        _ = sampler.consume(sample(1, 100, 100))
        _ = sampler.consume(sample(2, 38_500, 19_600))
        let frame = sampler.consume(sample(3, 91_725, 54_638))
        let rate = try XCTUnwrap(frame.last)
        XCTAssertEqual(frame.ceiling, 0.5, accuracy: 1e-9)
        XCTAssertNil(frame.scale.knee)
        for i in 0..<6 {
            let english = i % 2 == 1
            let bits = NetworkRatePair(rate, bits: true, english: english)
            let bytes = NetworkRatePair(rate, bits: false, english: english)
            XCTAssertEqual(bits.down, .init(number: english ? "425.8":"425,8", unit: "kbps"))
            XCTAssertEqual(bits.up, .init(number: english ? "280.3":"280,3", unit: "kbps"))
            XCTAssertEqual(bytes.down, .init(number: english ? "53.2":"53,2", unit: "kB/s"))
            XCTAssertEqual(bytes.up, .init(number: "35", unit: "kB/s"))
            for height in [NetworkTrafficFace.graph, NetworkToolFace.graph] {
                let box = CGRect(x: 0, y: 0, width: 220, height: height - 6)
                let down = frame.point(rate, incoming: true, edge: frame.now, plot: box)
                let up = frame.point(rate, incoming: false, edge: frame.now, plot: box)
                XCTAssertEqual(1 - down.y / box.height, 0.8516, accuracy: 1e-6)
                XCTAssertEqual(1 - up.y / box.height, 0.560608, accuracy: 1e-6)
                XCTAssertGreaterThan(up.y - down.y, height / 6)
                XCTAssertEqual(down.x, box.maxX)
            }
        }
        XCTAssertNil(frame.revealDuration(live: true, reduced: true))
        XCTAssertNil(frame.revealDuration(live: false, reduced: false))
        XCTAssertEqual(frame.revealDuration(live: true, reduced: false), 0.94)
    }

    /// Two seconds with 106,450 bytes in and 70,075 bytes out.
    func testBytesOfTwoSecondsBecomeTheSpeedOnTheCard() throws {
        var sampler = NetworkTrafficSampler()
        _ = sampler.consume(.init(when: 10, interfaces: ["en0": .init(inbound: 5_000, outbound: 900, index: 1)]))
        let frame = sampler.consume(.init(when: 12, interfaces: ["en0": .init(inbound: 111_450, outbound: 70_975, index: 1)]))
        let rate = try XCTUnwrap(frame.last), pair = NetworkRatePair(rate, bits: true, english: true)
        XCTAssertEqual([pair.down, pair.up], [.init(number: "425.8", unit: "kbps"), .init(number: "280.3", unit: "kbps")])
        let down = frame.point(rate, incoming: true, edge: frame.now, plot: plot), up = frame.point(rate, incoming: false, edge: frame.now, plot: plot)
        XCTAssertEqual((plot.maxY - up.y) / (plot.maxY - down.y), 70_075.0 / 106_450, accuracy: 1e-9, "The ends keep the ratio of the bytes")
        XCTAssertGreaterThan(up.y - down.y, 15)
    }

    /// Above the line of zero and below it the same speed has the same height, also where a peak is compressed.
    func testBothHalvesOfTheMirroredChartHaveOneScale() throws {
        let box = NetworkForm.plot(.init(width: 280, height: NetworkTrafficFace.graph), mirrored: true)
        XCTAssertEqual(box, CGRect(x: 0, y: 4, width: 276, height: 60))
        for values in [[2.0, 3, 5, 4], [0.3, 0.3, 90, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3]] {
            let list = values.enumerated().map { Frame.Reading(end: Double($0.offset + 1), span: 1, down: $0.element, up: $0.element) }
            let frame = Frame(samples: list, now: Double(list.count), status: .active)
            XCTAssertEqual(frame.scale.knee != nil, values.contains(90))
            for reading in list {
                let down = frame.point(reading, incoming: true, edge: frame.now, plot: box, mirrored: true), up = frame.point(reading, incoming: false, edge: frame.now, plot: box, mirrored: true)
                XCTAssertEqual(box.midY - down.y, up.y - box.midY, accuracy: 1e-9)
                XCTAssertEqual(box.midY - down.y, 30 * frame.scale.fraction(reading.down), accuracy: 1e-9)
                XCTAssertEqual(down.x, up.x)
            }
            // The line of zero, one line on each side only while a peak is compressed, and the mark of now.
            XCTAssertEqual(NetworkForm.axis(frame, plot: box, mirrored: true).count, values.contains(90) ? 4 : 2)
        }
        // Half of the received speed sent at the same time reaches half as far down.
        let frame = Frame(samples: [.init(end: 1, span: 1, down: 4, up: 2)], now: 1, status: .active), last = try XCTUnwrap(frame.last)
        let down = frame.point(last, incoming: true, edge: 1, plot: box, mirrored: true).y, up = frame.point(last, incoming: false, edge: 1, plot: box, mirrored: true).y
        XCTAssertEqual((box.midY - down) / (up - box.midY), 2, accuracy: 1e-9)
        XCTAssertTrue(NetworkForm.marked(box.midY, incoming: true, plot: box, mirrored: true))
        XCTAssertFalse(NetworkForm.marked(box.midY + 2, incoming: false, plot: box, mirrored: true))
    }

    @MainActor func testTheTooltipExplainsTheScale() {
        let old = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = old }
        OrbitLanguage.english = true
        let calm = Frame(samples: [.init(end: 1, span: 1, down: 4, up: 2)], now: 1, status: .active, link: .init(media: [.wifi]))
        XCTAssertEqual(NetworkTrafficFace.hint(calm, bits: true), "Last 30 s · Wi‑Fi · Peak 4 Mbps\nBoth ways on one scale, up to 5 Mbps")
        let values = [0.3, 90, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3], list = values.enumerated().map { Frame.Reading(end: Double($0.offset + 1), span: 1, down: $0.element, up: 0) }
        XCTAssertTrue(NetworkTrafficFace.hint(Frame(samples: list, now: 9, status: .active), bits: false).hasSuffix("\nPeaks beyond the outer lines are compressed"))
        XCTAssertTrue(NetworkTrafficFace.hint(Frame(samples: list, now: 9, status: .active), bits: false, mirrored: false).hasSuffix("\nPeaks above the upper line are compressed"))
        XCTAssertEqual(NetworkTrafficFace.hint(Frame(samples: [.init(end: 1, span: 1, down: 0, up: 0)], now: 1, status: .quiet), bits: true), "Last 30 s")
    }

    func testANumberCountsUpInTheUnitOfItsPair() {
        let pair = NetworkRatePair(.init(end: 1, span: 1, down: 0.4258, up: 0.01), bits: true, english: true)
        XCTAssertEqual(pair.down, .init(number: "425.8", unit: "kbps"))
        XCTAssertEqual([0, 0.1, 0.4258].map(pair.number), ["0", "100", "425.8"])
    }

    /// The same thirty seconds on every face: silence, a steady speed, small changes, one
    /// peak, an upload at the same time, a lost connection and its return.
    func testOneRecordingOfThirtySecondsTellsTheSameOnEveryFace() throws {
        let down = Array(repeating: 0, count: 5) + Array(repeating: 50_000, count: 6) + [48_000, 51_000, 49_000, 52_000, 4_000_000]
            + Array(repeating: 50_000, count: 5), up = Array(repeating: 0, count: 16) + Array(repeating: 30_000, count: 5)
        var sampler = NetworkTrafficSampler(), received: UInt64 = 1_000, sent: UInt64 = 500, frame = NetworkTrafficFrame.warming
        func read(_ second: Int, connected: Bool = true) -> SystemReadings.Network {
            .init(when: Double(second), interfaces: connected ? ["en0": .init(inbound: received, outbound: sent, index: 1)] : [:])
        }
        _ = sampler.consume(read(0))
        for second in 1...21 {
            received += UInt64(down[second - 1]); sent += UInt64(up[second - 1])
            frame = sampler.consume(read(second))
            XCTAssertEqual(frame.last?.down ?? -1, Double(down[second - 1]) / 125_000, accuracy: 1e-9, "\(second)")
        }
        for second in 22...24 { frame = sampler.consume(read(second, connected: false)) }
        XCTAssertEqual(frame.status, .disconnected)
        XCTAssertNil(frame.last)
        // Whatever arrived meanwhile belongs to no measured second.
        received += 9_000_000
        XCTAssertEqual(sampler.consume(read(25)).status, .warming)
        for second in 26...30 { received += 50_000; frame = sampler.consume(read(second)) }
        XCTAssertEqual(frame.samples.map { Int($0.end) }, Array(1...21) + Array(26...30))
        XCTAssertEqual(frame.runs.first { $0.contains { $0.end == 21 } }?.last?.end, 21, "No line crosses the lost connection")
        var faces: [[Double]] = []
        for height in [NetworkTrafficFace.graph, NetworkToolFace.graph] {
            let box = CGRect(x: 0, y: 0, width: 280, height: height - 6)
            func share(_ second: Int, incoming: Bool = true) -> Double {
                let sample = frame.samples.first { Int($0.end) == second }!
                return 1 - frame.point(sample, incoming: incoming, edge: frame.now, plot: box).y / box.height
            }
            XCTAssertEqual((1...5).map { share($0) }, Array(repeating: 0, count: 5), "Silence lies on the ground")
            XCTAssertEqual(Set((6...11).map { share($0) }).count, 1, "A steady speed is a level line")
            XCTAssertTrue(share(12) < share(14) && share(14) < share(6) && share(6) < share(13) && share(13) < share(15))
            XCTAssertEqual((1...30).filter { s in frame.samples.contains { Int($0.end) == s } }.max { share($0) < share($1) }, 16)
            XCTAssertLessThanOrEqual(share(16), 1)
            XCTAssertGreaterThan(share(6), 0.5, "The peak does not press the rest to the ground")
            XCTAssertEqual(share(18, incoming: false) / share(18), 0.6, accuracy: 1e-9)
            XCTAssertEqual(share(30), share(6), accuracy: 1e-9)
            faces.append(frame.samples.flatMap { [share(Int($0.end)), share(Int($0.end), incoming: false)] })
        }
        for other in faces.dropFirst() { XCTAssertTrue(zip(faces[0], other).allSatisfy { abs($0 - $1) < 1e-9 }, "Every face draws the same shares") }
    }

    func testTrueConstantRateDoesNotWobbleAndQuietStaysAtZero() {
        for speed in [0, 0.000008, 0.008, 0.4258, 3, 80] {
            let series = (1...30).map { Frame.Reading(end: Double($0), span: 1, down: speed, up: speed / 4) }
            let frame = Frame(samples: series, now: 30, status: speed > 0 ? .active : .quiet)
            let heights = series.map { frame.point($0, incoming: true, edge: frame.now, plot: plot).y }
            XCTAssertEqual(Set(heights).count, 1)
            XCTAssertNil(frame.scale.knee)
            XCTAssertEqual(frame.scale.fraction(speed), 4 * frame.scale.fraction(speed / 4))
            XCTAssertEqual(frame.scale.fraction(0), 0)
            if speed == 0 {
                XCTAssertEqual(heights[0], plot.maxY)
                XCTAssertNil(frame.revealDuration(live: true, reduced: false))
            } else {
                XCTAssertGreaterThan(plot.maxY - heights[0], 35)
            }
        }
    }

    func testAFormerSpikeLeavesSmallFluctuationsVisibleAndExitsSmoothly() throws {
        var samples: [Frame.Reading] = []
        for i in 1...31 {
            let even = i.isMultiple(of: 2)
            let down: Double = i == 1 ? 1_000 : (even ? 0.4258 : 0.390)
            let up: Double = even ? 0.2803 : 0.257
            samples.append(.init(end: Double(i), span: 1, down: down, up: up))
        }
        let first = Frame(samples: Array(samples.prefix(30)), now: 30, status: .active)
        XCTAssertEqual(first.summary?.peak.down, 1_000)
        XCTAssertEqual(first.scale.knee, 0.5)
        // The line of zero, the one above which a peak is compressed, and the mark of now.
        let axis = NetworkForm.axis(first, plot: plot, mirrored: false)
        XCTAssertEqual(axis.count, 3)
        let mark = axis[1].path.boundingRect.midY
        let usual = first.point(first.samples[28], incoming: true, edge: 30, plot: plot).y, peak = first.point(first.samples[0], incoming: true, edge: 30, plot: plot).y
        XCTAssertTrue(peak < mark && mark < usual, "The line stands between what is compressed and what is not")
        XCTAssertGreaterThan(first.scale.fraction(1_000), first.scale.fraction(0.4258))
        XCTAssertGreaterThan((first.scale.fraction(0.4258) - first.scale.fraction(0.390)) * 60, 3)
        XCTAssertGreaterThan((first.scale.fraction(0.2803) - first.scale.fraction(0.257)) * 60, 2)
        let next = Frame(samples: Array(samples.dropFirst()), now: 31, status: .active, previousScale: first.scale)
        XCTAssertEqual(next.ceiling, 0.5)
        XCTAssertNil(next.scale.knee)
        XCTAssertEqual(NetworkForm.axis(next, plot: plot, mirrored: false).count, 2, "The line leaves with the peak")
        let held = samples[29]
        let before = first.point(held, incoming: true, edge: 30, plot: plot)
        let after = next.point(held, incoming: true, edge: 31, plot: plot)
        for n in 0...60 {
            let t = Double(n) / 60
            let drawing = between(first, next, at: t)
            let p = drawing.point(held, incoming: true, frame: next, cursor: next.historyEdge, plot: plot)
            XCTAssertEqual(p.y, before.y + t * (after.y - before.y), accuracy: 1e-6)
            XCTAssertEqual(p.x, before.x + t * (after.x - before.x), accuracy: 1e-6)
        }
    }

    func testCubicPassesThroughMeasurementsWithoutOvershootingOrBendingPlateaus() {
        let samples = [CGPoint(x: 0, y: 20), CGPoint(x: 3, y: 50), CGPoint(x: 18, y: 50),
                       CGPoint(x: 19, y: 32), CGPoint(x: 24, y: 2), CGPoint(x: 27, y: 55)]
        var index = 0
        NetworkTrace.path(samples).forEach { element in
            guard case let .curve(to: end, control1: a, control2: b) = element else { return }
            let start = samples[index]
            index += 1
            XCTAssertEqual(end, samples[index])
            let range = min(start.y, end.y)...max(start.y, end.y)
            XCTAssertTrue(range.contains(a.y) && range.contains(b.y))
            XCTAssertTrue(start.x < a.x && a.x < b.x && b.x < end.x)
        }
        XCTAssertEqual(index, samples.count - 1)
    }
}
