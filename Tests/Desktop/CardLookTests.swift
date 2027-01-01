import XCTest
@testable import Desk

final class CardLookTests: XCTestCase {
    private func light(_ hex: Int) -> Double {
        func linear(_ shift: Int) -> Double {
            let part = Double(hex >> shift & 255) / 255
            return part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4)
        }
        let red: Double = linear(16) * 0.2126, green: Double = linear(8) * 0.7152, blue: Double = linear(0) * 0.0722
        return red + green + blue
    }
    private func contrast(_ a: Int, _ b: Int) -> Double {
        let first = light(a) + 0.05, second = light(b) + 0.05
        return max(first, second) / min(first, second)
    }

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
