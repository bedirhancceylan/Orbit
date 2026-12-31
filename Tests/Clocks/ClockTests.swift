import XCTest
@testable import Desk

final class ClockTests: XCTestCase {
    private func utc(_ s: String) -> Date {
        ISO8601DateFormatter().date(from: s)!
    }

    func testStopwatchRestoresAnchorAndPause() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var options: [String: String] = ["focus": "42", "laps": "2.5,8.7"]
        ClockRun(options).toggle(start, options: &options)
        XCTAssertEqual(ClockRun(options).elapsed(start.addingTimeInterval(3600)), 3600)
        ClockRun(options).toggle(start.addingTimeInterval(3600), options: &options)
        XCTAssertEqual(ClockRun(options).elapsed(start.addingTimeInterval(7200)), 3600)
        ClockRun(options).toggle(start.addingTimeInterval(7200), options: &options)
        XCTAssertEqual(ClockRun(options).elapsed(start.addingTimeInterval(7210)), 3610)
        ClockRun.reset(&options)
        XCTAssertEqual(options, ["focus": "42"])
    }

    func testDurationFormatting() {
        XCTAssertEqual(ClockMath.stopwatch(61.125), "01:01.12")
        XCTAssertEqual(ClockMath.mmss(60.01), "01:01")
        XCTAssertEqual(ClockMath.mmss(-100), "00:00")
        XCTAssertEqual(ClockMath.mmss(7200), "120:00")
    }

    func testMalformedClockOptionsAreSafeToRestoreAndRender() {
        for raw in ["nan", "inf", "-inf", "1e309", "-1e40", "1e40"] {
            let bad = ClockRun(["anchor": raw, "elapsed": raw])
            XCTAssertFalse(bad.running)
            XCTAssertEqual(bad.elapsed(.now), 0)
            let seconds = Double(raw)!
            XCTAssertEqual(ClockMath.stopwatch(seconds), "00:00.00")
            XCTAssertEqual(ClockMath.mmss(seconds), "00:00")
            XCTAssertEqual(ClockCycle(elapsed: seconds, focusMinutes: 25, restMinutes: 5, longMinutes: 15).step, 0)
        }
        let paused = ClockRun(["anchor": "inf", "elapsed": "12.5"])
        XCTAssertEqual(paused.elapsed(.now), 12.5)
        XCTAssertEqual(ClockMath.timestamp("-3600"), -3600)
        XCTAssertEqual(ClockMath.timestamp("253402300799"), 253402300799)
        XCTAssertNil(ClockMath.timestamp("253402300800"))
    }

    @MainActor func testOversizedBreakIntervalCannotOverflow() {
        let tile = Tile(Record(kind: .breaks))
        tile.options = ["eyes": String(Int.max), "stand": "30"]
        let clock = ClockTile(tile: tile)
        XCTAssertEqual(clock.int("eyes", 20), 20)
        XCTAssertEqual(clock.int("stand", 50), 30)
        XCTAssertEqual(tile.options["eyes"], String(Int.max))
    }

    func testPomodoroBoundariesAndLongRest() {
        func state(_ seconds: Double) -> ClockCycle {
            ClockCycle(elapsed: seconds, focusMinutes: 25, restMinutes: 5, longMinutes: 15)
        }
        XCTAssertEqual(state(1499).remaining, 1)
        XCTAssertFalse(state(1500).focus)
        XCTAssertEqual(state(1500).remaining, 300)
        XCTAssertEqual(state(1800).round, 1)
        XCTAssertEqual(state(6900).round, 3)
        XCTAssertEqual(state(6900).remaining, 900)
        XCTAssertEqual(state(7200).remaining, 600)
        XCTAssertEqual(state(7799).step, 7)
        XCTAssertEqual(state(7800).step, 8)
        XCTAssertEqual(state(7800 * 100 + 17).remaining, 1483)
    }

    func testARoundFillsOnlyWithItsOwnFocus() {
        func done(_ seconds: Double) -> [Double] {
            let cycle = ClockCycle(elapsed: seconds, focusMinutes: 25, restMinutes: 5, longMinutes: 15)
            return (0..<cycle.rounds).map(cycle.done)
        }
        XCTAssertEqual(done(0), [0, 0, 0, 0], "Nothing is done before the start")
        XCTAssertEqual(done(750), [0.5, 0, 0, 0])
        XCTAssertEqual(done(1500), [1, 0, 0, 0], "The break does not begin the round again")
        XCTAssertEqual(done(1799), [1, 0, 0, 0])
        XCTAssertEqual(done(1800), [1, 0, 0, 0])
        XCTAssertEqual(done(1800 + 375), [1, 0.25, 0, 0])
        XCTAssertEqual(done(6900), [1, 1, 1, 1])
        XCTAssertEqual(done(7800), [0, 0, 0, 0])
    }

    func testBreathRhythmsAndSkippedHold() {
        XCTAssertEqual(ClockBreath(elapsed: 4, rhythm: .box).phase, 1)
        XCTAssertEqual(ClockBreath(elapsed: 16, rhythm: .box).phase, 0)
        XCTAssertEqual(ClockBreath(elapsed: 11, rhythm: .relaxing).remaining, 8)
        XCTAssertEqual(ClockBreath(elapsed: 5, rhythm: .even).phase, 2)
        XCTAssertEqual(ClockBreath(elapsed: 7.5, rhythm: .even).volume, 0.5)
        XCTAssertEqual(ClockBreath(elapsed: 10, rhythm: .even).volume, 0)
    }

    func testALateTickNeverSkipsASecond() {
        // Started 5 ms after a whole second. Every other tick comes 10 ms later.
        let run = ClockRun(["elapsed": "0", "anchor": "1800000000.005"])
        var last: Int?, cues = 0
        for second in 1...601 {
            let elapsed = run.seconds(Date(timeIntervalSince1970: 1_800_000_000 + Double(second) + (second.isMultiple(of: 2) ? 0.002 : 0.012)))
            if elapsed != last, ClockBreakCue(previous: last, elapsed: elapsed, eyes: 60, stand: 120, active: true, soundEnabled: true, studyBreak: false) != nil { cues += 1 }
            last = elapsed
        }
        XCTAssertEqual(cues, 10)
    }

    func testBreathWordsAndRingTurnTogether() {
        for part in stride(from: 0.05, to: 1, by: 0.15) {
            let start = ClockMath.second(Date(timeIntervalSince1970: 1_800_000_000 + part))
            for second in 1...40 {
                // The words are drawn once a second, the ring all the time.
                let words = Date(timeIntervalSince1970: 1_800_000_000 + Double(second) + 0.004).timeIntervalSince(start)
                XCTAssertEqual(ClockBreath(elapsed: words, rhythm: .relaxing).phase, ClockBreath(elapsed: words + 0.9, rhythm: .relaxing).phase, "\(part) \(second)")
            }
        }
    }

    func testEveryQuickGlassCounts() {
        var options = ["day-2026-12-30": "4", "goal": "8"]
        for step in [1, 1, -1] { ClockWater.change(&options, "day-2026-12-31", by: step) }
        XCTAssertEqual(options["day-2026-12-31"], "1")
        // A new day starts at nothing and cannot take from the day before.
        ClockWater.change(&options, "day-2027-1-1", by: -1)
        XCTAssertEqual(options, ["day-2026-12-30": "4", "day-2026-12-31": "1", "day-2027-1-1": "0", "goal": "8"])
        options["day-2027-1-1"] = "?"
        ClockWater.change(&options, "day-2027-1-1", by: 1)
        XCTAssertEqual(options["day-2027-1-1"], "1")
    }

    func testCalendarAcrossDaylightChange() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        let noon = utc("2026-03-08T16:00:00Z")
        XCTAssertEqual(ClockMath.progress(.day, noon, calendar: cal), 11.0/23.0, accuracy: 0.00001)
        let keys = ClockMath.week(noon, calendar: cal).map { ClockMath.dayKey($0, calendar: cal) }
        XCTAssertEqual(keys, (2...8).map { "day-2026-3-\($0)" })
    }

    func testSolarDayAndElevation() throws {
        let sun = ClockSun(utc("2026-03-20T12:00:00Z"))
        let day = try XCTUnwrap(sun.interval(0, 0))
        XCTAssertEqual(day.duration / 3600, 12.11, accuracy: 0.05)
        XCTAssertGreaterThan(sun.elevation(0, 0), 85)
        XCTAssertLessThan(sun.elevation(0, 180), -85)
        let june = ClockSun(utc("2026-06-21T12:00:00Z"))
        XCTAssertNil(june.interval(89, 0))
        XCTAssertEqual(june.elevation(23.4, june.longitude), 90, accuracy: 0.3)
    }

    /// Without a sunrise the sun is up or down for the whole day, also in a
    /// place whose midnight is noon in Greenwich.
    func testPolarDaysAgreeWithTheHeightAtNoon() throws {
        let start = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-01-01T12:00:00Z"))
        for (lat, lon) in [(69.65, 18.96), (71.29, -156.79), (67.5, 180.0), (-67.0, -179.0)] {
            var days = 0
            for day in 0..<365 {
                let sky = ClockSun(start.addingTimeInterval(Double(day) * 86400))
                guard sky.interval(lat, lon) == nil else { continue }
                let height = 90 - abs(lat - sky.declination / ClockSun.degree)
                XCTAssertEqual(sky.staysUp(lat, lon), height > -0.833, "\(lat) \(lon) \(day)")
                days += 1
            }
            XCTAssertGreaterThan(days, 10)
        }
    }
    func testMoonLunationAndHorizon() throws {
        let start = utc("2026-12-18T00:00:00Z")
        let full = ClockMoon.next(0.5, after: start)
        XCTAssertEqual(full.timeIntervalSince(utc("2026-12-24T01:28:00Z")), 0, accuracy: 7200)
        XCTAssertEqual(ClockMoon(full).phase, 0.5, accuracy: 0.0001)
        let next = ClockMoon.next(0, after: full)
        XCTAssertTrue((12...17).contains(next.timeIntervalSince(full)/86400))
        let day = DateInterval(start: utc("2026-12-27T21:00:00Z"), duration: 86400)
        let result = ClockMoon.horizon(during: day, lat: 41, lon: 29)
        XCTAssertTrue(day.contains(try XCTUnwrap(result.rise)))
        XCTAssertTrue(day.contains(try XCTUnwrap(result.set)))
    }
}
