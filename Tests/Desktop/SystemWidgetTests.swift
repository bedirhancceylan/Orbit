import XCTest
import AppKit
@testable import Desk

/// Orbit's side of the widgets in the gallery of macOS.
final class SystemWidgetTests: XCTestCase {
    /// The names are heard on the whole Mac. These tests speak on a channel of their own.
    override func setUp() { WidgetOrder.channel = "local.kiyi.desktop.test.\(UUID().uuidString)." }
    override func tearDown() { WidgetOrder.channel = "local.kiyi.desktop.widget." }

    private func folder() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true) }

    @MainActor func testTheFileIsWrittenOnlyForAVisibleChange() throws {
        let place = folder()
        defer { try? FileManager.default.removeItem(at: place) }
        var drawn: [SystemWidget] = []
        let bridge = WidgetBridge(folder: place) { drawn.append($0) }
        var feed = WidgetFeed.sample(.now)
        bridge.publish(feed)
        XCTAssertEqual(drawn, SystemWidget.allCases)
        XCTAssertEqual(WidgetFeed.read(try Data(contentsOf: bridge.file)), feed)
        let mode = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: bridge.file.path)[.posixPermissions] as? NSNumber)
        XCTAssertEqual(mode.intValue, 0o600, "Nobody else on this Mac reads it")
        drawn = []
        feed.written += 5
        bridge.publish(feed)
        XCTAssertEqual(drawn, [])
        feed.tasks[1].done = true
        bridge.publish(feed)
        XCTAssertEqual(drawn, [.tasks])
        XCTAssertEqual(WidgetFeed.read(try Data(contentsOf: bridge.file))?.tasks[1].done, true)
    }

    /// The real way of a click: a name in the notification system of macOS.
    @MainActor func testButtonsArriveAndOldOnesAreNotHeard() throws {
        let place = folder()
        defer { try? FileManager.default.removeItem(at: place) }
        let bridge = WidgetBridge(folder: place) { _ in }
        var heard: [WidgetOrder] = []
        bridge.obey = { heard.append($0) }
        var feed = WidgetFeed.sample(.now)
        bridge.publish(feed)
        func post(_ order: WidgetOrder) {
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(order.name as CFString), nil, nil, true)
            RunLoop.main.run(until: .now + 0.2)
        }
        let second = WidgetOrder.start(feed.recent[1].mark), task = feed.tasks[0]
        post(second)
        post(.pause)
        XCTAssertEqual(heard, [second], "Nothing runs, so there is nothing to pause")
        feed.session = .init(topic: feed.recent[1], ends: .now + 1500, left: 1500, total: 1500)
        bridge.publish(feed)
        post(second)
        post(.pause)
        post(.task(task.id, done: task.done))
        post(.task(task.id, done: !task.done))
        post(.task(UUID(), done: true))
        XCTAssertEqual(heard, [second, .pause, .task(task.id, done: !task.done)])
    }

    /// The cards are covered while the disk is full. The widgets cannot show the cover, so they show nothing.
    @MainActor func testAFullDiskNeverKeepsPrivateWidgetsInSight() throws {
        let place = folder()
        defer { try? FileManager.default.removeItem(at: place) }
        var drawn: [SystemWidget] = []
        let bridge = WidgetBridge(folder: place) { drawn.append($0) }
        let open = WidgetFeed.sample(.now)
        bridge.publish(open)
        drawn = []
        bridge.store = { _, _ in throw CocoaError(.fileWriteOutOfSpace) }
        var other = open
        other.tasks[1].done = true
        bridge.publish(other)
        XCTAssertEqual(drawn, [])
        XCTAssertEqual(WidgetFeed.read(try Data(contentsOf: bridge.file)), open, "An open state only waits for the disk")
        var covered = open
        covered.cover([.tasks])
        bridge.publish(covered)
        XCTAssertFalse(FileManager.default.fileExists(atPath: bridge.file.path))
        XCTAssertEqual(drawn, SystemWidget.allCases)
        XCTAssertEqual(bridge.uncovered, open, "Its readings come back with the disk")
        drawn = []
        bridge.publish(covered)
        XCTAssertEqual(drawn, [], "Nothing is drawn again and again")
        bridge.store = { try $0.write(to: $1, options: .atomic) }
        bridge.publish(covered)
        XCTAssertEqual(WidgetFeed.read(try Data(contentsOf: bridge.file)), covered)
    }

    /// The question whether Orbit runs, and its goodbye.
    @MainActor func testOrbitAnswersWhileItRunsAndSaysGoodbye() throws {
        let place = folder()
        defer { try? FileManager.default.removeItem(at: place) }
        var drawn: [SystemWidget] = []
        let bridge = WidgetBridge(folder: place) { drawn.append($0) }
        bridge.leave()
        XCTAssertFalse(FileManager.default.fileExists(atPath: bridge.file.path), "Nothing was shown yet")
        bridge.publish(.sample(.now))
        let old = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: bridge.file.path)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(WidgetOrder.call as CFString), nil, nil, true)
        RunLoop.main.run(until: .now + 0.3)
        let stamp = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: bridge.file.path)[.modificationDate] as? Date)
        XCTAssertGreaterThan(stamp, old)
        drawn = []
        bridge.leave()
        XCTAssertEqual(drawn, [.nova, .tasks])
        XCTAssertEqual(WidgetFeed.read(try Data(contentsOf: bridge.file))?.closed, true)
    }

    /// macOS draws the widgets of one app one after the other.
    @MainActor func testThePressedWidgetIsDrawnFirst() throws {
        let place = folder()
        defer { try? FileManager.default.removeItem(at: place) }
        var drawn: [SystemWidget] = []
        let bridge = WidgetBridge(folder: place) { drawn.append($0) }
        bridge.patience = 0.1
        var feed = WidgetFeed.sample(.now)
        bridge.publish(feed)
        drawn = []
        func press(_ order: WidgetOrder, _ change: (inout WidgetFeed) -> Void) {
            bridge.pressed = order.widget
            change(&feed)
            bridge.publish(feed)
            bridge.pressed = nil
        }
        // The real way of a click, through the notification system of macOS.
        bridge.obey = { _ in
            feed.session = .init(topic: feed.recent[1], ends: .now + 1500, left: 1500, total: 1500)
            bridge.publish(feed)
        }
        let start = WidgetOrder.start(feed.recent[1].mark)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(start.name as CFString), nil, nil, true)
        let end = Date.now + 3
        while drawn.isEmpty, Date.now < end { RunLoop.main.run(until: .now + 0.01) }
        XCTAssertEqual(drawn, [.nova])
        RunLoop.main.run(until: .now + 0.4)
        XCTAssertEqual(drawn, [.nova, .study])
        drawn = []
        press(.pause) { $0.session?.ends = nil }
        press(.task(feed.tasks[1].id, done: true)) { $0.tasks[1].done = true }
        XCTAssertEqual(drawn, [.nova, .tasks])
        bridge.leave()
        XCTAssertEqual(drawn.filter { $0 == .study }, [.study], "Orbit quits, nothing waits any more")
        RunLoop.main.run(until: .now + 0.4)
        XCTAssertEqual(drawn.filter { $0 == .study }, [.study])
    }

    /// Orbit's own data in the shape of the widgets.
    @MainActor func testTheFeedShowsWhatOrbitKnows() throws {
        let s = GapWindowTests.Scenario(), desk = s.desk
        for (days, topic) in [(1.0, "CS 301"), (0.1, "CS 310")] {
            let id = UUID(), start = s.now - days * 86400
            desk.focus.archive.sessions[id] = FocusEntry(id: id, widget: id, label: topic, started: start, spans: [.init(start: start, end: start + 1800)], completed: true)
        }
        desk.focus.archive.goal = 90
        var feed = desk.widgetFeed(at: s.now)
        XCTAssertEqual(feed.goal, 90)
        XCTAssertEqual(feed.days.count, 7)
        XCTAssertEqual(feed.recent.map(\.name), ["CS 310", "CS 301"])
        XCTAssertNil(feed.ready)
        desk.setGapTopic(s.tile, "CS 310")
        feed = desk.widgetFeed(at: s.now)
        XCTAssertEqual(feed.ready, .init(name: "CS 310", slot: 1), "A plain start says which topic it gets")
        XCTAssertEqual(try XCTUnwrap(feed.readyUntil).timeIntervalSince(s.now), 7200, accuracy: 1)
        XCTAssertEqual(feed.today(s.now).pieces, [.init(topic: .init(name: "CS 310", slot: 1), seconds: 1800)])
        XCTAssertNil(feed.session)
        XCTAssertTrue(feed.tasks.isEmpty)
        desk.setGapTopic(s.tile, "CS 301")
        XCTAssertTrue(s.start())
        s.advance(600)
        s.update()
        feed = desk.widgetFeed(at: s.now)
        XCTAssertEqual(feed.session, .init(topic: .init(name: "CS 301", slot: 0), ends: s.now + 900, left: 900, total: 1500))
        XCTAssertEqual(feed.today(s.now).pieces.map(\.seconds), [1800, 600])
        // The widget goes on alone exactly as Orbit does.
        s.advance(300)
        s.update()
        XCTAssertTrue(SystemWidget.allCases.allSatisfy { $0.same(feed.at(s.now), desk.widgetFeed(at: s.now)) })
        XCTAssertTrue(desk.pauseGap(s.tile))
        XCTAssertNil(desk.widgetFeed(at: s.now).session?.ends)
        XCTAssertEqual(desk.widgetFeed(at: s.now).session?.left ?? 0, 600, accuracy: 0.01)
    }

    /// One topic in two spellings is one row, one colour and no reason for new pictures.
    @MainActor func testSpellingsOfOneTopicStandTogether() throws {
        let s = GapWindowTests.Scenario(), desk = s.desk
        for (minutes, topic) in [(180.0, "cs 301"), (120, "CS 310"), (60, "CS 301")] {
            let id = UUID(), start = s.now - minutes * 60
            desk.focus.archive.sessions[id] = FocusEntry(id: id, widget: id, label: topic, started: start, spans: [.init(start: start, end: start + 1200)], completed: true)
        }
        let feed = desk.widgetFeed(at: s.now)
        XCTAssertEqual(feed.recent.map(\.name), ["CS 301", "CS 310"])
        XCTAssertEqual(Set(feed.days.flatMap(\.topics).map { $0.topic.name }), ["CS 301", "CS 310"])
    }

    /// A forgotten pause never stands in front of the session that ran last.
    @MainActor func testOfTwoPausedSessionsTheLastOneCounts() throws {
        let s = GapWindowTests.Scenario(), desk = s.desk, study = Tile(PanelID.timer.record())
        study.setStudyMode(true)
        s.register(study)
        desk.setGapTopic(s.tile, "CS 301")
        XCTAssertTrue(s.start())
        s.advance(60)
        s.update()
        XCTAssertTrue(desk.pauseGap(s.tile))
        XCTAssertEqual(desk.widgetFeed(at: s.now).session?.topic.name, "CS 301")
        desk.focus.start(tile: study, label: "Fizik", minutes: 25)
        s.advance(60)
        desk.focus.update(study, at: s.now)
        desk.focus.pauseCounter(study)
        XCTAssertTrue(study.timer.paused)
        XCTAssertEqual(desk.widgetFeed(at: s.now).session?.topic.name, "Fizik")
    }

    /// The gallery offers Nova to everybody, also without its card on the desktop.
    @MainActor func testStartWithoutTheCardLeadsToItsPlaceInTheCatalog() throws {
        let place = folder()
        defer { try? FileManager.default.removeItem(at: place) }
        let desk = Desktop(file: LayoutFile(url: place.appendingPathComponent("layout.json")))
        desk.widgets = WidgetBridge(folder: place) { _ in }
        desk.hasStarted = true
        defer { desk.hasStarted = false }
        desk.refreshWidgets()
        desk.tab = .desktop
        desk.obey(.start(nil))
        XCTAssertEqual(desk.query, SystemWidget.nova.title)
        XCTAssertEqual(desk.tab, .all)
    }

    /// Behind a password the widgets are empty too.
    @MainActor func testAPasswordEmptiesTheWidgets() throws {
        let place = folder()
        defer { try? FileManager.default.removeItem(at: place) }
        var drawn: [SystemWidget] = []
        let bridge = WidgetBridge(folder: place) { drawn.append($0) }
        bridge.publish(.sample(.now))
        drawn = []
        bridge.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: bridge.file.path))
        XCTAssertEqual(drawn, SystemWidget.allCases)
        bridge.publish(.sample(.now))
        XCTAssertTrue(FileManager.default.fileExists(atPath: bridge.file.path), "The next start fills them again")
    }

    /// The name of a linked reminder is never written into a file of Orbit.
    @MainActor func testLinkedRemindersStayWithoutAName() throws {
        let s = GapWindowTests.Scenario(), card = Tile(PanelID.three.record())
        s.register(card)
        var board = StudyBoard()
        board.add("Write report", course: "Physics", now: s.now)
        board.add("Secret", course: "Private", now: s.now, remoteID: "x")
        card.studyBoard = board
        let feed = s.desk.widgetFeed(at: s.now)
        XCTAssertEqual(feed.tasks.map(\.title), ["Write report", ""])
        XCTAssertEqual(feed.tasks.map(\.own), [true, false])
        XCTAssertFalse(String(decoding: try XCTUnwrap(feed.data()), as: UTF8.self).contains("Secret"))
    }

    /// A click on a widget is the same click as on the card.
    @MainActor func testOrdersWorkOnTheRealCards() throws {
        let place = folder()
        defer { try? FileManager.default.removeItem(at: place) }
        let s = GapWindowTests.Scenario(), desk = s.desk
        let id = UUID(), start = s.now - 3600
        desk.focus.archive.sessions[id] = FocusEntry(id: id, widget: id, label: "CS 310", started: start, spans: [.init(start: start, end: start + 1800)], completed: true)
        let card = Tile(PanelID.three.record())
        s.register(card)
        var board = StudyBoard()
        board.add("Write report", course: "", now: s.now)
        card.studyBoard = board
        desk.widgets = WidgetBridge(folder: place) { _ in }
        desk.hasStarted = true
        defer { desk.hasStarted = false }
        desk.refreshWidgets()
        let task = card.studyBoard.rows[0].id
        desk.obey(.task(task, done: true))
        XCTAssertNotNil(card.studyBoard.rows[0].finished)
        XCTAssertEqual(desk.widgets?.feed?.tasks.first?.done, true)
        desk.obey(.task(task, done: true))
        XCTAssertNotNil(card.studyBoard.rows[0].finished, "The second click came from the same picture")
        let go = WidgetOrder.start(try XCTUnwrap(desk.widgets?.feed?.recent.first?.mark))
        desk.obey(go)
        XCTAssertTrue(s.tile.timer.running)
        XCTAssertEqual(s.tile.gapTopic(at: s.now), "CS 310")
        XCTAssertEqual(desk.widgets?.feed?.session?.topic.name, "CS 310")
        desk.obey(go)
        XCTAssertTrue(s.tile.timer.running, "The feed no longer offers a start")
        s.advance(60)
        s.update()
        desk.obey(.pause)
        XCTAssertTrue(s.tile.timer.paused)
        desk.obey(.resume)
        XCTAssertTrue(s.tile.timer.running)
        desk.writable = false
        desk.obey(.pause)
        XCTAssertTrue(s.tile.timer.running, "A read-only desktop changes nothing")
        // Quitting pauses the session first, so no widget goes on counting.
        desk.writable = true
        desk.focus.sleep(desk.items)
        desk.closeWidgets()
        let last = try XCTUnwrap(WidgetFeed.read(try Data(contentsOf: XCTUnwrap(desk.widgets?.file))))
        XCTAssertEqual(last.closed, true)
        XCTAssertEqual(last.session?.topic.name, "CS 310")
        XCTAssertNil(last.session?.ends)
        XCTAssertEqual(last.session?.check, true, "Orbit asks for the free time again after a break of this kind")
        // The next start remembers what stood there.
        XCTAssertEqual(WidgetBridge(folder: place) { _ in }.remembered, last)
    }

    /// Without its card a widget leads to the catalog, which knows the same name.
    @MainActor func testEveryWidgetFindsItsCardInTheCatalog() {
        let desk = Desktop(file: LayoutFile(url: folder())), previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            for kind in SystemWidget.allCases {
                XCTAssertFalse(desk.catalog(kind.title, group: .all).isEmpty, kind.title)
                XCTAssertNil(desk.card(for: kind))
            }
        }
        let s = GapWindowTests.Scenario(), tasks = Tile(PanelID.three.record()), day = Tile(PanelID.day.record()), date = Tile(PanelID.countdown.record()), limits = Tile(PanelID.limits.record())
        [tasks, day, date, limits].forEach(s.register)
        XCTAssertTrue(s.desk.card(for: .nova) === s.tile)
        XCTAssertTrue(s.desk.card(for: .tasks) === tasks)
        XCTAssertTrue(s.desk.card(for: .day) === day)
        XCTAssertTrue(s.desk.card(for: .countdown) === date)
        XCTAssertTrue(s.desk.card(for: .limits) === limits)
        // The earliest date is the one on the widget, with the name on its card.
        XCTAssertEqual(s.desk.widgetFeed(at: s.now).targets.map(\.title), [orbitText("Yılbaşı", "New Year")])
        let event = Tile(Record(kind: .countdown))
        event.options["target"] = String(s.now.timeIntervalSince1970 + 3600)
        event.options["title"] = " Final "
        s.register(event)
        XCTAssertEqual(s.desk.widgetFeed(at: s.now).targets.first?.title, "Final")
        XCTAssertTrue(s.desk.card(for: .countdown) === event)
        day.options["pZone"] = "Asia/Tokyo"
        XCTAssertEqual(s.desk.widgetFeed(at: s.now).place, "Asia/Tokyo")
        // Before the desktop is ready the click waits.
        s.desk.answer(SystemWidget.day.link)
        XCTAssertEqual(s.desk.widgetRequest?.link, SystemWidget.day.link)
    }

    /// Two displays: the list counts from the top of the main one, windows from its bottom.
    func testPlacesOfTheWidgetsOfMacOS() {
        func row(_ owner: pid_t, _ level: Int, _ x: Double, _ y: Double, _ w: Double, _ h: Double) -> [String: Any] {
            [kCGWindowOwnerPID as String: owner, kCGWindowLayer as String: level, kCGWindowBounds as String: ["X": x, "Y": y, "Width": w, "Height": h]]
        }
        let level = SystemPlaces.level
        XCTAssertEqual(level, Int(CGWindowLevelForKey(.desktopIconWindow)) + 2)
        let rows = [row(7, level, 8, 38, 180, 180), row(7, level, 1912, -500, 360, 180), row(7, 21, 0, 0, 1920, 1080), row(9, level, 8, 38, 180, 180), row(7, level, 0, 0, 40, 40), ["x": 1]]
        XCTAssertEqual(SystemPlaces.rects(rows, owner: 7, height: 1080), [CGRect(x: 16, y: 870, width: 164, height: 164), CGRect(x: 1920, y: 1408, width: 344, height: 164)])
    }
}
