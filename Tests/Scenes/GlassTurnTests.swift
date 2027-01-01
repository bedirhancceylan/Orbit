import SceneKit
import XCTest
@testable import Desk

/// The hourglass turns over when an empty glass gets a new run, and it stands as before when the turn is over.
final class GlassTurnTests: XCTestCase {
    private func keys(_ model: IslandModel) -> Set<String> {
        var keys = Set<String>()
        model.scene.rootNode.enumerateChildNodes { node, _ in keys.formUnion(node.animationKeys.filter { $0.hasPrefix("turn.") }) }
        return keys
    }
    private func pose(_ sand: Double, pouring: Bool = false) -> IslandPose { .init(sand: sand, pouring: pouring) }

    func testOnlyAnEmptyGlassIsTurnedOver() {
        XCTAssertTrue(GlassTurn.begins(0, 1))
        XCTAssertTrue(GlassTurn.begins(0, 0.999), "A new run that has just begun")
        XCTAssertFalse(GlassTurn.begins(0.4, 1), "A reset on the way only brings the sand back")
        XCTAssertFalse(GlassTurn.begins(1, 0.99))
        XCTAssertFalse(GlassTurn.begins(0.01, 0))
        XCTAssertFalse(GlassTurn.begins(0, 0))
    }

    @MainActor func testTheTurnPlaysOnceAndNeverWithLessMotion() {
        for still in [false, true] {
            let model = IslandModel(kind: .hourglass, tint: .white)
            XCTAssertTrue(model.show(pose(0), still: still))
            XCTAssertTrue(keys(model).isEmpty, "The first picture never moves")
            XCTAssertTrue(model.show(pose(1, pouring: true), still: still))
            XCTAssertEqual(keys(model).contains("turn.eulerAngles.x"), !still)
        }
        let running = IslandModel(kind: .hourglass, tint: .white)
        for sand in [1, 0.8, 0.4, 1] { _ = running.show(pose(sand, pouring: true), still: false) }
        XCTAssertTrue(keys(running).isEmpty)
    }

    /// Half a turn towards the viewer leads every bar to the place of a bar, from whatever side the model is seen.
    func testTheFrameLooksTheSameOnItsHead() {
        typealias Place = (x: Double, z: Double)
        func around(_ a: Double, _ p: Place) -> Place {
            let x: Double = p.x * cos(a) + p.z * sin(a), z: Double = p.z * cos(a) - p.x * sin(a)
            return (x: x, z: z)
        }
        let corners: [Double] = [0, 2 * .pi / 3, 4 * .pi / 3]
        let bars: [Place] = corners.map { a in (x: sin(a), z: -cos(a)) }
        for angle in stride(from: -Double.pi, through: .pi, by: 0.1) {
            let spin = GlassTurn.spin(angle)
            XCTAssertLessThanOrEqual(abs(spin), .pi / 3 + 1e-9)
            for bar in bars {
                let turned = around(angle + spin, bar)
                let over = around(-angle, (x: turned.x, z: -turned.z))
                let ways: [Double] = bars.map { place in hypot(place.x - over.x, place.z - over.z) }
                XCTAssertLessThan(ways.min() ?? 9, 1e-9)
            }
        }
    }

    /// The glass is 1.835 high above its middle and 1.25 wide. The stand ends at nought, and the camera sees 2.72 up and down.
    func testTheTurningGlassStaysAboveItsStandAndInThePicture() {
        let view = IslandCamera.of(.hourglass), down = atan((view.height - view.target) / 10)
        for share in stride(from: 0.0, through: 1, by: 0.01) {
            let turn: Double = .pi * share, high: Double = 1.835 * cos(turn), deep: Double = 1.835 * sin(turn)
            let middle: Double = GlassTurn.middle + GlassTurn.lift(share)
            XCTAssertGreaterThan(middle - abs(high) - 1.25 * sin(turn), 0, "\(share)")
            for step in 0..<36 {
                let rim: Double = 1.25 * sin(Double(step) * .pi / 18)
                for end in [-1.0, 1] {
                    let y: Double = middle + end * high - rim * sin(turn), z: Double = end * deep + rim * cos(turn)
                    let seen: Double = (y - view.target) * cos(down) - z * sin(down)
                    XCTAssertLessThan(seen, view.scale, "\(share)")
                }
            }
        }
        XCTAssertEqual([0, 0.5, 1].map { GlassTurn.outline($0) }, [1, 0, 1])
        XCTAssertEqual(GlassTurn.lift(0), 0)
        XCTAssertEqual(GlassTurn.lift(1), 0, accuracy: 1e-9)
    }
}
