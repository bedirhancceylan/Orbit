import SwiftUI
import XCTest
@testable import Desk

@MainActor final class CardSwitchTests: XCTestCase {
    /// No name moves when another side is chosen, and the light never leaves its frame.
    func testEverySideHasTheSameWidth() {
        for count in 1...4 {
            let side = CardSwitch.side(288, of: count)
            XCTAssertEqual(side * CGFloat(count), 284, accuracy: 0.001)
        }
        XCTAssertEqual(CardSwitch.side(0, of: 3), 0)
        XCTAssertEqual(CardSwitch.side(120, of: 0), 116)
    }

    /// The plate of the segments does the work of the old light, and it lies under the chosen name.
    func testThePlateLiesUnderTheChosenName() throws {
        let size = CGSize(width: 184, height: CardSwitch.height), side = CardSwitch.side(size.width, of: 3)
        for chosen in 0..<3 {
            let view = CardSwitch(names: ["A", "B", "C"], chosen: .constant(chosen)).background(InkColor.hex(CardLook.ground))
            let picture = try CardSheetTests.image(view, size)
            for place in 0..<3 {
                // Beside the letter, where only the plate or the ground of the switch is seen.
                let x = Int(2 + side * (CGFloat(place) + 0.5)) - 20
                let pixel = try XCTUnwrap(picture.colorAt(x: x, y: 12)?.usingColorSpace(.deviceRGB))
                XCTAssertEqual(pixel.brightnessComponent > 0.157, place == chosen, "\(chosen) at \(place)")
            }
        }
    }

    /// The square processor card writes in the points of the card, like its neighbours with a switch.
    func testCardsWithASwitchAreDrawnInTheirOwnPoints() {
        for panel in [PanelID.weather, .air, .activity, .limits, .network, .system, .cpu, .batteries] { XCTAssertEqual(panel.room, panel.size, panel.name) }
    }
}
