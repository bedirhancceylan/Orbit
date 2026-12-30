import XCTest
@testable import Desk

final class NightStageTests: XCTestCase {
    func testOnlyPlayingAndVisibleLightsTheStage() {
        func lit(_ value:StageStatus, visible:Bool=true, preview:Bool=false, reduced:Bool=false,
                 awake:Bool=true, low:Bool=false, pause:Bool=false) -> Bool {
            value.lights(visible:visible,preview:preview,reduced:reduced,awake:awake,lowPower:low,pendingPause:pause)
        }
        let playing = StageStatus.track("Sunlit","Mira West",playing:true)
        XCTAssertTrue(lit(playing))
        for state in [StageStatus.empty,.denied,.waiting,.unavailable,.disconnected,
                      .track("","",playing:true),.track("Sunlit","Mira West",playing:false)] {
            XCTAssertFalse(lit(state))
        }
        XCTAssertFalse(lit(playing,visible:false))
        XCTAssertFalse(lit(playing,preview:true))
        XCTAssertFalse(lit(playing,reduced:true))
        XCTAssertFalse(lit(playing,awake:false))
        XCTAssertFalse(lit(playing,low:true))
        XCTAssertFalse(lit(playing,pause:true))
    }
    @MainActor func testStageHasNoAutonomousAnimations() {
        let world = StageRig()
        world.scene.rootNode.enumerateChildNodes { node,_ in
            XCTAssertTrue(node.animationKeys.isEmpty)
            XCTAssertFalse(node.hasActions)
        }
        XCTAssertTrue(world.camera.camera?.usesOrthographicProjection == true)
    }
}

extension NightStageTests {
    func testMotionRequiresEveryGate() {
        for mask in 0..<32 {
            let gate = SceneMotion(visible:mask&1 != 0,awake:mask&2 != 0,reduced:mask&4 != 0,
                                   lowPower:mask&8 != 0,paused:mask&16 != 0)
            XCTAssertEqual(gate.canAnimate, mask == 3)
            let status = StageStatus.track("Track","Artist",playing:true)
            XCTAssertEqual(status.lights(visible:gate.visible,preview:false,reduced:gate.reduced,
                awake:gate.awake,lowPower:gate.lowPower,pendingPause:false,paused:gate.paused),mask == 3)
        }
    }
    @MainActor func testPlaybackFollowsTheSelectedSourceWithoutArtwork() async throws {
        let tile = Tile(Record(kind:.concert))
        let player = PersonalMusicSession(tile:tile,seek:{ _,_ in
            XCTFail("An outdated seek must not reach either source")
            return .failure(.stale)
        },artwork:{ _ in XCTFail("The stage must not fetch artwork"); return nil }) { source,_,_ in
            .success(.init(source:source,title:"Test",artist:"Artist",playing:true,elapsed:1,
                           duration:source == .spotify ? 180000 : 180,id:source.rawValue))
        }
        let client = UUID()
        player.display(client,visible:true)
        XCTAssertNil(tile.musicSource)
        player.connect(.apple)
        for _ in 0..<120 where player.pending { try await Task.sleep(for:.milliseconds(10)) }
        let first = try XCTUnwrap(player.track?.identity)
        player.connect(.spotify)
        for _ in 0..<120 where player.pending { try await Task.sleep(for:.milliseconds(10)) }
        XCTAssertEqual(player.track?.identity.source,.spotify)
        player.seek(0.3,identity:first)
        XCTAssertFalse(player.pending)
        player.display(client,visible:false)
        XCTAssertFalse(player.link.moving)
        XCTAssertEqual(tile.musicSource,.spotify)
        player.disconnect()
        XCTAssertNil(tile.musicSource)
    }
}
