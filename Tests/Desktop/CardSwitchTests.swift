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

    /// The square processor card writes in the points of the card, like its neighbours with a switch.
    func testCardsWithASwitchAreDrawnInTheirOwnPoints() {
        for panel in [PanelID.weather, .air, .activity, .limits, .network, .system, .cpu, .batteries] { XCTAssertEqual(panel.room, panel.size, panel.name) }
    }
}
