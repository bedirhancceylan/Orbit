import XCTest
import CoreGraphics
import Engine
@testable import Desk

final class PanelTests: XCTestCase {
    private let epoch = Date(timeIntervalSince1970: 1_765_400_000)
    private let five: [PanelID] = [.weather, .timer, .clock, .batteries, .system]

    /// The saved names of the accents are Turkish. People read them in their own language.
    func testEveryAccentHasANameInBothLanguages() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        OrbitLanguage.english = false
        XCTAssertEqual(Accent.allCases.map(\.title), Accent.allCases.map(\.rawValue))
        OrbitLanguage.english = true
        XCTAssertEqual(Accent.allCases.map(\.title), ["Sky", "Lilac", "Sea", "Coral", "Honey"])
    }

    @MainActor func testReferenceInventoryAndGeometry() {
        XCTAssertEqual(PanelID.allCases.map(\.rawValue), Array(1...23) + [25,26,27,28])
        XCTAssertEqual(Set(PanelID.galleryOrder), Set(PanelID.allCases))
        XCTAssertEqual(PanelID.galleryOrder.count, 27)
        XCTAssertEqual(Finish.surfaces, [.clear, .liquid, .dusk])
        XCTAssertEqual(WidgetSize.wide.size, CGSize(width: 320, height: 168))
        XCTAssertEqual(WidgetSize.square.size, CGSize(width: 320, height: 320))
        for panel in PanelID.allCases {
            let square = [1, 6, 13, 16, 17, 19, 20, 22, 25, 27, 28].contains(panel.rawValue)
            let expected = (square ? WidgetSize.square : .wide).size
            XCTAssertEqual(panel.size, expected, panel.name)
            // The sheet of a face has the shape of its card, so nothing is squeezed.
            XCTAssertEqual(panel.room.width / panel.room.height, expected.width / expected.height, accuracy: 0.0001, panel.name)
            for style in Finish.surfaces {
                let tile = Tile(panel.record(style: style, scale: 1.25), preview: true)
                XCTAssertEqual(tile.panel, panel)
                XCTAssertEqual(tile.finish, style)
                XCTAssertEqual(tile.size, expected)
                XCTAssertEqual(tile.scaled.width, expected.width * 1.25, accuracy: 0.001)
                XCTAssertEqual(tile.scaled.height, expected.height * 1.25, accuracy: 0.001)
            }
        }
    }

    @MainActor func testChangingStyleAndSizeDoesNotResetTimer() {
        let timer = Tile(PanelID.timer.record(), preview: true)
        let second = Tile(PanelID.timer.record(), preview: true)
        let originalID = timer.id
        timer.timer.configure(seconds: 91)
        timer.timer.toggle(at: epoch)
        timer.compact = true
        timer.finish = .clear
        timer.scale = 1.5
        XCTAssertEqual(timer.id, originalID)
        // Older layouts can still hold the retired small timer.
        XCTAssertEqual(timer.size, WidgetSize.wide.size)
        XCTAssertEqual(timer.scaled, CGSize(width: 480, height: 252))
        XCTAssertEqual(timer.timer.display(at: epoch + 31), "1:00")
        XCTAssertNotEqual(timer.id, second.id)
        XCTAssertEqual(second.timer.display(at: epoch + 31), "5:00")
        XCTAssertEqual(second.size, WidgetSize.wide.size)
        XCTAssertTrue(timer.timer.running)
    }

    func testScreenSpotTopLeftAndResizedNegativeDisplay() throws {
        let bounds = CGRect(x: -1800, y: -180, width: 1600, height: 900)
        let rect = CGRect(x: -1463, y: 211, width: 252, height: 118)
        let spot = ScreenSpot(screen: 42, bounds: bounds, rect: rect)
        XCTAssertEqual(spot.screen, 42)
        XCTAssertEqual(spot.x, 0.25, accuracy: 0.000001)
        XCTAssertEqual(spot.y, 0.5, accuracy: 0.000001)
        XCTAssertEqual(spot.location(in: bounds, size: rect.size), rect.origin)
        let resized = CGRect(x: 0, y: 42, width: 1200, height: 748)
        let size = CGSize(width: 400, height: 200)
        XCTAssertEqual(spot.location(in: resized, size: size), CGPoint(x: 200, y: 316))
        let escaped = ScreenSpot(screen: 42, bounds: bounds, rect: rect.offsetBy(dx: 10_000, dy: -10_000))
        XCTAssertEqual(escaped.location(in: resized, size: size), CGPoint(x: 800, y: 42))
        let full = ScreenSpot(screen: 42, bounds: bounds, rect: bounds)
        XCTAssertEqual(full.location(in: bounds, size: bounds.size), bounds.origin)
    }

    @MainActor func testResponsiveSamplePlacementAndSmallScreenFallback() {
        let screens: [CGRect] = [
            CGRect(x: 0, y: 75, width: 1440, height: 810),
            CGRect(x: -2048, y: -72, width: 2048, height: 824),
            CGRect(x: 200, y: 20, width: 800, height: 570),
            CGRect(x: 0, y: 0, width: 640, height: 480)
        ]
        for bounds in screens {
            let result = Desktop.sampleLayout(in: bounds, scale: 1.75, occupied: [])
            XCTAssertEqual(result.map { $0.0 }, five)
            var occupied = [CGRect]()
            for (panel, frame, scale) in result {
                XCTAssertTrue(bounds.contains(frame), panel.name)
                XCTAssertFalse(occupied.contains(where: { $0.intersects(frame) }), panel.name)
                XCTAssertEqual(frame.width, panel.size.width * scale, accuracy: 0.001)
                XCTAssertEqual(frame.height, panel.size.height * scale, accuracy: 0.001)
                XCTAssertTrue((0.65...1.75).contains(scale))
                occupied.append(frame)
            }
        }
        XCTAssertTrue(Desktop.sampleLayout(in: CGRect(x: 0, y: 0, width: 220, height: 180),
                                           scale: 1, occupied: []).isEmpty)
    }

    @MainActor func testOccupiedAreaNeverReplaced() {
        let bounds = CGRect(x: -1600, y: 46, width: 1600, height: 900)
        let existing = CGRect(x: -1584, y: 640, width: 430, height: 290)
        let result = Desktop.sampleLayout(in: bounds, scale: 1, occupied: [existing])
        XCTAssertEqual(result.map { $0.0 }, five)
        XCTAssertTrue(result.allSatisfy { !$0.1.intersects(existing) })
        XCTAssertTrue(Desktop.sampleLayout(in: bounds, scale: 1, occupied: [bounds]).isEmpty)
    }

    @MainActor func testVersionOneArchiveAndRepeatedRestore() throws {
        // No panel, screen spot, style inheritance, preferences or precise seconds.
        let legacy = """
        {"version":1,"items":[
          {"id":"45A3434A-BBDE-4F6A-97EF-7D5D5E07438F","kind":"timer","origin":[-522,310],
           "compact":true,"locked":true,"floating":false,"finish":"Sıvı cam","accent":"Gökyüzü",
           "label":"Ders","timer":{"minutes":90,"activeMinutes":90,"tone":"Ping","length":"10 sn",
           "phase":{"paused":{"remaining":145.25}}},"options":{"preserved":"yes"},"scale":1.25}
        ]}
        """
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = LayoutFile(url: root.appendingPathComponent("layout.json"))
        try Data(legacy.utf8).write(to: file.url)
        let archive = try XCTUnwrap(try file.load())
        XCTAssertNil(archive.preferences)
        let old = try XCTUnwrap(archive.items.first)
        XCTAssertNil(old.panel)
        XCTAssertNil(old.spot)
        let tile = Tile(old, preview: true)
        XCTAssertEqual(tile.panel, .timer)
        XCTAssertFalse(tile.followsScale)
        XCTAssertFalse(tile.followsStyle)
        XCTAssertEqual(tile.timer.duration, 5400)
        XCTAssertEqual(tile.timer.remaining(at: epoch), 145.25)

        let screen = CGRect(x: -1440, y: 20, width: 1440, height: 780)
        tile.spot = ScreenSpot(screen: 19, bounds: screen, rect: CGRect(origin: tile.origin, size: tile.scaled))
        let preferences = Preferences(style: .dusk, scale: 1.5, hidden: true)
        let expected = tile.record
        var current = expected
        for _ in 0..<4 {
            try file.save([current], preferences: preferences)
            let result = try XCTUnwrap(try file.load())
            XCTAssertEqual(result.preferences, preferences)
            let restored = Tile(try XCTUnwrap(result.items.first), preview: true)
            XCTAssertEqual(restored.id, expected.id)
            XCTAssertEqual(restored.scale, 1.25)
            XCTAssertTrue(restored.compact && restored.locked)
            XCTAssertEqual(restored.finish, .liquid)
            XCTAssertEqual(restored.label, "Ders")
            XCTAssertEqual(restored.options["preserved"], "yes")
            XCTAssertEqual(restored.timer, expected.timer)
            let origin = try XCTUnwrap(restored.spot).location(in: screen, size: restored.scaled)
            XCTAssertEqual(origin.x, expected.origin.x, accuracy: 0.0001)
            XCTAssertEqual(origin.y, expected.origin.y, accuracy: 0.0001)
            current = restored.record
        }
    }

    func testManualDurationInput() {
        let values = ["90": 5400, " 5 ": 300, "0:01": 1, "01:30": 90, "90:15": 5415,
                      "1:30:15": 5415, "23:59:59": 86_399, "24:00:00": 86_400, "1440": 86_400]
        for (text, expected) in values {
            XCTAssertEqual(DurationText.parse(text), expected, text)
            XCTAssertEqual(DurationText.parse(DurationText.display(expected)), expected)
        }
        for invalid in ["", " ", "0", "-1", "0:00", "1:", ":30", "1::2", "a", "10.5",
                        "1:60", "00:60:00", "24:00:01", "1441", "99999999999999"] {
            XCTAssertNil(DurationText.parse(invalid), invalid)
        }
    }

    func testPreciseDurationRoundTripAndActiveEdit() throws {
        var timer = Countdown()
        timer.configure(seconds: 95)
        timer.toggle(at: epoch)
        timer.configure(seconds: 11)
        XCTAssertEqual(timer.duration, 11)
        XCTAssertEqual(timer.activeDuration, 95)
        XCTAssertEqual(timer.display(at: epoch + 35), "1:00")
        let bytes = try JSONEncoder().encode(timer)
        var restored = try JSONDecoder().decode(Countdown.self, from: bytes)
        restored.update(at: epoch + 40, restoring: true)
        XCTAssertEqual(restored.remaining(at: epoch + 40), 55)
        restored.toggle(at: epoch + 40.5)
        restored.configure(seconds: 13)
        XCTAssertEqual(restored.remaining(at: epoch + 999), 54.5)
        restored.toggle(at: epoch + 1000)
        restored.update(at: epoch + 1054.5)
        XCTAssertTrue(restored.ringing)
        restored.silence()
        XCTAssertEqual(restored.display(at: epoch + 1055), "0:00")
        restored.reset()
        XCTAssertEqual(restored.display(at: epoch + 1055), "0:13")
        XCTAssertEqual(restored.activeDuration, 13)
    }

    func testPrecisePomodoroBoundaries() {
        func cycle(_ elapsed: Double) -> ClockCycle {
            ClockCycle(elapsed: elapsed, focusSeconds: 1565, restSeconds: 301, longSeconds: 907)
        }
        XCTAssertEqual(cycle(0).length, 1565)
        XCTAssertEqual(cycle(1564.75).remaining, 0.25, accuracy: 0.001)
        XCTAssertFalse(cycle(1565).focus)
        XCTAssertEqual(cycle(1565).remaining, 301)
        XCTAssertEqual(cycle(1866).round, 1)
        XCTAssertEqual(cycle(1866).step, 2)
        XCTAssertTrue(cycle(1866).focus)
        XCTAssertEqual(cycle(7163).length, 907)
        XCTAssertEqual(cycle(7163).step, 7)
        XCTAssertEqual(cycle(8069).remaining, 1)
        XCTAssertEqual(cycle(8070).round, 0)
        XCTAssertEqual(cycle(8070).step, 8)
        XCTAssertEqual(cycle(8070).remaining, 1565)
    }
}

extension PanelTests {
    @MainActor func testPomodoroDeadlineWithoutADrawingView() {
        let tile = Tile(Record(kind:.pomodoro),preview:true)
        tile.options = ["focusSeconds":"47", "restSeconds":"15", "phaseTone":"Ping",
                        "anchor":String(epoch.timeIntervalSince1970)]
        XCTAssertNil(tile.phaseAlarm(at:epoch))
        XCTAssertNil(tile.phaseAlarm(at:epoch+46.9))
        XCTAssertEqual(tile.phaseAlarm(at:epoch+47), .ping)
        XCTAssertNil(tile.phaseAlarm(at:epoch+47.2))
        tile.options["sound"] = "0"
        XCTAssertEqual(tile.phaseTone,.silent)
        XCTAssertNil(tile.phaseAlarm(at:epoch+62))
        tile.options["sound"] = "1"
        XCTAssertNil(tile.phaseAlarm(at:epoch+120))
        ClockRun.reset(&tile.options)
        XCTAssertNil(tile.phaseAlarm(at:epoch+121))
        XCTAssertEqual(tile.phaseSeconds("focus",25),47)
    }
}
