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
            for (side, distance) in [("left", ink.minX), ("right", 320 - ink.maxX), ("top", ink.minY)] {
                XCTAssertEqual(distance, CardLook.inset, accuracy: 2, "square \(side) \(english)")
            }
            XCTAssertGreaterThanOrEqual(320 - ink.maxY, CardLook.inset - 2)
        }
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
