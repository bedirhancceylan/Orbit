import SwiftUI
import XCTest
@testable import Desk

/// What a card says while it has nothing to show.
final class EmptyStateTests: XCTestCase {
    func testOnlyAnEmptyCalendarAsksForAnEvent() {
        let now = CampusClock.date(2026, 12, 28, 14, 0)
        func message(_ state: InkState) -> String? {
            guard case .empty(.upcoming, let message, _) = state else { return nil }
            return message
        }
        let agenda = CampusAgenda(saved: [], calendarID: "test")
        // The second line takes the place of the words that ask for an event.
        XCTAssertEqual(message(agenda.ink(at: now, live: [], permitted: true, index: 0, bad: true))?.split(separator: "\n").count, 2)
        XCTAssertEqual(message(agenda.ink(at: now, live: [], permitted: true, index: 0, partial: true))?.split(separator: "\n").count, 2)
        XCTAssertEqual(message(CampusAgenda().ink(at: now, live: [], permitted: false, index: 0))?.split(separator: "\n").count, 1)
    }

    /// A long text gives way to one short word of waiting. The picture above it must not move for that.
    @MainActor func testAToolCardKeepsItsPlacesWhileItLoads() throws {
        let long = "It says what the card does. It says what it sends and to whom. It says how often that happens and how to end it again."
        func top(_ busy: Bool) throws -> CGFloat {
            let intro = WorkIntro(art: .symbol("eurosign", .white), title: "Rates", text: long, primary: ("Connect", nil, {}), busy: busy)
            return try CardMotionTests.ink(intro.background(InkColor.hex(CardLook.ground)), CGSize(width: 288, height: 288)).minY
        }
        XCTAssertEqual(try top(true), try top(false), accuracy: 0.5)
    }
}
