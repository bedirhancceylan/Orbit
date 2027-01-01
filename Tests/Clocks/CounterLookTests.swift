import Engine
import SwiftUI
import XCTest
@testable import Desk

/// The cards that count: where their ink begins and what their rare moments wait for.
final class CounterLookTests: XCTestCase {
    private static let now = Date(timeIntervalSince1970: 1_798_609_140)

    @MainActor private func clock(_ kind: Kind, _ options: [String: String] = [:]) -> some View {
        let tile = Tile(Record(kind: kind), preview: true)
        tile.options = options
        return ClockTile(tile: tile, instant: Self.now).padding(WidgetSize.inset).background(InkColor.hex(CardLook.ground))
    }
    @MainActor private func inBothLanguages(_ check: (String) throws -> Void) rethrows {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            try check(english ? "en" : "tr")
        }
    }

    /// Before the start, while it runs, and with more laps than the list can show.
    @MainActor func testTheStopwatchKeepsItsDistanceToTheEdge() throws {
        let running = String(Self.now.timeIntervalSince1970), size = WidgetSize.square.size
        let states: [(String, [String: String])] = [("ready", [:]), ("running", ["elapsed": "83.46", "anchor": running]),
                                                    ("laps", ["elapsed": "200.51", "anchor": running, "laps": "34.24,78.95,117.85,150.87,192.07"])]
        try inBothLanguages { language in
            for (name, options) in states {
                CardMotionTests.check(try CardMotionTests.ink(clock(.stopwatch, options), size), "stopwatch \(name) \(language)", size)
            }
        }
    }

    // MARK: Pomodoro

    @MainActor func testThePomodoroKeepsItsDistanceToTheEdge() throws {
        try inBothLanguages { language in
            for (name, seconds) in [("ready", "0"), ("break", "1560"), ("long break", "7000")] {
                CardMotionTests.check(try CardMotionTests.ink(clock(.pomodoro, ["elapsed": seconds])), "pomodoro \(name) \(language)")
            }
        }
    }
    /// The check belongs to a focus that ran to its end. A phase that was skipped and a break get none.
    func testOnlyACompletedFocusClosesItsRing() {
        typealias Moment = PhaseDial.Moment
        XCTAssertTrue(Moment.completed(.init(step: 0, left: 0.4), .init(step: 1, left: 299.9)))
        XCTAssertTrue(Moment.completed(.init(step: 6, left: 1), .init(step: 7, left: 900)), "The last one before the long break")
        XCTAssertFalse(Moment.completed(.init(step: 0, left: 900), .init(step: 1, left: 300)), "Skipped")
        XCTAssertFalse(Moment.completed(.init(step: 1, left: 0.4), .init(step: 2, left: 1500)), "A break")
        XCTAssertFalse(Moment.completed(.init(step: 0, left: 0.4), .init(step: 3, left: 1500)), "The Mac slept")
        XCTAssertFalse(Moment.completed(.init(step: 1, left: 200), .init(step: 1, left: 199)))
    }

    /// Ten seconds before the end the digits answer once in every second and are at rest in between.
    func testTheLastTenSecondsBeatOnceEach() {
        XCTAssertEqual([1500, 11, 0].map { SecondBeat.count($0) }, [0, 0, 0])
        let beats = (1...10).reversed().map { SecondBeat.count(Double($0)) }
        XCTAssertEqual(beats, (1...10).map(Double.init))
        for beat in beats {
            XCTAssertEqual(SecondBeat.size(beat, to: beat), 1, accuracy: 1e-9)
            XCTAssertEqual(SecondBeat.size(beat - 0.5, to: beat), 1.06, accuracy: 1e-9)
        }
        // A counter that goes on after a pause comes from zero. That is one beat and not seven.
        let way = stride(from: 0.0, through: 7, by: 0.05).map { SecondBeat.size($0, to: 7) }
        XCTAssertTrue(way.prefix(120).allSatisfy { abs($0 - 1) < 1e-9 })
        XCTAssertEqual(way.max() ?? 0, 1.06, accuracy: 1e-3)
    }

    // MARK: Timer

    /// A panel is drawn on its sheet and shown larger, like on the desktop.
    @MainActor private func timer(_ seconds: Int, label: String = "") -> some View {
        let tile = Tile(PanelID.timer.record(), preview: true)
        tile.timer.configure(seconds: seconds)
        tile.label = label
        return Dial(tile: tile).scaleEffect(WidgetSize.sheetZoom).frame(width: WidgetSize.width, height: WidgetSize.wide.height)
            .foregroundStyle(Metrics.white).background(InkColor.hex(CardLook.ground))
    }
    @MainActor func testTheTimerKeepsItsDistanceToTheEdge() throws {
        try inBothLanguages { language in
            for seconds in [300, 1500, 86_400] { CardMotionTests.check(try CardMotionTests.ink(timer(seconds)), "timer \(seconds) \(language)") }
            CardMotionTests.check(try CardMotionTests.ink(timer(5400, label: "Algoritma analizi ve dinamik programlama")), "timer with a name \(language)")
        }
    }
    @MainActor func testTheStudyModeStandsOnTheEdgesOfTheTimer() throws {
        let tile = Tile(PanelID.timer.record(), preview: true)
        tile.setMode("focus")
        try inBothLanguages { language in
            let face = FocusFace(tile: tile).scaleEffect(WidgetSize.sheetZoom).frame(width: WidgetSize.width, height: WidgetSize.wide.height)
                .foregroundStyle(Metrics.white).background(InkColor.hex(CardLook.ground))
            CardMotionTests.check(try CardMotionTests.ink(face), "study mode \(language)")
        }
    }
    /// The large size belongs to the times that people set most. A longer one stays on its card.
    func testALongTimeGetsSmallerDigits() {
        XCTAssertEqual(["5:00", "25:00", "120:00", "1440:00"].map { CounterFigure.size($0) }, [44, 44, 35, 29])
    }
    @MainActor func testTheControlsOfTheTimerStandOnTheSameEdges() {
        let zoom = WidgetSize.sheetZoom, last = DialLayout.preset(Countdown.presets.count - 1)
        XCTAssertEqual(DialLayout.preset(0).minX * zoom, CardLook.inset, accuracy: 0.01)
        XCTAssertEqual(last.maxX * zoom, WidgetSize.width - CardLook.inset, accuracy: 0.01)
        XCTAssertEqual((last.midY + DialLayout.control / 2) * zoom, WidgetSize.wide.height - CardLook.inset, accuracy: 0.01)
        XCTAssertEqual((DialLayout.reset.midX + DialLayout.control / 2) * zoom, WidgetSize.width - CardLook.inset, accuracy: 0.01)
        XCTAssertEqual((DialLayout.transport.midX - DialLayout.ring / 2) * zoom, CardLook.inset, accuracy: 0.01)
        XCTAssertEqual(DialLayout.reset.midY, DialLayout.transport.midY, accuracy: 0.01)
    }

    // MARK: Countdown

    /// Days to seconds, seconds alone, a wait of many years, the end, and no date at all.
    @MainActor func testTheCountdownKeepsItsDistanceToTheEdge() throws {
        let stamp = Self.now.timeIntervalSince1970
        func options(_ left: Double) -> [String: String] { ["target": String(stamp + left), "since": String(stamp - 86400), "title": "Kanıt"] }
        let states: [(String, Double)] = [("days", 312_000), ("seconds", 9), ("years", 400_000_000), ("end", 0)]
        try inBothLanguages { language in
            for (name, left) in states {
                let ink = try CardMotionTests.ink(clock(.countdown, options(left)))
                for (side, distance) in [("left", ink.minX), ("right", WidgetSize.width - ink.maxX), ("top", ink.minY)] {
                    XCTAssertEqual(distance, CardLook.inset, accuracy: 2, "countdown \(name) \(side) \(language)")
                }
                // The name of a month may reach below its line.
                XCTAssertTrue((16...22).contains(WidgetSize.wide.height - ink.maxY), "countdown \(name) bottom \(language)")
            }
        }
    }
}
