import XCTest
@testable import Desk

final class BatteryChargeTests: XCTestCase {
    func testWarningsFollowTheNumberOnTheCard() {
        for (level, mood) in [(1.0, BatteryMood.calm), (0.5, .calm), (0.21, .calm), (0.204, .low), (0.2, .low), (0.11, .low), (0.106, .low),
                              (0.104, .urgent), (0.1, .urgent), (0.07, .urgent), (0.05, .urgent), (0.045, .urgent), (0.044, .closing), (0.01, .closing), (0, .closing)] {
            XCTAssertEqual(BatteryMood.of(level, powered: false), mood, "\(level)")
            XCTAssertEqual(BatteryMood.of(level, powered: true), .calm)
        }
        XCTAssertEqual(BatteryMood.of(nil, powered: false), .calm)
        XCTAssertEqual(BatteryMood.of(.nan, powered: false), .calm)
        XCTAssertNil(BatteryMood.low.call)
        XCTAssertNotNil(BatteryMood.urgent.call)
        XCTAssertNotEqual(BatteryMood.closing.call, BatteryMood.urgent.call)
    }

    func testTheColourGoesFromGreenThroughYellowToRedWithoutAJump() {
        func hue(_ level: Double) -> ChargeTint.RGB { ChargeTint(level: level, power: 0).bottom }
        XCTAssertGreaterThan(hue(0.8).green, hue(0.8).red)
        XCTAssertGreaterThan(hue(0.24).red, 0.85)
        XCTAssertGreaterThan(hue(0.24).green, 0.6)
        XCTAssertGreaterThan(hue(0.08).red, 0.8)
        XCTAssertLessThan(hue(0.08).green, 0.3)
        // The battery of the first report, 16%, is no longer green.
        XCTAssertGreaterThan(hue(0.16).red, hue(0.16).green * 1.4)
        var last = ChargeTint(level: 1, power: 0)
        for percent in stride(from: 99, through: 0, by: -1) {
            let next = ChargeTint(level: Double(percent) / 100, power: 0)
            for (a, b) in [(last.top, next.top), (last.bottom, next.bottom), (last.line, next.line)] {
                XCTAssertLessThan(max(abs(a.red - b.red), abs(a.green - b.green), abs(a.blue - b.blue)), 0.13, "\(percent)")
            }
            last = next
        }
    }

    func testTheAdapterBringsGreenBackAtOnce() {
        for level in [0.01, 0.1, 0.3, 0.9] { XCTAssertEqual(ChargeTint(level: level, power: 1), ChargeTint(level: 1, power: 0)) }
        let half = ChargeTint(level: 0.03, power: 0.5)
        XCTAssertNotEqual(half, ChargeTint(level: 0.03, power: 0))
        XCTAssertNotEqual(half, ChargeTint(level: 0.03, power: 1))
        XCTAssertEqual(ChargeTint(level: .nan, power: 0), ChargeTint(level: 1, power: 0))
    }

    /// Words keep a contrast of 4.5 to 1 on the dark and on the light card.
    func testWordsStayReadableAtEveryLevel() {
        func contrast(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
        let dark = ChargeTint.RGB(0x090B10).luminance, light = ChargeTint.RGB(0xF8F9FC).luminance
        for percent in 0...100 {
            let level = Double(percent) / 100
            XCTAssertGreaterThan(contrast(ChargeTint(level: level, power: 0).line.luminance, dark), 4.5, "\(percent) dark")
            XCTAssertGreaterThan(contrast(ChargeTint(level: level, power: 0, light: true).line.luminance, light), 4.5, "\(percent) light")
        }
        XCTAssertGreaterThan(contrast(ChargeTint.RGB(0xC9281E).luminance, 1), 4.5)
    }
}
