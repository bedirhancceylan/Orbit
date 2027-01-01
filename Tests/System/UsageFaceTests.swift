import XCTest
@testable import Desk

final class UsageFaceTests: XCTestCase {
    /// A card that stands still says so beside its number, also while the Mac is idle.
    @MainActor func testTheNumberSaysWhetherItGoesOn() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        func states() -> [String] {
            [(true, false), (true, true), (false, false), (false, true)].map { SensorUsageFace.state(tracking: $0.0, idle: $0.1) }
        }
        OrbitLanguage.english = false
        XCTAssertEqual(states(), ["bugün", "bugün, şu an boşta", "takip kapalı", "takip kapalı"])
        OrbitLanguage.english = true
        XCTAssertEqual(states(), ["today", "today, idle now", "tracking off", "tracking off"])
    }
}
