import XCTest
@testable import Desk

final class StudyTopicTests: XCTestCase {
    func testSmallLabelsUseShortEnglishUnits() {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        OrbitLanguage.english = true
        XCTAssertEqual([0, 0.5, 45, 60, 3420, 3600, 5700].map { StudyTime.short($0) }, ["0 sec", "<1 sec", "45 sec", "1m", "57m", "1h", "1h 35m"])
        OrbitLanguage.english = false
        XCTAssertEqual([45, 3420, 3600, 5700].map { StudyTime.short($0) }, ["45 sn", "57 dk", "1 saat", "1 sa 35 dk"])
    }

    private let day = Date(timeIntervalSince1970: 1_798_416_000)
    private func archive(_ rows: [(hour: Double, minutes: Double, topic: String)]) -> FocusArchive {
        var archive = FocusArchive(timeZone: "GMT")
        for row in rows {
            let id = UUID(), start = day + row.hour * 3600
            archive.sessions[id] = FocusEntry(id: id, widget: id, label: row.topic, started: start, spans: [.init(start: start, end: start + row.minutes * 60)], completed: true)
        }
        return archive
    }
    private func column(_ archive: FocusArchive, now: Double = 23) -> StudyColumn {
        let page = StudyPage(day, at: day + now * 3600, archive: archive, live: [])
        return page.days.first { $0.day == page.calendar.startOfDay(for: day) }!
    }

    /// The example of the owner: 301, 310 and 301 again on one day.
    func testTheBarKeepsTheOrderOfTheDay() {
        let bar = column(archive([(9, 60, "CS 301"), (11, 30, "CS 310"), (14, 120, "CS 301")]))
        XCTAssertEqual(bar.pieces.map(\.topic), ["CS 301", "CS 310", "CS 301"])
        XCTAssertEqual(bar.pieces.map(\.seconds), [3600, 1800, 7200])
        XCTAssertEqual(bar.pieces.reduce(0) { $0 + $1.seconds }, bar.study)
        XCTAssertEqual(StudyShare.of(bar.pieces), [.init(topic: "CS 301", seconds: 10800), .init(topic: "CS 310", seconds: 1800)])
    }

    func testTheSameWordsShareAColourAndOtherSpellingsDoNot() throws {
        let palette = StudyPalette(archive([(8, 10, "CS 301"), (9, 10, "CS301"), (10, 10, "  CS   301 "), (11, 10, "CS 310"), (12, 10, "cs 301")]))
        let first = try XCTUnwrap(palette["CS 301"])
        XCTAssertEqual(palette[StudyTopic.clean("  CS   301 ")], first)
        XCTAssertEqual(palette["cs 301"], first, "Capital letters make no other topic")
        XCTAssertNotEqual(palette["CS301"], first)
        XCTAssertNotEqual(palette["CS 310"], first)
        XCTAssertNil(palette["Unknown"])
        XCTAssertNil(palette[nil])
    }

    func testTimeWithoutATopicStaysUnclassified() {
        for name in ["", "  ", "Odak", "Focus", "Nova", "nova", "Boşluğum", "Focus Window", "Serbest odak", "Free focus",
                     "Sınıflandırılmamış", "SINIFLANDIRILMAMIŞ", "Unclassified", " free   focus "] { XCTAssertNil(StudyTopic.named(name), name) }
        XCTAssertEqual(StudyTopic.named(" Bitirme   projesi "), "Bitirme projesi")
        let bar = column(archive([(9, 20, "Nova"), (10, 20, "Fizik"), (11, 20, "")]))
        XCTAssertEqual(bar.pieces.map(\.topic), [nil, "Fizik", nil])
        XCTAssertEqual(column(archive([(9, 20, "Nova"), (10, 20, "")])).pieces.count, 1)
    }

    func testPausesAndOverlapsCountOnce() {
        // A pause joins, another counter at the same time never counts twice.
        let bar = column(archive([(9, 30, "A"), (9.75, 30, "A"), (10, 60, "B")]))
        XCTAssertEqual(bar.pieces.map(\.topic), ["A", "B"])
        XCTAssertEqual(bar.pieces[0].seconds, 3600)
        XCTAssertEqual(bar.pieces[1].seconds, 2700)
        XCTAssertEqual(bar.study, 6300)
        XCTAssertEqual(bar.pieces[0].start, day + 9 * 3600)
        XCTAssertEqual(bar.pieces[1].start, day + 10.25 * 3600)
    }

    /// The bar, the hours of the day and the plain total are one amount.
    func testThePartsAddUpToTheStudyTime() {
        let rows = archive([(0, 47, "A"), (0.5, 90, "B"), (1.9, 20, "A"), (6, 15, ""), (6.1, 200, "CS 301"), (7, 30, "CS301"), (23.2, 90, "B")])
        for now in [0.3, 1, 2.05, 6.2, 9.7, 23.9, 30] {
            let bar = column(rows, now: now), hours = StudyPage.hours(of: day, at: day + now * 3600, archive: rows, live: [])
            XCTAssertEqual(bar.pieces.reduce(0) { $0 + $1.seconds }, bar.study, accuracy: 0.001)
            XCTAssertEqual(hours.flatMap(\.pieces).reduce(0) { $0 + $1.seconds }, bar.study, accuracy: 0.001)
            for hour in hours { XCTAssertEqual(hour.pieces.reduce(0) { $0 + $1.seconds }, hour.study, accuracy: 0.001) }
            for (one, next) in zip(bar.pieces, bar.pieces.dropFirst()) {
                XCTAssertLessThanOrEqual(one.end, next.start)
                XCTAssertNotEqual(StudyTopic.id(one.topic), StudyTopic.id(next.topic))
            }
        }
    }

    /// The history window adds up names, the chart cuts a bar. Both must tell
    /// the same story, also for counters that ran at once in old archives.
    func testTheHistoryListAndTheBarAgree() {
        var random = SystemRandomNumberGenerator()
        let names = ["CS 301", "CS301", "cs 301", "", "Nova", "Fizik", "FİZİK", "Bitirme  projesi"]
        for _ in 0..<60 {
            let rows = archive((0..<14).map { _ in
                (hour: Double(Int.random(in: -8..<96, using: &random)) / 4, minutes: Double(Int.random(in: 1...160, using: &random)), topic: names.randomElement()!)
            })
            let bar = column(rows, now: 40), end = day + 24 * 3600
            var list: [String: Double] = [:]
            for (name, seconds) in rows.totals(from: day, through: end) { list[StudyTopic.id(StudyTopic.named(name)), default: 0] += seconds }
            let parts = Dictionary(uniqueKeysWithValues: StudyShare.of(bar.pieces).map { ($0.id, $0.seconds) })
            XCTAssertEqual(list, parts)
            XCTAssertEqual(parts.values.reduce(0, +), bar.study)
        }
    }

    func testMidnightAResetAndTheRunningMomentCutThePieces() {
        var rows = archive([(23.5, 60, "Night"), (9, 60, "Morning")])
        XCTAssertEqual(column(rows, now: 40).pieces.last?.seconds, 1800)
        XCTAssertEqual(column(rows, now: 9.5).pieces, [.init(topic: "Morning", start: day + 9 * 3600, end: day + 9.5 * 3600, seconds: 1800)])
        rows.ledger = StudyLedger(since: day)
        rows.ledger?.cutoffs[day] = [day + 9.5 * 3600]
        XCTAssertEqual(column(rows, now: 12).pieces.map(\.seconds), [1800])
        let hours = StudyPage.hours(of: day, at: day + 12 * 3600, archive: archive([(9.5, 60, "A"), (10.5, 30, "B")]), live: [])
        XCTAssertEqual(hours[9].pieces.map(\.topic), ["A"])
        XCTAssertEqual(hours[10].pieces.map(\.topic), ["A", "B"])
        XCTAssertEqual(hours[10].pieces.reduce(0) { $0 + $1.seconds }, hours[10].study)
    }

    func testAChangeDuringASessionSplitsIt() {
        var rows = archive([(9, 30, "CS 301")])
        let id = rows.sessions.keys.first!
        rows.sessions[id]?.changeTopic(to: "CS 310")
        rows.sessions[id]?.spans.append(.init(start: day + 9.5 * 3600, end: day + 10 * 3600))
        XCTAssertEqual(column(rows).pieces.map(\.topic), ["CS 301", "CS 310"])
        XCTAssertNotNil(StudyPalette(rows)["CS 310"])
    }

    /// New topics never repaint an old one. The colour that rested longest is
    /// the one that is handed on.
    func testColoursAreStable() throws {
        var rows: [(hour: Double, minutes: Double, topic: String)] = []
        var known: [String: Int] = [:]
        for index in 0..<StudyPalette.size {
            rows.append((Double(index), 30, "T\(index)"))
            let palette = StudyPalette(archive(rows))
            for (topic, slot) in known { XCTAssertEqual(palette[topic], slot) }
            known["T\(index)"] = try XCTUnwrap(palette["T\(index)"])
        }
        XCTAssertEqual(Set(known.values).count, StudyPalette.size)
        rows.append((20, 30, "T0"))
        let before = StudyPalette(archive(rows))
        XCTAssertEqual(before.preview("New", at: day + 21 * 3600), known["T1"])
        rows.append((21, 30, "New"))
        let palette = StudyPalette(archive(rows))
        XCTAssertEqual(palette["New"], known["T1"], "T1 rested longest, T0 came back")
        for index in 0..<StudyPalette.size { XCTAssertEqual(palette["T\(index)"], known["T\(index)"]) }
        XCTAssertEqual(StudyPalette().preview("First", at: day), 0)
        XCTAssertNil(StudyPalette().preview(nil, at: day))
    }

    /// Two months of rest free a colour, one second less does not.
    /// The numbers of the rule, not only that the code agrees with itself.
    func testTheRuleHasSixteenPlacesAndSixtyDays() {
        XCTAssertEqual(StudyPalette.size, 16)
        XCTAssertEqual(StudyPalette.rest, 60 * 86400)
        XCTAssertEqual(Set(["Sınır", "SINIR", "sinir", "SİNİR"].map(StudyTopic.key)).count, 1, "I belongs to ı and to i")
        XCTAssertEqual(Set(["CS 301", "CS301", "CS  301", "CS-301"].map(StudyTopic.key)).count, 4)
    }

    /// The hours of a day stop at the same reset as its bar.
    func testAResetAlsoCutsTheHours() {
        var rows = archive([(9, 30, "A"), (11, 60, "B")])
        var ledger = StudyLedger(since: day)
        ledger.cutoffs[day] = [day + 11.5 * 3600]
        rows.ledger = ledger
        let hours = StudyPage.hours(of: day, at: day + 20 * 3600, archive: rows, live: [])
        XCTAssertEqual(hours.flatMap(\.pieces).map(\.topic), ["B"])
        XCTAssertEqual(hours.flatMap(\.pieces).reduce(0) { $0 + $1.seconds }, 1800)
        XCTAssertEqual(hours.reduce(0) { $0 + $1.study }, 1800)
        XCTAssertEqual(column(rows).pieces.map(\.seconds), [1800])
    }

    /// Two counters that start together: the first name keeps the moment, a
    /// time without a name comes before all others. Windows does the same.
    func testACommonStartIsSettledByTheName() {
        XCTAssertEqual(column(archive([(9, 30, "B"), (9, 60, "A")])).pieces.map(\.topic), ["A"])
        XCTAssertEqual(column(archive([(9, 60, "A"), (9, 30, "Nova")])).pieces.map(\.topic), [nil, "A"])
    }

    func testARestOfSixtyDaysFreesAColour() {
        let end = day + 9.5 * 3600
        for (rest, slot) in [(StudyPalette.rest - 1, 1), (StudyPalette.rest, 0)] {
            let palette = StudyPalette(archive([(9, 30, "Old"), (9.5 + rest / 3600, 30, "New")]))
            XCTAssertEqual(palette["New"], slot)
            XCTAssertEqual(StudyPalette(archive([(9, 30, "Old")])).preview("New", at: end + rest), slot)
        }
        // The first place that is free wins, not the one that rested longest.
        let hours = StudyPalette.rest / 3600
        let palette = StudyPalette(archive([(0, 30, "A"), (1, 30, "B"), (hours, 30, "A"), (hours + 2, 30, "C")]))
        XCTAssertEqual([palette["A"], palette["B"], palette["C"]], [0, 1, 1])
    }

    /// A colour that was handed on belongs to its new topic. The old one gets
    /// another place when it returns, and so it looks the same in every week.
    func testATopicThatLostItsColourReturnsWithAnotherOne() {
        let hours = StudyPalette.rest / 3600
        let rows: [(hour: Double, minutes: Double, topic: String)] = [(0, 30, "Old"), (hours + 1, 30, "New")]
        XCTAssertEqual(StudyPalette(archive(rows))["New"], 0)
        let palette = StudyPalette(archive(rows + [(hours + 2, 30, "Old")]))
        XCTAssertEqual(palette["New"], 0)
        XCTAssertEqual(palette["Old"], 1)
        // Nobody took the place, so a long rest alone changes nothing.
        XCTAssertEqual(StudyPalette(archive([(0, 30, "Old"), (hours * 3, 30, "Old")]))["Old"], 0)
    }

    /// The order in which the archive is read must not matter.
    func testTheColoursAreTheSameAtEveryStart() {
        let rows = (0..<40).map { (hour: Double($0) * 7, minutes: 20.0, topic: "T\($0 % 21)") }
        let first = StudyPalette(archive(rows))
        for _ in 0..<12 { XCTAssertEqual(StudyPalette(archive(rows.shuffled())), first) }
    }

    func testRecentNamesFitWhatIsTyped() {
        let recent = ["CS 301", "CS301", "Fizik", "Bitirme projesi"]
        XCTAssertEqual(StudyTopic.suggestions(recent, typed: "", current: nil), recent)
        XCTAssertEqual(StudyTopic.suggestions(recent, typed: "cs 30", current: nil), ["CS 301"])
        XCTAssertEqual(StudyTopic.suggestions(recent, typed: "PROJE", current: nil), ["Bitirme projesi"])
        XCTAssertEqual(StudyTopic.suggestions(recent, typed: "Fizik", current: "fizik"), ["CS 301", "CS301", "Bitirme projesi"], "The current name offers the others")
        XCTAssertEqual(StudyTopic.suggestions(recent, typed: "Kimya", current: "Fizik"), [])
        XCTAssertEqual(StudyTopic.suggestions((0..<30).map { "T\($0)" }, typed: "", current: nil).count, 8)
    }

    func testAChosenTopicHasItsColourBeforeTheFirstMinute() {
        var rows = FocusArchive(timeZone: "GMT")
        let id = UUID()
        rows.sessions[id] = FocusEntry(id: id, widget: id, label: "Yeni", started: day)
        XCTAssertEqual(StudyPalette(rows)["Yeni"], 0)
    }

    /// Choosing a name is not studying it. Another topic may come first.
    func testAChosenTopicTakesNoColourBeforeItIsStudied() {
        var rows = FocusArchive(timeZone: "GMT")
        let nova = UUID(), other = UUID()
        rows.sessions[nova] = FocusEntry(id: nova, widget: nova, label: "Fizik", started: day, spans: [.init(start: day, end: day + 1200)], spanTopics: [0: "CS 301"])
        XCTAssertEqual(rows.sessions[nova]?.pieces.map(\.topic), ["CS 301"])
        XCTAssertEqual([StudyPalette(rows)["CS 301"], StudyPalette(rows)["Fizik"]], [0, 1])
        rows.sessions[other] = FocusEntry(id: other, widget: other, label: "CS 310", started: day + 1800, spans: [.init(start: day + 1800, end: day + 3300)], completed: true)
        XCTAssertEqual([StudyPalette(rows)["CS 310"], StudyPalette(rows)["Fizik"]], [1, 2])
        // Its first minute gives it the next one. Nobody else moves.
        rows.sessions[nova]?.spans.append(.init(start: day + 3600, end: day + 3700))
        rows.sessions[nova]?.spanTopics = [0: "CS 301", 1: "Fizik"]
        XCTAssertEqual(["CS 301", "CS 310", "Fizik"].map { StudyPalette(rows)[$0] }, [0, 1, 2])
        // The ended session never had it, so nothing remains of the choice.
        rows.sessions[nova]?.spans.removeLast()
        rows.sessions[nova]?.spanTopics = [0: "CS 301"]
        rows.sessions[nova]?.completed = true
        XCTAssertNil(StudyPalette(rows)["Fizik"])
    }

    /// The label of a topic, the strip above it and the bubble say the same.
    func testOneTopicHasOneFigureEverywhere() {
        let page = StudyPage(day, at: day + 23 * 3600, archive: archive([(9, 601.0 / 60, "CS 301"), (9.5, 899.0 / 60, "CS 310"), (11, 20, "cs 310"), (12, 5, "Nova")]), live: [])
        let bar = page.days.first { !$0.pieces.isEmpty }!, labels = StudyShare.labels(bar.pieces)
        XCTAssertEqual(labels.map(\.topic), ["CS 301", "CS 310", nil], "Capital letters make no second topic")
        XCTAssertEqual(bar.pieces.count, 3, "Neighbours of one topic are one part")
        for label in labels {
            let week = page.week(of: label.id)
            XCTAssertEqual(week.study, label.seconds, accuracy: 0.001)
            XCTAssertEqual(week.record, label.seconds, accuracy: 0.001)
            XCTAssertEqual(week.best?.day, bar.day)
        }
        XCTAssertEqual(page.week(of: StudyTopic.id("CS 301")).study, 601, accuracy: 0.001)
        XCTAssertEqual(page.week(of: StudyTopic.id("Fizik")).study, 0)
        XCTAssertNil(page.week(of: StudyTopic.id("Fizik")).best)
    }

    func testHoursThatHaveNotComeAreMarked() {
        let hours = StudyPage.hours(of: day, at: day + 9.5 * 3600, archive: archive([(8, 30, "A")]), live: [])
        XCTAssertEqual(hours.map(\.future), (0..<24).map { $0 > 9 }, "The running hour is not a coming one")
        XCTAssertEqual(hours.firstIndex { !$0.pieces.isEmpty }, 8)
    }

    /// A choice without its label could not be taken back.
    func testAChoiceLastsWhileItsLabelIsInSight() {
        func piece(_ topic: String?, _ seconds: Double) -> StudyPiece { .init(topic: topic, start: day, end: day + seconds, seconds: seconds) }
        let plain = StudyShare.labels([piece(nil, 600)])
        XCTAssertTrue(plain.isEmpty, "A day without a topic keeps its two buttons")
        XCTAssertNil(StudyShare.shown("", in: plain), "Its unclassified time has no label either")
        let labels = StudyShare.labels([piece("A", 60), piece(nil, 30), piece("A", 60)])
        XCTAssertEqual(labels, [.init(topic: "A", seconds: 120), .init(topic: nil, seconds: 30)])
        XCTAssertEqual(StudyShare.shown(StudyTopic.id("A"), in: labels), StudyTopic.id("A"))
        XCTAssertEqual(StudyShare.shown("", in: labels), "")
        XCTAssertNil(StudyShare.shown(StudyTopic.id("B"), in: labels))
        XCTAssertNil(StudyShare.shown(nil, in: labels))
    }

    func testThePointerFindsThePartUnderIt() {
        let archive = archive([(9, 60, "A"), (11, 60, "B")])
        let page = StudyPage(day, at: day + 23 * 3600, archive: archive, live: [])
        let scale = StudyWeekScale(page: page), bar = page.days.first { !$0.pieces.isEmpty }!
        let half = StudyWeekChart.tallest * 3600 / scale.seconds
        XCTAssertEqual(StudyWeekChart.piece(at: half * 0.5, of: bar, scale: scale)?.topic, "A")
        XCTAssertEqual(StudyWeekChart.piece(at: half * 1.5, of: bar, scale: scale)?.topic, "B")
        XCTAssertNil(StudyWeekChart.piece(at: half * 2.5, of: bar, scale: scale))
        XCTAssertNil(StudyWeekChart.piece(at: -4, of: bar, scale: scale))
    }
}
