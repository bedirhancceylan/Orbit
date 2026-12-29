import XCTest
@testable import Desk

final class DeveloperHandoffTests: XCTestCase {
    @MainActor func testLivePomodoroAndPausedBreakVetoRestartBeforeAutosave() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = LayoutFile(url: dir.appendingPathComponent("layout.json"))
        let desk = Desktop(file: file)
        desk.restore()
        let tile = Tile(Record(kind: .pomodoro))
        desk.track(tile, restoring: true)
        XCTAssertTrue(desk.prepareForDeveloperUpdate())
        let original = try Data(contentsOf: file.url)
        let now = Date()
        for elapsed in [12.5, 25 * 60 + 5.0] {
            ClockRun(tile.options).toggle(now, options: &tile.options)
            XCTAssertTrue(ClockRun(tile.options).running)
            XCTAssertFalse(desk.prepareForDeveloperUpdate())
            ClockRun(tile.options).toggle(now.addingTimeInterval(elapsed), options: &tile.options)
            XCTAssertFalse(ClockRun(tile.options).running)
            XCTAssertEqual(ClockRun(tile.options).offset, elapsed, accuracy: 0.001)
            XCTAssertFalse(desk.prepareForDeveloperUpdate())
            XCTAssertEqual(try Data(contentsOf: file.url), original)
            ClockRun.reset(&tile.options)
        }
        XCTAssertTrue(desk.prepareForDeveloperUpdate())
    }

    @MainActor func testLiveStateAndFailedFlushVetoRestart() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = LayoutFile(url: dir.appendingPathComponent("layout.json"))
        let desk = Desktop(file: file)
        XCTAssertFalse(desk.prepareForDeveloperUpdate())
        desk.restore()
        let tile = Tile(PanelID.timer.record())
        desk.track(tile, restoring: true)
        tile.timer.start(minutes: 25, at: Date())
        XCTAssertFalse(desk.prepareForDeveloperUpdate())
        tile.timer.toggle(at: Date())
        XCTAssertFalse(desk.prepareForDeveloperUpdate())
        tile.timer.reset()
        tile.options["elapsed"] = "1.5"
        XCTAssertFalse(desk.prepareForDeveloperUpdate())
        tile.options.removeValue(forKey: "elapsed")
        tile.label = "first"
        XCTAssertTrue(desk.prepareForDeveloperUpdate())
        XCTAssertEqual(try file.read().first?.label, "first")
        file.inject = { _ in throw LayoutFile.Problem.full }
        tile.label = "unsaved"
        XCTAssertFalse(desk.prepareForDeveloperUpdate())
        XCTAssertEqual(try LayoutFile(url: file.url).read().first?.label, "first")
        file.inject = nil
        XCTAssertTrue(desk.prepareForDeveloperUpdate())
        XCTAssertEqual(try file.read().first?.label, "unsaved")
    }
}
