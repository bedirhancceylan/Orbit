import XCTest
@testable import Desk

/// What the reminders card says about a record, and how it shares its room.
final class ReminderStageTests: XCTestCase {
    private let turkish = OrbitFormat(choice: .turkish, region: Locale(identifier: "tr_TR"))
    private let english = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
    private var previous = OrbitLanguage.snapshot
    private var local: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    override func setUp() {
        super.setUp()
        previous = OrbitLanguage.snapshot
        OrbitLanguage.snapshot = turkish
    }
    override func tearDown() {
        OrbitLanguage.snapshot = previous
        super.tearDown()
    }

    /// Thursday, 31 December 2026 at 10:00.
    private func now() throws -> Date { try XCTUnwrap(local.date(from: .init(year: 2026, month: 12, day: 31, hour: 10))) }
    private func due(_ days: Int, _ hour: Int? = nil, _ minute: Int = 0, zone: TimeZone? = nil) throws -> DateComponents {
        let day = try XCTUnwrap(local.date(byAdding: .day, value: days, to: now()))
        var parts = local.dateComponents([.year, .month, .day], from: day)
        parts.hour = hour
        parts.minute = hour == nil ? nil : minute
        parts.timeZone = zone
        return parts
    }
    private func item(_ id: String, _ due: DateComponents? = nil, title: String? = nil, list: String = "Kişisel", priority: Int = 0) -> WorkReminderItem {
        .init(id: id, title: title ?? id, due: due, list: list, priority: priority, readOnly: false)
    }

    func testDatesUseTheNearestWord() throws {
        let now = try now()
        func words(_ parts: DateComponents) throws -> (String, String) {
            let tr = try XCTUnwrap(ReminderDue(parts, now: now, format: turkish, local: local))
            let en = try XCTUnwrap(ReminderDue(parts, now: now, format: english, local: local))
            return (tr.large, en.large)
        }
        XCTAssertTrue(try words(due(-1, 16)) == ("Dün 16:00", "Yesterday 4:00 PM"))
        XCTAssertTrue(try words(due(0, 12, 30)) == ("Bugün 12:30", "Today 12:30 PM"))
        XCTAssertTrue(try words(due(1, 16)) == ("Yarın 16:00", "Tomorrow 4:00 PM"))
        // A whole day has no time.
        XCTAssertTrue(try words(due(0)) == ("Bugün", "Today"))
        XCTAssertTrue(try words(due(-6, 9)) == ("25 Ara 09:00", "Dec 25 9:00 AM"))
    }

    func testAnotherYearMovesTheTimeOutOfTheLargeLine() throws {
        let label = try XCTUnwrap(ReminderDue(due(7, 18, 30), now: now(), format: turkish, local: local))
        XCTAssertEqual(label.large, "7 Oca 2027")
        XCTAssertEqual(label.rest, "18:30")
        XCTAssertEqual(label.short, "7 Oca 2027 18:30")
        let near = try XCTUnwrap(ReminderDue(due(1, 18, 30), now: now(), format: turkish, local: local))
        XCTAssertNil(near.rest)
    }

    func testAForeignZoneIsNamedOnlyWhileItsClockDiffers() throws {
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let far = try XCTUnwrap(ReminderDue(due(0, 23, zone: tokyo), now: now(), format: turkish, local: local))
        XCTAssertNotNil(far.zone)
        XCTAssertEqual(far.time, "23:00")
        XCTAssertNil(try XCTUnwrap(ReminderDue(due(0, 23, zone: .gmt), now: now(), format: turkish, local: local)).zone)
        XCTAssertNil(try XCTUnwrap(ReminderDue(due(0, zone: tokyo), now: now(), format: turkish, local: local)).zone)
    }

    func testStatusFollowsOrderChoiceAndTime() throws {
        let now = try now()
        let items = [item("later", try due(1, 16), priority: 5), item("late", try due(-1, 16)), item("open"), item("soon", try due(0, 12), priority: 1)]
        func words(_ chosen: String? = nil, byPriority: Bool = false, _ list: [WorkReminderItem]? = nil) throws -> ReminderWords {
            let sorted = ReminderOrder.sorted(list ?? items, byPriority: byPriority, local: local)
            return ReminderWords(try XCTUnwrap(ReminderStage(sorted, chosen: chosen)), byPriority: byPriority, now: now, format: turkish, local: local)
        }
        XCTAssertEqual(ReminderOrder.sorted(items, byPriority: false, local: local).map(\.id), ["late", "soon", "later", "open"])
        XCTAssertEqual(ReminderOrder.sorted(items, byPriority: true, local: local).map(\.id), ["soon", "later", "late", "open"])
        XCTAssertEqual(try words().status, "Gecikti")
        XCTAssertTrue(try words().late)
        XCTAssertEqual(try words("later").status, "Seçili")
        XCTAssertEqual(try words(byPriority: true).status, "Yüksek öncelik")
        XCTAssertEqual(try words(nil, [items[0]]).status, "Sıradaki")
        XCTAssertEqual(try words(nil, [items[2]]).status, "Tarihsiz")
        XCTAssertNil(try words(nil, [items[2]]).value)
        XCTAssertEqual(try words(nil, [items[0]]).spoken, "Sıradaki, later, Yarın 16:00, Kişisel, Orta öncelik")
        // The priority is said once.
        XCTAssertEqual(try words(byPriority: true).spoken, "Yüksek öncelik, soon, Bugün 12:00, Kişisel")
        // The title of a record without a date is the large line, so it must not be lost for VoiceOver.
        XCTAssertEqual(try words("open").spoken, "Seçili, open, Kişisel")
    }

    func testAChoiceThatIsGoneFallsBackToTheFirst() throws {
        let items = [item("a"), item("b"), item("c")]
        let chosen = try XCTUnwrap(ReminderStage(items, chosen: "b"))
        XCTAssertEqual(chosen.item.id, "b")
        XCTAssertEqual(chosen.rows.map(\.id), ["a", "c"])
        XCTAssertFalse(chosen.first)
        let gone = try XCTUnwrap(ReminderStage([items[0], items[2]], chosen: "b"))
        XCTAssertEqual(gone.item.id, "a")
        XCTAssertTrue(gone.first)
        XCTAssertNil(ReminderStage([], chosen: "a"))
    }

    func testTheQuestionNamesBothDates() throws {
        let old = try due(0, 16)
        let plan = try XCTUnwrap(WorkReminderPlan(now: now(), original: old, local: local))
        let move = ReminderQuestion(identifier: "1", title: "Kitabı iade et", old: old, change: .tomorrow, plan: plan)
        let words = ReminderWords(move, now: try now(), format: turkish, local: local)
        // Never a word like tomorrow: midnight can pass before the answer.
        XCTAssertEqual(words.value, "1 Oca 16:00")
        XCTAssertEqual(words.status + words.kicker, "Eski tarih · 31 Ara 16:00")
        XCTAssertTrue(words.arrow)
        let bare = ReminderQuestion(identifier: "1", title: "Kitabı iade et", old: nil, change: .tomorrow, plan: try XCTUnwrap(WorkReminderPlan(now: now(), original: nil, local: local)))
        XCTAssertEqual(ReminderWords(bare, now: try now(), format: turkish, local: local).status, "Tarihsiz")
        let done = ReminderWords(ReminderQuestion(identifier: "1", title: "Kitabı iade et", old: old, change: .complete, plan: nil), now: try now(), format: turkish, local: local)
        XCTAssertEqual(done.value, "Bitirilsin mi?")
        XCTAssertFalse(done.arrow)
        XCTAssertTrue(done.spoken.contains("Kitabı iade et"))
    }

    func testOnlyAChangeThatChangesSomethingIsOffered() throws {
        let now = try now()
        func ways(_ parts: DateComponents?, at moment: Date? = nil) -> [ReminderChange] {
            ReminderChange.offered(item("1", parts), now: moment ?? now, local: local)
        }
        XCTAssertEqual(ways(try due(1, 16)), [.complete])
        XCTAssertEqual(ways(try due(1)), [.complete])
        // Late, today, later than tomorrow and without a date.
        for parts in [try due(-1, 16), try due(0, 16), try due(0), try due(2, 16), nil] { XCTAssertEqual(ways(parts), [.complete, .tomorrow]) }
        // After midnight the same record is due today.
        XCTAssertEqual(ways(try due(1, 16), at: now + 14 * 3600), [.complete, .tomorrow])
        // Tomorrow is that of its own time zone, where 1 January has just begun.
        let kiritimati = try XCTUnwrap(TimeZone(identifier: "Pacific/Kiritimati"))
        XCTAssertEqual(ways(try due(1, 16, zone: kiritimati)), [.complete, .tomorrow])
        XCTAssertEqual(ways(try due(2, 16, zone: kiritimati)), [.complete])
        let locked = WorkReminderItem(id: "1", title: "1", due: try due(0, 16), list: "", priority: 0, readOnly: true)
        XCTAssertEqual(ReminderChange.offered(locked, now: now, local: local), [])
    }

    func testTheCardIsFullWithAnyNumberOfRows() {
        for (count, rows) in [(1, 0), (2, 1), (3, 2), (4, 3), (50, 3)] {
            let layout = ReminderLayout(count: count)
            XCTAssertEqual(layout.rows, rows)
            XCTAssertEqual(layout.buttons + ReminderLayout.button + layout.seam + layout.list, ReminderLayout.room)
            // A line above, the date and two lines of the title.
            XCTAssertGreaterThanOrEqual(layout.stage, 16 + 34 + 2 + 36)
        }
        XCTAssertEqual(ReminderLayout(count: 4).buttons, 146)
        XCTAssertEqual(ReminderLayout(count: 1).buttons, 256)
    }

    func testTheNextMomentIsTheFirstTimeOfDay() throws {
        let items = [item("a", try due(-1, 9)), item("b", try due(0)), item("c", try due(1, 16)), item("d", try due(0, 12)), item("e")]
        let next = try XCTUnwrap(ReminderOrder.nextMoment(items, after: now(), local: local))
        XCTAssertEqual(next, try now() + 2 * 3600)
        XCTAssertNil(ReminderOrder.nextMoment([items[0], items[1], items[4]], after: try now(), local: local))
    }

    func testTheExampleFillsTheCard() {
        let items = CardSamples.reminders()
        XCTAssertEqual(ReminderLayout(count: items.count).rows, 3)
        XCTAssertTrue(items.allSatisfy { !$0.readOnly && $0.due != nil })
    }

    @MainActor func testTheSpokenTextNamesTheExample() {
        XCTAssertTrue(CatalogSpeech.result(.tool(.reminders)).hasPrefix("Dört anımsatıcı"))
        XCTAssertEqual(CardSamples.reminders().count, 4)
        for kind in [Kind.news, .github, .pulls] {
            let words = CatalogSpeech.result(.tool(kind))
            // The first entry stands out on the card, so it is named in full.
            let first = CardSamples.source(kind).result?.entries.first?.title ?? "-"
            XCTAssertTrue(words.contains(first), words)
        }
    }

    /// The check is complete before the text begins to go, and the next one waits for both.
    func testOnlyAFinishedReminderLeavesWithACheck() {
        for value in stride(from: -1.0, through: 1, by: 0.05) {
            let plain = ReminderMove.parts(value, finished: false), done = ReminderMove.parts(value, finished: true)
            XCTAssertEqual(plain.check, 0)
            if value < 0 { XCTAssertEqual(done.check, 0, "A text that comes has nothing to check") }
            if done.check > 0, done.check < 1 { XCTAssertEqual(done.text, 1, accuracy: 1e-9) }
        }
        let leave = ReminderLeave(), question = ReminderQuestion(identifier: "a", title: "A", old: nil, change: .complete, plan: nil)
        XCTAssertFalse(leave.recent)
        XCTAssertNil(leave.key)
        leave.finish(question)
        XCTAssertTrue(leave.recent)
        XCTAssertEqual(leave.key, question.id.uuidString)
        for finished in [false, true] {
            XCTAssertEqual(ReminderMove.parts(0, finished: finished).text, 1)
            XCTAssertEqual(ReminderMove.parts(0, finished: finished).check, 0)
            XCTAssertEqual(ReminderMove.parts(1, finished: finished).text, 0, accuracy: 1e-9)
            XCTAssertEqual(ReminderMove.parts(-1, finished: finished).text, 0, accuracy: 1e-9)
        }
    }
}
