import SwiftUI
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
    private func value(_ color: NSColor?) -> Int {
        guard let ink = color?.usingColorSpace(.sRGB) else { return -1 }
        func part(_ share: CGFloat) -> Int { Int((min(1, max(0, share)) * 255).rounded()) }
        return part(ink.redComponent) << 16 | part(ink.greenComponent) << 8 | part(ink.blueComponent)
    }

    func testEveryRoleOfTextIsReadable() {
        for ink in [CardLook.text, CardLook.quiet, CardLook.faint, CardLook.accent, CardLook.caution, CardLook.critical] {
            for ground in [CardLook.ground, CardLook.raised] { XCTAssertGreaterThan(contrast(ink, ground), 4.5) }
        }
        XCTAssertGreaterThan(contrast(CardLook.onAccent, CardLook.accent), 4.5)
    }

    /// The light finish has the same roles, and a word on a plate stays as readable as one on the card.
    func testEveryRoleOfTextIsReadableInBothFinishes() {
        typealias Light = CardLook.Light
        let finishes = [
            (name: "dark", words: [CardLook.text, CardLook.quiet, CardLook.faint, CardLook.accent, CardLook.caution, CardLook.critical],
             grounds: [CardLook.ground, CardLook.raised, CardLook.track], active: CardLook.active, on: CardLook.onAccent),
            (name: "light", words: [Light.text, Light.quiet, Light.faint, Light.accent, Light.caution, Light.critical],
             grounds: [Light.ground, Light.raised, Light.track], active: Light.active, on: Light.onAccent)
        ]
        for finish in finishes {
            for word in finish.words {
                for ground in finish.grounds {
                    XCTAssertGreaterThan(contrast(word, ground), 4.5, "\(finish.name) \(String(word, radix: 16)) on \(String(ground, radix: 16))")
                }
            }
            // A plate has no edge, only its tone. It stands out on a light card as much as on a dark one.
            XCTAssertGreaterThan(contrast(finish.grounds[1], finish.grounds[0]), 1.12, finish.name)
            XCTAssertGreaterThan(contrast(finish.active, finish.grounds[0]), 1.36, finish.name)
            // The plate under the pointer and the one of a choice.
            for word in finish.words.prefix(2) { XCTAssertGreaterThan(contrast(word, finish.active), 4.5, finish.name) }
            // The word on the main action, on a caution and on a failure.
            for plate in finish.words.suffix(3) { XCTAssertGreaterThan(contrast(finish.on, plate), 4.5, finish.name) }
        }
    }

    /// Two palettes draw the cards that can be light. Both take the values from the one list.
    @MainActor func testBothPalettesShareTheLightValues() {
        typealias Light = CardLook.Light
        func hex(_ color: Color, _ light: Bool) -> Int {
            var ink: NSColor?
            NSAppearance(named: light ? .aqua : .darkAqua)?.performAsCurrentDrawingAppearance { ink = NSColor(color).usingColorSpace(.sRGB) }
            return value(ink)
        }
        for light in [false, true] {
            let p = SystemPalette(light ? .light : .dark)
            let pairs: [(Color, Color, Int)] = [
                (ClockInk.white, p.text, light ? Light.text : CardLook.text), (ClockInk.gray, p.sub, light ? Light.quiet : CardLook.quiet),
                (ClockInk.faint, p.faint, light ? Light.faint : CardLook.faint), (ClockInk.mint, p.mint, light ? Light.accent : CardLook.accent),
                (ClockInk.gold, p.warm, light ? Light.caution : CardLook.caution), (ClockInk.ember, p.critical, light ? Light.critical : CardLook.critical),
                (ClockInk.track, p.line, light ? Light.active : CardLook.active)
            ]
            for (clock, system, wanted) in pairs {
                XCTAssertEqual(hex(clock, light), wanted, "\(light) \(String(wanted, radix: 16))")
                XCTAssertEqual(hex(system, light), wanted, "\(light) \(String(wanted, radix: 16))")
            }
            // A neutral measure and a line also write their names.
            for ink in [p.lilac, p.trace] { XCTAssertGreaterThan(contrast(hex(ink, light), light ? Light.ground : CardLook.ground), 4.5) }
        }
    }

    /// With more contrast a card gets an edge. It is seen on the card and on a desktop of the same tone.
    func testTheEdgeForMoreContrastIsSeen() {
        XCTAssertGreaterThan(contrast(CardEdge.ink(light: false), CardLook.ground), 4.5)
        XCTAssertGreaterThan(contrast(CardEdge.ink(light: false), 0x000000), 4.5)
        XCTAssertGreaterThan(contrast(CardEdge.ink(light: true), CardLook.Light.ground), 4.5)
        XCTAssertGreaterThan(contrast(CardEdge.ink(light: true), 0xFFFFFF), 4.5)
    }

    /// Glass lets a part of the desktop through. The worst one for off white words is plain white.
    func testWordsStayReadableOnGlassAboveAWhiteDesktop() {
        for stop in DesktopTint.glass + DesktopTint.frost {
            let parts = [16, 8, 0].map { Int((Double(stop.ink >> $0 & 255) * stop.cover + 255 * (1 - stop.cover)).rounded()) }
            let ground = parts[0] << 16 | parts[1] << 8 | parts[2]
            for word in [CardLook.text, CardLook.quiet, CardLook.accent, CardLook.caution, CardLook.critical] {
                XCTAssertGreaterThan(contrast(word, ground), 4.5, "\(String(word, radix: 16)) on \(String(ground, radix: 16))")
            }
        }
    }

    /// The colour of a provider is a bar on the card and a plate under a word.
    func testEveryProviderIsSeenInBothFinishes() {
        for provider in LimitProvider.allCases {
            let tint = provider.tints
            XCTAssertGreaterThan(contrast(tint.dark, CardLook.ground), 4.5, provider.name)
            XCTAssertGreaterThan(contrast(tint.light, CardLook.Light.ground), 4.5, provider.name)
            XCTAssertGreaterThan(contrast(tint.light, CardLook.Light.onAccent), 4.5, provider.name)
        }
    }

    /// The line of the mark was off white on every card. On a light one it was not there.
    @MainActor func testTheLineOfNowIsSeenInBothFinishes() throws {
        for light in [false, true] {
            let ground = light ? CardLook.Light.ground : CardLook.ground
            let mark = NowMark(value: nil, line: ClockInk.white).frame(height: 20).background(Color.rgb(ground))
            let picture = try CardSheetTests.image(mark.environment(\.colorScheme, light ? .light : .dark), .init(width: 8, height: 20), scale: 2)
            let line = (0..<picture.pixelsWide).map { contrast(value(picture.colorAt(x: $0, y: picture.pixelsHigh / 2)), ground) }.max() ?? 0
            XCTAssertGreaterThan(line, 1.8, light ? "light" : "dark")
        }
    }

    /// The three dots had a white plate on the black card of two cities when the Mac itself was light.
    @MainActor func testTheMenuOfABlackCardStaysDarkOnALightMac() throws {
        let card = InkOverlapFace.sample(active: false).environment(\.colorScheme, .light)
        let picture = try CardSheetTests.image(card, .init(width: 320, height: 168))
        // On the plate, left of the dots.
        XCTAssertLessThan(light(value(picture.colorAt(x: 283, y: 141))), 0.1)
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
