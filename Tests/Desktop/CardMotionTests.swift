import SwiftUI
import XCTest
@testable import Desk

/// Where the ink of a card begins, and where its motions lead.
final class CardMotionTests: XCTestCase {
    /// The edges of everything on a card that differs from its ground, in points.
    @MainActor static func ink<V: View>(_ card: V, _ size: CGSize = WidgetSize.wide.size, ground: Int = CardLook.ground) throws -> CGRect {
        let image = try CardSheetTests.image(card, size, scale: 2, settle: 0.1)
        var left = image.pixelsWide, right = -1, top = image.pixelsHigh, bottom = -1
        for y in 0..<image.pixelsHigh {
            for x in 0..<image.pixelsWide {
                guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let parts = zip([color.redComponent, color.greenComponent, color.blueComponent], [ground >> 16, ground >> 8 & 255, ground & 255])
                guard parts.contains(where: { abs($0 * 255 - CGFloat($1)) > 14 }) else { continue }
                (left, right, top, bottom) = (min(left, x), max(right, x), min(top, y), max(bottom, y))
            }
        }
        return CGRect(x: CGFloat(left) / 2, y: CGFloat(top) / 2, width: CGFloat(right - left + 1) / 2, height: CGFloat(bottom - top + 1) / 2)
    }
    @MainActor static func check(_ ink: CGRect, _ name: String, _ size: CGSize = WidgetSize.wide.size, file: StaticString = #filePath, line: UInt = #line) {
        // The distance counts from the capitals and the line they stand on. In Turkish the dot of an İ and the tail of a
        // decimal comma stand out of both, so the English card proves the exact distance.
        let inset = CardLook.inset, out: CGFloat = OrbitLanguage.english ? 2 : 4
        for (side, distance, near) in [("left", ink.minX, 2), ("right", size.width - ink.maxX, 2), ("top", ink.minY, out), ("bottom", size.height - ink.maxY, out)] {
            XCTAssertTrue(distance >= inset - near && distance <= inset + 2, "\(name) \(side): \(distance)", file: file, line: line)
        }
    }

    func testAnArrivalIsOneWaveWithTheLeadFirst() {
        XCTAssertLessThanOrEqual(CardArrival.length, 0.45)
        for run in stride(from: 0.0, through: 1, by: 0.05) {
            let parts = (0..<20).map { CardArrival.share(run, $0, of: 20) }
            XCTAssertEqual(parts, parts.sorted(by: >), "Nobody overtakes the part before")
            XCTAssertTrue(parts.allSatisfy { (0...1).contains($0) })
            XCTAssertEqual(CardArrival.share(run), parts[0], accuracy: 1e-9)
        }
        XCTAssertEqual((0..<20).map { CardArrival.share(0, $0, of: 20) }, .init(repeating: 0, count: 20))
        XCTAssertEqual((0..<20).map { CardArrival.share(1, $0, of: 20) }, .init(repeating: 1, count: 20))
        XCTAssertLessThan(CardArrival.share(0.5, 19, of: 20), CardArrival.share(0.5) - 0.1)
    }

    /// The readings of a covered card go away. What comes back after that stands still.
    @MainActor func testACardArrivesOnlyOnce() {
        let card = ArrivalMemory()
        XCTAssertFalse(card.over(at: 50), "Nothing has arrived yet, however long it takes")
        XCTAssertTrue(card.joins(at: 100))
        XCTAssertTrue(card.joins(at: 100.01), "A second part of the same card arrives with the first one")
        XCTAssertFalse(card.over(at: 100.2))
        XCTAssertTrue(card.over(at: 101))
        XCTAssertFalse(card.joins(at: 160), "The cover went away")
        XCTAssertTrue(ArrivalMemory().joins(at: 160), "Another card has its own")
    }

    @MainActor func testDigitsRollTowardsTheNewValue() {
        let way = CardNumber.Way()
        XCTAssertFalse(way.falls(40))
        XCTAssertFalse(way.falls(41))
        XCTAssertTrue(way.falls(39))
        XCTAssertTrue(way.falls(39), "The same value again changes nothing")
        XCTAssertFalse(way.falls(52))
    }

    // MARK: Battery

    private func power(_ level: Double?, charging: Bool = false, plugged: Bool = false) -> SystemReadings.Power {
        var power = SystemReadings.Power()
        power.level = level
        power.charging = charging
        power.plugged = plugged || charging
        power.onBattery = !power.plugged
        power.hasBattery = level != nil
        return power
    }

    func testTheBatteryIsMintUntilItsWordsWarn() {
        func tint(_ level: Double, charging: Bool = false) -> Int { BatteryFace.tint(power(level, charging: charging).mood) }
        XCTAssertEqual([1, 0.74, 0.21].map { tint($0) }, .init(repeating: CardLook.accent, count: 3))
        XCTAssertEqual([0.2, 0.15, 0.11].map { tint($0) }, .init(repeating: CardLook.caution, count: 3))
        XCTAssertEqual([0.1, 0.04, 0].map { tint($0) }, .init(repeating: CardLook.critical, count: 3))
        XCTAssertEqual(tint(0.04, charging: true), CardLook.accent, "The adapter is the answer to the warning")
        XCTAssertTrue(BatteryFace.full(1))
        XCTAssertFalse(BatteryFace.full(0.995) || BatteryFace.full(nil))
    }

    @MainActor func testChargedCellsFillOneAfterTheOther() {
        let room = CGRect(x: 0, y: 0, width: 280, height: 44)
        func end(_ level: Double, _ run: Double = 1) -> CGFloat { BatteryCells.Row(level: level, run: run).path(in: room).boundingRect.maxX }
        XCTAssertEqual(end(1), 280, accuracy: 0.01)
        XCTAssertEqual(end(0.5), BatteryCells.box(9, in: room.size).maxX, accuracy: 0.01)
        XCTAssertTrue(BatteryCells.Row(level: 0).path(in: room).isEmpty)
        XCTAssertTrue(BatteryCells.Row(level: 1, run: 0).path(in: room).isEmpty)
        XCTAssertLessThan(end(1, 0.3), end(1, 0.6))
        // A spring may shoot over its goal. The cells never leave the card.
        XCTAssertEqual(end(1.04), 280, accuracy: 0.01)
    }

    // MARK: Temperature

    /// A tool as it lies on its card, with the distance that the card keeps around it.
    @MainActor private func tool(_ kind: Kind, _ data: MeterReadings, heat: String = "") -> some View {
        SensorTool(kind: kind, data: data, heat: .constant(heat), refresh: {}).padding(WidgetSize.inset).background(InkColor.hex(CardLook.ground))
    }
    @MainActor func testTheTemperatureKeepsItsDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            for source in ["battery", "cpu", "gpu"] { Self.check(try Self.ink(tool(.temperature, SystemPreview.sample, heat: source)), "temperature \(source) \(english)") }
            var hot = SystemPreview.sample
            hot.heat?.cpu = .init(value: 103.4, warmest: 108, count: 12)
            Self.check(try Self.ink(tool(.temperature, hot, heat: "cpu")), "three digits \(english)")
        }
    }

    // MARK: Network

    @MainActor func testTheNetworkKeepsItsDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            for style in [NetworkTrafficStyle.ink, .bytes] {
                let face = NetworkTrafficFace(frame: .example, style: style).background(InkColor.hex(CardLook.ground)).environment(\.colorScheme, .dark)
                Self.check(try Self.ink(face), "network \(style) \(english)")
            }
        }
    }

    // MARK: Processor

    func testOnlyACoreWithoutRoomIsAmber() {
        XCTAssertTrue(SensorCores.busy(0.91) && SensorCores.busy(1))
        XCTAssertFalse(SensorCores.busy(0.9) || SensorCores.busy(0))
    }
    @MainActor func testTheProcessorKeepsItsDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            for held in [nil, SystemPreview.sample] {
                Self.check(try Self.ink(ProcessorCard(data: SystemPreview.sample, held: held).environment(\.colorScheme, .dark)), "processor \(english) \(held != nil)")
            }
        }
    }

    @MainActor func testTheBatteryKeepsItsDistanceToTheEdge() throws {
        for english in [false, true] {
            let previous = OrbitLanguage.snapshot
            defer { OrbitLanguage.snapshot = previous }
            OrbitLanguage.english = english
            for level in [0.03, 0.5, 1] {
                Self.check(try Self.ink(SensorBattery(source: power(level), ink: true).environment(\.colorScheme, .dark)), "battery \(level)")
            }
        }
    }
}
