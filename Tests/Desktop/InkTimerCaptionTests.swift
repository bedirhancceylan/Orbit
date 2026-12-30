import XCTest
import Engine
@testable import Desk

final class InkTimerCaptionTests:XCTestCase {
    @MainActor private func make(_ design:InkDesign)->Tile {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".json")
        let desk=Desktop(file:LayoutFile(url:url))
        return Tile(design.draft(desk).record)
    }

    @MainActor func testDialKeepsTheConfiguredIntervalAcrossPauseAndResume() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        let start=Date(timeIntervalSince1970:1000)
        for english in [false,true] {
            OrbitLanguage.english=english
            let tile=make(.timer)
            tile.timer.configure(seconds:90)
            tile.timer.toggle(at:start)
            let initial=english ? "1 min 30 s":"1 dk 30 sn"
            @MainActor func check(_ at:Date,_ remaining:Double,_ active:Bool) {
                guard case let .timer(left,total,running,caption,study,_,canSet)=tile.inkTimerState(at:at) else {
                    return XCTFail()
                }
                XCTAssertEqual(total,90)
                XCTAssertEqual(left,remaining,accuracy:0.001)
                XCTAssertEqual(caption,initial)
                XCTAssertFalse(study || canSet)
                XCTAssertEqual(running,active)
            }
            check(start+10,80,true)
            tile.timer.toggle(at:start+15)
            check(start+50,75,false)
            tile.timer.toggle(at:start+60)
            check(start+65,70,true)
            XCTAssertEqual(InkTimerCaption.duration(7),english ? "7 s":"7 sn")
            XCTAssertEqual(InkTimerCaption.duration(1500),english ? "25 min":"25 dk")
            XCTAssertEqual(InkTimerCaption.duration(3661),english ? "1 h 1 min 1 s":"1 sa 1 dk 1 sn")
            XCTAssertEqual(InkTimerCaption.duration(86400),english ? "24 h":"24 sa")
        }
    }

    @MainActor func testPauseKeepsTheWorkedTopicAndDistinguishesABreak() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        for english in [false,true] {
            OrbitLanguage.english=english
            let tile=make(.study)
            let start=Date(timeIntervalSince1970:1000)
            tile.label="Next"
            tile.options["studyLabel"]=english ? "Physics":"Fizik"
            tile.timer.toggle(at:start)
            tile.timer.toggle(at:start+12)
            guard case let .timer(_,_,false,caption,true,false,false)=tile.inkTimerState(at:start+100) else {
                return XCTFail()
            }
            XCTAssertEqual(caption,english ? "Physics":"Fizik")
            tile.options["studyBreak"]="1"
            guard case let .timer(_,_,false,pause,true,true,false)=tile.inkTimerState(at:start+120) else {
                return XCTFail()
            }
            XCTAssertEqual(pause,english ? "Break":"Mola")
            XCTAssertTrue(tile.timer.paused)
        }
    }
}
