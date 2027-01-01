import Engine
import XCTest
@testable import Desk

final class SceneCardTests: XCTestCase {
    private let gmt = TimeZone(identifier: "GMT")!
    private func each(_ run: (Bool) throws -> Void) rethrows {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            try run(english)
        }
    }

    // MARK: Hourglass

    func testStillSandFollowsTheTimerInSteps() {
        XCTAssertEqual(IslandSand.level(0.5, still: false), 0.5)
        XCTAssertEqual(IslandSand.level(1, still: true), 1)
        XCTAssertEqual(IslandSand.level(0, still: true), 0)
        XCTAssertEqual(IslandSand.level(0.96, still: true), 1)
        XCTAssertEqual(IslandSand.level(0.95, still: true), 0.95, accuracy: 0.0001)
        XCTAssertEqual(IslandSand.level(0.001, still: true), 0.05, accuracy: 0.0001, "The glass is not empty before the end")
        XCTAssertEqual(IslandSand.level(.nan, still: true), 0)
        XCTAssertEqual(IslandSand.level(4, still: false), 1)
    }

    func testStillSandReturnsAfterAResetAndEndsEmpty() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var timer = Countdown(minutes: 5)
        XCTAssertEqual(IslandSand.level(timer.fraction(at: start), still: true), 1)
        timer.toggle(at: start)
        XCTAssertEqual(IslandSand.level(timer.fraction(at: start + 150), still: true), 0.5, accuracy: 0.0001)
        XCTAssertEqual(IslandSand.level(timer.fraction(at: start + 300), still: true), 0)
        timer.reset()
        XCTAssertEqual(IslandSand.level(timer.fraction(at: start + 300), still: true), 1)
    }

    func testNoteSaysWhatTheTimeMeans() {
        // 14:30 on a day in GMT.
        let now = Date(timeIntervalSince1970: 1_799_937_000)
        let turkish = OrbitFormat(choice: .turkish, languages: ["tr-TR"], region: Locale(identifier: "tr_TR"))
        let english = OrbitFormat(choice: .english, languages: ["en-US"], region: Locale(identifier: "en_US"))
        func note(_ timer: Countdown, _ format: OrbitFormat) -> String { HourglassNote.text(timer, now: now, format: format, zone: gmt) }
        var timer = Countdown(minutes: 5)
        XCTAssertEqual(note(timer, turkish), "Süre")
        XCTAssertEqual(note(timer, english), "Duration")
        timer.toggle(at: now)
        XCTAssertEqual(note(timer, turkish), "14:35’te biter")
        XCTAssertEqual(note(timer, english), "Ends 2:35 PM")
        timer.toggle(at: now + 60)
        XCTAssertEqual(note(timer, turkish), "Duraklatıldı")
        XCTAssertEqual(note(timer, english), "Paused")
        var long = Countdown()
        long.configure(seconds: 86_400)
        long.toggle(at: now)
        XCTAssertEqual(note(long, turkish), "Yarın 14:30’da biter")
        XCTAssertEqual(note(long, english), "Ends tomorrow 2:30 PM")
    }

    func testTurningGoesOnThroughTheBack() {
        XCTAssertEqual(SceneTurn.turned(0, by: 1), .pi / 12, accuracy: 0.0001)
        XCTAssertEqual(SceneTurn.turned(.pi, by: 1), -.pi + .pi / 12, accuracy: 0.0001)
        XCTAssertEqual(SceneTurn.turned(-.pi, by: -1), .pi - .pi / 12, accuracy: 0.0001)
    }

    // MARK: Laptop

    func testPowerInWords() {
        each { english in
            var power = SystemReadings.Power()
            power.hasBattery = true
            power.level = 0.74
            power.charging = true
            power.plugged = true
            power.minutes = 48
            var shown = MacPower(power)
            XCTAssertEqual(shown, .example)
            XCTAssertEqual(shown.tone, .good)
            XCTAssertEqual(shown.state, english ? "Charging" : "Şarj oluyor")
            XCTAssertTrue(shown.detail.contains("48"))
            XCTAssertEqual(shown.spoken, english ? "Battery 74 percent, charging, 48 minutes until full" : "Pil yüzde 74, şarj oluyor, dolmasına 48 dakika")

            power.minutes = nil
            XCTAssertEqual(MacPower(power).detail, "", "An unknown time is not written as zero")

            power.charging = false
            power.adapterWatts = 70
            shown = MacPower(power)
            XCTAssertEqual(shown.state, english ? "On power adapter" : "Adaptöre bağlı")
            XCTAssertEqual(shown.detail, english ? "70 W adapter" : "70 W adaptör")
            power.level = 1
            XCTAssertEqual(MacPower(power).state, english ? "Fully charged" : "Tam dolu")

            power.plugged = false
            power.adapterWatts = nil
            power.onBattery = true
            power.level = 0.6
            power.minutes = 250
            shown = MacPower(power)
            XCTAssertEqual(shown.tone, .plain)
            XCTAssertEqual(shown.state, english ? "On battery" : "Pilde")
            XCTAssertFalse(shown.detail.isEmpty)
            power.level = 0.12
            shown = MacPower(power)
            XCTAssertEqual(shown.tone, .low)
            XCTAssertEqual(shown.state, english ? "Low battery" : "Düşük pil")
        }
    }

    func testTheTemperatureKnowsItsWay() {
        XCTAssertEqual(["21,4°", "21.4°", "-3°", "−3°", "0°"].map(CottageCard.number), [21.4, 21.4, -3, -3, 0])
    }

    func testTheBatterySignFollowsTheCharge() {
        XCTAssertEqual([1, 0.74, 0.5, 0.12, 0].map(MacPower.symbol), ["battery.100percent", "battery.75percent", "battery.50percent", "battery.25percent", "battery.25percent"])
    }

    func testLidTogglesBetweenOpenAndClosed() {
        XCTAssertTrue(MacLid.isOpen(MacLid.open))
        XCTAssertFalse(MacLid.isOpen(MacLid.closed))
        XCTAssertEqual(MacLid.toggled(MacLid.open), MacLid.closed)
        XCTAssertEqual(MacLid.toggled(1.2), MacLid.open)
        XCTAssertTrue(MacLid.range.contains(MacLid.open) && MacLid.range.contains(MacLid.closed))
    }

    // MARK: Cottage

    func testWeatherCodes() {
        each { english in
            let expected: [(Int, CottageSky, String?, String?)] = [
                (0, .clear, "Açık", "Clear sky"), (1, .partly, "Parçalı bulutlu", "Partly cloudy"), (3, .overcast, "Kapalı", "Overcast"),
                (45, .overcast, "Sis", "Fog"), (61, .heavy, "Yağmur", "Rain"), (75, .heavy, "Kar", "Snow"),
                (95, .heavy, "Gök gürültülü", "Thunderstorms"), (42, .overcast, nil, nil)
            ]
            for (code, sky, turkish, name) in expected {
                XCTAssertEqual(CottageSky(code: code), sky, "\(code)")
                XCTAssertEqual(CottageSky.condition(code), english ? name : turkish, "\(code)")
            }
            XCTAssertEqual(CottageSky(code: nil), .clear)
            XCTAssertNil(CottageSky.condition(nil))
        }
    }

    func testCottageOffersOneStepAtATime() {
        each { english in
            var model = CottageModel(night: true)
            XCTAssertEqual(model.value, english ? "Night" : "Gece")
            XCTAssertEqual(model.action, .choose)
            model.city = "Oslo"
            XCTAssertEqual(model.action, .connect)
            XCTAssertEqual(model.line, "Oslo")
            guard case .note(let sent) = model.foot else { return XCTFail("The card says what it sends") }
            XCTAssertTrue(sent.contains("Open-Meteo"))
            model.issue = "–"
            XCTAssertEqual(model.action, .retry)
            guard case .problem = model.foot else { return XCTFail("The reason stands on the card") }
            model.busy = true
            XCTAssertEqual(model.action, .waiting)
            model.busy = false
            model.degrees = "4°"
            model.code = 3
            XCTAssertEqual(model.value, "4°", "A failed refresh keeps the reading")
            XCTAssertEqual(model.line, (english ? "Overcast" : "Kapalı") + " · Oslo")
            XCTAssertEqual(model.action, .refresh)
            guard case .age = model.foot else { return XCTFail("The age stands below the reading") }
            XCTAssertEqual(model.spoken, english ? "Cottage, night, overcast" : "Kır evi, gece, kapalı")
        }
    }

    /// The sun stands beside the island. Nothing that turns may reach it.
    func testTheSkyStaysClearOfTheTurningCottage() {
        let view = IslandCamera.of(.landscape), tilt = atan((view.height - view.target) / 10)
        /// Where a point appears, in units of the scene.
        func screen(_ x: Double, _ y: Double, _ z: Double) -> (Double, Double) { (x, (y - view.target) * cos(tilt) - z * sin(tilt)) }
        let spot = CottageSky.ball, ball = screen(Double(spot.x), Double(spot.y), Double(spot.z))
        XCTAssertLessThan(ball.1 + Double(CottageSky.radius), view.scale, "The sun stays in the picture")
        // Tops of the roof, the chimney and the four trees.
        let tops = [(0.17, 2.31, -0.58), (0.60, 2.37, -0.82), (0.92, 2.37, -0.82), (-1.46, 1.82, 0.35), (-1.37, 1.82, -0.8), (1.65, 1.82, 0.05), (-0.88, 1.82, 1.1)]
        for step in 0..<72 {
            let turn = Double(step) * .pi / 36
            for top in tops {
                let x = top.0 * cos(turn) + top.2 * sin(turn), z = -top.0 * sin(turn) + top.2 * cos(turn)
                let point = screen(x, top.1, z)
                XCTAssertGreaterThan(hypot(point.0 - ball.0, point.1 - ball.1), Double(CottageSky.radius), "\(top) at \(step * 5) degrees")
            }
        }
    }
}
