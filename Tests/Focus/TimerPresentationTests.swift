import XCTest
import Engine
@testable import Desk

final class TimerPresentationTests:XCTestCase {
    @MainActor func testDialKeepsDurationAndTransportSeparateAtEveryScale() {
        for compact in [false, true] {
            let layout = DialLayout(compact: compact)
            var targets = [layout.duration, layout.transport]
            if let reset = layout.reset {
                targets.append(reset)
                targets += Countdown.presets.indices.map(DialLayout.preset)
            }
            let bounds = CGRect(origin: .zero, size: compact ? Metrics.grid(1,1) : PanelID.timer.size)
            for (index, rect) in targets.enumerated() {
                XCTAssertTrue(bounds.contains(rect))
                for other in targets.dropFirst(index + 1) {
                    XCTAssertFalse(rect.intersects(other))
                }
                for scale in Metrics.scales {
                    XCTAssertGreaterThanOrEqual(min(rect.width, rect.height) * scale, 28)
                }
            }
        }
    }

    @MainActor func testEditingNextDialIntervalPreservesTheRunningSelection() {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        for english in [false, true] {
            OrbitLanguage.english = english
            for compact in [false, true] {
                let tile = Tile(PanelID.timer.record())
                tile.compact = compact
                for seconds in [1, 300, 86_400] {
                    tile.timer.configure(seconds: seconds)
                    XCTAssertEqual(tile.durationValue(at: start), tile.timer.display(at: start))
                    XCTAssertEqual(tile.durationAction, english ? "Edit duration" : "Süreyi düzenle")
                    XCTAssertEqual(tile.timer.phase, .ready)
                }
                tile.timer.configure(seconds: 300)
                tile.timer.toggle(at: start)
                let run = tile.timer.runID
                tile.timer.configure(seconds: 600)
                XCTAssertEqual(tile.durationAction, english ? "Edit next duration" : "Sonraki süreyi düzenle")
                XCTAssertEqual(tile.durationValue(at: start + 105), "3:15")
                XCTAssertEqual(tile.timerSubtitle, english ? "of 5 min" : "Toplam 5 dk")
                tile.timer.toggle(at: start + 105)
                XCTAssertTrue(tile.timer.paused)
                XCTAssertEqual(tile.durationValue(at: start + 400), "3:15")
                XCTAssertTrue(tile.resetDestination.contains(english ? "10 min" : "10 dk"))
                tile.timer.toggle(at: start + 400)
                XCTAssertEqual(tile.timer.runID, run)
                XCTAssertEqual(tile.durationValue(at: start + 401), "3:14")
                tile.timer.reset()
                XCTAssertEqual(tile.timer.phase, .ready)
                XCTAssertEqual(tile.durationValue(at: start + 402), "10:00")
                tile.timer.toggle(at: start + 403)
                tile.timer.update(at: start + 1003)
                XCTAssertTrue(tile.timer.ringing)
                XCTAssertEqual(tile.durationAction, tile.timerActionLabel)
                XCTAssertTrue(tile.durationHintText.isEmpty)
            }
        }
    }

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
