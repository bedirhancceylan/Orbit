import XCTest
@testable import Desk

final class CoreWordsTests: XCTestCase {
    /// The bars are cores at one moment, and only a running card may call it now.
    func testTheBarsSayWhatTheyAreInBothLanguages() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        OrbitLanguage.english = false
        XCTAssertEqual(CoreWords.caption(held: false), "Çekirdekler · şu an")
        XCTAssertEqual(CoreWords.caption(held: true), "Çekirdekler")
        OrbitLanguage.english = true
        XCTAssertEqual(CoreWords.caption(held: false), "Cores · now")
        XCTAssertEqual(CoreWords.caption(held: true), "Cores")
    }
}
