import XCTest
import SwiftUI
import Engine
@testable import Desk

final class IslandFallbackTests: XCTestCase {
    func testUnknownBatteryDoesNotShowAnInventedPowerSourceOrPercentage() {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            var sample = SystemReadings.Power()
            var shown = MacPower(sample)
            XCTAssertEqual(shown.value, "—")
            XCTAssertNil(shown.level)
            XCTAssertEqual(shown.state, english ? "Battery unavailable" : "Pil bilgisi alınamadı")
            sample.hasBattery = true
            sample.level = 0.29
            shown = MacPower(sample)
            XCTAssertTrue(shown.value.contains("29"))
            XCTAssertEqual(shown.state, "", "An unknown source is not named")
            XCTAssertEqual(shown.detail, "")
            sample.level = nil
            XCTAssertEqual(MacPower(sample).value, "—")
            sample.level = 1.7
            XCTAssertEqual(MacPower(sample).value, "—")
            sample.hasBattery = false
            shown = MacPower(sample)
            XCTAssertFalse(shown.battery)
            XCTAssertNil(shown.level)
            XCTAssertEqual(shown.value, english ? "Plugged in" : "Prizde")
        }
    }

    func testStaticMacKeepsBatteryWithoutLidOrSceneTicks() {
        let fallback = IslandPresentation(kind: .mac, supports3D: false)
        XCTAssertFalse(fallback.showsLid)
        XCTAssertFalse(fallback.usesTimeline)
        XCTAssertTrue(fallback.showsPower)
        XCTAssertFalse(fallback.refreshPower(hasBattery: false))
        XCTAssertTrue(fallback.refreshPower(hasBattery: true))
        XCTAssertTrue(fallback.refreshPower(hasBattery: nil))
    }

    func testMetalMacRetainsItsControlsAndPowerUpdates() {
        let mac = IslandPresentation(kind: .mac, supports3D: true)
        XCTAssertTrue(mac.showsLid)
        XCTAssertFalse(mac.usesTimeline, "The laptop only changes when a person moves it")
        XCTAssertTrue(mac.showsPower)
        XCTAssertTrue(mac.refreshPower(hasBattery: true))
        XCTAssertFalse(mac.refreshPower(hasBattery: false))
    }

    func testHourglassClockStillRunsWithoutMetal() {
        let timer = IslandPresentation(kind: .hourglass, supports3D: false)
        XCTAssertTrue(timer.usesTimeline)
        XCTAssertFalse(timer.showsLid)
        XCTAssertFalse(timer.showsPower)
    }

    func testOnlyVisibleAwakeUnlockedScenesScheduleFutureRedraws() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        for mask in 0..<16 {
            for running in [false, true] {
                let schedule = IslandDrawSchedule(visible: mask & 1 != 0, awake: mask & 2 != 0,
                                                  unlocked: mask & 4 != 0, preview: mask & 8 != 0,
                                                  running: running)
                let dates = Array(schedule.entries(from: start, mode: .normal).prefix(3))
                let step: TimeInterval = running ? 1 : 60
                XCTAssertEqual(schedule.live, mask == 7)
                XCTAssertEqual(dates, mask == 7 ? [start, start + step, start + 2 * step] : [start])
            }
        }
    }

    func testResumingDrawingUsesTheOriginalHourglassDeadline() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var timer = Countdown(minutes: 5)
        timer.toggle(at: start)
        let run = try XCTUnwrap(timer.runID)
        let hidden = IslandDrawSchedule(visible: false, awake: true, unlocked: true,
                                        preview: false, running: timer.running)
        XCTAssertEqual(Array(hidden.entries(from: start, mode: .normal).prefix(2)), [start])
        let visible = IslandDrawSchedule(visible: true, awake: true, unlocked: true,
                                         preview: false, running: timer.running)
        let frames = visible.entries(from: start + 75, mode: .normal).prefix(2)
        XCTAssertEqual(frames.map {timer.display(at: $0)}, ["3:45", "3:44"])
        XCTAssertEqual(timer.phase, .running(until: start + 300))
        XCTAssertEqual(timer.runID, run)
    }
}
