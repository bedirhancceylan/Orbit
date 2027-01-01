import XCTest
@testable import Desk

final class CardLookTests: XCTestCase {
    private func light(_ hex: Int) -> Double {
        let parts = [hex >> 16, hex >> 8 & 255, hex & 255].map { Double($0) / 255 }.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
    }
    private func contrast(_ a: Int, _ b: Int) -> Double { (max(light(a), light(b)) + 0.05) / (min(light(a), light(b)) + 0.05) }

    func testEveryRoleOfTextIsReadable() {
        for ink in [CardLook.text, CardLook.quiet, CardLook.faint, CardLook.accent, CardLook.caution, CardLook.critical] {
            for ground in [CardLook.ground, CardLook.raised] { XCTAssertGreaterThan(contrast(ink, ground), 4.5) }
        }
        XCTAssertGreaterThan(contrast(CardLook.onAccent, CardLook.accent), 4.5)
    }

    func testAGroupArrivesAsAWave() {
        let waits = (0..<10).map { CardLook.wave($0, of: 10) }, gaps = zip(waits.dropFirst(), waits).map { $0 - $1 }
        XCTAssertEqual(waits.first, 0)
        XCTAssertEqual(waits.last ?? 0, 0.16, accuracy: 1e-9)
        XCTAssertTrue(zip(gaps.dropFirst(), gaps).allSatisfy { $0 < $1 } && gaps.allSatisfy { $0 > 0 })
        XCTAssertEqual(CardLook.wave(3, of: 1), 0)
        XCTAssertNil(CardLook.motion(.arrive, reduced: true))
        XCTAssertNil(CardLook.travel(reduced: true))
    }

    /// The network card once wrote 17.6 beside a 98,7 of another card.
    func testEveryCardWritesNumbersLikeThisMac() throws {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        for region in ["en_TR", "tr_TR", "en_US"] {
            OrbitLanguage.snapshot = OrbitFormat(choice: .system, languages: ["en"], region: Locale(identifier: region))
            let pair = NetworkRatePair(.init(end: 1, span: 1, down: 0.1408, up: 0.1768), bits: false)
            XCTAssertEqual(pair.down.number, OrbitFormat.current.number(17.6, digits: 1), region)
        }
    }
}
