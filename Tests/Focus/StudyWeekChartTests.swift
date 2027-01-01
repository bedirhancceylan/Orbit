import AppKit
import SwiftUI
import XCTest
@testable import Desk

final class StudyWeekChartTests: XCTestCase {
    private let zone = "Europe/Istanbul"

    private func day(_ index: Int) -> Date {
        let calendar = FocusArchive(timeZone: zone).calendar
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28))!
        return calendar.date(byAdding: .day, value: index, to: monday)!
    }

    private func archive() -> FocusArchive {
        var archive = FocusArchive(timeZone: zone)
        var ledger = StudyLedger(since: day(0))
        for index in 0..<7 {
            let start = day(index) + 8 * 3600
            let seconds = index == 2 ? 5400 : Double(60 * (index + 1))
            let id = UUID()
            archive.sessions[id] = FocusEntry(id: id, widget: id, label: "", started: start,
                spans: [.init(start: start, end: start + seconds)], completed: true)
            if index == 2 {
                ledger.other[day(index)] = [.init(start: start + 3600, end: start + 7200)]
            }
        }
        archive.ledger = ledger
        return archive
    }

    @MainActor func testSevenLocalDaysAndStableScaleAcrossNewYear() {
        let data = archive()
        let page = StudyPage(day(2), at: day(7), archive: data, live: [])
        let scale = StudyWeekScale(page: page)
        XCTAssertEqual(page.days.map(\.day), (0..<7).map(day))
        XCTAssertEqual(page.days.map { page.calendar.component(.day, from: $0.day) }, [28, 29, 30, 31, 1, 2, 3])
        for i in 0..<7 {
            XCTAssertEqual(StudyWeekChart.index(day(i) + 1, in: page), i)
            let other = StudyPage(day(i), at: day(7), archive: data, live: [])
            XCTAssertEqual(StudyWeekScale(page: other), scale)
        }
        let wednesday = StudyWeekLevel(page.days[2], scale: scale)
        XCTAssertEqual(wednesday.study * scale.seconds, 5400, accuracy: 0.001)
        XCTAssertEqual((wednesday.total - wednesday.study) * scale.seconds, 1800, accuracy: 0.001)
        XCTAssertEqual(wednesday.total * scale.seconds, 7200, accuracy: 0.001)
    }

    /// Weeks without an end before the first record were only empty pages.
    func testTheWayBackEndsAtTheWeekOfTheFirstRecord() {
        var data = archive()
        func earlier(_ index: Int) -> Bool { StudyPage(day(index), at: day(21), archive: data, live: []).earlier }
        XCTAssertFalse(earlier(0))
        XCTAssertFalse(earlier(6), "The first record lies in this week")
        XCTAssertTrue(earlier(7))
        XCTAssertTrue(earlier(14), "An empty week between two others stays within reach")
        data.ledger?.other[day(-10)] = []
        XCTAssertFalse(earlier(0), "A day without time is no record")
        data.ledger?.other[day(-10)] = [.init(start: day(-10) + 3600, end: day(-10) + 7200)]
        XCTAssertTrue(earlier(0), "The other counters count as well")
        XCTAssertFalse(StudyPage(day(0), at: day(0), archive: FocusArchive(timeZone: zone), live: []).earlier)
    }

    func testTallestBarCanResetAndUndoWithoutMovingItsNeighbors() {
        var data = archive()
        let before = StudyPage(day(2), at: day(7), archive: data, live: [])
        let scale = StudyWeekScale(page: before)
        data.ledger?.cutoffs[day(2)] = [day(3)]
        let after = StudyPage(day(2), at: day(7), archive: data, live: [])
        let held = StudyWeekScale(page: after, previous: scale)
        XCTAssertEqual(held, scale)
        for i in 0..<7 {
            let level = StudyWeekLevel(after.days[i], scale: held)
            if i == 2 {
                XCTAssertEqual(level.study, 0)
                XCTAssertEqual(level.total, 0)
            } else {
                XCTAssertEqual(level, StudyWeekLevel(before.days[i], scale: scale))
            }
        }
        data.ledger?.cutoffs[day(2)] = nil
        let undo = StudyPage(day(2), at: day(7), archive: data, live: [])
        XCTAssertEqual(undo.days, before.days)
        XCTAssertEqual(StudyWeekScale(page: undo, previous: held), scale)
        let other = StudyPage(day(-1), at: day(7), archive: data, live: [])
        XCTAssertLessThan(StudyWeekScale(page: other, previous: held).seconds, held.seconds)
    }

    @MainActor func testLiveExtraOnlyExtendsTodayAndKeepsSelection() {
        let data = archive()
        let now = day(6) + 12 * 3600
        let page = StudyPage(day(0), at: now, archive: data, live: [])
        let next = StudyPage(day(0), at: now + 7, archive: data, live: [.init(start: now, end: now + 7)])
        let scale = StudyWeekScale(page: page)
        XCTAssertEqual(StudyWeekChart.index(day(0), in: next), 0)
        XCTAssertEqual(StudyWeekScale(page: next, previous: scale), scale)
        XCTAssertEqual(next.days.prefix(6), page.days.prefix(6))
        let first = StudyWeekLevel(page.days[6], scale: scale)
        let last = StudyWeekLevel(next.days[6], scale: scale)
        XCTAssertEqual(last.study, first.study)
        XCTAssertEqual((last.total - first.total) * scale.seconds, 7, accuracy: 0.001)
    }

    @MainActor func testIncompleteEmptyFutureAndResetReadDifferently() {
        let old = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = old }
        let page = StudyPage(day(2), at: day(5), archive: archive(), live: [])
        let scale = StudyWeekScale(page: page)
        let partial = StudyColumn(day: day(0), study: 90, total: nil, future: false, reset: false)
        let zero = StudyColumn(day: day(1), study: 0, total: 0, future: false, reset: false)
        let reset = StudyColumn(day: day(2), study: 0, total: 0, future: false, reset: true)
        let extra = StudyColumn(day: day(3), study: 0, total: 0.5, future: false, reset: false)
        let known = StudyWeekLevel(partial, scale: scale)
        XCTAssertEqual(known.study, known.total)
        XCTAssertGreaterThan(known.study, 0)
        XCTAssertEqual(StudyWeekLevel(extra, scale: scale).study, 0)
        XCTAssertGreaterThan(StudyWeekLevel(extra, scale: scale).total, 0)
        XCTAssertEqual(StudyWeekLevel(page.days[6], scale: scale).total, 0)
        for english in [false, true] {
            OrbitLanguage.english = english
            func value(_ item: StudyColumn) -> String { StudyWeekChart.spoken(item, today: page.today) }
            XCTAssertTrue(value(partial).contains(english ? "incomplete history" : "eksik geçmiş"))
            XCTAssertTrue(value(zero).contains(english ? "All timers 0 sec" : "Tüm sayaçlar 0 sn"))
            XCTAssertTrue(value(reset).contains(english ? "Reset on this card" : "kartta sıfırlandı"))
            var during = reset
            during.resetUntil = day(2) + 14.5 * 3600
            let note = StudyWeekChart.resetNote(during, zone: page.calendar.timeZone)
            XCTAssertTrue(note.contains("2:30") || note.contains("14:30"), note)
            XCTAssertEqual(note.hasPrefix("Reset until"), english, note)
            XCTAssertEqual(StudyWeekChart.resetNote(reset), english ? "Card reset" : "Kartta sıfırlandı")
            XCTAssertTrue(value(extra).contains(english ? "Less than one second" : "Bir saniyeden az"))
            XCTAssertEqual(value(page.days[6]), english ? "Upcoming" : "Henüz başlamadı")
        }
    }

    /// Every scale a week can have, with every goal the editor offers.
    func testGuidesStandOnRoundValuesAndTheirNamesNeverMeet() {
        func scale(_ seconds: Double) -> StudyWeekScale {
            var archive = FocusArchive(timeZone: zone)
            let id = UUID()
            archive.sessions[id] = FocusEntry(id: id, widget: id, label: "", started: day(0), spans: [.init(start: day(0), end: day(0) + seconds)], completed: true)
            return StudyWeekScale(page: StudyPage(day(0), at: day(7), archive: archive, live: []))
        }
        let round: Set<Double> = [1, 2, 5, 10, 15, 30, 60, 120, 240, 480, 720]
        for minutes in Array(1...120) + Array(stride(from: 135, through: 1440, by: 15)) {
            let scale = scale(Double(minutes) * 60), plain = StudyWeekGuides(scale, goal: nil)
            XCTAssertTrue((1...2).contains(plain.lines.count), "\(minutes)")
            XCTAssertTrue(round.contains(plain.lines[0].seconds / 60), "\(minutes)")
            XCTAssertNil(plain.goal)
            for line in plain.lines {
                XCTAssertEqual(Double((StudyWeekChart.ground - line.y) / StudyWeekChart.tallest) * scale.seconds, line.seconds, accuracy: 0.01)
            }
            for goal in stride(from: 1, through: Int(scale.seconds / 60), by: max(1, minutes / 40)) {
                let guides = StudyWeekGuides(scale, goal: goal)
                guard let line = guides.goal else { return XCTFail("\(minutes) \(goal)") }
                XCTAssertEqual(Double((StudyWeekChart.ground - line) / StudyWeekChart.tallest) * scale.seconds, Double(goal * 60), accuracy: 0.01)
                // Its name stands above the line and its value below, both inside the chart.
                XCTAssertGreaterThanOrEqual(line - StudyWeekGuides.room, 5, "The chart cuts off what is higher")
                XCTAssertTrue(guides.lines.allSatisfy { plain.lines.contains($0) })
                for other in guides.lines { XCTAssertGreaterThanOrEqual(abs(other.y - line), 1.5 * StudyWeekGuides.room - 0.001, "\(minutes) \(goal)") }
            }
        }
    }

    /// A value right beside the name of the goal would pass for the goal.
    func testAGoalTakesThePlaceOfARoundValueNextToIt() {
        var data = archive()
        data.goal = 60
        let page = StudyPage(day(2), at: day(7), archive: data, live: []), scale = StudyWeekScale(page: page)
        XCTAssertEqual(StudyWeekGuides(scale, goal: nil).lines.map(\.seconds), [3600, 7200])
        XCTAssertEqual(StudyWeekGuides(scale, goal: 60).lines.map(\.seconds), [7200])
        XCTAssertEqual(StudyWeekGuides(scale, goal: 110).lines.map(\.seconds), [3600])
    }

    func testTheGoalSaysItsValueInOneUnit() {
        let old = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = old }
        OrbitLanguage.snapshot = OrbitFormat(choice: .turkish, region: Locale(identifier: "tr_TR"))
        XCTAssertEqual([45, 60, 90, 105, 600].map { StudyWeekGuides.text(goal: $0) }, ["45 dk", "1 sa", "1,5 sa", "1,75 sa", "10 sa"])
        OrbitLanguage.snapshot = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
        XCTAssertEqual([45, 90].map { StudyWeekGuides.text(goal: $0) }, ["45 min", "1.5 h"])
    }

    /// A running counter closes the ring by a hair every second. A spring for each of them would paint it all day,
    /// so only steps of two points travel.
    func testARunningCounterRarelyMovesTheRing() {
        let steps = (0...600).map { StudyGoalProgress(minutes: 90, seconds: 1800 + Double($0)).steps }
        XCTAssertEqual(zip(steps, steps.dropFirst()).filter { $0 != $1 }.count, 8, "Ten minutes of a session")
        XCTAssertEqual(StudyGoalProgress(minutes: 90, seconds: 0).steps, 0)
        XCTAssertGreaterThan(StudyGoalProgress(minutes: 90, seconds: 5400).steps, steps[600], "A day that is chosen still travels")
    }

    func testGuideValuesAreShortInBothLanguages() {
        let old = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = old }
        OrbitLanguage.english = false
        XCTAssertEqual([60.0, 1800, 3600, 57600].map(StudyWeekGuides.text), ["1 dk", "30 dk", "1 sa", "16 sa"])
        OrbitLanguage.english = true
        XCTAssertEqual([60.0, 1800, 3600, 57600].map(StudyWeekGuides.text), ["1 min", "30 min", "1 h", "16 h"])
    }

    /// A goal that was missed on a day before today is not something that is left to do.
    @MainActor func testAMissedGoalOfAPastDayIsNotLeft() {
        let old = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = old }
        let progress = StudyGoalProgress(minutes: 120, seconds: 1800)
        OrbitLanguage.english = false
        XCTAssertEqual([false, true].map { StudyWeekCard.missing(progress, over: $0) }, ["Hedefe 1 sa 30 dk kaldı", "Hedeften 1 sa 30 dk eksik"])
        OrbitLanguage.english = true
        XCTAssertEqual([false, true].map { StudyWeekCard.missing(progress, over: $0) }, ["1 h 30 min to your goal", "1 h 30 min short of your goal"])
    }

    /// The large number of the card. An empty day has minutes too, never "0 sec".
    func testTheLargeFigureKeepsItsUnitsApart() {
        let old = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = old }
        func text(_ seconds: Double) -> [String] { StudyTime.figures(seconds).map { $0.figure + " " + $0.unit } }
        OrbitLanguage.english = false
        XCTAssertEqual([0, 0.4, 42, 60, 3599, 3600, 5700].map(text), [["0 dk"], ["<1 sn"], ["42 sn"], ["1 dk"], ["59 dk"], ["1 sa"], ["1 sa", "35 dk"]])
        OrbitLanguage.english = true
        XCTAssertEqual([0, 18480].map(text), [["0 min"], ["5 h", "8 min"]])
    }

    /// A counter that runs adds less than half a point a second. The bar moves only when it can be seen.
    func testASecondOfARunningCounterStartsNoMotion() {
        XCTAssertEqual(StudyWeekLevel(study: 0.5, total: 0.5).steps, StudyWeekLevel(study: 0.5 + 1.0 / 7200, total: 0.5 + 1.0 / 7200).steps)
        XCTAssertNotEqual(StudyWeekLevel(study: 0.5, total: 0.5).steps, StudyWeekLevel(study: 0.52, total: 0.52).steps)
    }

    /// The grey key belongs to days with other counters, not to unknown or future ones.
    func testOnlyOtherCountersAskForTheirKey() {
        func column(_ study: Double, _ total: Double?, future: Bool = false) -> StudyColumn {
            .init(day: day(0), study: study, total: total, future: future, reset: false)
        }
        XCTAssertTrue(column(600, 660).hasOthers)
        XCTAssertTrue(column(0, 60).hasOthers)
        XCTAssertFalse(column(600, 600.0001).hasOthers)
        XCTAssertFalse(column(600, nil).hasOthers)
        XCTAssertFalse(column(0, 60, future: true).hasOthers)
    }

    // Ask our own SwiftUI host directly. No AX client, system changes or permission prompts.
    @MainActor func testSevenAccessibleDayButtonsAndActionsInBothLanguages() throws {
        _ = NSApplication.shared
        let old = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = old }
        let page = StudyPage(day(2), at: day(7) - 1, archive: archive(), live: [])
        for english in [false, true] {
            OrbitLanguage.snapshot = OrbitFormat(choice: english ? .english : .turkish,
                                                  region: Locale(identifier: english ? "en_US" : "tr_TR"))
            var picks = [Date]()
            let chart = StudyWeekChart(page: page, selection: day(2)) { picks.append($0) }
            let host = NSHostingView(rootView: chart.environment(\.accessibilityEnabled, true))
            let rect = CGRect(origin: .zero, size: StudyWeekChart.size)
            let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            defer { panel.close() }
            host.sizingOptions = []
            host.frame = rect
            panel.contentView = host
            host.layoutSubtreeIfNeeded()
            _ = host.accessibilityHitTest(panel.convertPoint(toScreen: NSPoint(x: 60, y: 70)))
            let buttons = try XCTUnwrap(host.accessibilityChildren()?.map { $0 as AnyObject })
            XCTAssertEqual(buttons.count, 7)
            let weekdays = english
                ? ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
                : ["Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi", "Pazar"]
            for (i, button) in buttons.prefix(7).enumerated() {
                XCTAssertEqual(button.accessibilityRole?(), NSAccessibility.Role.button)
                XCTAssertEqual(button.accessibilityIdentifier?(), "study.week.day.\(i)")
                let date = try XCTUnwrap(button.accessibilityLabel?())
                XCTAssertTrue(date.contains(weekdays[i]))
                XCTAssertTrue(date.contains(i < 4 ? "2026" : "2027"))
                XCTAssertEqual(button.isAccessibilitySelected?(), i == 2)
                let value: String = try XCTUnwrap(button.accessibilityValue?())
                XCTAssertEqual(value.contains(english ? "Today" : "Bugün"), i == 6)
                XCTAssertTrue(value.contains(english ? "Study time" : "Net ders"))
                XCTAssertTrue(value.contains(english ? "All timers" : "Tüm sayaçlar"))
                if i == 2 {
                    XCTAssertEqual(value, english ? "Study time 1 h 30 min, All timers 2 h"
                                                  : "Net ders 1 sa 30 dk, Tüm sayaçlar 2 saat")
                }
                XCTAssertTrue(button.accessibilityPerformPress?() == true)
            }
            XCTAssertEqual(picks, (0..<7).map(day))
        }
    }

    func testGoalLineAlwaysFitsAndNeverChangesRecordedTime() {
        var data = archive()
        let plain = StudyPage(day(2), at: day(7), archive: data, live: [])
        data.goal = 300
        let page = StudyPage(day(2), at: day(7), archive: data, live: [])
        XCTAssertEqual(page.days, plain.days)
        XCTAssertGreaterThan(StudyWeekScale(page: page).seconds, 300 * 60)
        XCTAssertEqual(page.progress(page.days[2]), .init(minutes: 300, seconds: 5400))
        XCTAssertNil(plain.progress(plain.days[2]))
        let done = StudyGoalProgress(minutes: 90, seconds: 5400), near = StudyGoalProgress(minutes: 90, seconds: 5399)
        XCTAssertTrue(done.reached)
        XCTAssertEqual(done.left, 0)
        XCTAssertFalse(near.reached)
        XCTAssertLessThan(near.share, 1)
        XCTAssertTrue(StudyGoalRing.celebrates(false, true, same: true))
        for (old, new, same) in [(true, true, true), (false, true, false), (true, false, true), (false, false, true)] {
            XCTAssertFalse(StudyGoalRing.celebrates(old, new, same: same))
        }
        XCTAssertFalse(StudyGoalRing.celebrates(false, true, same: true, done: true), "A reset that is taken back reaches nothing new")
    }

    @MainActor func testBubbleAndHourMarksInBothLanguages() {
        let old = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = old }
        let data = archive()
        let page = StudyPage(day(2), at: day(5), archive: data, live: [])
        let hours = StudyPage.hours(of: day(2), at: day(5), archive: data, live: [])
        XCTAssertEqual(hours.count, 24)
        XCTAssertEqual(hours[8].study, 3600)
        XCTAssertEqual(hours[9].study, 1800)
        XCTAssertEqual(hours[9].total, 3600)
        OrbitLanguage.snapshot = OrbitFormat(choice: .turkish, region: Locale(identifier: "tr_TR"))
        XCTAssertEqual(StudyWeekChart.brief(page.days[2], zone: page.calendar.timeZone), "30 Ara · 1 sa 30 dk / 2 saat")
        XCTAssertEqual(StudyWeekChart.brief(page.days[6], zone: page.calendar.timeZone), "3 Oca · Henüz başlamadı")
        XCTAssertEqual(hours.compactMap { StudyHoursChart.mark($0, calendar: page.calendar) }, ["00", "06", "12", "18"])
        XCTAssertEqual(StudyHoursChart.range(hours[8], calendar: page.calendar), "08:00 – 09:00")
        OrbitLanguage.snapshot = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
        XCTAssertEqual(hours.compactMap { StudyHoursChart.mark($0, calendar: page.calendar) }, ["12 AM", "6 AM", "12 PM", "6 PM"])
        XCTAssertTrue(StudyWeekChart.brief(page.days[0], zone: page.calendar.timeZone).hasSuffix("1 min"))
    }

    /// A long name gives way in the bubble. Durations and hours are never cut.
    @MainActor func testTheBubbleKeepsItsFigures() throws {
        let old = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = old }
        let zone = TimeZone(identifier: "GMT")!, nine = Date(timeIntervalSince1970: 1_798_621_200)
        XCTAssertEqual(OrbitFormat(choice: .turkish).time(nine, zone: zone), "09:00")
        func hour(_ parts: [(String?, Double)], total: Double) -> StudyHour {
            var start = nine
            let pieces = parts.map { topic, minutes in
                defer { start += minutes * 60 }
                return StudyPiece(topic: topic, start: start, end: start + minutes * 60, seconds: minutes * 60)
            }
            return .init(start: nine, end: nine + 3600, study: parts.reduce(0) { $0 + $1.1 } * 60, total: total * 60, future: false, pieces: pieces)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        func text(_ hour: StudyHour) -> String { StudyHoursChart.brief(hour, calendar: calendar).map(\.text).joined() }
        OrbitLanguage.snapshot = OrbitFormat(choice: .turkish, region: Locale(identifier: "tr_TR"))
        let shared = hour([("CS 301", 20)], total: 50)
        XCTAssertEqual(text(shared), "09–10 · CS 301 20 dk · tüm sayaçlar 50 dk")
        XCTAssertEqual(StudyHoursChart.value(shared), "CS 301 20 dk · tüm sayaçlar 50 dk")
        XCTAssertEqual(text(hour([(nil, 20)], total: 20)), "09:00 – 10:00 · 20 dk")
        let many = hour([("A", 5), ("B", 20), (nil, 8), ("C", 15)], total: 48)
        XCTAssertEqual(text(many), "09–10 · B 20 dk · C 15 dk · +2")
        XCTAssertEqual(StudyHoursChart.value(many), "A 5 dk · B 20 dk · Sınıflandırılmamış 8 dk · C 15 dk")
        OrbitLanguage.snapshot = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
        XCTAssertEqual(text(hour([("CS 301", 25), ("CS 310", 20)], total: 45)), "9–10 AM · CS 301 25m · CS 310 20m")
        let long = StudyPiece(topic: "Differential equations and applications", start: nine, end: nine + 11400, seconds: 9900)
        XCTAssertEqual(StudyWeekChart.brief(long, zone: zone), [.name("Differential equations and applications"), .figure(" · 2 h 45 min · 9:00 AM – 12:10 PM")])
        let host = NSHostingView(rootView: StudyBubble(parts: StudyWeekChart.brief(long, zone: zone), center: 20).fixedSize())
        XCTAssertLessThanOrEqual(host.fittingSize.width, StudyWeekChart.size.width)
    }
}
