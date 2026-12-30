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
        let second = Frame(samples: [a,b], now: 16, status: .active)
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
