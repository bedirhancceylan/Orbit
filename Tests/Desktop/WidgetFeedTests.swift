import XCTest
import Foundation
@testable import Desk

/// What the widgets of macOS draw while Orbit does not say anything new.
final class WidgetFeedTests: XCTestCase {
    /// Thursday, 31 December 2026, 14:00 in Istanbul.
    private let now = Date(timeIntervalSince1970: 1_798_714_800)
    private let a = WidgetFeed.Topic(name: "CS 301", slot: 0), b = WidgetFeed.Topic(name: "CS 310", slot: 1)

    override func setUp() { WidgetFeed.here = TimeZone(identifier: "Europe/Istanbul")! }
    override func tearDown() { WidgetFeed.here = .autoupdatingCurrent }

    private func feed(_ minutes: Double = 25, topic: WidgetFeed.Topic? = nil) -> WidgetFeed {
        var feed = WidgetFeed(written: now, zone: "Europe/Istanbul", goal: 60)
        let today = feed.calendar.startOfDay(for: now)
        feed.days = (0..<7).map { .init(start: feed.calendar.date(byAdding: .day, value: $0 - 3, to: today)!) }
        feed.days[2].pieces = [.init(topic: b, seconds: 1800)]
        feed.days[3].pieces = [.init(topic: a, seconds: 1200)]
        if let topic { feed.session = .init(topic: topic, ends: now + minutes * 60, left: minutes * 60, total: 1500) }
        return feed
    }

    func testTheExampleIsAThursdayAfternoon() {
        XCTAssertEqual(feed().calendar.component(.weekday, from: now), 5)
        XCTAssertEqual(feed().calendar.component(.hour, from: now), 14)
    }

    func testARunningSessionGrowsItsDayUntilItsEnd() {
        let same = feed(topic: a), other = feed(topic: b)
        XCTAssertEqual(same.at(now + 600).today(now).pieces, [.init(topic: a, seconds: 1800)], "It goes on with the last part")
        XCTAssertEqual(other.at(now + 600).today(now).pieces, [.init(topic: a, seconds: 1200), .init(topic: b, seconds: 600)])
        XCTAssertEqual(other.at(now + 600).session?.left, 900)
        let late = other.at(now + 7200)
        XCTAssertEqual(late.today(now).study, 2700, "Nothing is counted after the end")
        XCTAssertEqual(late.session?.left, 0)
        XCTAssertEqual(other.at(now).days, other.days)
        XCTAssertEqual(feed().at(now + 7200).days, feed().days, "Nothing grows without a session")
        // The order in which moments are asked for makes no difference.
        XCTAssertEqual(other.at(now + 300).at(now + 600).days, other.at(now + 600).days)
    }

    func testAPausedSessionStandsStill() {
        var paused = feed(topic: a)
        paused.session?.ends = nil
        let later = paused.at(now + 3600)
        XCTAssertEqual(later.days, paused.days)
        XCTAssertEqual(later.session, paused.session)
    }

    func testMidnightStartsADayAndMondayAWeek() {
        var night = feed()
        let midnight = night.calendar.date(byAdding: .day, value: 1, to: night.calendar.startOfDay(for: now))!
        night.written = midnight - 600
        night.session = .init(topic: a, ends: midnight + 900, left: 1500, total: 1500)
        night.tasks = [.init(id: UUID(), title: "A", course: "", done: true, own: true), .init(id: UUID(), title: "B", course: "", done: false, own: true)]
        XCTAssertEqual(night.at(midnight - 1).tasks.count, 2)
        let friday = night.at(midnight + 1200)
        XCTAssertEqual(friday.days[3].pieces.last?.seconds, 1800)
        XCTAssertEqual(friday.today(midnight + 1200).pieces, [.init(topic: a, seconds: 900)])
        XCTAssertEqual(friday.tasks.map(\.title), ["B"], "A finished task belongs to its day")
        XCTAssertEqual(friday.days.map(\.start), night.days.map(\.start))
        let monday = night.at(midnight + 4 * 86400)
        XCTAssertEqual(monday.days.count, 7)
        XCTAssertEqual(monday.days.reduce(0) { $0 + $1.study }, 0)
        XCTAssertEqual(monday.calendar.component(.weekday, from: monday.days[0].start), 2)
        // A session from Sunday into Monday belongs to both weeks.
        var sunday = night
        let start = night.calendar.date(byAdding: .day, value: 3, to: midnight)!
        sunday.written = start - 600
        sunday.session = .init(topic: b, ends: start + 900, left: 1500, total: 1500)
        XCTAssertEqual(sunday.at(start + 900).days[0].pieces, [.init(topic: b, seconds: 900)])
    }

    /// Autumn and spring move the clocks. The days stay whole days.
    func testDaysOfTwentyThreeAndTwentyFiveHours() {
        for month in [3, 10] {
            var feed = WidgetFeed(zone: "Europe/Berlin")
            let noon = feed.calendar.date(from: DateComponents(year: 2026, month: month, day: 26, hour: 12))!
            feed = feed.at(noon)
            XCTAssertEqual(feed.days.count, 7)
            XCTAssertTrue(feed.days.allSatisfy { feed.calendar.startOfDay(for: $0.start) == $0.start })
            XCTAssertEqual(Set(feed.days.map(\.start)).count, 7)
        }
    }

    func testTheGoalFillsOneRing() {
        XCTAssertEqual(feed().share(now)!, 1 / 3, accuracy: 0.0001)
        XCTAssertEqual(feed(120, topic: a).at(now + 7200).share(now), 1)
        var none = feed()
        none.goal = nil
        XCTAssertNil(none.share(now))
    }

    func testMomentsOfTheNextPictures() {
        let running = feed(topic: a), midnight = Date(timeIntervalSince1970: 1_798_750_800)
        XCTAssertEqual(SystemWidget.study.moments(running, from: now), [0, 300, 600, 900, 1200, 1500].map { now + $0 } + [midnight])
        XCTAssertEqual(SystemWidget.nova.moments(running, from: now), SystemWidget.study.moments(running, from: now), "Both show the time of today")
        XCTAssertEqual(SystemWidget.nova.moments(feed(), from: now), [now, midnight])
        var chosen = feed()
        chosen.readyUntil = now + 7200
        XCTAssertEqual(SystemWidget.nova.moments(chosen, from: now), [now, now + 7200, midnight])
        XCTAssertEqual(SystemWidget.tasks.moments(feed(), from: now), [now, midnight])
        var data = feed()
        data.limits = [.init(name: "Codex", windows: [.init(title: "A", left: 40, reset: now + 100), .init(title: "B", left: 40, reset: now - 100)], read: now)]
        XCTAssertEqual(SystemWidget.limits.moments(data, from: now), [now, now + 100, now + 1800, midnight])
        data.targets = [.init(title: "A", date: now + 5400), .init(title: "B", date: now + 6000), .init(title: "C", date: now + 900_000)]
        let hours = SystemWidget.countdown.moments(data, from: now)
        XCTAssertEqual(Array(hours.prefix(5)), [0, 1801, 5400, 5401, 6000].map { now + $0 }, "Full hours before the date, and the dates themselves")
        let hourly = (0..<24).map { now + 1801 + Double($0) * 3600 }
        XCTAssertEqual(hours, (hourly + [now, now + 5400, now + 6000, midnight, midnight + 1]).sorted(), "C loses a day one second after midnight")
        for kind in SystemWidget.allCases {
            for source in [nil, running, data] {
                let moments = kind.moments(source, from: now)
                XCTAssertEqual(moments.first, now)
                XCTAssertEqual(moments, Array(Set(moments)).sorted(), "\(kind)")
                XCTAssertLessThanOrEqual(moments.count, 81)
            }
        }
    }

    func testCountdownStartsTheLiveTimerOneSecondAfterExactlyOneDay() {
        var data = feed()
        let target = now + 86400
        data.targets = [.init(title: "A", date: target)]
        let moments = SystemWidget.countdown.moments(data, from: now)
        XCTAssertEqual(Array(moments.prefix(2)), [now, now + 1])
        XCTAssertTrue(moments.contains(target))

        data.targets.insert(.init(title: "Earlier", date: now + 5400), at: 0)
        XCTAssertEqual(Array(SystemWidget.countdown.moments(data, from: now).prefix(2)), [now, now + 1], "The second row also switches to a live timer")
    }

    func testCountdownRowsLoseDaysAtTheirOwnMinutes() {
        var data = feed()
        data.targets = [.init(title: "A", date: now + 86400 + 11 * 60), .init(title: "B", date: now + 86400 + 37 * 60)]
        let moments = SystemWidget.countdown.moments(data, from: now)
        XCTAssertEqual(Array(moments.prefix(4)), [now, now + 661, now + 2221, now + 4261])
        XCTAssertFalse(moments.contains(now + 5821), "The second row needs no hourly steps")

        let late = now + 23 * 3600 + 37 * 60
        data.targets[1].date = late + 2 * 86400
        XCTAssertTrue(SystemWidget.countdown.moments(data, from: now).contains(late + 1),
                      "The second row can lose a day after the last hourly step")
    }

    func testCountdownSchedulesRowsVisibleAtTheDayChange() {
        var data = feed()
        data.targets = [.init(title: "A", date: now + 1200), .init(title: "B", date: now + 86400 + 300),
                        .init(title: "C", date: now + 86400 + 600), .init(title: "D", date: now + 86400 + 900),
                        .init(title: "E", date: now + 2 * 86400 + 1500), .init(title: "F", date: now + 3 * 86400 + 1800)]
        let moments = SystemWidget.countdown.moments(data, from: now)
        XCTAssertEqual(Array(moments.prefix(8)), [0, 301, 601, 901, 1200, 1201, 1501, 4801].map { now + $0 },
                       "E becomes visible after A expires, F is still hidden")
    }

    /// macOS asks for the next list after the last moment. No picture may outlive
    /// its step until then, also a week after Orbit was used last.
    func testNoPictureOutlivesItsStep() {
        var data = feed()
        data.targets = [.init(title: "A", date: now + 9 * 86400 + 5400)]
        data.readyUntil = now + 7200
        let long = feed(20 * 60, topic: a)
        for (kind, source, step) in [(SystemWidget.day, data, 600.0), (.countdown, data, 3600), (.study, data, 86400), (.nova, data, 86400), (.tasks, data, 86400), (.limits, data, 86400),
                                     (.study, long, 300), (.nova, long, 300)] {
            var time = now, lists = 0, shown: [(Date, Date)] = []
            while time < now + (source == long ? 19 * 3600 : 8 * 86400) {
                let moments = kind.moments(source, from: time), again = SystemWidget.again(after: moments)
                XCTAssertGreaterThan(again, time)
                shown += zip(moments, moments.dropFirst() + [again])
                lists += 1
                time = again
            }
            // After its end a session needs no steps any more.
            let counted = shown.filter { source != long || $0.0 < long.session!.ends! }
            XCTAssertLessThanOrEqual(counted.map { $1.timeIntervalSince($0) }.max() ?? 0, step + 61, "\(kind)")
            XCTAssertLessThanOrEqual(lists, source == long ? 5 : 8 * 5, "\(kind): macOS allows only some lists a day")
            guard kind == .countdown else { continue }
            // The hours beside the days are those of the card at nearly every minute.
            let target = data.targets[0].date
            let wrong = stride(from: 30.0, to: 8 * 86400, by: 60).filter { offset in
                let moment = now + offset, picture = shown.last { $0.0 <= moment }!.0
                return Int(target.timeIntervalSince(moment)) / 3600 != Int(target.timeIntervalSince(picture)) / 3600
            }
            XCTAssertLessThanOrEqual(wrong.count, lists)
        }
    }

    /// Two hours after the last session a new one starts without its topic.
    func testAChosenTopicIsForgottenInTime() {
        var data = feed()
        (data.ready, data.readyUntil) = (a, now + 600)
        XCTAssertEqual(data.at(now + 599).ready, a)
        XCTAssertNil(data.at(now + 600).ready)
        XCTAssertFalse(SystemWidget.nova.same(data, feed()))
    }

    /// The study days keep their zone when the Mac travels, the rest follows it.
    func testAJourneyMovesTasksAndTheDayButNotTheStudyDays() {
        var data = feed()
        data.tasks = [.init(id: UUID(), title: "A", course: "", done: true, own: true)]
        WidgetFeed.here = TimeZone(identifier: "America/New_York")!
        // 02:00 on Friday in Istanbul is still Thursday in New York.
        let night = data.at(now + 12 * 3600)
        XCTAssertEqual(night.tasks.count, 1)
        XCTAssertEqual(night.today(now + 12 * 3600).study, 0)
        XCTAssertEqual(data.dayZone.identifier, "America/New_York")
        data.place = "Asia/Tokyo"
        XCTAssertEqual(data.dayZone.identifier, "Asia/Tokyo")
        XCTAssertFalse(SystemWidget.day.same(feed(), data))
        let tokyo = SystemWidget.day.moments(data, from: now), midnight = WidgetFeed.calendar(data.dayZone).startOfDay(for: now) + 86400
        XCTAssertTrue(tokyo.contains(midnight))
    }

    func testTheEndOfAPeriodIsKnown() {
        let window = WidgetFeed.Limit.Window(title: "A", left: 0, reset: now)
        XCTAssertFalse(window.ended(now - 1))
        XCTAssertTrue(window.ended(now))
        XCTAssertFalse(WidgetFeed.Limit.Window(title: "A", left: 4).ended(now))
    }

    func testLimitGaugeReservesZeroForAnExhaustedAllowance() {
        let tr = OrbitFormat(choice: .turkish), en = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
        let cases: [(Double, String, String)] = [
            (0, "%0", "0%"), (0.01, "<%0,1", "<0.1%"), (100 - 99.9, "%0,1", "0.1%"),
            (0.5, "%0,5", "0.5%"), (0.99, "%0,9", "0.9%"), (1, "%1", "1%"),
            (9.9, "%9", "9%"), (10.1, "%10", "10%"), (99.99, "%99", "99%"), (100, "%100", "100%")
        ]
        for (left, turkish, english) in cases {
            let window = WidgetFeed.Limit.Window(title: "A", left: left, reset: now + 1)
            XCTAssertEqual(window.gauge(at: now)?.text(tr), turkish, "left = \(left)")
            XCTAssertEqual(window.gauge(at: now)?.text(en), english, "left = \(left)")
            XCTAssertNil(window.gauge(at: now + 1))
        }
        XCTAssertNil(WidgetFeed.Limit.Window(title: "A", left: nil).gauge(at: now))
    }

    func testLimitReloadFollowsBothTheDisplayedNumberAndTheWarning() {
        func reading(_ left: Double?) -> WidgetFeed {
            var data = feed()
            data.limits = [.init(name: "Codex", windows: [.init(title: "A", left: 68),
                                                        .init(title: "B", left: left, reset: now + 600)], read: now)]
            return data
        }
        let limits = SystemWidget.limits
        XCTAssertFalse(limits.same(reading(10.1), reading(9.9)))
        XCTAssertFalse(limits.same(reading(41.1), reading(40.9)), "The number alone changes")
        XCTAssertFalse(limits.same(reading(10.1), reading(10)), "Only the critical warning changes")
        XCTAssertFalse(limits.same(reading(30.1), reading(30)), "Only the caution warning changes")
        XCTAssertFalse(limits.same(reading(1), reading(0.5)))
        XCTAssertFalse(limits.same(reading(0.4), reading(0.3)))
        XCTAssertFalse(limits.same(reading(0.01), reading(0)))
        XCTAssertFalse(limits.same(reading(0), reading(nil)))
        XCTAssertTrue(limits.same(reading(40.2), reading(40.9)))
        XCTAssertTrue(limits.same(reading(0.5), reading(0.59)))
        XCTAssertTrue(limits.same(reading(0.01), reading(0.09)))
    }

    /// Orbit saves every few seconds. A widget may not be drawn anew each time.
    func testOnlyAVisibleChangeAsksForANewPicture() {
        let old = feed(topic: a), later = old.at(now + 40)
        XCTAssertTrue(SystemWidget.allCases.allSatisfy { $0.same(old.at(now + 40), later) })
        func changed(_ change: (inout WidgetFeed) -> Void) -> [SystemWidget] {
            var next = later
            change(&next)
            return SystemWidget.allCases.filter { !$0.same(old.at(now + 40), next) }
        }
        XCTAssertEqual(changed { $0.session = nil }, [.study, .nova])
        XCTAssertEqual(changed { $0.session?.ends = nil }, [.study, .nova])
        XCTAssertEqual(changed { $0.session?.topic = b }, [.study, .nova])
        XCTAssertEqual(changed { $0.goal = 90 }, [.study])
        XCTAssertEqual(changed { $0.days[0].pieces = [.init(topic: b, seconds: 60)] }, [.study])
        XCTAssertEqual(changed { $0.days[3].pieces[0].seconds += 60 }, [.study, .nova])
        XCTAssertEqual(changed { $0.recent = [b] }, [.nova])
        XCTAssertEqual(changed { $0.session?.check = true }, [.study, .nova])
        XCTAssertEqual(changed { $0.tasks = [.init(id: UUID(), title: "A", course: "", done: false, own: true)] }, [.tasks])
        XCTAssertEqual(changed { $0.targets = [.init(title: "A", date: now)] }, [.countdown])
        XCTAssertEqual(changed { $0.language = .english }, SystemWidget.allCases)
        XCTAssertEqual(changed { $0.english = true }, SystemWidget.allCases, "The Mac changed its language")
        XCTAssertEqual(SystemWidget.allCases.filter { !$0.same(nil, later) }, SystemWidget.allCases)
        var limits = later
        limits.limits = [.init(name: "Codex", windows: [.init(title: "A", left: 40.2, reset: now + 100)], read: now)]
        var again = limits
        again.limits[0].read = now + 60
        again.limits[0].windows[0].left = 40.4
        XCTAssertTrue(SystemWidget.limits.same(limits, again))
        again.limits[0].read = now + 1600
        XCTAssertFalse(SystemWidget.limits.same(limits, again), "It proves that it is still new")
        again = limits
        again.limits[0].windows[0].left = 38
        XCTAssertFalse(SystemWidget.limits.same(limits, again))
    }

    func testAFeedOffersOnlyWhatItShows() {
        var data = feed()
        data.recent = [a, b]
        let own = UUID(), linked = UUID()
        data.tasks = [.init(id: own, title: "A", course: "", done: false, own: true), .init(id: linked, title: "", course: "", done: false, own: false)]
        XCTAssertEqual(WidgetOrder.all(data), [.start(nil), .start(a.mark), .start(b.mark), .task(own, done: true)])
        data.session = .init(topic: a, ends: now + 1, left: 1, total: 1500)
        XCTAssertEqual(WidgetOrder.all(data), [.pause, .task(own, done: true)])
        XCTAssertEqual(WidgetOrder.all(data.at(now + 1)), [.start(nil), .start(a.mark), .start(b.mark), .task(own, done: true)])
        data.session?.ends = nil
        data.tasks[0].done = true
        XCTAssertEqual(WidgetOrder.all(data), [.resume, .task(own, done: false)], "A late second click does not take the first one back")
        data.session?.left = 0
        XCTAssertEqual(WidgetOrder.all(data), [.start(nil), .start(a.mark), .start(b.mark), .task(own, done: false)])
        XCTAssertEqual(Set(([.start(nil), .start(a.mark), .start(b.mark), .pause, .resume, .task(own, done: true), .task(own, done: false), .task(linked, done: true)] as [WidgetOrder]).map(\.name)).count, 8)
        // The mark belongs to the words, not to the place or the colour.
        XCTAssertEqual(a.mark, WidgetFeed.Topic(name: "CS 301", slot: 7).mark)
        XCTAssertEqual(Set(["CS 301", "CS301", "cs 301", "", "Türkçe"].map { WidgetFeed.Topic(name: $0).mark }).count, 5)
    }

    func testNovaSwitchesToStartExactlyWhenTimeRunsOut() {
        var data = feed(topic: a)
        data.closed = true
        let end = now + 1500, nova = SystemWidget.nova
        let last = data.at(end - 0.5), finished = data.at(end)
        XCTAssertTrue(nova.same(data.at(end - 1), last), "Small differences still count as the same running clock")
        XCTAssertFalse(nova.same(last, finished), "The clock tolerance must not hide the new button")
        XCTAssertEqual(nova.address(last, .small), WidgetOrder.pause.link)
        XCTAssertEqual(finished.session?.left, 0, "Nova still needs the finished session for its checkmark")
        XCTAssertEqual(WidgetOrder.all(finished), [.start(nil)])
        XCTAssertEqual(nova.address(finished, .small), WidgetOrder.start(nil).link)
        XCTAssertEqual(nova.address(data.at(end + 60), .small), WidgetOrder.start(nil).link)

        var paused = last
        paused.session?.ends = nil
        paused.session?.check = true
        XCTAssertEqual(nova.address(paused, .small), WidgetOrder.resume.link)
        var over = paused
        over.session?.left = 0
        XCTAssertFalse(nova.same(paused, over))
        XCTAssertEqual(nova.address(over, .small), WidgetOrder.start(nil).link)
        over.cover([.nova])
        XCTAssertEqual(WidgetOrder.all(over), [])
        XCTAssertEqual(nova.address(over, .small), nova.link)
    }

    /// macOS hands over addresses. Everything but its own ones is ignored.
    func testOnlyTheAddressesOfTheWidgetsAreUnderstood() {
        for kind in SystemWidget.allCases {
            XCTAssertEqual(SystemWidget(link: kind.link), kind)
            XCTAssertNil(WidgetOrder(link: kind.link), "A click beside the buttons is no order")
        }
        for order in [.start(nil), .start(a.mark), .start(WidgetFeed.Topic().mark), .pause, .resume, .task(UUID(), done: true), .task(UUID(), done: false)] as [WidgetOrder] {
            XCTAssertEqual(WidgetOrder(link: order.link), order)
            XCTAssertNil(SystemWidget(link: order.link))
        }
        for text in ["orbit-widget:", "orbit-widget:all", "orbit-widget:study/x", "https://study", "study", "orbit-widget:study?x=1", "orbit-widget:start.",
                     "orbit-widget:start.-1", "orbit-widget:start.X", "orbit-widget:start.a.b", "orbit-widget:pause.1", "orbit-widget:task", "orbit-widget:task.1", "https:start",
                     "orbit-widget:task.5A5AF40F-915D-4793-9C31-05E1D839502B", "orbit-widget:task.5A5AF40F-915D-4793-9C31-05E1D839502B.maybe"] {
            XCTAssertNil(SystemWidget(link: URL(string: text)!), text)
            XCTAssertNil(WidgetOrder(link: URL(string: text)!), text)
        }
    }

    /// Nobody hears a button of a closed Orbit. The same place opens it then
    /// and brings the order along.
    func testAClosedOrbitIsOpenedWithTheOrder() {
        var feed = feed()
        XCTAssertEqual(SystemWidget.nova.address(nil, .small), SystemWidget.nova.link)
        XCTAssertEqual(SystemWidget.nova.address(feed, .small), SystemWidget.nova.link, "The button works by itself")
        let open = feed
        feed.closed = true
        XCTAssertEqual(SystemWidget.nova.address(feed, .small), WidgetOrder.start(nil).link)
        feed.session = .init(topic: a, ends: now + 600, left: 600, total: 1500)
        XCTAssertEqual(SystemWidget.nova.address(feed.at(now + 60), .small), WidgetOrder.pause.link, "It stays closed at a later moment")
        feed.session?.ends = nil
        XCTAssertEqual(SystemWidget.nova.address(feed, .small), WidgetOrder.resume.link)
        for kind in SystemWidget.allCases {
            XCTAssertEqual(kind.address(feed, .medium), kind.link, "Larger widgets have a link for every button")
            if kind != .nova { XCTAssertEqual(kind.address(feed, .small), kind.link) }
        }
        var closed = open
        closed.closed = true
        XCTAssertEqual(SystemWidget.allCases.filter { !$0.same(open, closed) }, [.nova, .tasks], "Only widgets with buttons change")
        closed.closed = false
        XCTAssertTrue(SystemWidget.allCases.allSatisfy { $0.same(open, closed) })
    }

    func testTheFileKeepsEverythingAndRejectsDamage() throws {
        var data = feed(topic: a)
        data.recent = [a]
        data.limits = [.init(name: "Codex", windows: [.init(title: "A", left: nil, reset: nil)], read: now)]
        let bytes = try XCTUnwrap(data.data())
        XCTAssertEqual(WidgetFeed.read(bytes), data)
        XCTAssertNil(WidgetFeed.read(nil))
        XCTAssertNil(WidgetFeed.read(Data("{".utf8)))
        XCTAssertNil(WidgetFeed.read(Data(count: WidgetFeed.limit + 1)))
        XCTAssertLessThan(bytes.count, 4096)
    }
}
