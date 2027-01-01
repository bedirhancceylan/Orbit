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
                let all = [RiverLayers.Part.sky, .life].flatMap { parts(RiverBrush(shelf, sheet, light).record($0)) }
                if first.isEmpty { first = all.map(\.part.place) }
                XCTAssertEqual(all.count, first.count)
                for ((part, reel), start) in zip(all, first) {
                    let place = part.place.matrix, x = Double(place.tx), y = Double(place.ty)
                    // The sheet of a whole animal has no edge of its own.
                    let wide = part.kind == .picture ? Double(part.rect.width) / 2 : 50, tall = part.kind == .picture ? Double(part.rect.height) / 2 : 50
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

    private func layers(_ layer: CALayer) -> [CALayer] { (layer.sublayers ?? []).flatMap { [$0] + layers($0) } }

    /// The light changes every minute for as long as a card is seen. Nothing may pile up.
    func testANewMinuteKeepsEveryLayer() throws {
        let start = EndlessMotion.Moment()
        for part in [RiverLayers.Part.sky, .life] {
            let stage = RiverStage(frame: CGRect(origin: .zero, size: sheet)), root = try XCTUnwrap(stage.layer)
            EndlessMotion.held = start
            stage.show(.init(light: RiverLight(hour: 9, minute: 20), part: part, saving: false))
            let first = layers(root), motions = first.map { $0.animationKeys()?.sorted() ?? [] }
            XCTAssertGreaterThan(motions.joined().count, part == .sky ? 5 : 100)
            XCTAssertLessThan(first.count, 400)
            for minute in 21...24 {
                EndlessMotion.held = .init(media: start.media + Double(minute - 20) * 60, date: start.date + Double(minute - 20) * 60)
                stage.show(.init(light: RiverLight(hour: 9, minute: minute), part: part, saving: false))
                let next = layers(root)
                XCTAssertEqual(next.map(ObjectIdentifier.init), first.map(ObjectIdentifier.init))
                XCTAssertEqual(next.map { $0.animationKeys()?.sorted() ?? [] }, motions)
            }
        }
    }
}
