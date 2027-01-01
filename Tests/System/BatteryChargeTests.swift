import SwiftUI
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

    /// The colour of a battery follows its words, and the adapter is the answer to all of them.
    func testTheColourFollowsTheWords() {
        for light in [false, true] {
            let palette = SystemPalette(light ? .light : .dark)
            func colour(_ level: Double?, powered: Bool = false) -> Color { palette.charge(.of(level, powered: powered)) }
            XCTAssertEqual([1, 0.5, 0.21].map { colour($0) }, .init(repeating: palette.mint, count: 3))
            XCTAssertEqual([0.2, 0.11].map { colour($0) }, .init(repeating: palette.warm, count: 2))
            XCTAssertEqual([0.1, 0.04].map { colour($0) }, .init(repeating: palette.critical, count: 2))
            XCTAssertEqual([0.01, 0.1, 0.3].map { colour($0, powered: true) }, .init(repeating: palette.mint, count: 3))
            XCTAssertEqual(colour(nil), palette.mint)
        }
    }

    /// Words keep a contrast of 4.5 to 1 on the dark and on the light card.
    func testWordsStayReadableAtEveryLevel() {
        func light(_ colour: Color) -> Double {
            let parts = colour.resolve(in: EnvironmentValues())
            return 0.2126 * Double(parts.linearRed) + 0.7152 * Double(parts.linearGreen) + 0.0722 * Double(parts.linearBlue)
        }
        for palette in [SystemPalette(.dark), SystemPalette(.light)] {
            let ground = light(palette.background)
            for (name, word) in [("calm", palette.mint), ("low", palette.warm), ("urgent", palette.critical), ("quiet", palette.sub), ("faint", palette.faint)] {
                let colour = light(word), contrast = (max(colour, ground) + 0.05) / (min(colour, ground) + 0.05)
                XCTAssertGreaterThan(contrast, 4.5, name + (palette.light ? " light" : " dark"))
            }
        }
    }
}
