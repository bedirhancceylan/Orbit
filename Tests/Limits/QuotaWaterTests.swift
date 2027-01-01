import XCTest
import SwiftUI
import AppKit
import QuartzCore
@testable import Desk

final class QuotaWaterTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func report(_ value: Double = 42, reversed: Bool = false) -> LimitReading {
        let short = LimitWindow(minutes: 300, remaining: 68, reset: now + 2350)
        let week = LimitWindow(minutes: 10080, remaining: value, reset: now + 43510)
        return LimitReading(windows: reversed ? [week, short] : [short, week], date: now)
    }

    @MainActor private func pair(_ data: LimitReading, time: Double = 0.65) -> PairedLimits {
        PairedLimits(providers: [.claude, .codex], data: [.codex: .init(weekly: data.weekly(at: now), measured: data.date)],
                     live: false, select: { _ in }, date: now, time: time)
    }

    @MainActor func testProviderAndWindowOrderDoNotChangeTheReading() {
        for reversed in [false, true] {
            let data = report(reversed: reversed)
            let rings = pair(data).rings
            XCTAssertEqual(rings.map(\.provider), [.codex, .claude])
            XCTAssertEqual(rings[0].level, 0.42)
            XCTAssertNil(rings[1].level)
            XCTAssertEqual(rings[0].period.reset, now + 43510)
            guard case let .limits(values) = data.ink(at: now) else { return XCTFail() }
            XCTAssertEqual(values.compactMap(\.readableFraction).sorted(), [0.42, 0.68])
            XCTAssertEqual(values.compactMap(\.cycleEnd).sorted(), [now + 2350, now + 43510])
        }
        XCTAssertEqual(LimitProvider.ringOrder([.cursor, .codex]), [.cursor, .codex])
        XCTAssertEqual(QuotaRing.center(0, count: 1), 160)
        XCTAssertEqual(QuotaRing.center(0, count: 2) + QuotaRing.center(1, count: 2), 320)
    }

    @MainActor func testOnlyVisiblePartialMeasuredLevelsNeedFrames() {
        for n: Double? in [nil, -.infinity, .nan, -0.01, 0, 0.42, 1, 1.01] {
            for provider in LimitProvider.allCases {
                let ring = QuotaRing(provider: provider, fraction: n, slot: 0, name: "weekly", reset: nil)
                if provider == .cursor || provider == .copilot { XCTAssertNil(ring.level) }
                for live in [false, true] {
                    let drawing = QuotaWater(rings: [ring], y: 66, time: 0, live: live)
                    XCTAssertEqual(drawing.running, live && provider.live && n == 0.42)
                }
            }
        }
        let empty = LimitReading(windows: [report().windows[0]], date: now)
        XCTAssertNil(pair(empty).rings.first?.level)
        let stale = LimitReading(windows: report().windows, date: now - 900)
        XCTAssertNil(pair(stale).rings.first?.level)
        let hidden = PairedLimits(providers: [.codex, .claude],
                                  data: [.codex: .init(weekly: report().weekly(at: now), actionTitle: "Connect")], live: true, select: { _ in }, date: now)
        XCTAssertTrue(hidden.rings.allSatisfy { $0.level == nil })
    }

    @MainActor func testCoverStopsWavesAndRefreshMotionUntilTheCardIsVisibleAgain() throws {
        let tile = Tile(PanelID.limits.record())
        tile.options[InkDesign.key] = "1"
        let wave = QuotaRing(provider: .codex, fraction: 0.42, slot: 0, name: "weekly", reset: now)
        let request = QuotaRing(provider: .claude, fraction: 0, slot: 0, name: "weekly", reset: now, busy: true)
        for rings in [[wave], [wave, request]] {
            let fill = try XCTUnwrap(QuotaLevelChange(filling: rings, at: 1))
            func water(visible: Bool) -> QuotaWater {
                QuotaWater(rings: rings, y: 66, time: 0, live: tile.showsQuotaMotion(visible: visible))
            }
            for covered in [false, true, false] {
                tile.covered = covered
                let card = water(visible: true)
                XCTAssertEqual(card.running, !covered)
                XCTAssertEqual(card.needsTimeline(for: fill), !covered)
                XCTAssertEqual(card.needsTimeline(for: nil), !covered && rings.contains(request))
                XCTAssertFalse(water(visible: false).running)
                XCTAssertFalse(water(visible: false).needsTimeline(for: fill))
            }
        }
    }

    func testFlowMovesWithoutChangingTheMeanOrExceedingTheWell() {
        let codex = QuotaWave.layers(.codex), claude = QuotaWave.layers(.claude)
        XCTAssertEqual(codex.count, 3)
        XCTAssertTrue(Set(codex.map { abs($0.period) }).isDisjoint(with: claude.map { abs($0.period) }), "Two wells must not move as copies")
        for layer in codex + claude {
            let turns = QuotaWave.loop / abs(layer.period)
            XCTAssertEqual(turns, turns.rounded(), accuracy: 0.000001, "A layer would jump at the end of the loop")
        }
        for level in [0, 0.0001, 0.01, 0.42, 0.5, 0.68, 0.99, 0.9999, 1] {
            let baseline = QuotaWave.baseline(level)
            for layer in codex + claude {
                for wanted in [-40.0, 0, 40] {
                    let tilt = QuotaWave.tilt(wanted, level: level), phase = QuotaWave.phase(3.1, layer: layer, right: true)
                    let ends = (0...64).map { QuotaWave.height(Double($0) / 64, level: level, layer: layer, phase: phase, tilt: tilt) }
                    XCTAssertTrue(ends.allSatisfy { (-0.000001...104.000001).contains($0) }, "\(level) \(wanted)")
                }
                func points(_ t: Double) -> [Double] {
                    let phase = QuotaWave.phase(t, layer: layer, right: false)
                    return (0..<64).map { QuotaWave.height(Double($0) / 64, level: level, layer: layer, phase: phase, tilt: 0) }
                }
                for time in [0.0, 0.07, 0.5, 2.37, 45.59, 45.6] {
                    let heights = points(time)
                    XCTAssertTrue(heights.allSatisfy { (0...104).contains($0) })
                    XCTAssertEqual(heights.reduce(0, +) / 64, baseline, accuracy: 0.000001)
                }
                XCTAssertTrue(zip(points(0), points(QuotaWave.loop)).allSatisfy { abs($0 - $1) < 0.000001 })
                XCTAssertEqual(points(0) == points(0.5), level == 0 || level == 1)
            }
        }
    }

    /// The first reading fills both wells from the bottom. A missing one stays as it is.
    func testTheFirstReadingFillsTheWells() throws {
        func rings(_ a: Double?, _ b: Double?) -> [QuotaRing] {
            [a, b].enumerated().map { QuotaRing(provider: .codex, fraction: $1, slot: $0, name: "weekly", reset: now) }
        }
        XCTAssertNil(QuotaLevelChange(filling: rings(nil, nil), at: 1))
        XCTAssertNil(QuotaLevelChange(filling: rings(0, nil), at: 1))
        let first = try XCTUnwrap(QuotaLevelChange(filling: rings(0.42, nil), at: 1))
        XCTAssertEqual(first.value(0, target: 0.42, at: 1), 0)
        XCTAssertEqual(first.value(1, target: 0, at: 1), 0)
        XCTAssertGreaterThan(first.value(0, target: 0.42, at: 1.2), 0.1)
        XCTAssertEqual(first.value(0, target: 0.42, at: 1 + QuotaWave.duration), 0.42)
        XCTAssertTrue(first.finished(at: 1 + QuotaWave.rest))
    }

    /// Amber is a little left and red is nearly nothing. Both are the same for every provider, and enough is no colour.
    func testOnlyALowLevelWarns() {
        for level in [nil, 0.15, 0.42, 1] { XCTAssertNil(QuotaPalette.alarm(level)) }
        for level in [0.149, 0.05] { XCTAssertEqual(QuotaPalette.alarm(level), CardLook.caution) }
        for level in [0.049, 0] { XCTAssertEqual(QuotaPalette.alarm(level), CardLook.critical) }
    }

    /// The water asks for the frames of clouds, and nothing in it lies under a moving mask.
    @MainActor func testTheWaterTakesFewFramesAndNoMask() throws {
        Cadence.held = false
        defer { Cadence.held = nil }
        for (provider, level) in [(LimitProvider.codex, 0.42), (.claude, 0.03)] {
            let stage = QuotaLiquidStage(frame: CGRect(x: 0, y: 0, width: 104, height: 104))
            stage.show(QuotaLiquidLayers(provider: provider, level: level, right: false))
            func all(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(all) }
            let layers = all(try XCTUnwrap(stage.layer)), motions = layers.flatMap { layer in (layer.animationKeys() ?? []).compactMap(layer.animation) }
            XCTAssertTrue(layers.allSatisfy { $0.mask == nil })
            XCTAssertEqual(motions.count, 6, "Three surfaces and their lines")
            XCTAssertTrue(motions.allSatisfy { $0.preferredFrameRateRange.maximum == 15 && $0.repeatCount == .infinity })
        }
    }

    /// Every side of the two vessels keeps the inset of all cards, and the last line ends on it.
    @MainActor func testTheVesselsKeepTheInsetOfEveryCard() throws {
        let data = LimitRingData(weekly: report().weekly(at: now), session: report().session(at: now), measured: now)
        let card = PairedLimits(providers: [.codex, .claude], data: [.codex: data, .claude: data], live: false, select: { _ in }, date: now)
        let ink = try CardInk.bounds(card.environment(\.colorScheme, .dark))
        XCTAssertEqual(ink.minY, CardLook.inset, accuracy: 1.5)
        XCTAssertEqual(WidgetSize.wide.height - ink.maxY, CardLook.inset, accuracy: 1.5)
        XCTAssertGreaterThanOrEqual(ink.minX, CardLook.inset - 1)
        XCTAssertLessThanOrEqual(ink.maxX, WidgetSize.width - CardLook.inset + 1)
        XCTAssertEqual(ink.midX, WidgetSize.width / 2, accuracy: 4)
    }

    func testARequestKeepsTheLevelAndOnlyAddsALight() {
        let calm = QuotaRing(provider: .claude, fraction: 1, slot: 0, name: "weekly", reset: nil)
        let busy = QuotaRing(provider: .claude, fraction: 1, slot: 0, name: "weekly", reset: nil, busy: true)
        XCTAssertEqual(busy.level, 1)
        XCTAssertEqual(busy.period, calm.period)
        XCTAssertFalse(QuotaWater(rings: [calm], y: 66, time: 0, live: true).running)
        XCTAssertTrue(QuotaWater(rings: [busy], y: 66, time: 0, live: true).running)
        XCTAssertFalse(QuotaWater(rings: [busy], y: 66, time: 0, live: false).running, "Reduce Motion stays still")
        XCTAssertFalse(QuotaRing(provider: .cursor, fraction: nil, slot: 0, name: "", reset: nil, busy: true).busy)
        XCTAssertTrue(QuotaFace.used(42)?.contains("58") == true)
        XCTAssertNil(QuotaFace.used(nil))
        XCTAssertNil(QuotaFace.used(.nan))
    }

    func testSameWindowInterpolatesButANewPeriodOrGapReplacesTheSurface() {
        func ring(_ amount: Double?, reset: Date? = nil) -> QuotaRing {
            QuotaRing(provider: .codex, fraction: amount, slot: 0, name: "weekly", reset: reset ?? now)
        }
        XCTAssertEqual(ring(0.42).period, ring(0.36).period)
        XCTAssertNotEqual(ring(0.42).period, ring(nil).period)
        XCTAssertNotEqual(ring(0.42).period, ring(0.36, reset: now + 10).period)
    }

    func testProviderChangeNeverInheritsTheOtherWaterLevelOrItsFill() throws {
        for reset: Date? in [now, nil] {
            func ring(_ provider: LimitProvider, _ level: Double) -> QuotaRing {
                QuotaRing(provider: provider, fraction: level, slot: 0, name: "weekly", reset: reset)
            }
            let chat = ring(.codex, 0.42), claude = ring(.claude, 0.78)
            XCTAssertNotEqual(chat.period, claude.period)
            for (old, new) in [(chat, claude), (claude, chat)] {
                let fill = try XCTUnwrap(QuotaLevelChange(filling: [old], at: 1))
                XCTAssertNil(QuotaLevelChange(from: [old], to: [new], previous: nil, at: 1.2))
                XCTAssertNil(QuotaLevelChange(from: [old], to: [new], previous: fill, at: 1.2))
            }
        }
    }

    func testEmptyAndFullWellsStopAsSoonAsTheLevelArrives() throws {
        func rings(_ level: Double) -> [QuotaRing] {
            [QuotaRing(provider: .codex, fraction: level, slot: 0, name: "weekly", reset: now)]
        }
        let start = 1.0, arrival = start + 0.9
        for target in [0.0, 1.0] {
            let change = try XCTUnwrap(QuotaLevelChange(from: rings(0.42), to: rings(target), previous: nil, at: start))
            XCTAssertFalse(change.finished(at: arrival.nextDown))
            XCTAssertEqual(change.value(0, target: target, at: arrival), target)
            XCTAssertEqual(change.tilt(0, target: target, at: arrival), 0)
            XCTAssertTrue(change.finished(at: arrival))
        }
        let full = try XCTUnwrap(QuotaLevelChange(filling: rings(1), at: start))
        XCTAssertFalse(full.finished(at: arrival.nextDown))
        XCTAssertTrue(full.finished(at: arrival))
        let partial = try XCTUnwrap(QuotaLevelChange(filling: rings(0.42), at: start))
        XCTAssertFalse(partial.finished(at: arrival))
        XCTAssertTrue(partial.finished(at: start + QuotaWave.rest))
    }

    @MainActor func testOnlyAChangingPartialWellNeedsTimeToSettleInAPair() throws {
        func rings(_ chat: Double, _ claude: Double) -> [QuotaRing] {
            let data: [LimitProvider: LimitRingData] = [
                .codex: .init(weekly: report(chat).weekly(at: now)),
                .claude: .init(weekly: report(claude, reversed: true).weekly(at: now))
            ]
            return PairedLimits(providers: [.claude, .codex], data: data, live: true, select: { _ in }, date: now).rings
        }
        let old = rings(42, 73), drained = rings(0, 73)
        XCTAssertEqual(old.map(\.level), [0.42, 0.73])
        XCTAssertNotEqual(old[0].period, old[1].period)
        let one = try XCTUnwrap(QuotaLevelChange(from: old, to: drained, previous: nil, at: 1))
        XCTAssertTrue(one.finished(at: 1 + QuotaWave.duration))
        let water = QuotaWater(rings: drained, y: 66, time: 0, live: true)
        XCTAssertTrue(water.running, "The other surface keeps moving in Core Animation")
        XCTAssertFalse(water.needsTimeline(for: nil))
        let both = try XCTUnwrap(QuotaLevelChange(from: old, to: rings(0, 52), previous: nil, at: 1))
        XCTAssertFalse(both.finished(at: 1 + QuotaWave.duration))
        XCTAssertNotEqual(both.tilt(1, target: 0.52, at: 2), 0)
        XCTAssertTrue(both.finished(at: 1 + QuotaWave.rest))
    }

    func testLevelRetargetsFromVisibleHeightAndSkipsMissingMeasurements() throws {
        func rings(_ level: Double?, reset: Date? = nil) -> [QuotaRing] {
            [QuotaRing(provider: .codex, fraction: level, slot: 0, name: "weekly", reset: reset ?? now)]
        }
        let first = try XCTUnwrap(QuotaLevelChange(from: rings(0.42), to: rings(0.78), previous: nil, at: 1))
        XCTAssertEqual(first.value(0, target: 0.78, at: 1), 0.42, accuracy: 0.000001)
        let middle = first.value(0, target: 0.78, at: 1.2)
        XCTAssertGreaterThan(middle, 0.42)
        XCTAssertLessThan(middle, 0.78)
        XCTAssertEqual(first.value(0, target: 0.78, at: 1 + QuotaWave.duration), 0.78)
        XCTAssertEqual(first.tilt(0, target: 0.78, at: 1), 0)
        XCTAssertNotEqual(first.tilt(0, target: 0.78, at: 1.2), 0)
        XCTAssertLessThan(abs(first.tilt(0, target: 0.78, at: 3.2)), 0.2, "The surface comes to rest")
        XCTAssertEqual(first.tilt(0, target: 0.78, at: 1 + QuotaWave.rest), 0)
        XCTAssertFalse(first.finished(at: 1 + QuotaWave.duration))
        let next = try XCTUnwrap(QuotaLevelChange(from: rings(0.78), to: rings(0), previous: first, at: 1.2))
        XCTAssertEqual(next.value(0, target: 0, at: 1.2), middle, accuracy: 0.000001)
        XCTAssertEqual(next.value(0, target: 0, at: 1.2 + QuotaWave.duration), 0)
        XCTAssertTrue(next.finished(at: 1.2 + QuotaWave.duration))
        XCTAssertTrue(next.finished(at: 1.2 + QuotaWave.rest))
        XCTAssertNil(QuotaLevelChange(from: rings(nil), to: rings(0.42), previous: nil, at: 2))
        XCTAssertNil(QuotaLevelChange(from: rings(0.42), to: rings(nil), previous: first, at: 2))
        XCTAssertNil(QuotaLevelChange(from: rings(0.42), to: rings(0.42), previous: nil, at: 2))
        XCTAssertNil(QuotaLevelChange(from: rings(0.42), to: rings(1, reset: now+60), previous: nil, at: 2))
    }

    @MainActor func testBothButtonsRemainAccessibleAndIndependent() throws {
        _ = NSApplication.shared
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            var taps = [LimitProvider]()
            let connect = english ? "Connect" : "Bağlan"
            let card = PairedLimits(providers: [.claude, .codex],
                                    data: [.codex: .init(weekly: report().weekly(at: now)), .claude: .init(actionTitle: connect)], live: false, select: { taps.append($0) }, date: now)
            let host = NSHostingView(rootView: card.environment(\.accessibilityEnabled, true))
            let bounds = CGRect(x: 0, y: 0, width: 320, height: 168)
            let panel = NSPanel(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            defer { panel.close() }
            host.sizingOptions = []
            host.frame = bounds
            panel.contentView = host
            host.layoutSubtreeIfNeeded()
            _ = host.accessibilityHitTest(panel.convertPoint(toScreen: NSPoint(x: 85, y: 100)))
            let buttons = try XCTUnwrap(host.accessibilityChildren()?.map { $0 as AnyObject })
            XCTAssertEqual(buttons.count, 2)
            for (index, item) in buttons.enumerated() {
                XCTAssertEqual(item.accessibilityRole?(), NSAccessibility.Role.button)
                let name: String = try XCTUnwrap(item.accessibilityLabel?())
                let value: String = try XCTUnwrap(item.accessibilityValue?())
                if index == 0 {
                    XCTAssertEqual(name, english ? "Chat (Codex) weekly allowance remaining" : "Chat (Codex) haftalık kalan hak")
                    XCTAssertTrue(value.hasPrefix(english ? "42%" : "%42"))
                } else {
                    XCTAssertTrue(name.contains("Claude"))
                    XCTAssertEqual(value, connect)
                }
                XCTAssertTrue(item.accessibilityPerformPress?() == true)
            }
            XCTAssertEqual(taps, [.codex, .claude])
        }
    }

    @MainActor func testBothLiquidLayersStayInsideTheirOwnWells() throws {
        _ = NSApplication.shared
        func render(_ level: Double, at time: Double) throws -> CGImage {
            let rings = (0...1).map { QuotaRing(provider: .codex, fraction: level, slot: $0,
                                                 name: "test", reset: nil) }
            let face = QuotaWater(rings: rings, y: 72, time: time, live: false)
                .background(InkColor.black)
            let renderer = ImageRenderer(content: face)
            renderer.scale = 1
            return try XCTUnwrap(renderer.cgImage)
        }
        func red(_ image: CGImage, at x: Int, _ y: Int) throws -> CGFloat {
            let dot = try XCTUnwrap(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
            let bitmap = NSBitmapImageRep(cgImage: dot)
            return try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB)).redComponent
        }
        let empty = try render(0, at: 0)
        let full = try render(1, at: 0)
        let first = try render(0.42, at: 0)
        let next = try render(0.42, at: 0.5)
        XCTAssertEqual(first.width, 320)
        XCTAssertEqual(first.height, 168)
        for x in [85, 235] {
            XCTAssertGreaterThan(try red(full, at: x, 104), try red(empty, at: x, 104) + 0.1)
            XCTAssertEqual(try red(full, at: x, 158), try red(empty, at: x, 158), accuracy: 0.01)
            var changed = 0
            for y in 74...86 {
                if abs(try red(first, at: x, y) - red(next, at: x, y)) > 0.02 { changed += 1 }
            }
            XCTAssertGreaterThan(changed, 0)
        }
    }
}
