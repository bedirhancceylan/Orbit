import XCTest
import SwiftUI
import AppKit
@testable import Desk

/// The pictures of the guides, drawn from the real cards with example data at
/// twice their size. Runs only with ORBIT_CARD_SHEETS. The names are those in
/// Docs/Showcase/assets/cards, an English picture ends with -en.
final class CardGuideTests: XCTestCase {
    @MainActor private func save<V: View>(_ name: String, _ size: CGSize, _ view: V) throws {
        guard let path = ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] else {
            throw XCTSkip("Set ORBIT_CARD_SHEETS to draw the pictures of the guides.")
        }
        let folder = URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent("guide")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let shape = RoundedRectangle(cornerRadius: WidgetSize.radius, style: .continuous)
        let bitmap = try CardSheetTests.image(view.clipShape(shape).foregroundStyle(.white), size, scale: 2, settle: 0.4)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: folder.appendingPathComponent(name + ".png"))
    }

    @MainActor private func inBothLanguages(_ draw: (_ ending: String) throws -> Void) rethrows {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            try draw(english ? "-en" : "")
        }
    }

    /// One session of the guide: 25 minutes at 14:19 with an event at 15:14.
    @MainActor func testNovaPictures() throws {
        let afternoon = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 14, minute: 19)))
        @MainActor func scenario() -> GapWindowTests.Scenario {
            let s = GapWindowTests.Scenario(afternoon)
            for (days, topic) in [(4.0, "CS 301"), (3, "CS 310"), (2, "Bitirme projesi"), (1, "Lineer cebir")] {
                let id = UUID(), start = s.now - days * 86400
                s.desk.focus.archive.sessions[id] = FocusEntry(id: id, widget: id, label: topic, started: start,
                                                               spans: [.init(start: start, end: start + 3000)], completed: true)
            }
            s.busy(55)
            s.advance(3)
            return s
        }
        @MainActor func draw(_ name: String, _ s: GapWindowTests.Scenario, naming: Bool = false, typed: String = "") throws {
            let origin = s.tile.gapRun?.origin(at: s.desk.focus.gapEntry(s.tile)?.spans.last?.end ?? s.now, fallback: s.now)
            let plan = s.desk.gapPlan(for: s.tile, at: s.now, origin: origin)
            try save(name, WidgetSize.wide.size, InkGapFace(tile: s.tile, desk: s.desk, plan: plan, now: s.now, minutes: 25, reference: s.time.base, visible: false,
                                                            refresh: {}, naming: naming, topicInput: typed))
        }
        try inBothLanguages { ending in
            try save("nova-catalog" + ending, WidgetSize.wide.size, GapCatalogArtwork())
            var s = scenario()
            try draw("boslugum" + ending, s)
            try draw("boslugum-konu-yaz" + ending, s, naming: true)
            s.desk.setGapTopic(s.tile, "CS 301")
            try draw("boslugum-konu" + ending, s)
            XCTAssertTrue(s.start())
            s.advance(600)
            s.update()
            try draw("boslugum-odak" + ending, s)
            XCTAssertTrue(s.desk.pauseGap(s.tile))
            s.advance(120)
            try draw("boslugum-duraklat" + ending, s)
            XCTAssertTrue(s.desk.resumeGap(s.tile, at: s.now))
            try draw("boslugum-surdur" + ending, s)
            s.advance(900)
            s.update()
            s.tile.acknowledge()
            XCTAssertEqual(s.saved, 1500, accuracy: 0.01)
            try draw("boslugum-tamamla" + ending, s)
            s = scenario()
            XCTAssertTrue(s.start())
            s.advance(4)
            s.update()
            let request = try XCTUnwrap(s.desk.beginEndingGap(s.tile))
            XCTAssertTrue(s.desk.confirmEndGap(s.tile, request: request))
            s.desk.hasStarted = true
            try draw("boslugum-erken" + ending, s)
            s.desk.hasStarted = false
        }
    }

    @MainActor func testNovaLongSessionPictures() throws {
        let date = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 11, minute: 55)))
        try inBothLanguages { ending in
            let s = GapWindowTests.Scenario(date)
            s.tile.options["gapMinutes"] = "150"
            s.tile.options["12h"] = "0"
            try save("nova-150" + ending, WidgetSize.wide.size, InkGap(tile: s.tile, desk: s.desk, visible: false))
            try save("nova-presets" + ending, WidgetSize.wide.size,
                     InkGapFace(tile: s.tile, desk: s.desk, plan: s.plan, now: s.now, minutes: 150, reference: s.now, visible: false, refresh: {}, input: "150", typing: true))
            XCTAssertTrue(s.start(150))
            try save("nova-start" + ending, WidgetSize.wide.size, InkGap(tile: s.tile, desk: s.desk, visible: false))
            s.tile.options["12h"] = "1"
            s.advance(3600)
            s.update()
            try save("nova-running" + ending, WidgetSize.wide.size, InkGap(tile: s.tile, desk: s.desk, visible: false))

            let mirrored = GapWindowTests.Scenario(date)
            let dial = Tile(InkDesign.timer.draft(mirrored.desk).record)
            mirrored.register(dial)
            dial.timer.configure(minutes: 90)
            dial.toggle()
            mirrored.advance(36 * 60)
            try save("nova-diger-tur" + ending, WidgetSize.wide.size, InkGap(tile: mirrored.tile, desk: mirrored.desk, visible: false))

            let other = GapWindowTests.Scenario(date)
            let pomo = Tile(Record(kind: .pomodoro))
            other.register(pomo)
            pomo.options = ["focus":"40","rest":"7","long":"18","rounds":"3"]
            XCTAssertTrue(pomo.toggleClockRun())
            other.advance(59 * 60)
            try save("nova-pomodoro" + ending, WidgetSize.wide.size, InkGap(tile: other.tile, desk: other.desk, visible: false))
        }
    }

    /// The week of the guide with topics, its hours and one topic kept bright.
    @MainActor func testStudyPictures() throws {
        try inBothLanguages { ending in
            let base = StudyWeekCard.sample
            @MainActor func card(hours: Bool = false, chosen: String? = nil) -> StudyWeekCard {
                .init(now: base.now, archive: base.archive, live: [], desk: nil, chosen: chosen, showsHours: hours)
            }
            try save("04-bugunku-calisma" + ending, WidgetSize.square.size, card())
            try save("04-bugunku-calisma-saatler" + ending, WidgetSize.square.size, card(hours: true))
            try save("04-bugunku-calisma-konu" + ending, WidgetSize.square.size, card(chosen: StudyTopic.id("CS 310")))
        }
    }
}

/// Every card of the catalog on its own, for the pages that show them all.
final class CardGalleryPictureTests: XCTestCase {
    @MainActor func testEveryCardInBothLanguages() throws {
        guard let path = ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] else {
            throw XCTSkip("Set ORBIT_CARD_SHEETS to draw every card for the guides.")
        }
        let folder = URL(fileURLWithPath: path, isDirectory: true).appendingPathComponent("gallery")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let desk = Desktop(file: LayoutFile(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let moment = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 14, minute: 5, second: 20)))
        let shape = RoundedRectangle(cornerRadius: WidgetSize.radius, style: .continuous), previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            for entry in desk.catalog("", group: .all) {
                try autoreleasepool {
                    let tile = entry.draft(in: desk)
                    let bitmap = try CardSheetTests.image(Card(tile: tile, shadow: false).environment(\.catalogSampleTime, moment).clipShape(shape),
                                                          tile.size, scale: 2, settle: 0.2)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                        .write(to: folder.appendingPathComponent(entry.dragKey + (english ? "-en.png" : "-tr.png")))
                }
            }
        }
    }
}
