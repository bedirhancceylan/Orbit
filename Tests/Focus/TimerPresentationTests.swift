import XCTest
import Engine
@testable import Desk

final class TimerPresentationTests:XCTestCase {
    @MainActor func testSubtitleTracksTheActiveDurationAndKeepsTheUsersLabel() async {
        let previous=OrbitLanguage.english
        defer { OrbitLanguage.english=previous }
        let tile=Tile(PanelID.timer.record())
        let start=Date(timeIntervalSince1970:1_800_000_000)
        OrbitLanguage.english=false
        XCTAssertEqual(tile.timerSubtitle,"Toplam 5 dk")
        tile.timer.configure(seconds:1)
        XCTAssertEqual(tile.timerSubtitle,"Toplam 0:01")
        tile.timer.configure(seconds:86_399)
        tile.timer.toggle(at:start)
        tile.timer.configure(seconds:60)
        XCTAssertEqual(tile.timerSubtitle,"Toplam 1439:59")
        OrbitLanguage.english=true
        XCTAssertEqual(tile.timerSubtitle,"of 1439:59")
        tile.timer.reset()
        XCTAssertEqual(tile.timerSubtitle,"of 1 min")
        tile.timer.configure(seconds:DurationText.limit)
        XCTAssertEqual(tile.timerSubtitle,"of 1440 min")
        tile.label="Algoritma analizi ve DP"
        for english in [false,true] {
            OrbitLanguage.english=english
            XCTAssertEqual(tile.timerSubtitle,"Algoritma analizi ve DP")
        }
    }

    @MainActor func testPlayAndPresetsFollowTheCurrentPhase() async {
        let previous=OrbitLanguage.english
        defer { OrbitLanguage.english=previous }
        OrbitLanguage.english=false
        let tile=Tile(PanelID.timer.record())
        let start=Date(timeIntervalSince1970:1_800_000_000)
        tile.timer.configure(seconds:30)
        XCTAssertFalse(tile.timerPresetsLocked)
        XCTAssertEqual(tile.timerActionLabel,"Başlat")
        tile.timer.toggle(at:start)
        let active=tile.timer
        XCTAssertEqual(tile.timerActionLabel,"Duraklat")
        XCTAssertTrue(tile.timerPresetsLocked)
        tile.choosePreset(10)
        XCTAssertEqual(tile.timer,active)
        tile.timer.toggle(at:start+10)
        let paused=tile.timer
        XCTAssertEqual(tile.timerActionLabel,"Devam et")
        XCTAssertTrue(tile.timerPresetsLocked)
        tile.choosePreset(25)
        XCTAssertEqual(tile.timer,paused)
        tile.timer.toggle(at:start+20)
        tile.timer.update(at:start+40)
        let ringing=tile.timer
        XCTAssertTrue(tile.timerPresetsLocked)
        XCTAssertEqual(tile.timerActionLabel,"Alarmı durdur")
        XCTAssertEqual(tile.timerSubtitle,"Sustur")
        tile.choosePreset(1)
        XCTAssertEqual(tile.timer,ringing)
        OrbitLanguage.english=true
        XCTAssertEqual(tile.timerActionLabel,"Stop alarm")
        tile.timer.silence()
        XCTAssertFalse(tile.timerPresetsLocked)
        XCTAssertEqual(tile.timerActionLabel,"Start")
    }

    @MainActor func testPanelFiveDraftDoesNotStartATimer() async {
        for study in [false,true] {
            let tile=Tile(PanelID.timer.record(),preview:true)
            if study { tile.setMode("focus") }
            let prior=tile.record
            tile.toggleInstalledTimer()
            XCTAssertEqual(tile.timer,prior.timer)
            XCTAssertNil(tile.timer.runID)
            XCTAssertNil(tile.options["timerNotify"])
            XCTAssertNil(tile.desktop)
        }
    }
}
