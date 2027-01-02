import AppKit
import Engine
import SwiftUI
import XCTest
@testable import Desk

/// Counts how often SwiftUI asks for its picture.
private struct CountedPatch: View, Animatable {
    final class Paints { var count = 0 }
    var amount: Double
    let paints: Paints
    var animatableData: Double {
        get { amount }
        set { amount = newValue }
    }
    var body: some View {
        paints.count += 1
        return Color.white.opacity(amount)
    }
}

/// Layers that play by themselves show the same picture as the painted cards.
@MainActor final class MovingLayersTests: XCTestCase {
    private func picture<V: View>(_ view: V, _ size: CGSize) throws -> NSBitmapImageRep {
        try CardSheetTests.image(view.background(Color.black), size, scale: 2, settle: 0.02)
    }
    /// Both pictures show this instant, however long the Mac takes to draw them.
    private func hold(_ date: Double) -> EndlessMotion.Moment {
        var moment = EndlessMotion.Moment()
        moment.date = date
        EndlessMotion.held = moment
        return moment
    }
    override func tearDown() async throws { EndlessMotion.held = nil }

    private func distance(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> (worst: Double, mean: Double) {
        XCTAssertEqual([a.pixelsWide, a.pixelsHigh], [b.pixelsWide, b.pixelsHigh])
        guard let p = a.bitmapData, let q = b.bitmapData else { XCTFail("No picture"); return (1, 1) }
        // The bytes themselves. Both pictures are opaque, and a colour object for each pixel takes longer than the drawing.
        var worst = 0, sum = 0, count = 0, y = 0
        while y < min(a.pixelsHigh, b.pixelsHigh) {
            var x = 0
            while x < min(a.pixelsWide, b.pixelsWide) {
                let i = y * a.bytesPerRow + x * 4, j = y * b.bytesPerRow + x * 4
                var d = 0, k = 0
                while k < 3 { d = max(d, abs(Int(p[i + k]) - Int(q[j + k]))); k += 1 }
                worst = max(worst, d)
                sum += d
                count += 1
                x += 2
            }
            y += 2
        }
        return (Double(worst) / 255, Double(sum) / Double(max(1, count)) / 255)
    }

    func testWaterAtRestLooksLikeThePaintedWater() throws {
        // The start of a round, its middle and the last moment before it joins on to itself.
        for (left, right, share) in [(0.42, 0.68, 0.0), (0.42, 0.68, 0.5), (0.02, 0.96, 0.5), (0.42, 0.68, 0.999)] {
            let rings = [QuotaRing(provider: .codex, fraction: left, slot: 0, name: "a", reset: nil),
                         QuotaRing(provider: .claude, fraction: right, slot: 1, name: "b", reset: nil)]
            func water(_ time: Double, live: Bool) -> QuotaWater { .init(rings: rings, y: 84, time: time, live: live) }
            let moment = hold(share * QuotaWave.loop), moving = try picture(water(0, live: true), WidgetSize.wide.size)
            let result = distance(moving, try picture(water(moment.date, live: false), WidgetSize.wide.size))
            XCTAssertLessThan(result.worst, 0.25, "\(left) \(right) at \(share)")
            XCTAssertLessThan(result.mean, 0.008, "\(left) \(right) at \(share)")
        }
    }

    func testTheRibbonLooksLikeThePaintedRibbon() throws {
        // With Reduce Motion the painted ribbon stands at the start of its round. A card
        // then shows only that one, the hosted Macs have the setting on.
        let shares: [Double] = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? [0] : [0, 0.5, 0.98]
        for (tint, worked) in [(CardLook.accent, [Range<Double>]()), (0xE95CB6, [0.0..<900])] {
            for share in shares {
                var painted = OrbitGapRibbon(state: .playing, selection: 0..<5400, now: 900, busy: [6300..<6900],
                                             spans: worked, phase: 0.07 + share, tint: tint)
                let whole = try picture(painted, OrbitGapRibbon.size), moment = hold(0)
                var under = painted
                under.part = .under
                painted.part = .over
                let bars = OrbitGapBars(shape: .init(start: 0, end: OrbitGapRibbon.x(5400), tint: tint), passed: worked.map { OrbitGapRibbon.x($0.lowerBound)..<OrbitGapRibbon.x($0.upperBound) },
                                        elapsed: share * OrbitGapRibbon.period, uptime: moment.media)
                let layered = try picture(ZStack(alignment: .topLeading) { under; bars.frame(width: 280, height: 44).offset(x: 6); painted }, OrbitGapRibbon.size)
                let result = distance(layered, whole)
                XCTAssertLessThan(result.worst, 0.08, "\(tint) at \(share)")
                XCTAssertLessThan(result.mean, 0.006, "\(tint) at \(share)")
            }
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
        for (mirrored, height, peak) in [(true, NetworkTrafficFace.graph, false), (true, NetworkTrafficFace.graph, true),
                                         (false, NetworkToolFace.graph, false), (false, NetworkToolFace.graph, true)] {
            let frame = traffic(peak: peak), size = CGSize(width: 284, height: height)
            XCTAssertEqual(frame.scale.knee != nil, peak)
            let moving = try picture(NetworkTraceLayers(frame: frame, look: colors.trace(mirrored: mirrored, apart: false), duration: nil), size)
            let painted = try picture(NetworkHistory(frame: frame, colors: colors, mirrored: mirrored, cursor: .init(now: 30, previous: nil),
                                                     motion: NetworkPlotMotion(frame)), size)
            let result = distance(moving, painted)
            XCTAssertLessThan(result.worst, 0.25, "mirrored \(mirrored) peak \(peak)")
            XCTAssertLessThan(result.mean, 0.008, "mirrored \(mirrored) peak \(peak)")
        }
    }

    /// A reading that only moves on is one picture under a limited pace. A new scale bends the outline.
    func testTheTraceTakesNoMoreFramesThanItNeeds() throws {
        Cadence.held = false
        defer { Cadence.held = nil }
        let colors = NetworkColors(light: false), size = CGSize(width: 284, height: NetworkTrafficFace.graph), plot = NetworkForm.plot(size, mirrored: true)
        func look() -> NetworkTraceLayers.Look { colors.trace(mirrored: true, apart: false) }
        func frame(_ last: Int, rise: Double = 0) -> NetworkTrafficFrame {
            .init(samples: (1...last).map { .init(end: Double($0), span: 1, down: 10 + ($0 == 40 ? rise : 0), up: 5) }, now: Double(last), status: .active)
        }
        // An old peak far from the quiet end comes down by a third with the new scale.
        let quiet = (1...40).map { NetworkTrafficFrame.Reading(end: Double($0), span: 1, down: $0 < 9 ? 10 : 0.5, up: 0.4) }
        let sunk = NetworkTrafficFrame(samples: quiet, now: 40, status: .active, previousScale: .init([], fixed: 20), window: 60)
        // Points in a second: a minute and half a minute across the card, a small rise, a steep fall, and a new scale.
        for (name, before, after, pace, bends) in [("peak", frame(39).extended, sunk, Float(30), true),
                                                   ("minute", frame(39).extended, frame(40).extended, 15, false), ("half", frame(39), frame(40), 30, false),
                                                   ("rise", frame(39).extended, frame(40, rise: 1.4).extended, 15, false),
                                                   ("fall", frame(39).extended, frame(40, rise: -6).extended, 30, false), ("scale", frame(39), frame(40, rise: 9), 30, true)] {
            let host = NetworkTraceHost(frame: CGRect(origin: .zero, size: size)), duration = try XCTUnwrap(after.revealDuration(live: true, reduced: false), name)
            XCTAssertEqual(NetworkTraceShape(after, plot: plot, mirrored: true).rescaled, bends, name)
            host.show(before, look(), nil)
            host.show(after, look(), duration)
            func all(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(all) + (layer.mask.map(all) ?? []) }
            let layers = all(try XCTUnwrap(host.layer)), motions = layers.flatMap { layer in (layer.animationKeys() ?? []).compactMap(layer.animation) }
            XCTAssertFalse(motions.isEmpty, name)
            XCTAssertTrue(motions.allSatisfy { $0.preferredFrameRateRange.maximum == pace }, name)
            XCTAssertEqual(layers.contains { $0.mask != nil }, bends, name)
        }
        // At its end the bent outline is the painted one.
        let peak = traffic(peak: true), frame = NetworkTrafficFrame(samples: Array(peak.samples.prefix(9)), now: 9, status: .active)
        XCTAssertTrue(NetworkTraceShape(frame, plot: plot, mirrored: true).rescaled)
        let result = distance(try picture(NetworkTraceLayers(frame: frame, look: look(), duration: 0.94), size),
                              try picture(NetworkHistory(frame: frame, colors: colors, mirrored: true, cursor: .init(now: 9, previous: nil), motion: NetworkPlotMotion(frame)), size))
        XCTAssertLessThan(result.worst, 0.25)
        XCTAssertLessThan(result.mean, 0.008)
    }

    func testTheTraceOpensAtTheLatestReadingAndScrollsOnlyFromItsOwnWindow() throws {
        let samples = [8.0, 2, 6, 4, 3, 5].enumerated().map {
            NetworkTrafficFrame.Reading(end: Double($0.offset + 1), span: 1, down: $0.element, up: 0)
        }
        func keys(_ layer: CALayer) -> [String] {
            (layer.animationKeys() ?? []) + (layer.sublayers ?? []).flatMap(keys) + (layer.mask.map(keys) ?? [])
        }
        for (mirrored, height) in [(true, NetworkTrafficFace.graph), (false, NetworkToolFace.graph)] {
            let size = CGSize(width: 284, height: height), plot = NetworkForm.plot(size, mirrored: mirrored)
            let look = NetworkColors(light: false).trace(mirrored: mirrored, apart: false)
            for minute in [false, true] {
                let host = NetworkTraceHost(frame: CGRect(origin: .zero, size: size))
                let layer = try XCTUnwrap(host.layer)
                func show(_ count: Int, minute: Bool) throws -> [String] {
                    let frame = NetworkTrafficFrame(samples: Array(samples.prefix(count)), now: Double(count), status: .active)
                    let shown = minute ? frame.extended : frame
                    let duration = try XCTUnwrap(shown.revealDuration(live: true, reduced: false))
                    host.show(shown, look, duration)
                    let tip = try XCTUnwrap(layer.sublayers?.last?.sublayers?.first)
                    let level = NetworkForm.level(shown.scale.fraction(samples[count - 1].down), incoming: true, plot: plot, mirrored: mirrored)
                    XCTAssertEqual(tip.position.y, level, accuracy: 0.001)
                    return keys(layer)
                }
                // Changing the window creates a new host with the 8 → 2 Mbps drop already in its history.
                XCTAssertTrue(try show(2, minute: minute).isEmpty, "Opening the window must not replay the drop")
                let live = try show(3, minute: minute)
                XCTAssertTrue(live.contains("position.x"))
                XCTAssertTrue(live.contains("position.y"))
                XCTAssertTrue(try show(4, minute: !minute).isEmpty, "Even a reused host must settle on a window change")
                XCTAssertTrue(try show(6, minute: !minute).isEmpty, "The host never displayed the fifth reading")
            }
        }
    }

    /// The trace of a card that arrives comes out once. A reading in the middle of it does not start it again.
    func testTheTraceArrivesOnlyOnce() throws {
        Cadence.held = false
        defer { Cadence.held = nil; EndlessMotion.held = nil }
        EndlessMotion.held = .init(media: 5000, date: 820_497_600)
        let size = CGSize(width: 280, height: NetworkTrafficFace.graph), host = NetworkTraceHost(frame: CGRect(origin: .zero, size: size))
        let look = NetworkColors(light: false).trace(mirrored: true, apart: false)
        func opening() -> [CFTimeInterval] { (host.layer?.sublayers ?? []).compactMap { $0.animation(forKey: "bounds.size.width")?.beginTime } }
        host.show(traffic(), look, nil, grown: false)
        XCTAssertEqual(host.layer?.sublayers?.filter(\.isHidden).count, 2, "The trace and its marks wait, the axis is there")
        host.show(traffic(), look, nil)
        XCTAssertEqual(host.layer?.sublayers?.filter(\.isHidden).count, 0)
        XCTAssertEqual(opening(), [5000 + CardLook.wave(1, of: 2)])
        EndlessMotion.held = .init(media: 5000.3, date: 820_497_600.3)
        host.show(traffic(swapped: true), look, 0.94)
        XCTAssertEqual(opening(), [5000 + CardLook.wave(1, of: 2)], "It goes on where it was")
        EndlessMotion.held = .init(media: 5001, date: 820_497_601)
        host.show(traffic(), look, 0.94)
        XCTAssertEqual(opening(), [])
    }

    /// In one colour only the form is left to tell the two ways apart. Two lines of one form
    /// would give the same picture with the ways exchanged.
    func testReceivedAndSentDifferWithoutColour() throws {
        for (mirrored, height) in [(true, NetworkTrafficFace.graph), (false, NetworkToolFace.graph)] {
            let look = NetworkTraceLayers.Look(down: .white, up: .white, upMark: .white, idle: .gray, core: .black, ink: .white, mirrored: mirrored, apart: false)
            func grey(_ frame: NetworkTrafficFrame) throws -> NSBitmapImageRep {
                try picture(NetworkTraceLayers(frame: frame, look: look, duration: nil), .init(width: 284, height: height))
            }
            let result = distance(try grey(traffic()), try grey(traffic(swapped: true)))
            XCTAssertGreaterThan(result.worst, 0.5, "mirrored \(mirrored)")
            XCTAssertGreaterThan(result.mean, 0.04, "mirrored \(mirrored)")
        }
    }

    /// The layers of the river are recorded from the painted scene. Nothing may get lost there.
    func testTheRiverLooksLikeThePaintedRiver() throws {
        let sheet = CGSize(width: 252, height: 252)
        // Drinking, turning around, walking, diving, and a night with fireflies and a meteor.
        for (hour, second) in [(9, 2.0), (9, 47.8), (11, 57), (5, 20), (12, 54.5), (0, 57), (20, 22.3)] {
            let light = RiverLight(hour: hour, minute: 20), date = 820_454_400 - RiverVisit.handover + second
            EndlessMotion.held = .init(media: CACurrentMediaTime(), date: date)
            XCTAssertEqual(RiverVisit.clock(Date(timeIntervalSinceReferenceDate: date)), second, accuracy: 1e-6)
            let moving = try picture(RiverScene(light: light, still: false), sheet)
            let result = distance(moving, try picture(RiverScene(light: light, still: true, phase: second), sheet))
            XCTAssertLessThan(result.worst, 0.45, "\(light.visitor) at \(second)")
            XCTAssertLessThan(result.mean, 0.005, "\(light.visitor) at \(second)")
        }
    }

    /// With Reduce Motion, without a window in sight and in the catalog the scene is only painted.
    func testAStillRiverHasNoLayers() {
        func stages(_ still: Bool) -> Int {
            let host = NSHostingView(rootView: RiverScene(light: RiverLight(hour: 9, minute: 0), still: still).frame(width: 252, height: 252))
            host.frame = CGRect(x: 0, y: 0, width: 252, height: 252)
            host.layoutSubtreeIfNeeded()
            func count(_ view: NSView) -> Int { (view is RiverStage ? 1 : 0) + view.subviews.map(count).reduce(0, +) }
            return count(host)
        }
        XCTAssertEqual(stages(true), 0)
        XCTAssertEqual(stages(false), 2)
    }

    func testTheStarsGlimmerLikeThePaintedStars() throws {
        let sky = CGSize(width: StarField.size.width, height: StarField.size.height)
        for second in [0.0, 3.7, 61.2] {
            let now = Date(timeIntervalSinceReferenceDate: 820_497_600)
            var motion = ClockStarMotion()
            motion.setRunning(true, at: now - second)
            EndlessMotion.held = .init(media: CACurrentMediaTime(), date: now.timeIntervalSinceReferenceDate)
            let result = distance(try picture(StarLayers(motion: motion), sky), try picture(SkyLights(time: motion.time(now)), sky))
            XCTAssertLessThan(result.worst, 0.2, "\(second)")
            XCTAssertLessThan(result.mean, 0.002, "\(second)")
        }
    }

    func testTheLightsOfTheStageBreatheLikeThePaintedLights() throws {
        let size = CGSize(width: 288, height: 150)
        for pearl in [false, true] {
            let moment = hold(820_497_600), moving = try picture(StageLight(active: true, pearl: pearl), size)
            let result = distance(moving, try picture(StageLight(active: true, pearl: pearl, moment: moment.media), size))
            XCTAssertLessThan(result.worst, 0.05)
            XCTAssertLessThan(result.mean, 0.01)
        }
    }

    func testTheRecordTurnsLikeThePaintedRecord() throws {
        let size = CGSize(width: TurningLabel.side, height: TurningLabel.side), moment = hold(820_497_600)
        let start = Date(timeIntervalSinceReferenceDate: moment.date - 2.4), angle = 15 + 2.4 * TurningLabel.speed
        let moving = try picture(ZStack { RecordPlate(); TurningLabel(image: nil, phase: 15, start: start) }, size)
        let result = distance(moving, try picture(ZStack { RecordPlate(); RecordLabel().rotationEffect(.degrees(angle)) }, size))
        XCTAssertLessThan(result.worst, 0.35)
        XCTAssertLessThan(result.mean, 0.008)
    }

    func testTheMirroredCounterLooksLikeThePaintedOne() throws {
        let colors = GapPalette(dark: true), now = Date(timeIntervalSinceReferenceDate: 820_497_600)
        for (kind, minutes) in [(Kind.pomodoro, 41.0), (.stopwatch, 38.02)] {
            let tile = Tile(Record(kind: kind))
            tile.options = ["focus": "48", "rest": "5", "long": "15", "rounds": "4"]
            tile.options["anchor"] = String(now.timeIntervalSince1970 - minutes * 60)
            let counter = try XCTUnwrap(GapConflict(tile, at: now))
            EndlessMotion.held = .init(media: CACurrentMediaTime(), date: now.timeIntervalSinceReferenceDate)
            func strip(_ visible: Bool) -> GapCounterStrip { .init(counter: counter, now: now, colors: colors, visible: visible, reduced: false) }
            let result = distance(try picture(strip(true), CGSize(width: 292, height: 84)), try picture(strip(false), CGSize(width: 292, height: 84)))
            XCTAssertLessThan(result.worst, 0.25, "\(kind)")
            XCTAssertLessThan(result.mean, 0.006, "\(kind)")
        }
    }

    func testTheHandsOfTheClockCardPointLikeThePaintedHands() throws {
        // One second after midnight, and 03:27:41.
        let stamps: [Double] = [820_497_601, 820_510_061]
        for stamp in stamps {
            let model = PersonalDateModel(date: Date(timeIntervalSinceReferenceDate: stamp), preview: false, options: ["pZone": "UTC"])
            func dial(_ reduced: Bool) throws -> NSBitmapImageRep { try picture(PersonalTick(date: model, reduced: reduced), CGSize(width: 96, height: 96)) }
            let result = distance(try dial(false), try dial(true))
            XCTAssertLessThan(result.worst, 0.45)
            XCTAssertLessThan(result.mean, 0.006)
        }
    }

    /// With a second only the long thin hand and the head of the line move, and nothing lies under a mask.
    func testASecondOfTheClockCardMovesTwoLayers() throws {
        Cadence.held = false
        defer { Cadence.held = nil }
        let stage = PersonalHandStage(frame: CGRect(x: 0, y: 0, width: 96, height: 96))
        func show(_ minute: Int, _ second: Int, _ stamp: Double) throws -> [CAAnimation] {
            var parts = DateComponents()
            (parts.hour, parts.minute, parts.second) = (3, minute, second)
            stage.show(PersonalHands(parts: parts, second: stamp)) { _ in CGColor(gray: 1, alpha: 1) }
            let layers = try XCTUnwrap(stage.layer?.sublayers)
            XCTAssertTrue(layers.allSatisfy { $0.mask == nil })
            return layers.flatMap { layer in (layer.animationKeys() ?? []).compactMap(layer.animation) }
        }
        XCTAssertTrue(try show(27, 40, 100).isEmpty)
        let motions = try show(27, 41, 101)
        XCTAssertEqual(motions.count, 2)
        XCTAssertTrue(motions.allSatisfy { $0.preferredFrameRateRange.maximum == 30 && $0.duration == PersonalHandStage.pace })
        // A clock that was set does not run through the time between.
        XCTAssertTrue(try show(30, 7, 250).isEmpty)
        // The full minute closes the line before it begins again.
        XCTAssertTrue(try show(30, 59, 302).isEmpty)
        let closing = try show(31, 0, 303)
        XCTAssertEqual(closing.count, 4)
        let trail = try XCTUnwrap(stage.layer?.sublayers?.first)
        XCTAssertNotNil(trail.contents)
        XCTAssertEqual(trail.opacity, 0)
        XCTAssertNotNil(trail.animation(forKey: "opacity"))
        _ = try show(31, 1, 304)
        XCTAssertNil(trail.contents)
    }

    /// Bars of the system cards that live in layers, against the painted ones.
    func testTheBarsLookLikeThePaintedBars() throws {
        let palette = SystemPalette(.dark), wide = CGSize(width: 200, height: 10)
        for value in [nil, 0.0, 0.012, 0.4, 1] as [Double?] {
            let bar = ReadingBars(shares: [value], color: palette.lilac, plate: palette.plate, duration: 0.16)
            let result = distance(try picture(bar, wide), try picture(SystemBar(value: value, color: palette.lilac, height: 10), wide))
            XCTAssertLessThan(result.worst, 0.5, "\(String(describing: value))")
            XCTAssertLessThan(result.mean, 0.008, "\(String(describing: value))")
        }
        // The window of a test can have coarser pixels than its picture. These columns and lengths are whole in both.
        for (cores, width) in [([0.25, 0.875, 0.5], 150.0), ((1...8).map { Double($0) / 8 }, 152), ((1...12).map { Double($0) / 12 }, 216)] {
            let tall = CGSize(width: width, height: 48)
            let bars = ReadingBars(shares: cores, color: palette.lilac, busy: palette.warm, plate: palette.plate, upright: true, duration: 0.20)
            let layers = try picture(bars, tall), result = distance(layers, try picture(SensorCores(cores: cores), tall))
            XCTAssertLessThan(result.worst, 0.5, "\(cores.count)")
            XCTAssertLessThan(result.mean, 0.012, "\(cores.count)")
            let other = distance(layers, try picture(SensorCores(cores: cores.map { $0 > 0.5 ? $0 - 0.2 : $0 + 0.2 }), tall))
            XCTAssertGreaterThan(other.mean, 2 * result.mean, "\(cores.count)")
        }
    }

    /// Every edge of a core stands between two pixels, on an example and on a card of any size.
    func testNoCoreIsBlurred() throws {
        let palette = SystemPalette(.dark), room = CGSize(width: 152, height: 72)
        // Only the plates, which are all alike. A blurred edge would be a third colour.
        func check(_ name: String, _ count: Int, _ view: some View) throws {
            let image = try picture(view, CGSize(width: 200, height: 90)), bytes = try XCTUnwrap(image.bitmapData), row = bytes + image.pixelsHigh * 2 / 5 * image.bytesPerRow
            let line = (0..<image.pixelsWide).map { Int(row[$0 * 4]) + Int(row[$0 * 4 + 1]) + Int(row[$0 * 4 + 2]) }, plate = line.max() ?? 0
            XCTAssertGreaterThan(plate, 60, name)
            XCTAssertTrue(line.allSatisfy { $0 < 4 || $0 > plate - 4 }, name)
            var runs: [(lit: Bool, length: Int)] = []
            for value in line {
                if runs.last?.lit == (value > 30) { runs[runs.count - 1].length += 1 } else { runs.append((value > 30, 1)) }
            }
            let columns = runs.filter(\.lit).map(\.length), gaps = runs.dropFirst().dropLast().filter { !$0.lit }.map(\.length)
            XCTAssertEqual(columns.count, count, name)
            XCTAssertEqual(Set(columns).count, 1, name)
            XCTAssertEqual(Set(gaps).count, 1, name)
        }
        for count in [8, 10, 12] {
            let cores = Array(repeating: 0.0, count: count)
            try check("\(count) painted", count, SensorCores(cores: cores).frame(width: room.width, height: room.height).frame(width: 200, height: 90))
            for scale in [0.68, 1, 1.175] {
                let bars = ReadingBars(shares: cores, color: palette.lilac, busy: palette.warm, plate: palette.plate, upright: true, duration: nil)
                try check("\(count) in layers at \(scale)", count, bars.frame(width: room.width, height: room.height).scaleEffect(scale).frame(width: 200, height: 90))
            }
        }
    }

    func testABarMovesOnlyWhereItCanBeSeen() throws {
        Cadence.held = false
        defer { Cadence.held = nil }
        let stage = ReadingBarStage(frame: CGRect(x: 0, y: 0, width: 100, height: 48)), white = Color.white.resolve(in: EnvironmentValues())
        func show(_ shares: [Double?]) throws -> [[String]] {
            stage.show(.init(shares: shares, color: white, plate: white, upright: true), over: 0.2)
            return try XCTUnwrap(stage.layer?.sublayers).map { $0.sublayers?.first?.animationKeys() ?? [] }
        }
        XCTAssertEqual(try show([0.5, 0.5, 0.5, nil]), [[], [], [], []])
        // One hundredth is half a point here, and a first reading has no way behind it.
        XCTAssertEqual(try show([0.5, 0.51, 0.8, 0.4]), [[], [], ["bounds.size.height"], []])
        let fill = try XCTUnwrap(stage.layer?.sublayers?[2].sublayers?.first), motion = try XCTUnwrap(fill.animation(forKey: "bounds.size.height"))
        // 38.4 points end inside of a pixel, on any display.
        XCTAssertEqual(fill.bounds.height, 38.4, accuracy: 0.5)
        XCTAssertEqual(fill.bounds.height * 2, (fill.bounds.height * 2).rounded(), accuracy: 1e-6)
        XCTAssertEqual(motion.duration, 0.2)
        XCTAssertEqual(motion.preferredFrameRateRange.maximum, 30)
    }

    /// The cores rise one after the other when their card arrives, and never again.
    func testCoresRiseAsAWaveOnlyOnce() throws {
        Cadence.held = false
        defer { Cadence.held = nil; EndlessMotion.held = nil }
        EndlessMotion.held = .init(media: 5000, date: 820_497_600)
        let stage = ReadingBarStage(frame: CGRect(x: 0, y: 0, width: 100, height: 48)), white = Color.white.resolve(in: EnvironmentValues())
        let amber = Color.orange.resolve(in: EnvironmentValues())
        func show(_ shares: [Double?], grown: Bool = true) throws -> [CALayer] {
            stage.show(.init(shares: shares, color: white, busy: amber, plate: white, upright: true, grown: grown), over: 0.22)
            return try XCTUnwrap(stage.layer?.sublayers).compactMap { $0.sublayers?.first }
        }
        XCTAssertTrue(try show([0.5, 0.95, 0.7], grown: false).allSatisfy { $0.bounds.height == 0 && $0.animationKeys() == nil })
        let risen = try show([0.5, 0.95, 0.7]), motions = risen.compactMap { $0.animation(forKey: "bounds.size.height") as? CABasicAnimation }
        XCTAssertEqual(motions.map(\.beginTime), (0..<3).map { 5000 + CardLook.wave($0, of: 3) })
        XCTAssertTrue(motions.allSatisfy { $0.fillMode == .backwards && $0.fromValue as? CGFloat == 0 && $0.duration == 0.28 })
        XCTAssertEqual(risen[1].backgroundColor, amber.cgColor)
        XCTAssertEqual(risen[2].backgroundColor, white.cgColor)
        // Another display in the middle of it. The layers are new and go on with the same wave.
        stage.rebuild()
        XCTAssertEqual(stage.layer?.sublayers?.last?.sublayers?.first?.animation(forKey: "bounds.size.height")?.beginTime, 5000 + CardLook.wave(2, of: 3))
        EndlessMotion.held = .init(media: 5001, date: 820_497_601)
        stage.rebuild()
        XCTAssertNil(stage.layer?.sublayers?.last?.sublayers?.first?.animationKeys())
        // A core that runs out of room changes its colour on the way.
        let later = try show([0.5, 0.95, 0.96])
        XCTAssertNil(later[0].animationKeys())
        XCTAssertEqual(Set(later[2].animationKeys() ?? []), ["backgroundColor", "bounds.size.height"])
        XCTAssertEqual(later[2].backgroundColor, amber.cgColor)
    }

    func testReduceMotionStopsTheCoreWaveAndLaterChangesBetweenReadings() throws {
        EndlessMotion.held = .init(media: 5000, date: 820_497_600)
        let stage = ReadingBarStage(frame: CGRect(x: 0, y: 0, width: 100, height: 48))
        let white = Color.white.resolve(in: EnvironmentValues()), amber = Color.orange.resolve(in: EnvironmentValues())
        var look = ReadingBarStage.Look(shares: [0.25, 0.5], color: white, busy: amber, plate: white, upright: true, grown: false)
        func fills() throws -> [CALayer] {
            try XCTUnwrap(stage.layer?.sublayers).map { try XCTUnwrap($0.sublayers?.first) }
        }
        stage.show(look, over: 0.22)
        look.grown = true
        stage.show(look, over: 0.22)
        XCTAssertEqual(try fills().compactMap { $0.animation(forKey: "bounds.size.height") }.count, 2)

        // The first core is rising, the second still waiting. Neither reading changes.
        EndlessMotion.held = .init(media: 5000.05, date: 820_497_600.05)
        stage.show(look, over: nil)
        XCTAssertTrue(try fills().allSatisfy { $0.animationKeys() == nil })
        XCTAssertEqual(try fills().map { $0.bounds.height }, [12, 24])
        stage.rebuild()
        XCTAssertTrue(try fills().allSatisfy { $0.animationKeys() == nil })

        // Motion resumes only on a new reading, without replaying the wave.
        stage.show(look, over: 0.22)
        XCTAssertTrue(try fills().allSatisfy { $0.animationKeys() == nil })
        let changed = ReadingBarStage.Look(shares: [0.25, 1], color: white, busy: amber, plate: white, upright: true)
        stage.show(changed, over: 0.22)
        let last = try XCTUnwrap(fills().last)
        XCTAssertEqual(last.animation(forKey: "bounds.size.height")?.duration, 0.22)
        XCTAssertNotNil(last.animation(forKey: "backgroundColor"))
        stage.show(changed, over: nil)
        XCTAssertTrue(try fills().allSatisfy { $0.animationKeys() == nil })
        XCTAssertEqual(last.bounds.height, 48)
        XCTAssertEqual(last.backgroundColor, amber.cgColor)
    }

    /// SwiftUI asks a short change for its value with every frame of the display. Where the value
    /// stayed the same, nothing may be painted. The line in the log says how often it was.
    func testAStepThatStaysIsNotPaintedAgain() throws {
        guard ProcessInfo.processInfo.environment["CI"] != nil else { throw XCTSkip("Shows a small window, so it runs on a disposable Mac.") }
        Cadence.held = false
        defer { Cadence.held = nil }
        func paints(_ change: Animation) -> Int {
            let paints = CountedPatch.Paints()
            func view(_ amount: Double) -> some View {
                CountedPatch(amount: amount, paints: paints).frame(width: 40, height: 40).animation(change, value: amount)
            }
            let host = NSHostingView(rootView: view(0)), window = NSWindow(contentRect: CGRect(x: 60, y: 60, width: 40, height: 40), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.contentView = nil; window.close() }
            RunLoop.main.run(until: .now + 0.2)
            let before = paints.count
            host.rootView = view(1)
            RunLoop.main.run(until: .now + 1.3)
            return paints.count - before
        }
        let even = paints(.easeOut(duration: 1)), brief = paints(.brief(1))
        print("ORBIT PAINTS in a change of one second: \(even) with easeOut, \(brief) with the frames of a scene")
        guard even > 45 else { throw XCTSkip("This display plays \(even) frames a second, too few to tell the two apart.") }
        XCTAssertLessThanOrEqual(brief, 34)
    }

    func testTheHandsOfTheDialPointLikeThePaintedHands() throws {
        // 08:17:42 and, for the long way of the hour hand, 23:59:00.
        for time in [29_862.0, 86_340] {
            let date = Calendar.current.startOfDay(for: Date(timeIntervalSinceReferenceDate: 820_497_600)) + time
            EndlessMotion.held = .init(media: CACurrentMediaTime(), date: date.timeIntervalSinceReferenceDate)
            let size = CGSize(width: 128, height: 128)
            let moving = try picture(PrecisionDial(now: date, seconds: true, moving: true), size)
            let result = distance(moving, try picture(PrecisionDial(now: date, seconds: true, moving: false), size))
            // The two ways of smoothing differ by up to half the light of one pixel on the edge of a thin hand.
            XCTAssertLessThan(result.worst, 0.5, "\(time)")
            XCTAssertLessThan(result.mean, 0.005, "\(time)")
            // A hand that points one second too far is far beyond that, so the limits still tell them apart.
            let late = distance(moving, try picture(PrecisionDial(now: date + 1, seconds: true, moving: false), size))
            XCTAssertGreaterThan(late.worst, 0.75, "\(time)")
            XCTAssertGreaterThan(late.mean, 2 * result.mean, "\(time)")
        }
    }

    /// The hand of the dial timer and the petals go on alone until their clock changes.
    func testACounterStartsItsMotionOnce() throws {
        func state(_ left: Double, study: Bool) -> InkState { .timer(left: left, total: 1500, running: true, caption: "", study: study, rest: false, canSet: false) }
        let start = EndlessMotion.Moment(media: 5000, date: 820_497_600)
        for study in [false, true] {
            let host = InkLayerHost(frame: CGRect(x: 0, y: 0, width: 320, height: 168)), key = study ? "transform" : "transform.rotation.z"
            func show(_ left: Double, media: Double, date: Double) throws -> (begin: Double, layer: CALayer) {
                EndlessMotion.held = .init(media: start.media + media, date: start.date + date)
                host.configure(state(left, study: study), Date(timeIntervalSinceReferenceDate: start.date + date))
                let layer = try XCTUnwrap(host.layer?.sublayers?.first?.sublayers?.first)
                return (try XCTUnwrap(layer.animation(forKey: key)).beginTime, layer)
            }
            let first = try show(762.5, media: 0, date: 0)
            if !study {
                let angle = atan2(Double(first.layer.transform.m12), Double(first.layer.transform.m11))
                XCTAssertEqual(angle, remainder(-Double.pi / 2 - 42.5 * .pi / 30, 2 * .pi), accuracy: 1e-5)
            }
            let second = try show(761.5, media: 1, date: 1)
            XCTAssertEqual(second.begin, first.begin)
            XCTAssertTrue(second.layer === first.layer)
            // The Mac slept for a while. Its own clock went on.
            XCTAssertNotEqual(try show(660.5, media: 2, date: 102).begin, first.begin)
        }
    }

    func testTheChargingLightRunsLikeThePaintedLight() throws {
        let size = CGSize(width: 282, height: 66)
        for level in [0.07, 0.63, 0.99] {
            // At the start, on its way, and in the long pause after it.
            for seconds in [0.1, 0.7, 1.2, 3.0] {
                let moment = hold(820_497_600)
                let sweep = seconds < BatterySweep.run ? BatterySweep.way(seconds / BatterySweep.run) : 1
                let moving = try picture(BatteryCells(level: level, empty: .gray).overlay { BatterySweep(level: level, began: moment.media - seconds) }, size)
                let result = distance(moving, try picture(BatteryCells(level: level, sweep: sweep, empty: .gray), size))
                XCTAssertLessThan(result.worst, 0.2, "\(level) after \(seconds)")
                XCTAssertLessThan(result.mean, 0.006, "\(level) after \(seconds)")
            }
        }
    }

    /// Another percentage changes the cells, not the rhythm of the light. In Low Power Mode it comes half as often.
    func testTheChargingLightKeepsItsRhythm() throws {
        Cadence.held = false
        defer { Cadence.held = nil }
        EndlessMotion.held = .init(media: 5000, date: 820_497_600)
        let stage = BatterySweepStage(frame: CGRect(x: 0, y: 0, width: 282, height: 66))
        func lights() -> [CAAnimation] {
            (stage.layer?.sublayers ?? []).compactMap { $0.sublayers?.first?.animation(forKey: "opacity") }
        }
        stage.show(0.5, nil)
        XCTAssertEqual(lights().count, 10)
        XCTAssertTrue(lights().allSatisfy { $0.beginTime == 5000 && $0.duration == 5 })
        EndlessMotion.held = .init(media: 5003, date: 820_497_603)
        stage.show(0.56, nil)
        XCTAssertEqual(lights().count, 12)
        XCTAssertTrue(lights().allSatisfy { $0.beginTime == 5000 && $0.duration == 5 })
        Cadence.held = true
        stage.changePace()
        XCTAssertTrue(lights().allSatisfy { $0.beginTime == 5000 && $0.duration == 10 })
    }

    /// Low Power Mode can begin while a motion runs. It keeps its place and takes half the frames.
    func testEveryLayerFollowsLowPowerMode() throws {
        Cadence.held = false
        defer { Cadence.held = nil }
        let start = EndlessMotion.Moment(media: 5000, date: 820_497_600), now = Date(timeIntervalSinceReferenceDate: start.date)
        EndlessMotion.held = start
        func paint(_ color: Color) -> CGColor { CGColor(gray: 1, alpha: 1) }
        let white = Color.white.resolve(in: EnvironmentValues()), room = CGRect(x: 0, y: 0, width: 320, height: 168)
        let hands = ClockHandStage(frame: room), light = StageGlowView(frame: room), record = TurningLabelStage(frame: room)
        let bars = GapCounterBarStage(frame: room), dial = InkLayerHost(frame: room), vinyl = InkLayerHost(frame: room), river = RiverStage(frame: CGRect(x: 0, y: 0, width: 252, height: 252))
        // What a card tells its layers with every second.
        func second() {
            hands.show(white, white)
            light.show(white, 0.3)
            record.show(TurningLabel(image: nil, phase: 0, start: now))
            bars.show(GapCounterBars(bars: [.init(x: 20, unit: 0.4, tint: .white, opacity: nil)], elapsed: 60, now: now), paint)
            dial.configure(.timer(left: 762.5, total: 1500, running: true, caption: "", study: false, rest: false, canSet: false), now)
            vinyl.configure(.music("", "", playing: true, position: 0.4, canSeek: false), now)
            river.show(.init(light: RiverLight(hour: 9, minute: 20), part: .life, saving: Cadence.saving))
        }
        func motions(_ stage: NSView) -> [CAAnimation] {
            func all(_ layer: CALayer) -> [CAAnimation] {
                (layer.animationKeys() ?? []).sorted().compactMap { layer.animation(forKey: $0) } + (layer.sublayers ?? []).flatMap(all)
            }
            return stage.layer.map(all) ?? []
        }
        let stages: [(String, NSView)] = [("hands", hands), ("light", light), ("record", record), ("bars", bars), ("dial", dial), ("vinyl", vinyl), ("river", river)]
        second()
        let before = stages.map { motions($0.1) }
        // The end of a hand moves by less than six points in a second, a bar only breathes and the river is calm.
        func pace(_ name: String) -> Float { ["hands", "dial", "bars", "river"].contains(name) ? 15 : 30 }
        for (stage, motions) in zip(stages, before) {
            XCTAssertFalse(motions.isEmpty, stage.0)
            XCTAssertTrue(motions.allSatisfy { $0.preferredFrameRateRange.maximum == pace(stage.0) }, stage.0)
        }
        Cadence.held = true
        NotificationCenter.default.post(name: .NSProcessInfoPowerStateDidChange, object: nil)
        // The news comes with a later turn of the main loop, and on a busy Mac not with the first one. The dial and
        // the river follow with their next second.
        func told() -> Bool {
            stages.filter { !["dial", "river"].contains($0.0) }.allSatisfy { name, stage in
                motions(stage).allSatisfy { $0.preferredFrameRateRange.maximum < pace(name) }
            }
        }
        for _ in 0..<100 where !told() { RunLoop.main.run(until: .now + 0.05) }
        second()
        for (stage, old) in zip(stages, before) {
            let new = motions(stage.1)
            XCTAssertTrue(new.allSatisfy { $0.preferredFrameRateRange.maximum == pace(stage.0) / 2 }, stage.0)
            XCTAssertEqual(new.map(\.beginTime), old.map(\.beginTime), stage.0)
        }
    }

    private func dial(_ timer: Countdown, _ now: Date, reduced: Bool = false) -> DialStage.Look {
        .init(timer: timer, now: now, tint: Color.mint.resolve(in: EnvironmentValues()), reduced: reduced)
    }

    func testTheRingOfTheCounterLooksLikeThePaintedRing() throws {
        let size = CGSize(width: 66, height: 66), start = Date(timeIntervalSinceReferenceDate: 820_497_600)
        // Put in its place with every second, and played by Core Animation.
        for (seconds, passed) in [(1500, 437.0), (60, 12.3)] {
            var timer = Countdown()
            timer.configure(seconds: seconds)
            func ring(_ timer: Countdown, _ now: Date) throws -> NSBitmapImageRep {
                _ = hold(now.timeIntervalSinceReferenceDate)
                return try picture(DialLayers(timer: timer, now: now, tint: .mint, reduced: false), size)
            }
            func compare(_ layers: NSBitmapImageRep, _ fraction: Double, _ name: String) throws {
                let result = distance(layers, try picture(DialTrace(progress: fraction, tint: .mint), size))
                XCTAssertLessThan(result.worst, 0.5, "\(seconds) \(name)")
                XCTAssertLessThan(result.mean, 0.008, "\(seconds) \(name)")
                // A ring that is two ticks further is far beyond that.
                let other = distance(layers, try picture(DialTrace(progress: fraction > 0.5 ? fraction - 1.0 / 30 : fraction + 1.0 / 30, tint: .mint), size))
                XCTAssertGreaterThan(other.worst, 0.5, "\(seconds) \(name)")
                XCTAssertGreaterThan(other.mean, 2 * result.mean, "\(seconds) \(name)")
            }
            try compare(ring(timer, start), 1, "ready")
            timer.toggle(at: start)
            let now = start + passed, fraction = 1 - passed / Double(seconds)
            try compare(ring(timer, now), fraction, "running")
            timer.toggle(at: now)
            try compare(ring(timer, now + 40), fraction, "paused")
        }
    }

    /// What the ring of a running counter costs in a minute. Painted, it was drawn for every frame of the display.
    func testARunningRingIsTouchedOnceASecond() throws {
        Cadence.held = false
        defer { Cadence.held = nil }
        let start = Date(timeIntervalSinceReferenceDate: 820_497_600)
        for (seconds, most) in [(5400, 1.05), (1500, 1.05), (300, 2.6)] {
            var timer = Countdown(), last: Date?, looks = 0, share = 1.0, leap = 0.0
            timer.configure(seconds: seconds)
            timer.toggle(at: start)
            let clock = TimerRenderClock(), stage = DialStage(frame: CGRect(x: 0, y: 0, width: 66, height: 66))
            // The desktop looks at its counters five times a second.
            for tick in 0..<300 {
                let now = start + 0.03 + Double(tick) / 5
                EndlessMotion.held = .init(media: 5000 + Double(tick) / 5, date: now.timeIntervalSinceReferenceDate)
                clock.sample(timer, at: now)
                guard clock.date != last else { continue }
                last = clock.date
                looks += 1
                stage.show(dial(timer, clock.date))
                let next = timer.fraction(at: clock.date)
                leap = max(leap, (share - next) * 2 * .pi * DialRing.way(66))
                share = next
            }
            XCTAssertLessThanOrEqual(Double(looks) / 60, most, "\(seconds)")
            XCTAssertGreaterThanOrEqual(looks, 59, "\(seconds): the digits change with every second")
            XCTAssertEqual(stage.steps, looks, "\(seconds)")
            XCTAssertEqual(stage.starts, 0, "\(seconds)")
            XCTAssertLessThan(leap, 0.5, "\(seconds) would be seen to jump")
            XCTAssertTrue((stage.layer?.sublayers ?? []).allSatisfy { $0.animationKeys() == nil }, "\(seconds)")
        }
    }

    /// A short counter is played once, from its start to its end. Pause and reset stop it at once.
    func testAShortRunIsPlayedOnce() throws {
        Cadence.held = false
        defer { Cadence.held = nil }
        let start = Date(timeIntervalSinceReferenceDate: 820_497_600), stage = DialStage(frame: CGRect(x: 0, y: 0, width: 66, height: 66))
        var timer = Countdown()
        func show(_ seconds: Double, reduced: Bool = false) {
            EndlessMotion.held = .init(media: 5000 + seconds, date: start.timeIntervalSinceReferenceDate + seconds)
            stage.show(dial(timer, start + seconds, reduced: reduced))
        }
        func playing() -> [CAAnimation] { (stage.layer?.sublayers ?? []).flatMap { layer in (layer.animationKeys() ?? []).compactMap(layer.animation) } }
        timer.configure(seconds: 60)
        show(0)
        XCTAssertTrue(playing().isEmpty)
        timer.toggle(at: start)
        for second in 0..<30 { show(Double(second)) }
        XCTAssertEqual(stage.starts, 1)
        XCTAssertEqual(playing().count, DialRing.count + 1)
        XCTAssertTrue(playing().allSatisfy { $0.preferredFrameRateRange.maximum == 15 && $0.beginTime == 5000 })
        // It stays empty at its end until the card hears of it, and does not begin again.
        XCTAssertTrue(playing().allSatisfy { $0.duration > 61 })
        timer.toggle(at: start + 30)
        show(30)
        XCTAssertTrue(playing().isEmpty)
        let tip = try XCTUnwrap(stage.layer?.sublayers?.last)
        XCTAssertEqual(tip.transform.m11, -1, accuracy: 1e-6)
        timer.toggle(at: start + 45)
        show(45)
        XCTAssertEqual(stage.starts, 2)
        show(46, reduced: true)
        XCTAssertTrue(playing().isEmpty)
        timer.reset()
        show(47)
        XCTAssertTrue(tip.isHidden)
        XCTAssertTrue(playing().isEmpty)
    }

    /// The old moment of the card with the new end of a counter would show more time than is left.
    func testTheClockOfACardHearsOfAShortPause() {
        let start = Date(timeIntervalSinceReferenceDate: 820_497_600), clock = TimerRenderClock()
        var timer = Countdown()
        timer.configure(seconds: 1500)
        timer.toggle(at: start)
        clock.sample(timer, at: start + 10.1)
        timer.toggle(at: start + 10.3)
        timer.toggle(at: start + 10.9)
        clock.sample(timer, at: start + 10.9)
        XCTAssertEqual(clock.date, start + 10.9)
        XCTAssertEqual(timer.display(at: clock.date), "24:50")
    }

    /// The frames of a motion follow from its speed on the display, so a larger card can need more of them.
    func testAStageKnowsHowLargeItsCardIsShown() throws {
        struct Probe: NSViewRepresentable {
            func makeNSView(context: Context) -> LayerStage { LayerStage(frame: .zero) }
            func updateNSView(_ view: LayerStage, context: Context) {}
        }
        func stage(_ view: NSView) -> LayerStage? {
            if let found = view as? LayerStage { return found }
            for child in view.subviews { if let found = stage(child) { return found } }
            return nil
        }
        for scale in [0.68, 1, 2] {
            let host = NSHostingView(rootView: Probe().frame(width: 50, height: 50).scaleEffect(scale).frame(width: 200, height: 200))
            host.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
            let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.contentView = nil; window.close() }
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: .now + 0.05)
            XCTAssertEqual(Double(try XCTUnwrap(stage(host)).zoom), scale, accuracy: 0.01)
        }
    }

    func testThePetalsCloseTheirRound() {
        for ring in 0...7 {
            for progress in [0.0, 0.4, 1] {
                let a = InkLayerHost.petal(ring, progress: progress, wave: 0), b = InkLayerHost.petal(ring, progress: progress, wave: 2 * .pi)
                XCTAssertEqual(a.a, b.a, accuracy: 1e-9)
                XCTAssertEqual(a.b, b.b, accuracy: 1e-9)
                XCTAssertEqual(a.d, b.d, accuracy: 1e-9)
            }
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
