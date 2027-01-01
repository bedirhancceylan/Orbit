import AppKit
import XCTest
@testable import Desk

/// Shortcuts, home shortcuts and the reading list without their cards.
final class WorkTilesTests: XCTestCase {
    func testScenesFillTheRoomWithoutTouching() {
        let room = CGRect(origin: .zero, size: WorkSceneGrid.room)
        for count in 1...12 {
            let grid = WorkSceneGrid(count)
            let places = (0..<count).map(grid.frame) + [grid.spare].compactMap(\.self)
            for (i, place) in places.enumerated() {
                XCTAssertTrue(room.contains(place), "\(count), \(i)")
                for other in places.dropFirst(i + 1) { XCTAssertTrue(place.intersection(other).isEmpty, "\(count), \(i)") }
            }
            XCTAssertGreaterThan(places.map(\.maxY).max() ?? 0, 240, "\(count)")
            XCTAssertEqual(grid.spare != nil, count == 1 || count == 3 || count % 2 == 1, "\(count)")
        }
        XCTAssertEqual([1, 4, 5, 6, 7, 12].map { WorkSceneGrid($0).size }, [.large, .large, .medium, .medium, .small, .small])
    }
    func testArrowsStayInsideTheGrid() {
        let grid = WorkSceneGrid(5)
        XCTAssertEqual(grid.next(0, .left), 0)
        XCTAssertEqual(grid.next(0, .up), 0)
        XCTAssertEqual(grid.next(0, .right), 1)
        XCTAssertEqual(grid.next(1, .down), 3)
        // The cell beside the fifth name only adds one.
        XCTAssertEqual(grid.next(3, .down), 3)
        XCTAssertEqual(grid.next(4, .right), 4)
        XCTAssertEqual(WorkSceneGrid(2).next(0, .down), 1)
    }
    func testPicturesFollowTheWordsOfAName() {
        func symbol(_ name: String, home: Bool = false) -> String { WorkGlyph.pick(name, home: home).symbol }
        XCTAssertEqual(symbol("Gece"), "moon.fill")
        XCTAssertEqual(symbol("Masa lambası"), "lightbulb.fill")
        XCTAssertEqual(symbol("IŞIKLAR"), "lightbulb.fill")
        XCTAssertEqual(symbol("Isıtıcıyı aç"), "thermometer.medium")
        XCTAssertEqual(symbol("Perdeler"), "curtains.closed")
        XCTAssertEqual(symbol("Not al"), "square.and.pencil")
        XCTAssertEqual(symbol("Çalışma"), "target")
        // A word that only begins like a short one keeps the plain picture.
        for name in ["Notification", "Çalıştır", "Yazıcı", "Fantastik"] { XCTAssertEqual(symbol(name), "play.fill", name) }
        XCTAssertEqual(symbol("Kahve", home: true), "house.fill")
        XCTAssertEqual(WorkGlyph.pick("Kahve", home: false).tint, WorkGlyph.pick("KAHVE", home: false).tint)
        for symbol in WorkGlyph.table.map(\.symbol) + ["house.fill", "play.fill", "checkmark.circle.fill", "exclamationmark.circle.fill"] {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
        }
    }
    func testNothingRunsBeforeTheSecondPress() {
        var run = WorkShortcutRun()
        run.confirm()
        XCTAssertNil(run.running)
        run.ask("Gece")
        run.ask("Gece")
        XCTAssertNil(run.running)
        run.ask("Film")
        XCTAssertEqual(run.asked, "Film")
        run.confirm()
        XCTAssertEqual(run.running, "Film")
        // One at a time.
        run.ask("Gece")
        XCTAssertNil(run.asked)
        run.finish("Gece", good: true)
        XCTAssertEqual(run.running, "Film")
        run.finish("Film", good: false)
        XCTAssertEqual(run.answer, .init(name: "Film", good: false))
        run.ask("Gece")
        XCTAssertNil(run.answer)
        // The screen is locked while the question stands.
        run.clear()
        run.confirm()
        XCTAssertEqual(run, .init())
    }

    func testHeadlinesComeFromTheAddress() {
        let turkish = Locale(identifier: "tr_TR"), english = Locale(identifier: "en_US")
        func words(_ address: String, _ locale: Locale? = nil) -> String? { WorkReadingQueue.headline(address, locale: locale ?? english) }
        XCTAssertEqual(words("https://example.org/g%C3%BCn-%C4%B1%C5%9F%C4%B1%C4%9F%C4%B1nda-renk", turkish), "Gün ışığında renk")
        XCTAssertEqual(words("https://example.org/istanbul-gezisi", turkish), "İstanbul gezisi")
        XCTAssertEqual(words("https://example.org/a/city_sketches+today.html?page=2#end"), "City sketches today")
        XCTAssertEqual(words("https://example.org/kent-notes/index.html"), "Kent notes")
        XCTAssertEqual(words("https://example.org/deep-sea-report-4f2a91c07be3"), "Deep sea report")
        for address in ["https://example.org", "https://example.org/", "https://example.org/2026/12/31/", "https://example.org/watch?v=dQw4", "https://example.org/bad-%ZZ-code", "Not"] {
            XCTAssertNil(words(address), address)
        }
        XCTAssertEqual(words("https://example.org/a-" + String(repeating: "b", count: 300))?.count, 200)
    }
    func testLinksWithTheSameWordsCanBeToldApart() {
        let items = ["https://example.org/kent-notes?a=1", "https://example.org/kent-notes?a=2", "https://www.example.com/", "https://example.com/watch?v=1", "kötü değer"]
        let entries = WorkReadingQueue.entries(items, locale: Locale(identifier: "en_US"))
        XCTAssertEqual(entries.map(\.address), items)
        XCTAssertEqual(entries.map(\.headline), ["Kent notes", "Kent notes", "example.com", "example.com", "—"])
        XCTAssertEqual(entries.map(\.detail), ["example.org/kent-notes?a=1", "example.org/kent-notes?a=2", "", "/watch?v=1", "kötü değer"])
        XCTAssertNil(entries[4].url)
    }
    func testLinksWithTheSameWordsKeepTheirSite() {
        let items = ["https://example.org/kent-notes?a=1", "https://example.org/kent-notes", "https://www.example.org/kent-notes", "http://example.org/kent-notes", "https://example.com/kent-notes"]
        let entries = WorkReadingQueue.entries(items, locale: Locale(identifier: "en_US"))
        XCTAssertEqual(entries.map(\.detail), ["example.org/kent-notes?a=1", items[1], items[2], items[3], "example.com"])
    }
    func testOpenedLinkIsTheOneThatIsRead() throws {
        let items = ["https://example.org/a", "https://example.org/b", "https://example.org/c"]
        let entries = WorkReadingQueue.entries(items)
        var turn = WorkReadingQueue.Turn()
        XCTAssertNil(turn.order([]))
        XCTAssertEqual(turn.order(entries)?.next.address, items[0])
        turn.open(items[1])
        XCTAssertEqual(turn.order(entries)?.next.address, items[1])
        XCTAssertEqual(turn.order(entries)?.waiting.map(\.address), [items[0], items[2]])
        let rest = try XCTUnwrap(turn.read(items[1], in: items))
        XCTAssertEqual(rest.items, [items[0], items[2]])
        XCTAssertEqual(turn.order(WorkReadingQueue.entries(rest.items))?.next.address, items[0])
        XCTAssertEqual(turn.restore(rest.removal, in: rest.items), items)
        XCTAssertEqual(turn.order(entries)?.next.address, items[1])
        XCTAssertNil(turn.read("https://example.org/none", in: items))
    }
    func testNewLinksGoToTheEndOnce() {
        let old = ["https://example.org/a"]
        let list = WorkReadingQueue.adding(["https://example.org/b", "file:///etc", old[0], "https://example.org/b"], to: old)
        XCTAssertEqual(list.items, old + ["https://example.org/b"])
        XCTAssertEqual(list.added, ["https://example.org/b"])
        XCTAssertEqual(list.known, "https://example.org/b")
        XCTAssertNil(WorkReadingQueue.adding(["ftp://example.org/"], to: old).known)
    }
    /// What VoiceOver says about the example is what stands on the card.
    @MainActor func testExampleLinksCarryTheSpokenNames() {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            let entries = WorkReadingQueue.entries(Tile(Record(kind: .reading), preview: true, example: true).workItems)
            XCTAssertEqual(entries.map(\.headline), english ? ["Color in daylight", "City sketches"] : ["Gün ışığında renk", "Kent çizimleri"])
            XCTAssertTrue(entries.allSatisfy { $0.url != nil })
        }
    }
    /// A layout from before with every place taken still shows each name.
    @MainActor func testStoredNamesStay() {
        let names = (1...12).map { "Kestirme \($0)" }
        let first = Tile(Record(kind: .shortcut), preview: true)
        first.workItems = names
        XCTAssertEqual(Tile(first.record, preview: true).workItems, names)
        XCTAssertEqual(WorkSceneGrid(names.count).count, names.count)
        XCTAssertNil(WorkSceneGrid(names.count).spare)
    }
}
