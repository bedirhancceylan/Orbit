import SwiftUI
import XCTest
@testable import Desk

/// The cards of the Mac itself in their states, for review, and the distance that each of them keeps to its edge.
extension CardStateTests {
    /// One card of the wide size. A panel draws to its edge, a tool leaves the room of its card around it.
    @MainActor static func panel(_ id: PanelID, _ data: MeterReadings, light: Bool = false) -> AnyView { card(SensorPanel(id: id, data: data), light: light) }
    @MainActor static func tool(_ kind: Kind, _ data: MeterReadings, light: Bool = false) -> AnyView {
        card(SensorTool(kind: kind, data: data).padding(WidgetSize.inset), light: light)
    }
    @MainActor static func card(_ view: some View, light: Bool = false) -> AnyView {
        AnyView(view.frame(width: WidgetSize.width, height: WidgetSize.wide.height).background(light ? Color.white : InkColor.hex(CardLook.ground))
            .environment(\.colorScheme, light ? .light : .dark))
    }
    /// Both languages, one after the other.
    @MainActor static func each(_ body: @MainActor (Bool) throws -> Void) rethrows {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            try body(english)
        }
    }

    @MainActor func testSystemSummaryStates() throws {
        try Self.each { english in
            let usual = SystemPreview.sample
            var full = usual, bare = usual, unread = MeterReadings()
            full.system = [.init(name: "CPU", number: 1, detail: ""), .init(name: "GPU", number: 0.97, detail: ""), .init(name: "RAM", number: 0.93, detail: ""), .init(name: "Disk", number: 1, detail: "")]
            bare.system = [.init(name: "CPU", number: 0.08, detail: ""), .init(name: "GPU", number: nil, detail: ""), .init(name: "RAM", number: 0.61, detail: ""), .init(name: "Disk", number: nil, detail: "")]
            unread.unavailable = true
            @MainActor func page(_ data: MeterReadings, _ metric: String, compact: Bool) -> AnyView {
                let view = SensorSystem(data: data, compact: compact, selected: metric, historical: true)
                return compact ? Self.card(view) : Self.card(view.frame(width: 288, height: 136).padding(WidgetSize.inset))
            }
            try export("system-summary-" + (english ? "en" : "tr"), columns: 4, cell: WidgetSize.wide.size, [
                ("Panel", Self.panel(.system, usual)), ("Panel, all full", Self.panel(.system, full)), ("Panel, no GPU, no disk", Self.panel(.system, bare)),
                ("Panel, light", Self.panel(.system, usual, light: true)), ("Panel, last minute", page(usual, "CPU", compact: true)),
                ("Panel, not read", Self.panel(.system, unread)), ("Tool", Self.tool(.system, usual)), ("Tool, all full", Self.tool(.system, full)),
                ("Tool, no GPU, no disk", Self.tool(.system, bare)), ("Tool, light", Self.tool(.system, usual, light: true)),
                ("Tool, last minute", page(usual, "CPU", compact: false)), ("Tool, first reading", Self.tool(.system, .init()))
            ])
        }
    }

    @MainActor func testLoadHistoryStates() throws {
        try Self.each { english in
            let usual = SystemPreview.sample
            var full = usual, first = MeterReadings(), unread = MeterReadings()
            full.cpu = 1
            first.observations.append(["CPU": 0.4], at: 0)
            unread.unavailable = true
            try export("load-history-" + (english ? "en" : "tr"), columns: 3, cell: WidgetSize.wide.size, [
                ("Usual", Self.panel(.cpu, usual)), ("Held, with its time", Self.card(SensorCPU(data: usual, held: usual))), ("Full", Self.panel(.cpu, full)),
                ("Light", Self.panel(.cpu, usual, light: true)), ("First reading", Self.panel(.cpu, first)), ("Not read", Self.panel(.cpu, unread))
            ])
        }
    }

    @MainActor static func battery(_ level: Double?, charging: Bool = false, plugged: Bool = false, minutes: Int? = nil) -> SystemReadings.Power {
        var power = SystemReadings.Power()
        power.level = level
        power.hasBattery = level != nil
        power.charging = charging
        power.plugged = plugged || charging
        power.onBattery = !power.plugged
        power.minutes = minutes
        return power
    }
    @MainActor func testBatteryRowAndStandingBatteryStates() throws {
        try Self.each { english in
            @MainActor func standing(_ power: SystemReadings.Power, light: Bool = false) -> AnyView {
                var data = MeterReadings()
                data.powerSource = power
                return Self.tool(.battery, data, light: light)
            }
            let usual = SystemPreview.sample
            var many = usual, low = usual, none = MeterReadings()
            many.power += [.init(name: "Magic Keyboard with Touch ID", level: 1, symbol: "keyboard"), .init(name: "iPhone", level: nil, symbol: "iphone")]
            low.power = [.init(name: "This Mac", level: 0.18, symbol: "laptopcomputer", charging: false), .init(name: orbitText("Kulaklık", "Headphones"), level: 0.07, symbol: "headphones"),
                         .init(name: orbitText("Fare", "Mouse"), level: 0.04, symbol: "computermouse", charging: true)]
            none.powerSource = Self.battery(nil)
            try export("batteries-" + (english ? "en" : "tr"), columns: 4, cell: WidgetSize.wide.size, [
                ("Three", Self.panel(.batteries, usual)), ("Five, first page", Self.panel(.batteries, many)), ("Low, very low, charging", Self.panel(.batteries, low)),
                ("None", Self.panel(.batteries, none)), ("Three, light", Self.panel(.batteries, usual, light: true)),
                ("Charging", standing(Self.battery(0.74, charging: true, minutes: 48))), ("On battery", standing(Self.battery(0.56, minutes: 312))),
                ("Low", standing(Self.battery(0.16, minutes: 41))), ("Very low", standing(Self.battery(0.08, minutes: 18))), ("Closing", standing(Self.battery(0.03))),
                ("Full", standing(Self.battery(1, plugged: true))), ("Light", standing(Self.battery(0.16, minutes: 41), light: true)), ("No battery", standing(Self.battery(nil)))
            ])
        }
    }

    @MainActor func testBusyProgramStates() throws {
        try Self.each { english in
            let usual = SystemPreview.sample
            var full = usual, bare = usual
            full.cores = (0..<24).map { Double(4 + $0 * 37 % 7) / 10 }
            full.top = [.init(name: "com.apple.WebKit.WebContent", load: 1240, bytes: 13_314_000_000), .init(name: "Adobe Photoshop 2027", load: 318, bytes: 3_328_000_000),
                        .init(name: "Read", load: 19, bytes: 410_000_000)]
            full.topMemory = full.top
            (bare.top, bare.topMemory, bare.cores) = ([], [], [])
            @MainActor func face(_ data: MeterReadings, memory: Bool = false, selected: ProcessSample? = nil) -> AnyView {
                Self.card(SensorActivity(data: data, compact: false, memory: memory, selected: selected).frame(width: 288, height: 136).padding(WidgetSize.inset))
            }
            let one = ProcessSample(program: usual.top[0], memory: false, time: usual.measuredAt ?? .distantPast)
            try export("busy-programs-" + (english ? "en" : "tr"), columns: 3, cell: WidgetSize.wide.size, [
                ("Usual", face(usual)), ("Memory", face(usual, memory: true)), ("All cores, long names", face(full)), ("One program", face(usual, selected: one)),
                ("Nothing measured", face(bare)), ("Light", Self.tool(.activity, usual, light: true))
            ])
        }
    }

    @MainActor func testBackupStates() throws {
        try Self.each { english in
            let moment = SystemPreview.sample.measuredAt ?? .distantPast
            @MainActor func face(_ backup: SystemReadings.Backup, light: Bool = false) -> AnyView {
                var data = MeterReadings()
                data.backup = backup
                return Self.tool(.timeMachine, data, light: light)
            }
            try export("backup-" + (english ? "en" : "tr"), columns: 4, cell: WidgetSize.wide.size, [
                ("Running", face(.init(running: true, percent: 0.63, last: moment - 3600))), ("Running, no share yet", face(.init(running: true, percent: nil, last: moment - 3600))),
                ("First backup", face(.init(running: true, percent: 0.02, last: nil))), ("At rest", face(.init(running: false, percent: nil, last: moment - 3600))),
                ("No date", face(.init())), ("Light", face(.init(running: true, percent: 0.63, last: moment - 3600), light: true))
            ])
        }
    }
}

final class SystemCardInsetTests: XCTestCase {
    @MainActor private func check(_ names: [(String, AnyView)]) throws {
        try CardStateTests.each { english in
            for (name, card) in names { CardMotionTests.check(try CardMotionTests.ink(card), name + (english ? " en" : " tr")) }
        }
    }

    @MainActor func testTheSystemCardsKeepTheirDistanceToTheEdge() throws {
        try check([("panel", CardStateTests.panel(.system, SystemPreview.sample)), ("tool", CardStateTests.tool(.system, SystemPreview.sample)),
                   ("minute", CardStateTests.card(SensorSystem(data: SystemPreview.sample, compact: true, selected: "CPU", historical: true)))])
    }

    @MainActor func testTheLoadHistoryKeepsItsDistanceToTheEdge() throws {
        try check([("history", CardStateTests.panel(.cpu, SystemPreview.sample)), ("held", CardStateTests.card(SensorCPU(data: SystemPreview.sample, held: SystemPreview.sample)))])
        try CardStateTests.each { english in
            let card = SensorActivity(data: SystemPreview.sample, compact: true).frame(width: 320, height: 320).background(InkColor.hex(CardLook.ground)).environment(\.colorScheme, .dark)
            let ink = try CardMotionTests.ink(card, WidgetSize.square.size)
            // The list ends where its last row ends, so the lower edge may be farther away.
            CardMotionTests.check(CGRect(x: ink.minX, y: ink.minY, width: ink.width, height: min(ink.maxY, 300) < 300 ? 300 - ink.minY : ink.height), "square \(english)", WidgetSize.square.size)
        }
    }

    @MainActor func testTheBatteriesKeepTheirDistanceToTheEdge() throws {
        try check([("standing", CardStateTests.tool(.battery, SystemPreview.sample))])
        try CardStateTests.each { english in
            let ink = try CardMotionTests.ink(CardStateTests.panel(.batteries, SystemPreview.sample))
            // Three batteries leave room at the right.
            CardMotionTests.check(CGRect(x: ink.minX, y: ink.minY, width: max(ink.width, WidgetSize.width - CardLook.inset - ink.minX), height: ink.height), "row \(english)")
        }
    }

    @MainActor func testThePowerCardKeepsItsDistanceToTheEdge() throws {
        func card(_ historical: Bool) -> AnyView {
            CardStateTests.card(SensorEnergy(source: SystemPreview.sample.powerSource ?? .init(), timeline: SystemPreview.sample.observations, historical: historical)
                .frame(width: 288, height: 136).padding(WidgetSize.inset))
        }
        try check([("power", card(false)), ("power, minute", card(true))])
    }
    @MainActor func testPowerNamesItsDirectionAndKeepsOneScale() {
        // The words follow the language, the numbers follow this Mac.
        let half = OrbitFormat.current.number(21.5, digits: 1), tenth = OrbitFormat.current.number(0.1, digits: 1)
        let amounts: [String] = ["+\(half)", "−12", "0", "+<\(tenth)", "−<\(tenth)"]
        CardStateTests.each { _ in
            XCTAssertEqual([21.5, -12, 0, 0.04, -0.04].map { SensorEnergy.amount($0) }, amounts)
            XCTAssertEqual(Set([5.0, -5, 0].map { SensorEnergy.direction($0) }).count, 3)
        }
        XCTAssertEqual([0, 21.5, -50, 50.1, 140].map { SensorEnergy.bound($0) }, [50, 50, 50, 100, 150])
        XCTAssertEqual(SensorEnergy.bound(12, 96), 100, "A former peak stays on the chart")
    }

    @MainActor func testTheNetworkToolKeepsItsDistanceToTheEdge() throws {
        try CardStateTests.each { english in
            let ink = try CardMotionTests.ink(CardStateTests.tool(.network, SystemPreview.sample))
            // The chart ends with its own mark, so the lowest point stands a little above the line of text on other cards.
            for (side, distance) in [("left", ink.minX), ("right", WidgetSize.width - ink.maxX), ("top", ink.minY)] {
                XCTAssertEqual(distance, CardLook.inset, accuracy: 2, "\(side) \(english)")
            }
            XCTAssertEqual(WidgetSize.wide.height - ink.maxY, CardLook.inset, accuracy: 3, "bottom \(english)")
        }
    }

    @MainActor func testTheProgramsKeepTheirDistanceToTheEdge() throws {
        try CardStateTests.each { english in
            let ink = try CardMotionTests.ink(CardStateTests.tool(.activity, SystemPreview.sample))
            for (side, distance) in [("left", ink.minX), ("right", WidgetSize.width - ink.maxX), ("top", ink.minY)] {
                XCTAssertEqual(distance, CardLook.inset, accuracy: 2, "\(side) \(english)")
            }
            XCTAssertGreaterThanOrEqual(WidgetSize.wide.height - ink.maxY, CardLook.inset - 2)
        }
    }

    @MainActor func testTheBackupKeepsItsDistanceToTheEdge() throws {
        try check([("backup", CardStateTests.tool(.timeMachine, SystemPreview.sample))])
    }

    @MainActor func testTheAppUsageKeepsItsDistanceToTheEdge() throws {
        var day = UsageDay(now: .now)
        day.values = ["Draft": 4320, "Sketch": 2700, "Read": 1080]
        func card(_ day: UsageDay, tracking: Bool) -> AnyView {
            CardStateTests.card(SensorUsageFace(day: day, tracking: tracking).frame(width: 288, height: 136).padding(WidgetSize.inset))
        }
        try check([("counting", card(day, tracking: true)), ("before the start", card(UsageDay(now: .now), tracking: false))])
    }

    func testOnlyAFullPartIsAmber() {
        for light in [false, true] {
            let palette = SystemPalette(light ? .light : .dark)
            XCTAssertEqual([0, 0.5, 0.9].map { palette.load($0) }, .init(repeating: palette.lilac, count: 3))
            XCTAssertEqual(palette.load(0.91), palette.warm)
            XCTAssertEqual(palette.load(nil), palette.lilac)
        }
    }
    func testTheMinuteIsNamedOnlyWhenItWasMeasured() {
        var line = SensorTimeline()
        XCTAssertNil(SystemTrend.span(line, "CPU"))
        line.append(["CPU": 0.4], at: 0)
        XCTAssertNil(SystemTrend.span(line, "CPU"), "One reading covers no time")
        for second in 1...12 { line.append(["CPU": 0.4], at: Double(second)) }
        XCTAssertEqual(SystemTrend.span(line, "CPU"), SystemText.duration(12))
        for second in 13...70 { line.append(["CPU": 0.4], at: Double(second)) }
        XCTAssertEqual(SystemTrend.span(line, "CPU"), SystemText.duration(60))
        XCTAssertNil(SystemTrend.span(line, "GPU"))
    }
}
