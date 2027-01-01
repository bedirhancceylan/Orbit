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
}
