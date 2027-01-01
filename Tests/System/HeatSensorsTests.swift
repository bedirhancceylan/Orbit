import XCTest
@testable import Desk

/// Answers like the hardware controller of a Mac, from a table.
private final class FakeController: HeatPort {
    var keys: [(name: String, type: String, bytes: [UInt8])]
    var alive = true
    private(set) var commands: Set<UInt8> = []

    init(_ keys: [(String, String, [UInt8])]) {
        self.keys = [("#KEY", "ui32", [0, 0, 0, UInt8(keys.count + 1)])] + keys.map { (name: $0.0, type: $0.1, bytes: $0.2) }
    }
    func set(_ name: String, _ value: Float) {
        for i in keys.indices where keys[i].name == name { keys[i].bytes = float(value) }
    }
    func send(_ request: [UInt8]) -> [UInt8]? {
        guard alive else { return nil }
        XCTAssertEqual(request.count, 80)
        commands.insert(request[42])
        var reply = [UInt8](repeating: 0, count: 80)
        if request[42] == 8 {
            let index = Int(HeatMessage.word(request, at: 44))
            guard keys.indices.contains(index) else { reply[40] = 0x84; return reply }
            HeatMessage.put(HeatMessage.code(keys[index].name), at: 0, in: &reply)
            return reply
        }
        let name = HeatMessage.name(HeatMessage.word(request, at: 0))
        guard let key = keys.first(where: { $0.name == name }) else { reply[40] = 0x84; return reply }
        if request[42] == 9 {
            HeatMessage.put(UInt32(key.bytes.count), at: 28, in: &reply)
            HeatMessage.put(HeatMessage.code(key.type), at: 32, in: &reply)
        } else {
            for (i, byte) in key.bytes.enumerated() { reply[48 + i] = byte }
        }
        return reply
    }
}

private func float(_ value: Float) -> [UInt8] {
    (0..<4).map { UInt8(truncatingIfNeeded: value.bitPattern >> (8 * $0)) }
}

final class HeatSensorsTests: XCTestCase {
    private func sensors(_ port: FakeController, apple: Bool = true) -> HeatSensors {
        HeatSensors(apple: apple, clock: { 0 }, connect: { port })
    }

    func testAppleSiliconIgnoresParkedCoresAndUnusedSlots() throws {
        let port = FakeController([
            ("F0Ac", "flt ", float(1820)), ("F0Mx", "flt ", float(5777)), ("TB0T", "flt ", float(31.5)), ("TCMz", "flt ", float(88)),
            ("Te05", "flt ", float(44)), ("Tg05", "flt ", float(-4)), ("Tg0D", "flt ", float(41)), ("Tp01", "flt ", float(40)),
            ("Tp05", "flt ", float(56)), ("Tp09", "flt ", float(2.2)), ("Tp0D", "flt ", float(8.43)), ("TW0P", "flt ", float(39))
        ])
        let reading = try XCTUnwrap(sensors(port).read())
        XCTAssertEqual(reading.cpu, .init(value: 50, warmest: 56, count: 2))
        XCTAssertEqual(reading.gpu, .init(value: 41, warmest: 41, count: 1))
        XCTAssertEqual(reading.battery, [31.5])
        XCTAssertEqual(reading.fans, [.init(rpm: 1820, top: Double(Float(5777)))])
        XCTAssertEqual(reading.known, [.battery, .cpu, .gpu])
        XCTAssertEqual(port.commands, [5, 8, 9], "Orbit must only read")
    }

    func testIntelUsesTheClosestGroupAndNeverThePowerSupply() throws {
        let port = FakeController([
            ("F0Ac", "fpe2", [0x1C, 0x70]), ("TB1T", "sp78", [0x1F, 0x80]), ("TC0P", "sp78", [0x30, 0]), ("TC0c", "sp78", [0x28, 0]),
            ("TC1c", "sp78", [0x3C, 0]), ("TCGC", "sp78", [0x2D, 0]), ("TG0D", "sp78", [0x81, 0]), ("Tp0C", "sp78", [0x50, 0])
        ])
        let reading = try XCTUnwrap(sensors(port, apple: false).read())
        XCTAssertEqual(reading.cpu, .init(value: 50, warmest: 60, count: 2), "A measured 40 is real on Intel")
        XCTAssertEqual(reading.gpu?.value, 45)
        XCTAssertEqual(reading.battery, [31.5])
        XCTAssertEqual(reading.fans.map(\.rpm), [1820])
    }

    func testASleepingGraphicsUnitKeepsItsPlaceWithoutAValue() throws {
        let port = FakeController([("Te05", "flt ", float(44)), ("Tg05", "flt ", float(47))])
        let sensors = sensors(port)
        XCTAssertEqual(try XCTUnwrap(sensors.read()).gpu?.value, 47)
        port.set("Tg05", 0)
        let asleep = try XCTUnwrap(sensors.read())
        XCTAssertNil(asleep.gpu)
        XCTAssertTrue(asleep.known.contains(.gpu))
        XCTAssertFalse(asleep.known.contains(.battery))
    }

    func testAMissingControllerIsAskedRarelyAndALostOneRecovers() {
        var time = 0.0, calls = 0
        let port = FakeController([("Te05", "flt ", float(44))])
        let sensors = HeatSensors(apple: true, clock: { time }, connect: { calls += 1; return calls == 1 ? nil : port })
        for _ in 0..<5 { XCTAssertNil(sensors.read()) }
        XCTAssertEqual(calls, 1)
        time = 61
        XCTAssertEqual(sensors.read()?.cpu?.value, 44)
        port.alive = false
        XCTAssertNil(sensors.read())
        port.alive = true
        time = 200
        XCTAssertEqual(sensors.read()?.cpu?.value, 44)
        XCTAssertEqual(calls, 3)
    }

    func testMessageMatchesTheControllerLayout() {
        let request = HeatMessage.request(.read, key: HeatMessage.code("Tp01"), size: 4, type: HeatMessage.code("flt "))
        XCTAssertEqual(request.count, 80)
        XCTAssertEqual(Array(request[0..<4]), Array("10pT".utf8))
        XCTAssertEqual(request[28], 4)
        XCTAssertEqual(request[42], 5)
        XCTAssertEqual(HeatMessage.name(HeatMessage.code("TB0T")), "TB0T")
        XCTAssertEqual(HeatMessage.number("sp78", [0xFF, 0x80]), -0.5)
        XCTAssertNil(HeatMessage.number("flt ", float(.nan)))
        XCTAssertNil(HeatMessage.number("flt ", [1, 2]))
        XCTAssertNil(HeatMessage.number("ioft", [0, 0, 0, 0, 0, 0, 0, 0]))
        XCTAssertFalse(HeatMessage.valid([]))
    }

    func testBatteryFallsBackToTheControllerBeforeAnEstimate() {
        var power = SystemReadings.Power()
        power.applyBattery(["VirtualTemperature": 2500], sensors: [31.5, 30.9])
        XCTAssertEqual(power.heat?.source, .sensor)
        XCTAssertEqual(power.celsius, 31.5)
        power.applyBattery(["Temperature": 3200], sensors: [31.5])
        XCTAssertEqual(power.heat?.source, .battery)
        XCTAssertEqual(power.celsius, 32)
        power.hasBattery = false
        power.applyBattery([:], sensors: [31.5])
        XCTAssertNil(power.celsius)
    }

    func testOnlyMeasuredComponentsAreOffered() {
        var data = MeterReadings()
        XCTAssertTrue(SensorTemperature.sources(data).isEmpty)
        data.heat = .init(cpu: .init(value: 50, warmest: 60, count: 4), known: [.cpu])
        XCTAssertEqual(SensorTemperature.sources(data), [.cpu])
        XCTAssertEqual(SensorTemperature.selection("gpu", in: [.cpu]), .cpu)
        data = SystemPreview.sample
        XCTAssertEqual(SensorTemperature.sources(data), [.battery, .cpu, .gpu])
        XCTAssertEqual(SensorTemperature.selection("", in: [.battery, .cpu]), .battery)
        XCTAssertEqual(SensorTemperature.selection("cpu", in: [.battery, .cpu]), .cpu)
        XCTAssertNil(data.filtered(for: .power).heat)
        XCTAssertNotNil(data.filtered(for: .heat).heat)
        XCTAssertEqual(MeterQuery.heat.channel, .power)
    }

    func testOnlyAHighTemperatureIsAmber() {
        XCTAssertTrue(HeatScale.hot(98.7, .cpu) && HeatScale.hot(95, .gpu) && HeatScale.hot(45, .battery))
        XCTAssertFalse(HeatScale.hot(94.9, .cpu) || HeatScale.hot(44.9, .battery) || HeatScale.hot(45, .gpu))
        XCTAssertEqual(HeatStateFace.level(.critical), 3)
        XCTAssertNil(HeatStateFace.level(nil))
    }

    @MainActor func testTheRangeNamesWhatWasMeasured() {
        let old = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = old }
        OrbitLanguage.english = true
        XCTAssertEqual(SensorTemperature.range([70.8, 98.7, 80]), "70.8 – 98.7°")
        XCTAssertNil(SensorTemperature.range([31.2, 31.25]), "A flat line has no range")
        XCTAssertNil(SensorTemperature.range([]))
    }

    func testOneOutlineTurnsIntoTheOther() {
        let band = HeatBand(low: 0, high: 100)
        let flat = HeatShape([[.init(x: 0, y: 20), .init(x: 60, y: 20)]], now: 60, window: 60, band: band)
        let steep = HeatShape([[.init(x: 30, y: 40), .init(x: 60, y: 100)]], now: 60, window: 60, band: band)
        XCTAssertEqual(flat.heights, .init(repeating: 0.2, count: HeatShape.places))
        XCTAssertNil(steep.heights.first ?? 1)
        XCTAssertEqual((steep.heights.last ?? nil) ?? 0, 1, accuracy: 1e-9)
        XCTAssertEqual(flat.toward(steep, 0), flat)
        XCTAssertEqual((flat.toward(steep, 0.5).heights.last ?? nil) ?? 0, 0.6, accuracy: 1e-9)
        XCTAssertEqual((flat.toward(steep, 0.9).heights.first ?? nil) ?? 0, 0.2, accuracy: 1e-9, "Only one of them was measured there")
        // A gap stays a gap, and the newest place is empty when the newest reading failed.
        let gap = HeatShape([[.init(x: 0, y: 1), .init(x: 20, y: 1)], [.init(x: 40, y: 1), .init(x: 50, y: 1)]], now: 60, window: 60, band: band)
        XCTAssertNil(gap.heights[HeatShape.places / 2])
        XCTAssertNil(gap.heights[HeatShape.places - 1])
        XCTAssertEqual(HeatShape.share(0, from: 0, to: 1), 0)
        XCTAssertEqual(HeatShape.share(1, from: 0, to: 1), 1)
        // Another source is chosen at 0.4 of the first change. The second one begins there.
        XCTAssertEqual(HeatShape.share(0.4, from: 0.4, to: 2), 0)
        XCTAssertEqual(HeatShape.share(1.2, from: 0.4, to: 2), 0.5, accuracy: 1e-9)
        XCTAssertEqual(HeatShape.share(0, from: 1, to: 1), 1, "Without motion the new one is there at once")
    }

    func testTheCurveStaysBetweenItsReadings() {
        let points = [40, 41, 78, 77, 42, 42, 60].enumerated().map { CGPoint(x: Double($0.offset) * 10, y: Double($0.element)) }
        let bounds = HeatPath.smooth(points).cgPath.boundingBoxOfPath
        XCTAssertGreaterThanOrEqual(bounds.minY, 40 - 0.001)
        XCTAssertLessThanOrEqual(bounds.maxY, 78 + 0.001)
        XCTAssertTrue(HeatPath.smooth([]).isEmpty)
        let calm = HeatBand([31.2, 31.4]), wide = HeatBand([40, 90])
        XCTAssertGreaterThanOrEqual(calm.high - calm.low, 8)
        XCTAssertTrue(wide.low < 40 && wide.high > 90)
    }
}
