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
        XCTAssertEqual(SceneLean(.init(x: 200, y: 100), in: room), SceneLean(.init(x: 201, y: 101), in: room), "A hand that almost rests draws nothing")
        XCTAssertEqual(SceneLean(.init(x: 20, y: 20), in: .zero), SceneLean())
    }

    func testTheGroundComesFirstAndThenTheBackBeforeTheFront() {
        let places: [(y: Double, z: Double)] = [(0.67, -0.58), (0, 0), (0.36, 1.1), (-0.29, 0), (1.8, -0.58), (0.36, -0.8)]
        XCTAssertEqual(SceneBuild.order(places), [3, 1, 5, 0, 4, 2])
        XCTAssertEqual(SceneBuild.order([]), [])
    }

    @MainActor func testEveryPartEndsWhereItBelongs() {
        for kind in [Kind.mac, .landscape, .hourglass] {
            let model = IslandModel(kind: kind, tint: .systemBlue)
            XCTAssertTrue(model.show(.init(sky: .overcast), still: true))
            let parts = model.parts, before = parts.map { [Double($0.position.x), Double($0.position.y), Double($0.position.z), Double($0.opacity)] }
            XCTAssertGreaterThan(parts.count, 8)
            XCTAssertFalse(parts.contains { $0.light != nil || $0.camera != nil })
            SceneBuild.play(parts)
            XCTAssertEqual(parts.map { [Double($0.position.x), Double($0.position.y), Double($0.position.z), Double($0.opacity)] }, before)
            XCTAssertTrue(parts.allSatisfy { Set($0.animationKeys) == ["arrive.opacity", "arrive.position"] })
        }
    }

    @MainActor func testASceneStaysBehindItsCurtainUntilItsFirstPicture() async throws {
        guard SceneMotion.supports3D else { throw XCTSkip("Needs a Metal device.") }
        let model = IslandModel(kind: .mac, tint: .systemBlue), view = SCNView(frame: .init(x: 0, y: 0, width: 288, height: 178))
        view.scene = model.scene
        XCTAssertTrue(model.show(.init(), still: true))
        model.arrive(in: view)
        let curtain = try XCTUnwrap(view.delegate as? SceneCurtain)
        XCTAssertLessThan(model.scene.rootNode.opacity, 0.01)
        XCTAssertGreaterThan(model.scene.rootNode.opacity, 0, "A part without any opacity would not be prepared")
        curtain.renderer(view, didRenderScene: model.scene, atTime: 0)
        for _ in 0..<100 where model.scene.rootNode.opacity < 1 { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(model.scene.rootNode.opacity, 1, accuracy: 0.0001)
        XCTAssertNil(view.delegate, "It opens once")
    }

    @MainActor func testTheMusicStageLeansAndKeepsTheTurnOfItsSlider() {
        let rig = StageRig(), parts = rig.parts, before = parts.map { Double($0.position.y) }
        XCTAssertEqual(parts.count, 6, "The platform with its edge, the ribbon and the two speakers")
        rig.rotate(to: 0.5, lean: SceneLean(.init(x: 0, y: 0), in: room))
        XCTAssertEqual(rig.yaw, 0.5, "The slider does not move with the pointer")
        rig.rotate(to: .nan)
        XCTAssertEqual(rig.yaw, StageRig.initialYaw)
        XCTAssertEqual(rig.lean, SceneLean())
        SceneBuild.play(parts)
        XCTAssertEqual(parts.map { Double($0.position.y) }, before)
    }

    @MainActor func testTheLightOfTheStageGrowsFromThePaintedOne() {
        for rest in [0.19, 0.31] {
            for uptime in stride(from: 0.0, through: 7, by: 0.25) {
                let share = StageGlow.dawn(uptime, rest: rest)
                XCTAssertEqual(share * StageGlow.strength(uptime, rest: rest), rest, accuracy: 0.0001)
                XCTAssertTrue((0.4..<1).contains(share), "It grows and never falls")
            }
        }
        XCTAssertEqual(StageGlow.dawn(3, rest: 0), 0)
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
        }
    }
}
