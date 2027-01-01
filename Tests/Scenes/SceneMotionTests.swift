import AppKit
import SceneKit
import XCTest
@testable import Desk

final class SceneMotionTests: XCTestCase {
    private let room = CGSize(width: 288, height: 288)

    func testASceneLeansFromTheMiddleOfItsCard() {
        XCTAssertEqual(SceneLean(.init(x: 144, y: 144), in: room), SceneLean())
        let corner = SceneLean(.init(x: 288, y: 0), in: room)
        XCTAssertEqual(corner.x, 1)
        XCTAssertEqual(corner.y, -1)
        let outside = SceneLean(.init(x: -40, y: 900), in: room)
        XCTAssertEqual(outside.x, -1, "It never leans further than at the edge")
        XCTAssertEqual(outside.y, 1)
        XCTAssertEqual(SceneLean(.init(x: 20, y: 20), in: .zero), SceneLean())
    }

    func testSmallPointerMovesOnlyChangeTheLeanWhenTheyCrossAStep() {
        // At y = 90 the pointer is exactly 7.5 steps above the centre. Ties round away from zero.
        let boundary = SceneLean(.init(x: 200, y: 90), in: room)
        XCTAssertEqual(boundary.x, 0.4)
        XCTAssertEqual(boundary.y, -0.4)
        XCTAssertEqual(SceneLean(.init(x: 201, y: 89), in: room), boundary)
        let next = SceneLean(.init(x: 201, y: 91), in: room)
        XCTAssertEqual(next.x, boundary.x)
        XCTAssertEqual(next.y, -0.35)
        XCTAssertEqual(SceneLean(.init(x: 144, y: 198), in: room).y, 0.4)
    }

    func testTheGroundComesFirstAndThenTheBackBeforeTheFront() {
        let places: [(y: Double, z: Double)] = [(0.67, -0.58), (0, 0), (0.36, 1.1), (-0.29, 0), (1.8, -0.58), (0.36, -0.8)]
        XCTAssertEqual(SceneBuild.order(places), [3, 1, 5, 0, 4, 2])
        XCTAssertEqual(SceneBuild.order([]), [])
    }

    @MainActor private func checkParts(_ parts: [SCNNode], in model: IslandModel) throws {
        let body = parts.filter { $0.parent === model.base }
        let fixed = parts.filter { $0.parent === model.scene.rootNode }
        XCTAssertEqual(Set(parts.map(ObjectIdentifier.init)).count, parts.count, "Each part arrives once")
        XCTAssertEqual(body.count + fixed.count, parts.count, "Children travel with their group")
        XCTAssertEqual(Set(body.map(ObjectIdentifier.init)), Set(model.base.childNodes.map(ObjectIdentifier.init)))
        XCTAssertFalse(parts.contains { $0 === model.base || $0.light != nil || $0.camera != nil })

        switch model.kind {
        case .mac:
            XCTAssertEqual(body.count, 49, "Two desk layers, coaster, case, trackpad, 40 keys, lid and three cup parts")
            XCTAssertTrue(fixed.isEmpty)
            XCTAssertEqual(body.filter { $0.geometry is SCNBox }.count, 44)
            let lid = try XCTUnwrap(body.first { $0.geometry == nil })
            XCTAssertEqual(lid.childNodes.filter { $0.geometry is SCNBox }.count, 3)
            XCTAssertEqual(lid.childNodes.filter { $0.geometry is SCNSphere }.count, 4)
        case .landscape:
            XCTAssertEqual(body.count, 32, "Three ground layers, pond, nine cottage pieces, three steps and four trees of four parts")
            XCTAssertEqual(body.filter { $0.geometry is SCNCone }.count, 13, "Roof and three tiers per tree")
            let ball = try XCTUnwrap(model.ball), cloud = try XCTUnwrap(model.cloud)
            XCTAssertEqual(fixed.count, 2)
            XCTAssertTrue(fixed.contains { $0 === ball } && fixed.contains { $0 === cloud })
            XCTAssertEqual(ball.opacity, 0, "The sun stays hidden under an overcast sky")
            XCTAssertEqual(cloud.childNodes.filter { $0.geometry is SCNSphere }.count, 3)
        case .hourglass:
            XCTAssertEqual(body.count, 3, "Stand, rim and the turning glass")
            XCTAssertEqual(body.filter { $0.geometry is SCNCylinder }.count, 1)
            XCTAssertEqual(body.filter { $0.geometry is SCNTorus }.count, 1)
            let frame = try XCTUnwrap(body.first { $0.geometry == nil })
            XCTAssertEqual(Double(frame.position.y), GlassTurn.middle, accuracy: 0.0001)
            var cones = 0
            frame.enumerateChildNodes { node, _ in
                if node.geometry is SCNCone { cones += 1 }
            }
            XCTAssertEqual(cones, 4, "The two bulbs and both piles of sand travel together")
            XCTAssertEqual(fixed.count, 4, "Two outlines per bulb stay outside the turning glass")
            for edge in fixed {
                XCTAssertEqual(edge.childNodes.count, 1)
                XCTAssertTrue(edge.childNodes.first?.geometry is SCNCylinder)
            }
        default: XCTFail("Unexpected scene \(model.kind)")
        }
    }

    @MainActor func testEveryPartEndsWhereItBelongs() throws {
        for kind in [Kind.mac, .landscape, .hourglass] {
            let model = IslandModel(kind: kind, tint: .systemBlue)
            XCTAssertTrue(model.show(.init(sky: .overcast), still: true))
            let parts = model.parts, before = parts.map { [Double($0.position.x), Double($0.position.y), Double($0.position.z), Double($0.opacity)] }
            try checkParts(parts, in: model)
            XCTAssertTrue(parts.allSatisfy { $0.animationKeys.isEmpty }, "The still pose needs no animation")
            SceneBuild.play(parts)
            XCTAssertEqual(parts.map { [Double($0.position.x), Double($0.position.y), Double($0.position.z), Double($0.opacity)] }, before)
            XCTAssertTrue(parts.allSatisfy { Set($0.animationKeys) == ["arrive.opacity", "arrive.position"] })
            let order = SceneBuild.order(parts.map { (y: Double($0.position.y), z: Double($0.position.z)) })
            for (index, number) in order.enumerated() {
                let part = parts[number]
                for key in ["arrive.opacity", "arrive.position"] {
                    let motion = try XCTUnwrap(part.animationPlayer(forKey: key)?.animation)
                    XCTAssertEqual(motion.startDelay, CardLook.wave(index, of: parts.count), accuracy: 0.000001)
                    XCTAssertEqual(motion.duration, CardLook.Pace.arrive.rawValue, accuracy: 0.000001)
                    XCTAssertTrue(motion.fillsBackward, "A delayed part waits at its starting point")
                }
            }
        }
    }

    @MainActor func testStoppingMotionBeforeOrDuringArrivalRevealsTheFinalSceneOnce() throws {
        for started in [false, true] {
            let model = IslandModel(kind: .landscape, tint: .systemBlue)
            let pose = IslandPose(sky: .overcast)
            let view = SCNView()
            model.arrive(in: view)
            XCTAssertTrue(model.show(pose, still: false))
            let curtain = try XCTUnwrap(view.delegate as? SceneCurtain)
            XCTAssertEqual(model.scene.rootNode.opacity, 0)
            if started {
                curtain.lift()
                XCTAssertTrue(model.parts.allSatisfy { Set($0.animationKeys) == ["arrive.opacity", "arrive.position"] })
            }

            XCTAssertTrue(model.show(pose, still: true), "A pause must take effect even when the pose is unchanged")
            XCTAssertNil(view.delegate)
            XCTAssertEqual(model.scene.rootNode.opacity, 1)
            XCTAssertTrue(model.parts.allSatisfy { $0.animationKeys.isEmpty })
            XCTAssertEqual(model.ball?.opacity, 0)
            XCTAssertEqual(model.cloud?.opacity, 1)
            XCTAssertFalse(model.show(pose, still: true))
            XCTAssertFalse(model.show(pose, still: false))
            curtain.lift() // A late first frame or fallback must not replay the arrival.
            XCTAssertTrue(model.parts.allSatisfy { $0.animationKeys.isEmpty })
        }
    }

    @MainActor func testPausingAfterArrivalDoesNotRedrawOrRemoveOtherAnimations() throws {
        let model = IslandModel(kind: .hourglass, tint: .systemBlue)
        let view = SCNView()
        model.arrive(in: view)
        let pose = IslandPose()
        XCTAssertTrue(model.show(pose, still: false))
        let curtain = try XCTUnwrap(view.delegate as? SceneCurtain)
        curtain.lift()
        let frame = try XCTUnwrap(model.base.childNodes.first { $0.geometry == nil })
        GlassTurn.keep(frame, "eulerAngles.y", 0)
        XCTAssertTrue(SceneBuild.stop(model.parts))
        XCTAssertEqual(frame.animationKeys, ["turn.eulerAngles.y"])
        XCTAssertFalse(model.show(pose, still: true), "The arrival is already over")
        XCTAssertEqual(frame.animationKeys, ["turn.eulerAngles.y"])
    }

    @MainActor func testStoppingMotionIgnoresPendingLeanButKeepsTheChosenAngle() {
        for kind in [Kind.mac, .landscape, .hourglass] {
            let model = IslandModel(kind: kind, tint: .systemBlue)
            var pose = IslandPose(angle: 0.65)
            pose.lean = SceneLean(.init(x: 288, y: 0), in: room)
            XCTAssertTrue(model.show(pose, still: false))
            XCTAssertTrue(model.show(pose, still: true))
            XCTAssertEqual(Double(model.base.eulerAngles.y), pose.angle, accuracy: 0.0001)
            XCTAssertEqual(Double(model.base.eulerAngles.x), 0, accuracy: 0.0001)
            pose.lean = SceneLean(.init(x: 0, y: 288), in: room)
            XCTAssertFalse(model.show(pose, still: true), "A pending spring frame cannot move the scene")
            XCTAssertTrue(model.show(pose, still: false))
            XCTAssertEqual(Double(model.base.eulerAngles.y), pose.angle - SceneLean.turn, accuracy: 0.0001)
        }
    }

    @MainActor func testThePointerLeansTheModelAndNothingElse() {
        for kind in [Kind.mac, .landscape, .hourglass] {
            let model = IslandModel(kind: kind, tint: .systemBlue)
            var pose = IslandPose()
            XCTAssertTrue(model.show(pose, still: true))
            XCTAssertFalse(model.show(pose, still: true))
            pose.lean = SceneLean(.init(x: 288, y: 288), in: room)
            XCTAssertTrue(model.show(pose, still: false))
            XCTAssertEqual(Double(model.base.eulerAngles.y), IslandPose.front + SceneLean.turn, accuracy: 0.0001)
            XCTAssertEqual(Double(model.base.eulerAngles.x), kind == .hourglass ? 0 : SceneLean.tip, accuracy: 0.0001, "The outline of the glass cannot tip with it")
            pose.lean = SceneLean()
            XCTAssertTrue(model.show(pose, still: false))
            XCTAssertEqual(Double(model.base.eulerAngles.y), IslandPose.front, accuracy: 0.0001)
            XCTAssertEqual(Double(model.base.eulerAngles.x), 0, accuracy: 0.0001)
        }
    }
}
