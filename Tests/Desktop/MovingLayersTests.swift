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
        for (ready, worked) in [(true, [Range<Double>]()), (false, [0.0..<900])] {
            for share in shares {
                var painted = OrbitGapRibbon(state: ready ? .ready : .playing, selection: 0..<5400, now: ready ? 0 : 900, busy: [6300..<6900],
                                             spans: worked, phase: 0.07 + share, active: true)
                let whole = try picture(painted, OrbitGapRibbon.size), moment = hold(0)
                var under = painted
                under.part = .under
                painted.part = .over
                let bars = OrbitGapBars(shape: .init(start: 0, end: 210, ready: ready), passed: worked.map { OrbitGapRibbon.x($0.lowerBound)..<OrbitGapRibbon.x($0.upperBound) },
                                        elapsed: share * OrbitGapRibbon.period, uptime: moment.media)
                let layered = try picture(ZStack(alignment: .topLeading) { under; bars.frame(width: 280, height: 44).offset(x: 6); painted }, OrbitGapRibbon.size)
                let result = distance(layered, whole)
                XCTAssertLessThan(result.worst, 0.08, "ready \(ready) at \(share)")
                XCTAssertLessThan(result.mean, 0.006, "ready \(ready) at \(share)")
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

    /// The layers of the river are recorded from the painted scene. Nothing may get lost there.
    func testTheRiverLooksLikeThePaintedRiver() throws {
        let sheet = CGSize(width: 252, height: 252)
        // Drinking, turning around, walking, diving, and a night with fireflies and a meteor.
        for (hour, second) in [(9, 2.0), (9, 52.8), (11, 57), (5, 20), (12, 54.5), (0, 57), (20, 22.3)] {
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
        let bars = GapCounterBarStage(frame: room), dial = InkLayerHost(frame: room), river = RiverStage(frame: CGRect(x: 0, y: 0, width: 252, height: 252))
        // What a card tells its layers with every second.
        func second() {
            hands.show(white, white)
            light.show(white, 0.3)
            record.show(TurningLabel(image: nil, phase: 0, start: now))
            bars.show(GapCounterBars(bars: [.init(x: 20, unit: 0.4, tint: .white, opacity: nil)], elapsed: 60, now: now), paint)
            dial.configure(.timer(left: 762.5, total: 1500, running: true, caption: "", study: false, rest: false, canSet: false), now)
            river.show(.init(light: RiverLight(hour: 9, minute: 20), part: .life, saving: Cadence.saving))
        }
        func motions(_ stage: NSView) -> [CAAnimation] {
            func all(_ layer: CALayer) -> [CAAnimation] {
                (layer.animationKeys() ?? []).sorted().compactMap { layer.animation(forKey: $0) } + (layer.sublayers ?? []).flatMap(all)
            }
            return stage.layer.map(all) ?? []
        }
        let stages: [(String, NSView)] = [("hands", hands), ("light", light), ("record", record), ("bars", bars), ("dial", dial), ("river", river)]
        second()
        let before = stages.map { motions($0.1) }
        for (stage, motions) in zip(stages, before) {
            XCTAssertFalse(motions.isEmpty, stage.0)
            XCTAssertTrue(motions.allSatisfy { $0.preferredFrameRateRange.maximum == 30 }, stage.0)
        }
        Cadence.held = true
        NotificationCenter.default.post(name: .NSProcessInfoPowerStateDidChange, object: nil)
        RunLoop.main.run(until: .now + 0.05)
        second()
        for (stage, old) in zip(stages, before) {
            let new = motions(stage.1)
            XCTAssertTrue(new.allSatisfy { $0.preferredFrameRateRange.maximum == 15 }, stage.0)
            XCTAssertEqual(new.map(\.beginTime), old.map(\.beginTime), stage.0)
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
