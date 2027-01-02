import XCTest
import Engine
@testable import Desk

private final class TopicClock {
    var date = Date(timeIntervalSince1970: 1_798_449_647)
    private var elapsed = 0.0

    func advance(_ seconds: Double) {
        date.addTimeInterval(seconds)
        elapsed += seconds
    }

    func store() -> FocusStore {
        let store = FocusStore()
        store.now = { self.date }
        store.reading = { ClockReading(continuous: self.elapsed, awake: self.elapsed) }
        store.archive.timeZone = "Europe/Istanbul"
        store.announce = { _, _ in }
        store.cancelAlert = { _ in }
        return store
    }

    func timer(work: Int = 60, rest: Int = 3) -> Tile {
        let tile = Tile(PanelID.timer.record())
        tile.timer.tone = .silent
        tile.setStudyMode(true)
        tile.configureStudy(work: work, rest: rest)
        return tile
    }
}

final class TopicHistoryTests: XCTestCase {
    func testChangingRunningAndPausedTopicsPreservesPriorIntervalsIncludingLiveSeconds() throws {
        let clock = TopicClock(), store = clock.store(), tile = clock.timer()
        store.setTopic("CS 201", for: tile)
        store.toggle(tile)
        let id = try XCTUnwrap(tile.timer.runID)
        clock.advance(11)
        store.update(tile, at: clock.date)
        clock.advance(3.25)
        XCTAssertEqual(store.summary().today, ["CS 201": 14.25])
        store.setTopic("  Algoritmalar\n", for: tile)
        XCTAssertEqual(tile.timer.runID, id)
        XCTAssertEqual(tile.timer.remaining(at: clock.date), 45.75)
        XCTAssertEqual(store.day(clock.date), ["CS 201": 14.25])
        XCTAssertEqual(store.summary().today, ["CS 201": 14.25])

        clock.advance(0.75)
        store.toggle(tile)
        XCTAssertTrue(tile.timer.paused)
        clock.advance(120)
        store.setTopic("Çizgeler", for: tile)
        XCTAssertEqual(store.day(clock.date), ["CS 201":14.25, "Algoritmalar":0.75])
        XCTAssertEqual(tile.timer.remaining(at: clock.date), 45)
        store.toggle(tile)
        clock.advance(45)
        store.update(tile, at: clock.date)
        XCTAssertEqual(store.archive.sessions[id]?.label, "Çizgeler")
        XCTAssertEqual(store.archive.sessions[id]?.seconds, 60)
        XCTAssertEqual(store.archive.completedCount, 1)

        tile.acknowledge()
        store.toggle(tile)
        XCTAssertTrue(tile.studyBreak)
        clock.advance(3)
        store.update(tile, at: clock.date)
        tile.acknowledge()
        store.toggle(tile)
        clock.advance(1)
        XCTAssertEqual(store.day(clock.date), ["CS 201":14.25, "Algoritmalar":0.75, "Çizgeler":46])
        XCTAssertEqual(store.archive.sessions.count, 2)
    }

    func testChangeAfterCompletionOrDuringBreakAppliesOnlyToNextWork() throws {
        enum Moment: CaseIterable { case ringing, finished, resting, pausedRest }
        for moment in Moment.allCases {
            let clock = TopicClock(), store = clock.store(), tile = clock.timer(work: 7)
            store.setTopic("Fizik", for: tile)
            store.toggle(tile)
            let first = try XCTUnwrap(tile.timer.runID)
            clock.advance(7)
            store.update(tile, at: clock.date)
            XCTAssertTrue(tile.timer.ringing)
            if moment == .ringing { store.setTopic("Kimya", for: tile) }
            tile.acknowledge()
            if moment == .finished { store.setTopic("Kimya", for: tile) }
            store.toggle(tile)
            XCTAssertTrue(tile.studyBreak)
            let rest = try XCTUnwrap(tile.timer.runID)
            clock.advance(1)
            if moment == .resting { store.setTopic("Kimya", for: tile) }
            if moment == .pausedRest {
                store.toggle(tile)
                XCTAssertTrue(tile.timer.paused)
                store.setTopic("Kimya", for: tile)
                clock.advance(15)
                store.toggle(tile)
            }
            clock.advance(2)
            store.update(tile, at: clock.date)
            XCTAssertEqual(store.day(clock.date), ["Fizik": 7], "\(moment)")
            XCTAssertEqual(store.archive.sessions[first]?.label, "Fizik")
            XCTAssertNil(store.archive.sessions[rest])
            tile.acknowledge()
            store.toggle(tile)
            clock.advance(2)
            XCTAssertEqual(store.day(clock.date), ["Fizik": 7, "Kimya": 2], "\(moment)")
            XCTAssertEqual(store.archive.completedCount, 1)
        }
    }

    func testLiveTurnSplitAtLocalMidnightExcludesPauseAndFutureDays() throws {
        let clock = TopicClock(), store = clock.store(), tile = clock.timer()
        let midnight = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-27T21:00:00Z"))
        clock.date = midnight - 8
        store.setTopic("CS 306", for: tile)
        store.toggle(tile)
        clock.advance(7)
        XCTAssertEqual(store.day(clock.date), ["CS 306": 7])
        clock.advance(4)
        XCTAssertEqual(store.day(midnight - 3600), ["CS 306": 8])
        XCTAssertEqual(store.day(midnight), ["CS 306": 3])
        XCTAssertEqual(store.summary().week, ["CS 306": 11])
        store.toggle(tile)
        clock.advance(3600)
        store.toggle(tile)
        clock.advance(5)
        XCTAssertEqual(store.day(midnight), ["CS 306": 8])
        XCTAssertEqual(store.day(midnight - 1), ["CS 306": 8])
        XCTAssertTrue(store.day(midnight + 86400).isEmpty)
    }

    func testHistoricalDaysUseCalendarBoundariesOnBothDSTTransitions() throws {
        let clock = TopicClock(), store = clock.store()
        for (zone, stamp, hours) in [("America/New_York", "2026-03-08T05:00:00Z", 23), ("America/New_York", "2026-11-01T04:00:00Z", 25),
                                     ("Africa/Cairo", "2026-04-23T22:00:00Z", 23), ("Africa/Cairo", "2026-10-28T21:00:00Z", 25),
                                     ("America/Santiago", "2026-09-06T04:00:00Z", 23)] {
            store.archive = FocusArchive(timeZone: zone)
            let start = try XCTUnwrap(ISO8601DateFormatter().date(from: stamp))
            let end = start + Double(hours * 3600)
            let row = FocusEntry(id: UUID(), widget: UUID(), label: "Tarih", started: start - 2,
                                 spans: [.init(start: start - 2, end: start + 3),
                                         .init(start: end - 5, end: end + 7)])
            XCTAssertTrue(store.archive.complete(row))
            XCTAssertEqual(store.day(start), ["Tarih": 8], stamp)
            XCTAssertEqual(store.day(end), ["Tarih": 7], stamp)
        }
    }

    /// In Cairo 24 April 2026 began at one o'clock. On that day and six days later every other day looked
    /// empty, and the day itself was missing one week later.
    func testADayWithoutMidnightHidesNoOtherDay() throws {
        for (zone, stamp) in [("Africa/Cairo", "2026-04-24T12:00:00Z"), ("America/Santiago", "2026-09-06T12:00:00Z")] {
            let noon = try XCTUnwrap(ISO8601DateFormatter().date(from: stamp)), store = FocusStore()
            var archive = FocusArchive(timeZone: zone)
            for offset in -14...15 {
                let start = noon + Double(offset) * 86400
                XCTAssertTrue(archive.complete(.init(id: UUID(), widget: UUID(), label: "CS", started: start, spans: [.init(start: start, end: start + 600)])))
            }
            store.archive = archive
            for today in 0...15 {
                let now = noon + Double(today) * 86400 + 3600
                store.now = { now }
                store.weekPage = nil
                for back in 0...14 {
                    let day = now - Double(back) * 86400
                    XCTAssertEqual(store.day(day), ["CS": 600], "\(zone), day \(today), \(back) back")
                    XCTAssertEqual(store.entries(on: day).count, 1)
                }
                XCTAssertEqual(archive.totals(through: now, days: 7), ["CS": 4200])
                let page = store.week(containing: now)
                XCTAssertEqual(page.dates, page.dates.map(archive.calendar.startOfDay(for:)))
            }
        }
    }

    func testLegacyTopicsMergeAcrossCaseAndWhitespaceWithoutDuplicatingOverlaps() throws {
        // Encode the original archive fields only, independent of new defaults.
        struct OldFocus: Encodable {
            let sessions: [UUID: FocusEntry]
            let pots: [Int] = []
            let timeZone = "Europe/Istanbul"
        }
        struct OldLayout: Encodable {
            let version = 2
            let items: [Record] = []
            let board = OrbitBoard([])
            let focus: OldFocus
        }
        let clock = TopicClock(), store = clock.store()
        let start = clock.date - 120
        func entry(_ label: String, _ offset: Double, _ duration: Double) -> FocusEntry {
            let date = start + offset
            return FocusEntry(id: UUID(), widget: UUID(), label: label, started: date,
                              spans: [.init(start: date, end: date + duration)], completed: true)
        }
        let a = entry("  CS 201\n", 0, 24), b = entry("cs 201", 20, 10), c = entry("MAT", 40, 10)
        let old = OldLayout(focus: OldFocus(sessions: [a.id: a, b.id: b, c.id: c]))
        let data = try JSONEncoder().encode(old)
        store.archive = try XCTUnwrap(LayoutFile.decode(data).focus)
        let totals = store.day(clock.date)
        XCTAssertEqual(totals.count, 2)
        XCTAssertEqual(totals["MAT"], 10)
        XCTAssertEqual(totals.values.reduce(0, +), 40)
        XCTAssertEqual(Set(store.recentTopics().map { $0.lowercased() }), ["cs 201", "mat"])
        XCTAssertEqual(store.recentTopics().count, 2)
        XCTAssertEqual(store.archive.completedCount, 3)
        XCTAssertFalse(store.correct(c.id, label: "CS 201", seconds: 0))
        XCTAssertTrue(store.correct(c.id, label: "CS 201", seconds: 7))
        XCTAssertEqual(store.day(clock.date).count, 1)
        XCTAssertEqual(store.day(clock.date).values.first, 37)
        XCTAssertEqual(store.recentTopics().map { $0.lowercased() }, ["cs 201"])
        XCTAssertEqual(store.archive.completedCount, 3)
        XCTAssertTrue(store.archive.validForStorage)
    }

    func testInterruptedTurnReloadsFromDiskThenRenamesAndCorrectsPausedTime() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("OrbitTopics-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("layout.json")
        let clock = TopicClock(), store = clock.store(), tile = clock.timer()
        store.setTopic("Veri", for: tile)
        store.toggle(tile)
        let id = try XCTUnwrap(tile.timer.runID)
        clock.advance(12)
        store.update(tile, at: clock.date)
        store.setTopic("Veri yapıları", for: tile)
        let rows = [tile.record]
        try LayoutFile(url: url).commit(.init(items: rows, preferences: nil, board: OrbitBoard(rows), focus: store.archive))

        clock.advance(3600)
        let saved = try XCTUnwrap(LayoutFile(url: url).load())
        let recovered = clock.store(), restored = Tile(try XCTUnwrap(saved.items.first))
        recovered.archive = try XCTUnwrap(saved.focus)
        recovered.update(restored, at: clock.date, restoring: true)
        XCTAssertTrue(restored.timer.paused)
        XCTAssertEqual(restored.timer.runID, id)
        XCTAssertEqual(recovered.day(clock.date), ["Veri": 12])
        recovered.setTopic("Ağaçlar", for: restored)
        XCTAssertEqual(recovered.day(clock.date), ["Veri": 12])
        XCTAssertFalse(recovered.correct(id, label: "Ağaçlar", seconds: 60))
        XCTAssertTrue(recovered.correct(id, label: "Ağaçlar", seconds: 8))
        XCTAssertEqual(restored.timer.remaining(at: clock.date), 52)
        XCTAssertEqual(recovered.day(clock.date), ["Veri": 8])
        recovered.toggle(restored)
        clock.advance(52)
        recovered.update(restored, at: clock.date)
        XCTAssertEqual(recovered.day(clock.date), ["Veri":8,"Ağaçlar":52])
        XCTAssertEqual(recovered.archive.sessions.count, 1)
        XCTAssertEqual(recovered.archive.completedCount, 1)
    }
}

extension TopicHistoryTests {
    func testSavedPausedTurnFrom401AdoptsOnlyMissingTopic() throws {
        for original in ["", "MAT 101"] {
            let clock=TopicClock(),source=clock.store(),tile=clock.timer(work:3000)
            tile.label=original
            source.toggle(tile)
            clock.advance(1.375)
            source.toggle(tile)
            let id=try XCTUnwrap(tile.timer.runID)
            // The old settings field edited the next label, leaving the current one unchanged.
            tile.label="CS"
            let restored=Tile(tile.record), store=clock.store()
            store.restore(source.archive)
            store.update(restored,at:clock.date,restoring:true)
            let expected=original.isEmpty ? "CS":original
            XCTAssertEqual(restored.timer,tile.timer)
            XCTAssertEqual(restored.studyLabel,expected)
            XCTAssertEqual(store.archive.sessions[id]?.label,expected)
            XCTAssertEqual(store.day(clock.date),[expected:1.375])
        }
    }

    func testWeekPagesCorrectionsAndArchiveSwap() throws {
        let clock=TopicClock(),store=clock.store(),tile=clock.timer()
        let cal=store.archive.calendar
        let today=cal.startOfDay(for:clock.date)
        let old=try XCTUnwrap(cal.date(byAdding:.day,value:-42,to:today))
        let entry=FocusEntry(id:UUID(),widget:tile.id,label:"CS",started:old-90,spans:[
            .init(start:old-90,end:old+10),.init(start:today,end:today+20)])
        XCTAssertTrue(store.archive.complete(entry))
        XCTAssertEqual(store.day(old),["CS":10])
        XCTAssertEqual(store.week(containing:old).dates.count,7)
        XCTAssertEqual(store.week(containing:today).dates.last,today)
        XCTAssertEqual(store.entries(on:old).map(\.id),[entry.id])
        XCTAssertTrue(store.entries(on:old+90000).isEmpty)
        XCTAssertEqual(store.entries(on:today).map(\.id),[entry.id])
        XCTAssertTrue(store.correct(entry.id,label:"MAT",seconds:95))
        XCTAssertEqual(store.day(old),["MAT":5])
        XCTAssertTrue(store.day(today).isEmpty)
        store.toggle(tile)
        clock.advance(5)
        XCTAssertEqual(store.light,.work)
        store.restore(FocusArchive(timeZone:"Europe/Istanbul"))
        XCTAssertEqual(store.light,.idle)
        XCTAssertTrue(store.recentTopics().isEmpty)
        XCTAssertTrue(store.day(old).isEmpty)
        XCTAssertTrue(store.entries(on:clock.date).isEmpty)
    }
}

extension TopicHistoryTests {
    /// The window was opened on an earlier day from the card. Today led back to that day.
    func testTheHistoryWindowComesBackToToday() throws {
        let clock=TopicClock(),store=clock.store(),cal=store.archive.calendar
        let today=cal.startOfDay(for:clock.date),earlier=try XCTUnwrap(cal.date(byAdding:.day,value:-3,to:today))
        XCTAssertEqual(store.shownDay,today)
        store.showDay(earlier+15*3600)
        XCTAssertEqual(store.shownDay,earlier)
        store.showDay(nil)
        XCTAssertEqual(store.shownDay,today)
        store.showDay(earlier)
        // A click on the bar of today says the same as the button.
        store.showDay(clock.date)
        XCTAssertEqual(store.shownDay,today)
        clock.advance(86400)
        XCTAssertEqual(store.shownDay,cal.startOfDay(for:clock.date),"An open window follows midnight")
    }

    func testMetadataOnlyCorrectionPreservesSubsecondsAndNextTurn() throws {
        let clock=TopicClock(),store=clock.store(),tile=clock.timer()
        store.setTopic("Konu",for:tile)
        store.toggle(tile)
        let id=try XCTUnwrap(tile.timer.runID)
        clock.advance(4.375)
        XCTAssertFalse(store.rename(id,to:"A"))
        store.toggle(tile)
        let spans=store.archive.sessions[id]?.spans
        let remaining=tile.timer.remaining(at:clock.date)
        XCTAssertFalse(store.rename(id,to:"   "))
        XCTAssertTrue(store.rename(id,to:"  İstatistik "))
        XCTAssertEqual(tile.timer.remaining(at:clock.date),remaining)
        XCTAssertEqual(tile.studyLabel,"İstatistik")
        XCTAssertEqual(store.archive.sessions[id]?.spans,spans)
        XCTAssertEqual(store.day(clock.date),["İstatistik":4.375])
        XCTAssertEqual(StudyTopic.key("İstatistik"),StudyTopic.key("istatistik"))
        store.remove(tile)
        tile.reset()
        clock.advance(20)
        store.toggle(tile)
        clock.advance(2)
        XCTAssertEqual(store.day(clock.date),["İstatistik":6.375])
        XCTAssertEqual(store.entries(on:clock.date).count,2)
    }

    func testEnglishDayTallyUsesSingularForms() {
        XCTAssertEqual(FocusHistory.tally(topics:1,sessions:1),"1 topic  ·  1 session")
        XCTAssertEqual(FocusHistory.tally(topics:0,sessions:2),"2 sessions","Unclassified time is not a topic")
    }
}
