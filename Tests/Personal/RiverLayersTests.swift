import AppKit
import QuartzCore
import XCTest
@testable import Desk

/// The river is painted once in a minute and moved by Core Animation in between.
@MainActor final class RiverLayersTests: XCTestCase {
    private let sheet = CGSize(width: 252, height: 252)
    override func tearDown() async throws { EndlessMotion.held = nil }

    private func parts(_ reel: RiverReel) -> [(part: RiverReel.Part, reel: RiverReel)] {
        reel.parts.flatMap { part in [(part, reel)] + (part.reel.map(parts) ?? []) }
    }

    /// Between two kept moments a layer moves evenly. That way has to meet the drawn one.
    func testEveryLayerMovesLikeTheDrawing() throws {
        // A walker with its young, a family, a swimmer, a diver and one that stays.
        for hour in [9, 11, 0, 12, 3] {
            let light = RiverLight(hour: hour, minute: 0), shelf = RiverShelf()
            var first: [RiverTape.Place] = []
            for now in [0.0, 24.13, 55.37, 78.91, 1000.77] {
                shelf.open(now: now, density: 1)
                let all = [RiverLayers.Part.sky, .life].flatMap { parts(RiverBrush(shelf, sheet, light).record($0, in: sheet)) }
                if first.isEmpty { first = all.map(\.part.place) }
                XCTAssertEqual(all.count, first.count)
                for ((part, reel), start) in zip(all, first) {
                    let place = part.place.matrix, x = Double(place.tx), y = Double(place.ty)
                    // The sheet of a whole animal has no edge of its own.
                    let edged = part.kind == .picture || part.kind == .film
                    let wide = edged ? Double(part.rect.width) / 2 : 50, tall = edged ? Double(part.rect.height) / 2 : 50
                    // What has no track may not move.
                    func still(_ key: String) -> Bool { !part.tracks.contains { $0.key == key } }
                    if still("position.x") { XCTAssertEqual(x, Double(start.matrix.tx), accuracy: 0.05) }
                    if still("position.y") { XCTAssertEqual(y, Double(start.matrix.ty), accuracy: 0.05) }
                    if still("opacity") { XCTAssertEqual(part.place.opacity, start.opacity, accuracy: 0.01) }
                    guard part.place.opacity > 0.05 else { continue }
                    let passed = (now - reel.from) / reel.period, share = passed - passed.rounded(.down)
                    for track in part.tracks {
                        XCTAssertEqual(track.times.first, 0)
                        XCTAssertEqual(track.times.last, 1)
                        XCTAssertEqual(track.times, track.times.sorted())
                        XCTAssertEqual(track.times.count, track.values.count)
                        let next = try XCTUnwrap(track.times.dropFirst().firstIndex { $0 >= share }), from = track.times[next - 1]
                        let t = (share - from) / (track.times[next] - from)
                        func number(_ read: (Any) -> Double?) throws -> Double {
                            let a = try XCTUnwrap(read(track.values[next - 1])), b = try XCTUnwrap(read(track.values[next]))
                            return a + (b - a) * t
                        }
                        func plain() throws -> Double { try number { ($0 as? NSNumber)?.doubleValue } }
                        let name = "\(light.visitor) at \(now), \(track.key)"
                        switch track.key {
                        case "position.x": XCTAssertEqual(try plain(), x, accuracy: 0.3, name)
                        case "position.y": XCTAssertEqual(try plain(), y, accuracy: 0.3, name)
                        case "transform.scale.x": XCTAssertEqual(try plain() * wide, Double(place.a) * wide, accuracy: 0.3, name)
                        case "transform.scale.y": XCTAssertEqual(try plain() * tall, Double(place.d) * tall, accuracy: 0.3, name)
                        case "transform.rotation.z": XCTAssertEqual(try plain() * hypot(wide, tall), atan2(Double(place.b), Double(place.a)) * hypot(wide, tall), accuracy: 0.3, name)
                        case "transform":
                            let stretch = try number { ($0 as? NSValue).map { Double($0.caTransform3DValue.m11) } }, slant = try number { ($0 as? NSValue).map { Double($0.caTransform3DValue.m21) } }
                            XCTAssertEqual(stretch * wide, Double(place.a) * wide, accuracy: 0.3, name)
                            XCTAssertEqual(slant * tall, Double(place.c) * tall, accuracy: 0.3, name)
                        case "opacity": XCTAssertEqual(try plain(), part.place.opacity, accuracy: 0.08, name)
                        default: XCTAssertTrue(["path", "bounds.size.height"].contains(track.key), track.key)
                        }
                    }
                }
            }
        }
    }

    /// A pose that does not close would make the animal jump once in every visit.
    func testAPoseRepeatsWithEveryVisit() {
        for time in stride(from: 0.0, to: RiverVisit.round, by: 1.7) {
            let now = RiverPose(time: time), next = RiverPose(time: time + RiverVisit.round)
            for value in [\RiverPose.breath, \.tail, \.blink, \.sip, \.neck, \.head, \.gaze, \.sway, \.glance, \.dip, \.crouch] {
                XCTAssertEqual(now[keyPath: value], next[keyPath: value], accuracy: 1e-6)
            }
        }
    }

    /// What a visitor does is recorded once. Another minute, a covered card and a slept night use it again.
    func testAVisitorIsRecordedOnce() throws {
        let start = EndlessMotion.Moment(media: 40_000, date: 820_486_800)
        for part in [RiverLayers.Part.sky, .life] {
            let stage = RiverStage(frame: CGRect(origin: .zero, size: sheet)), root = try XCTUnwrap(stage.layer)
            func show(_ minute: Int, paused: Bool = false, after seconds: Double, slept: Double = 0) {
                EndlessMotion.held = .init(media: start.media + seconds, date: start.date + seconds + slept)
                stage.show(.init(light: RiverLight(hour: 9, minute: minute), part: part, paused: paused))
            }
            show(20, after: 0)
            let recordings = stage.shelf.recordings, first = layers(root)
            XCTAssertGreaterThan(recordings, 3)
            func begins() -> [Double] { first.flatMap { layer in (layer.animationKeys() ?? []).sorted().compactMap { layer.animation(forKey: $0)?.beginTime } } }
            let played = begins()
            show(20, paused: true, after: 30)
            let tree = try XCTUnwrap(root.sublayers?.first)
            XCTAssertEqual(tree.speed, 0)
            XCTAssertEqual(tree.timeOffset, start.media + 30, accuracy: 1e-6, "It stands where it was covered")
            show(23, paused: true, after: 200)
            show(23, after: 230)
            XCTAssertEqual(tree.speed, 1)
            XCTAssertEqual(tree.timeOffset, 0)
            XCTAssertEqual(layers(root).map(ObjectIdentifier.init), first.map(ObjectIdentifier.init))
            XCTAssertEqual(begins(), played, "Uncovered, every motion is where it would have been")
            // The layers stop while a Mac sleeps, the visits follow its clock.
            show(24, paused: true, after: 240)
            show(25, after: 260, slept: 4_000)
            XCTAssertNotEqual(begins(), played)
            XCTAssertEqual(stage.shelf.recordings, recordings)
        }
    }

    /// A recording with a name stays when the light changes. It has to be as good as a new one.
    func testAKeptRecordingIsAsGoodAsANewOne() {
        // The last pair goes from dusk into the night, with stars and flies that were not there before.
        for (hour, minute, later) in [(9, 20, 21), (11, 0, 59), (0, 5, 6), (17, 30, 59)] {
            let light = RiverLight(hour: hour, minute: minute, night: false), next = RiverLight(hour: hour, minute: later, night: false)
            for part in [RiverLayers.Part.sky, .life] {
                let old = RiverShelf(), new = RiverShelf()
                old.open(now: 0, density: 1)
                _ = RiverBrush(old, sheet, light).record(part, in: sheet)
                for shelf in [old, new] { shelf.open(now: 33.3, density: 1) }
                let kept = parts(RiverBrush(old, sheet, next).record(part, in: sheet)), made = parts(RiverBrush(new, sheet, next).record(part, in: sheet))
                XCTAssertEqual(kept.count, made.count)
                for (a, b) in zip(kept, made) {
                    XCTAssertEqual(a.part.kind, b.part.kind)
                    XCTAssertEqual(a.part.tracks.map(\.key), b.part.tracks.map(\.key))
                    XCTAssertEqual(a.part.tracks.map(\.times), b.part.tracks.map(\.times))
                    let away = zip(a.part.tracks.flatMap(\.numbers), b.part.tracks.flatMap(\.numbers)).map { abs($0 - $1) }.max() ?? 0
                    XCTAssertEqual(away, 0, accuracy: 1e-6)
                    XCTAssertEqual(a.part.rect, b.part.rect)
                    XCTAssertEqual(a.part.place.matrix, b.part.place.matrix)
                    XCTAssertEqual(a.part.place.opacity, b.part.place.opacity)
                    XCTAssertEqual(a.part.image?.width, b.part.image?.width)
                    XCTAssertEqual(a.part.image?.height, b.part.image?.height)
                }
            }
        }
    }

    /// At night the colours stay, so a minute only paints what the moon moves.
    func testAPictureIsPaintedOnlyForAnotherLook() {
        let shelf = RiverShelf()
        func images(_ minute: Int) -> [ObjectIdentifier] {
            shelf.open(now: 0, density: 1)
            return parts(RiverBrush(shelf, sheet, RiverLight(hour: 2, minute: minute)).record(.life, in: sheet)).compactMap { $0.part.image.map(ObjectIdentifier.init) }
        }
        let first = images(10), next = images(11)
        XCTAssertEqual(first.count, next.count)
        XCTAssertGreaterThan(zip(first, next).filter { $0 == $1 }.count, first.count * 3 / 4)
    }

    /// With Reduce Motion the layers show the moment that is painted elsewhere, and nothing moves.
    func testAFrozenRiverHasFewLayersAndNoMotion() throws {
        EndlessMotion.held = EndlessMotion.Moment()
        for hour in [9, 0, 12] {
            let stage = RiverStage(frame: CGRect(origin: .zero, size: sheet))
            stage.show(.init(light: RiverLight(hour: hour, minute: 20), part: .life, frozen: true))
            let all = layers(try XCTUnwrap(stage.layer))
            XCTAssertGreaterThan(all.count, 2)
            XCTAssertLessThan(all.count, 60)
            XCTAssertTrue(all.allSatisfy { $0.animationKeys()?.isEmpty != false })
            XCTAssertEqual(stage.shelf.recordings, 0)
        }
    }

    /// Writes down how long the river keeps the thread of the cards busy, with everything that
    /// Core Animation sends on. The time has no limit, because it depends on the Mac and the build.
    /// What one piece sends has one. The work is the time without that of other programs.
    func testTheTimeOnTheThreadOfTheCardsIsWrittenDown() throws {
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: sheet), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let box = NSView(frame: CGRect(origin: .zero, size: sheet))
        box.wantsLayer = true
        window.contentView = box
        defer { window.contentView = nil; window.close() }
        for (hour, name) in [(9, "deer"), (11, "lions"), (0, "crocodile at night")] {
            var stages: [RiverStage] = [], left = 2
            func look(_ minute: Int, _ part: RiverLayers.Part, paused: Bool = false) -> RiverLayers.Look {
                .init(light: RiverLight(hour: hour, minute: minute), part: part, paused: paused)
            }
            let first = busiest(until: { left == 0 }) {
                stages = [RiverLayers.Part.sky, .life].map { part in
                    let stage = RiverStage(frame: box.bounds)
                    stage.ready = { left -= 1 }
                    box.addSubview(stage)
                    stage.show(look(20, part))
                    return stage
                }
            }
            XCTAssertEqual(left, 0, "The layers never came")
            let build = stages.flatMap(\.pieces), recordings = stages.map(\.shelf.recordings)
            func next(_ work: () -> Void) -> (turn: Turn, pieces: [RiverStage.Piece]) {
                let turn = busiest(until: { stages.allSatisfy { !$0.busy } }, work)
                return (turn, stages.flatMap(\.pieces))
            }
            let minute = next { zip(stages, [RiverLayers.Part.sky, .life]).forEach { $0.show(look(21, $1)) } }
            _ = next { zip(stages, [RiverLayers.Part.sky, .life]).forEach { $0.show(look(21, $1, paused: true)) } }
            let uncovered = next { zip(stages, [RiverLayers.Part.sky, .life]).forEach { $0.show(look(24, $1)) } }
            XCTAssertEqual(stages.map(\.shelf.recordings), recordings)
            func ms(_ seconds: Double) -> String { String(format: "%.1f ms", seconds * 1000) }
            func line(_ pieces: [RiverStage.Piece], _ turn: Turn) -> String {
                "\(pieces.count) pieces, \(pieces.map(\.pictures).reduce(0, +)) pictures, longest \(ms(pieces.map(\.seconds).max() ?? 0)), longest turn \(ms(turn.length)) with \(ms(turn.work)) of work"
            }
            print("RIVER \(name): first \(line(build, first)) · minute \(line(minute.pieces, minute.turn)) · uncovered \(line(uncovered.pieces, uncovered.turn))")
            for pieces in [build, minute.pieces, uncovered.pieces] {
                XCTAssertLessThanOrEqual(pieces.map(\.pictures).max() ?? 0, RiverStage.handful, name)
            }
            // By day a minute brings another light and with it nearly every picture.
            if hour > 0 { XCTAssertGreaterThan(minute.pieces.map(\.pictures).reduce(0, +), 2 * RiverStage.handful, name) }
            stages.forEach { $0.removeFromSuperview() }
        }
    }

    private struct Turn {
        var length = 0.0, work = 0.0
        /// The clock of the Mac and the one that runs only while this thread does.
        static var now: Turn {
            var spent = timespec()
            clock_gettime(CLOCK_THREAD_CPUTIME_ID, &spent)
            return Turn(length: CACurrentMediaTime(), work: Double(spent.tv_sec) + Double(spent.tv_nsec) * 1e-9)
        }
        func since(_ began: Turn) -> Turn { Turn(length: length - began.length, work: work - began.work) }
    }

    /// The longest turn of the main run loop until `done`. Core Animation sends its changes at the end of a turn.
    private func busiest(until done: () -> Bool, _ work: () -> Void) -> Turn {
        var began = Turn.now, longest = Turn()
        let watch = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.allActivities.rawValue, true, .max) { _, activity in
            let now = Turn.now
            if activity == .afterWaiting || activity == .entry { began = now }
            if activity == .beforeWaiting || activity == .exit {
                let turn = now.since(began)
                if turn.length > longest.length { longest = turn }
                began = now
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), watch, .commonModes)
        defer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), watch, .commonModes) }
        work()
        CATransaction.flush()
        longest = Turn.now.since(began)
        let end = Date.now + 30
        repeat { RunLoop.main.run(mode: .default, before: .now + 0.02) } while !done() && Date.now < end
        // One more turn sends the last piece.
        RunLoop.main.run(mode: .default, before: .now + 0.02)
        return longest
    }

    /// Light on the water has no place on the land. Such a picture is empty, and nothing moves it.
    func testAnEmptyPictureRests() throws {
        EndlessMotion.held = EndlessMotion.Moment()
        for hour in [0, 9, 11] {
            let stage = RiverStage(frame: CGRect(origin: .zero, size: sheet))
            stage.show(.init(light: RiverLight(hour: hour, minute: 20), part: .life))
            let all = layers(try XCTUnwrap(stage.layer)), empty = all.filter(\.isHidden)
            XCTAssertGreaterThan(empty.count, 10, "\(hour)")
            XCTAssertTrue(empty.allSatisfy { $0.contents == nil && $0.animationKeys() == nil }, "\(hour)")
            XCTAssertTrue(all.allSatisfy { $0.isHidden || $0.sublayers != nil || $0.contents != nil }, "\(hour)")
            // A line that changes would be drawn again for every frame.
            XCTAssertFalse(all.contains { $0 is CAShapeLayer }, "\(hour)")
        }
    }

    /// Right after the start of a Mac a round of 27 minutes began before its clock did.
    func testARoundMayBeOlderThanTheMac() throws {
        for (began, now) in [(40.0, 100.0), (-1500, 100), (0, 5)] {
            let layer = CALayer()
            EndlessMotion.play(layer, "opacity", every: 1640, began: began, values: [0, 1], at: [0, 1])
            let motion = try XCTUnwrap(layer.animation(forKey: "opacity"))
            XCTAssertGreaterThan(motion.beginTime, 0)
            XCTAssertLessThanOrEqual(motion.beginTime, now)
            XCTAssertEqual(now - motion.beginTime + motion.timeOffset, now - began, accuracy: 1e-9)
        }
    }

    /// All of them but the one that only asks for frames.
    private func layers(_ layer: CALayer) -> [CALayer] { (layer.sublayers ?? []).filter { $0.name != "beat" }.flatMap { [$0] + layers($0) } }

    /// The river has the frames of clouds, and those of a scene only while a visitor walks or bows.
    func testQuickMomentsGetMoreFrames() throws {
        Cadence.held = false
        defer { Cadence.held = nil }
        var shares: [RiverLight.Visitor: Double] = [:]
        for hour in [9, 4, 12, 20] {
            let light = RiverLight(hour: hour, minute: 20), shelf = RiverShelf(), way = light.visitor.way
            shelf.open(now: 0, density: 1)
            let quick = RiverBrush(shelf, sheet, light).record(.life, in: sheet).quick(from: 0, to: 900, over: RiverStage.brisk)
            XCTAssertEqual(quick, quick.sorted { $0.lowerBound < $1.lowerBound })
            shares[light.visitor] = quick.map { min(900, $0.upperBound) - max(0, $0.lowerBound) }.reduce(0, +) / 900
            // Whoever can be seen to walk, and a muzzle on its way down to the water.
            func place(_ time: Double) -> (point: CGPoint, away: Bool) {
                let visit = RiverVisit(time, way), nose = light.visitor == .stag ? RiverPose(time: time, visit).nose : .zero
                return (CGPoint(x: visit.offset + visit.facing * (nose.x - 95), y: nose.y), visit.away)
            }
            for time in stride(from: 0.0, to: 90, by: 0.05) {
                let a = place(time), b = place(time + 0.05), speed = hypot(a.point.x - b.point.x, a.point.y - b.point.y) / 0.05
                guard !a.away, !b.away, speed > 1.2 * RiverStage.brisk else { continue }
                XCTAssertTrue(quick.contains { $0.contains(time) }, "\(light.visitor) moves \(speed) points a second at \(time)")
            }
        }
        // A stag bows twelve times in a visit, a fox sits still and an owl only turns its head.
        XCTAssertLessThan(try XCTUnwrap(shares[.stag]), 0.9)
        XCTAssertLessThan(try XCTUnwrap(shares[.fox]), 0.1)
        XCTAssertLessThan(try XCTUnwrap(shares[.hippo]), 0.3)
        XCTAssertLessThan(try XCTUnwrap(shares[.eagleOwl]), 0.4)

        EndlessMotion.held = EndlessMotion.Moment()
        let stage = RiverStage(frame: CGRect(origin: .zero, size: sheet))
        stage.show(.init(light: RiverLight(hour: 9, minute: 20), part: .life))
        let root = try XCTUnwrap(stage.layer), beat = try XCTUnwrap(root.sublayers?.first?.sublayers?.first { $0.name == "beat" })
        func paces(_ layer: CALayer) -> Set<Float> {
            Set((layer.animationKeys() ?? []).compactMap { layer.animation(forKey: $0)?.preferredFrameRateRange.preferred })
        }
        XCTAssertEqual(paces(beat), [30])
        XCTAssertEqual(layers(root).map(paces).reduce(Set<Float>()) { $0.union($1) }, [15])
        // Nobody sees a covered card, and a still one has nothing to ask for.
        stage.show(.init(light: RiverLight(hour: 9, minute: 20), part: .life, paused: true))
        XCTAssertEqual(root.sublayers?.first?.speed, 0)
    }

    /// The light changes every minute for as long as a card is seen. Nothing may pile up.
    func testANewMinuteKeepsEveryLayer() throws {
        let start = EndlessMotion.Moment()
        for part in [RiverLayers.Part.sky, .life] {
            let stage = RiverStage(frame: CGRect(origin: .zero, size: sheet)), root = try XCTUnwrap(stage.layer)
            EndlessMotion.held = start
            stage.show(.init(light: RiverLight(hour: 9, minute: 20), part: part))
            let first = layers(root), motions = first.map { $0.animationKeys()?.sorted() ?? [] }
            XCTAssertGreaterThan(motions.joined().count, part == .sky ? 5 : 100)
            XCTAssertLessThan(first.count, 400)
            for minute in 21...24 {
                EndlessMotion.held = .init(media: start.media + Double(minute - 20) * 60, date: start.date + Double(minute - 20) * 60)
                stage.show(.init(light: RiverLight(hour: 9, minute: minute), part: part))
                let next = layers(root)
                XCTAssertEqual(next.map(ObjectIdentifier.init), first.map(ObjectIdentifier.init))
                XCTAssertEqual(next.map { $0.animationKeys()?.sorted() ?? [] }, motions)
            }
        }
    }
}
