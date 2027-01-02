import SwiftUI
import XCTest
@testable import Desk

final class CadenceTests: XCTestCase {
    func testLowPowerHalvesTheFrames() {
        XCTAssertEqual(Cadence.interval(Cadence.drift, saving: false), 1 / 30, accuracy: 1e-9)
        XCTAssertEqual(Cadence.interval(Cadence.scene, saving: true), 1 / 15, accuracy: 1e-9)
        XCTAssertEqual(Cadence.interval(Cadence.sky, saving: false), 1 / 15, accuracy: 1e-9)
        XCTAssertEqual(Cadence.interval(Cadence.sky, saving: true), 1 / 7.5, accuracy: 1e-9)
    }

    /// Half a point from one frame to the next. Only what moves faster gets more of them.
    func testTheFramesFollowTheSpeed() {
        for speed in [0.0, 0.08, 5.7, -7.5] { XCTAssertEqual(Cadence.pace(speed), 15, "\(speed)") }
        for speed in [7.6, -40, .infinity] { XCTAssertEqual(Cadence.pace(speed), 30, "\(speed)") }
    }

    /// The steps of a short change lie on `easeOut`. There are as many as thirty frames a second
    /// have, however often the display asks.
    func testAShortChangeTakesFewSteps() throws {
        for display in [60.0, 120, 144] {
            for (duration, most) in [(0.14, 5), (0.18, 6), (0.20, 6)] {
                let ease = BriefEase(duration: duration, frames: 30)
                var steps: [Double] = [], time = 0.0
                while let share = ease.share(time) {
                    if share != steps.last { steps.append(share) }
                    XCTAssertGreaterThanOrEqual(share, min(1, time / duration) - 0.02, "A step is never late")
                    XCTAssertLessThanOrEqual(share, min(1, time / duration + 1 / (30 * duration)) + 1e-9)
                    time += 1 / display
                }
                XCTAssertEqual(steps.first, 0)
                XCTAssertEqual(steps, steps.sorted())
                XCTAssertGreaterThanOrEqual(try XCTUnwrap(steps.last), 0.9)
                XCTAssertLessThanOrEqual(steps.count - 1, most, "\(duration) at \(display)")
                XCTAssertGreaterThanOrEqual(time, duration - 1e-9)
                XCTAssertEqual(BriefEase.way(0), 0, accuracy: 1e-6)
                XCTAssertEqual(BriefEase.way(1), 1, accuracy: 1e-6)
            }
        }
    }

    /// A schedule without a limit runs as fast as the display, up to 144 times a second.
    func testNoEndlessMotionRunsAtThePaceOfTheDisplay() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        // The opening ends by itself after a moment.
        let brief = ["OrbitOpening.swift"]
        let walker = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        var seen = 0
        for case let file as URL in walker where file.pathExtension == "swift" && !brief.contains(file.lastPathComponent) {
            for (number, line) in try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n").enumerated() {
                guard let start = line.range(of: "TimelineView(.animation") else { continue }
                seen += 1
                let rest = line[start.upperBound...], place = "\(file.lastPathComponent):\(number + 1)"
                XCTAssertTrue(rest.hasPrefix("(minimumInterval"), "\(place) has no limit")
                XCTAssertFalse(rest.contains("nil"), "\(place) can lose its limit")
            }
        }
        XCTAssertGreaterThan(seen, 5, "The sources were not found")
    }
}

/// The moving layers against the curve that was painted frame by frame.
final class NetworkTraceShapeTests: XCTestCase {
    private typealias Frame = NetworkTrafficFrame
    private let plot = CGRect(x: 3, y: 3, width: 278, height: 60)
    private func readings(_ values: [Double]) -> [Frame.Reading] {
        values.enumerated().map { .init(end: Double($0.offset + 1), span: 1, down: $0.element, up: $0.element / 3) }
    }

    func testTheTraceTravelsExactlyOneReading() throws {
        let frame = Frame(samples: readings([1, 4, 2, 6, 3]), now: 5, status: .active)
        let shape = NetworkTraceShape(frame, plot: plot)
        XCTAssertEqual(shape.shift, plot.width / 30, accuracy: 1e-6)
        XCTAssertEqual(shape.curves.count, 2)
        for curve in shape.curves {
            XCTAssertEqual(curve.last.x, plot.maxX, accuracy: 1e-6)
            XCTAssertEqual(curve.fill != nil, curve.incoming, "Only the received line stands on a fill")
            // It starts where the last frame of the reading before stood and ends on this one.
            let rate = curve.incoming ? 6.0 : 2, target = curve.incoming ? 3.0 : 1
            XCTAssertEqual(try XCTUnwrap(curve.ends.first), plot.maxY - plot.height * frame.previousScale.fraction(rate), accuracy: 1e-6)
            XCTAssertEqual(try XCTUnwrap(curve.ends.last), plot.maxY - plot.height * frame.scale.fraction(target), accuracy: 1e-6)
        }
    }
    private func points(_ path: CGPath) -> [CGPoint] {
        var ends: [CGPoint] = []
        path.applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint: ends.append(element.pointee.points[0])
            case .addCurveToPoint: ends.append(element.pointee.points[2])
            default: break
            }
        }
        return ends
    }
    func testEveryPointStandsWhereTheFrameByFrameCurveHadIt() throws {
        let frame = Frame(samples: readings([1, 4, 2, 6, 3, 5, 5, 0.5]), now: 8, status: .active)
        let motion = NetworkPlotMotion(frame)
        for mirrored in [false, true] { for curve in NetworkTraceShape(frame, plot: plot, mirrored: mirrored).curves {
            let ends = points(curve.path)
            XCTAssertEqual(ends.count, frame.samples.count)
            for (point, sample) in zip(ends, frame.samples) {
                let before = motion.point(sample, incoming: curve.incoming, frame: frame, cursor: frame.historyEdge, plot: plot, mirrored: mirrored)
                // A path keeps its points in single precision.
                XCTAssertEqual(point.x, before.x, accuracy: 0.001)
                XCTAssertEqual(point.y, before.y, accuracy: 0.001)
            }
        } }
    }
    /// The way to a new reading at its start, in the middle and at its end, while a peak changes the scale.
    func testTheMovingTraceStandsOnThePaintedOneAllTheWay() throws {
        let frame = Frame(samples: readings([1, 4, 2, 6, 3, 40]), now: 6, status: .active)
        let shape = NetworkTraceShape(frame, plot: plot, mirrored: true), edge = frame.historyEdge, before = try XCTUnwrap(edge.previous)
        XCTAssertTrue(shape.rescaled)
        XCTAssertEqual(shape.curves.count, 2)
        for share in [0.0, 0.5, 1.0] {
            var motion = NetworkPlotMotion(frame)
            motion.vector = before + share * (edge.now - before)
            let part = CGFloat(share)
            for curve in shape.curves {
                let then = points(curve.before), now = points(curve.path)
                XCTAssertEqual(then.count, frame.samples.count)
                XCTAssertEqual(now.count, frame.samples.count)
                for (sample, (start, end)) in zip(frame.samples, zip(then, now)) {
                    let painted = motion.point(sample, incoming: curve.incoming, frame: frame, cursor: edge, plot: plot, mirrored: true)
                    // Core Animation moves the belt and the outline in straight lines.
                    let x = start.x + (end.x - start.x) * part
                    XCTAssertEqual(x + shape.shift * (1 - part), painted.x, accuracy: 0.001)
                    XCTAssertEqual(start.y + (end.y - start.y) * part, painted.y, accuracy: 0.001)
                }
            }
        }
    }

    func testLosingCompressionDoesNotInventAnUploadPeak() throws {
        // The second reading compresses peaks above 12.5 kbps. The third
        // removes compression as upload rises from zero to just 1 Mbps.
        let readings: [Frame.Reading] = [
            .init(end: 1, span: 1, down: 100, up: 0),
            .init(end: 2, span: 1, down: 0.01, up: 0),
            .init(end: 3, span: 1, down: 100, up: 1)
        ]
        let frame = Frame(samples: readings, now: 3, status: .active)
        XCTAssertNotNil(frame.previousScale.knee)
        XCTAssertNil(frame.scale.knee)
        for mirrored in [false, true] {
            let shape = NetworkTraceShape(frame, plot: plot, mirrored: mirrored)
            let upload = try XCTUnwrap(shape.curves.first { !$0.incoming })
            let before = try XCTUnwrap(points(upload.before).last)
            let after = try XCTUnwrap(points(upload.path).last)
            let floor = NetworkForm.floor(plot, mirrored: mirrored)
            let target = NetworkForm.level(1.0 / 125, incoming: false, plot: plot, mirrored: mirrored)
            XCTAssertEqual(before.x + shape.shift, plot.maxX, accuracy: 0.001)
            XCTAssertEqual(before.y, floor, accuracy: 0.001)
            XCTAssertEqual(after.y, target, accuracy: 0.001)
            XCTAssertGreaterThanOrEqual(upload.ends.count, 2)
            for (index, height) in upload.ends.enumerated() {
                let t = CGFloat(index) / CGFloat(upload.ends.count - 1)
                XCTAssertEqual(height, floor + (target - floor) * t, accuracy: 0.001)
            }
        }
    }

    func testNothingMovesWithoutAReadingBefore() {
        let shape = NetworkTraceShape(Frame(samples: readings([2]), now: 1, status: .active), plot: plot)
        XCTAssertEqual(shape.shift, 0)
        XCTAssertTrue(shape.curves.allSatisfy(\.single))
    }
}
