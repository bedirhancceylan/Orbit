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
            for height in [NetworkTrafficStyle.ink.graphHeight, NetworkTrafficStyle.compact.graphHeight, NetworkToolFace.graph] {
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
        XCTAssertGreaterThan(first.scale.fraction(1_000), first.scale.fraction(0.4258))
        XCTAssertGreaterThan((first.scale.fraction(0.4258) - first.scale.fraction(0.390)) * 60, 3)
        XCTAssertGreaterThan((first.scale.fraction(0.2803) - first.scale.fraction(0.257)) * 60, 2)
        let next = Frame(samples: Array(samples.dropFirst()), now: 31, status: .active, previousScale: first.scale)
        XCTAssertEqual(next.ceiling, 0.5)
        XCTAssertNil(next.scale.knee)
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
