import AppKit
import SwiftUI
import XCTest
@testable import Desk

/// Layers that play by themselves show the same picture as the painted cards.
@MainActor final class MovingLayersTests: XCTestCase {
    private func picture<V: View>(_ view: V, _ size: CGSize) throws -> NSBitmapImageRep {
        try CardSheetTests.image(view.background(Color.black), size, scale: 2, settle: 0.02)
    }
    /// Both pictures show this instant, however long the Mac takes to draw them.
    private func hold() -> EndlessMotion.Moment {
        let moment = EndlessMotion.Moment()
        EndlessMotion.held = moment
        return moment
    }
    override func tearDown() async throws { EndlessMotion.held = nil }

    private func distance(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> (worst: Double, mean: Double) {
        var worst = 0.0, sum = 0.0, count = 0.0
        for y in stride(from: 0, to: a.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: a.pixelsWide, by: 2) {
                guard let p = a.colorAt(x: x, y: y), let q = b.colorAt(x: x, y: y) else { continue }
                let d = Double(max(abs(p.redComponent - q.redComponent), abs(p.greenComponent - q.greenComponent), abs(p.blueComponent - q.blueComponent)))
                worst = max(worst, d)
                sum += d
                count += 1
            }
        }
        return (worst, sum / max(1, count))
    }

    func testWaterAtRestLooksLikeThePaintedWater() throws {
        for (left, right) in [(0.42, 0.68), (0.02, 0.96)] {
            let rings = [QuotaRing(provider: .codex, fraction: left, slot: 0, name: "a", reset: nil),
                         QuotaRing(provider: .claude, fraction: right, slot: 1, name: "b", reset: nil)]
            func water(_ time: Double, live: Bool) -> QuotaWater { .init(rings: rings, y: 84, time: time, live: live) }
            let moment = hold(), moving = try picture(water(0, live: true), WidgetSize.wide.size)
            let result = distance(moving, try picture(water(moment.date, live: false), WidgetSize.wide.size))
            XCTAssertLessThan(result.worst, 0.25, "\(left) \(right)")
            XCTAssertLessThan(result.mean, 0.008, "\(left) \(right)")
        }
    }

    func testTheRibbonLooksLikeThePaintedRibbon() throws {
        // With Reduce Motion the painted ribbon stands at the start of its round. A card
        // then shows only that one, the hosted Macs have the setting on.
        let elapsed = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 1.13
        for (ready, worked) in [(true, [Range<Double>]()), (false, [0.0..<900])] {
            var painted = OrbitGapRibbon(state: ready ? .ready : .playing, selection: 0..<5400, now: ready ? 0 : 900, busy: [6300..<6900],
                                         spans: worked, phase: 0.07 + elapsed / OrbitGapRibbon.period, active: true)
            let whole = try picture(painted, OrbitGapRibbon.size), moment = hold()
            var under = painted
            under.part = .under
            painted.part = .over
            let bars = OrbitGapBars(shape: .init(start: 0, end: 210, ready: ready), passed: worked.map { OrbitGapRibbon.x($0.lowerBound)..<OrbitGapRibbon.x($0.upperBound) },
                                    elapsed: elapsed, uptime: moment.media)
            let layered = try picture(ZStack(alignment: .topLeading) { under; bars.frame(width: 280, height: 44).offset(x: 6); painted }, OrbitGapRibbon.size)
            let result = distance(layered, whole)
            XCTAssertLessThan(result.worst, 0.08, "ready \(ready)")
            XCTAssertLessThan(result.mean, 0.006, "ready \(ready)")
        }
    }

    /// Traffic that crosses, with a mark at both ends. A brief peak compresses the scale.
    private func traffic(swapped: Bool = false, peak: Bool = false) -> NetworkTrafficFrame {
        let list = (1...30).map { second -> NetworkTrafficFrame.Reading in
            let t = Double(second), a = 10 + 6 * sin(t / 3), b = 11 + 6 * cos(t / 2.3)
            return .init(end: t, span: 1, down: peak && second == 9 ? 900 : swapped ? b : a, up: swapped ? a : b)
        }
        return .init(samples: list, now: 30, status: .active)
    }

    func testTheNetworkLayersLookLikeThePaintedLines() throws {
        let colors = NetworkColors(light: false)
        for (compact, height, peak) in [(false, NetworkTrafficStyle.ink.graphHeight, false), (false, NetworkTrafficStyle.ink.graphHeight, true),
                                        (true, NetworkToolFace.graph, false)] {
            let frame = traffic(peak: peak), size = CGSize(width: 284, height: height)
            XCTAssertEqual(frame.scale.knee != nil, peak)
            let moving = try picture(NetworkTraceLayers(frame: frame, look: colors.trace(compact: compact, apart: false), duration: nil), size)
            let painted = try picture(NetworkHistory(frame: frame, colors: colors, compact: compact, cursor: .init(now: 30, previous: nil),
                                                     motion: NetworkPlotMotion(frame)), size)
            let result = distance(moving, painted)
            XCTAssertLessThan(result.worst, 0.25, "compact \(compact) peak \(peak)")
            XCTAssertLessThan(result.mean, 0.008, "compact \(compact) peak \(peak)")
        }
    }

    /// In one colour only the form is left to tell the two ways apart. Two lines of one form
    /// would give the same picture with the ways exchanged.
    func testReceivedAndSentDifferWithoutColour() throws {
        for (compact, height) in [(false, NetworkTrafficStyle.ink.graphHeight), (true, NetworkToolFace.graph)] {
            let look = NetworkTraceLayers.Look(down: .white, up: .white, idle: .gray, grid: .darkGray, core: .black, ink: .white, compact: compact, apart: false)
            func grey(_ frame: NetworkTrafficFrame) throws -> NSBitmapImageRep {
                try picture(NetworkTraceLayers(frame: frame, look: look, duration: nil), .init(width: 284, height: height))
            }
            let result = distance(try grey(traffic()), try grey(traffic(swapped: true)))
            XCTAssertGreaterThan(result.worst, 0.5, "compact \(compact)")
            XCTAssertGreaterThan(result.mean, 0.04, "compact \(compact)")
        }
    }

    /// Every round has to join on to itself, or the motion would jump once in each.
    func testEveryWaveClosesItsRound() {
        for provider in [LimitProvider.codex, .claude] {
            for layer in QuotaWave.layers(provider) {
                XCTAssertEqual((QuotaWave.loop / layer.period).rounded(), QuotaWave.loop / layer.period, accuracy: 1e-6)
                XCTAssertEqual(QuotaWave.height(0.3, level: 0.5, layer: layer, phase: 0, tilt: 0),
                               QuotaWave.height(1.3, level: 0.5, layer: layer, phase: 0, tilt: 0), accuracy: 1e-9)
            }
        }
        for unit in stride(from: 0.0, to: 1, by: 0.1) {
            XCTAssertEqual(OrbitGapRibbon.halfHeight(at: unit, phase: 0.07, ready: true), OrbitGapRibbon.halfHeight(at: unit, phase: 1.07, ready: true), accuracy: 1e-9)
        }
    }
}
