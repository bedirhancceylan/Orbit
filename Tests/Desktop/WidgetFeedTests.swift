import XCTest
import Foundation
@testable import Desk

/// What the widgets of macOS draw while Orbit does not say anything new.
final class WidgetFeedTests: XCTestCase {
    /// Thursday, 31 December 2026, 14:00 in Istanbul.
    private let now = Date(timeIntervalSince1970: 1_798_714_800)
    private let a = WidgetFeed.Topic(name: "CS 301", slot: 0), b = WidgetFeed.Topic(name: "CS 310", slot: 1)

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
        XCTAssertEqual(SystemWidget.nova.moments(running, from: now), [now, now + 1500])
        XCTAssertEqual(SystemWidget.nova.moments(feed(), from: now), [now])
        XCTAssertEqual(SystemWidget.tasks.moments(feed(), from: now), [now, midnight])
        var data = feed()
        data.limits = [.init(name: "Codex", windows: [.init(minutes: 300, left: 40, reset: now + 100), .init(minutes: 10080, left: 40, reset: now - 100)], read: now)]
        XCTAssertEqual(SystemWidget.limits.moments(data, from: now), [now, now + 100, now + 1800])
        data.targets = [.init(title: "A", date: now + 5400)]
        XCTAssertTrue(SystemWidget.countdown.moments(data, from: now).contains(now + 5400))
        XCTAssertEqual(SystemWidget.countdown.moments(data, from: now).count, 26)
        for kind in SystemWidget.allCases {
            for source in [nil, running, data] {
                let moments = kind.moments(source, from: now)
                XCTAssertEqual(moments.first, now)
                XCTAssertEqual(moments, Array(Set(moments)).sorted(), "\(kind)")
                XCTAssertLessThanOrEqual(moments.count, 81)
            }
        }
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
        XCTAssertEqual(changed { $0.tasks = [.init(id: UUID(), title: "A", course: "", done: false, own: true)] }, [.tasks])
        XCTAssertEqual(changed { $0.targets = [.init(title: "A", date: now)] }, [.countdown])
        XCTAssertEqual(changed { $0.language = .english }, SystemWidget.allCases)
        XCTAssertEqual(SystemWidget.allCases.filter { !$0.same(nil, later) }, SystemWidget.allCases)
        var limits = later
        limits.limits = [.init(name: "Codex", windows: [.init(minutes: 300, left: 40.2, reset: now + 100)], read: now)]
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
        XCTAssertEqual(WidgetOrder.all(data), [.start(nil), .start(0), .start(1), .task(own)])
        data.session = .init(topic: a, ends: now, left: 0, total: 1500)
        XCTAssertEqual(WidgetOrder.all(data), [.pause, .task(own)])
        data.session?.ends = nil
        XCTAssertEqual(WidgetOrder.all(data), [.resume, .task(own)])
        XCTAssertEqual(Set(([.start(nil), .start(0), .start(1), .pause, .resume, .task(own), .task(linked)] as [WidgetOrder]).map(\.name)).count, 7)
    }

    /// macOS hands over addresses. Everything but its own ones is ignored.
    func testOnlyTheAddressesOfTheWidgetsAreUnderstood() {
        for kind in SystemWidget.allCases {
            XCTAssertEqual(SystemWidget(link: kind.link), kind)
            XCTAssertNil(WidgetOrder(link: kind.link), "A click beside the buttons is no order")
        }
        for order in [.start(nil), .start(0), .start(2), .pause, .resume, .task(UUID())] as [WidgetOrder] {
            XCTAssertEqual(WidgetOrder(link: order.link), order)
            XCTAssertNil(SystemWidget(link: order.link))
        }
        for text in ["orbit-widget:", "orbit-widget:all", "orbit-widget:study/x", "https://study", "study", "orbit-widget:study?x=1", "orbit-widget:start.",
                     "orbit-widget:start.-1", "orbit-widget:start.x", "orbit-widget:pause.1", "orbit-widget:task", "orbit-widget:task.1", "https:start"] {
            XCTAssertNil(SystemWidget(link: URL(string: text)!), text)
            XCTAssertNil(WidgetOrder(link: URL(string: text)!), text)
        }
    }

    func testTheFileKeepsEverythingAndRejectsDamage() throws {
        var data = feed(topic: a)
        data.recent = [a]
        data.limits = [.init(name: "Codex", windows: [.init(minutes: nil, left: nil, reset: nil)], read: now)]
        let bytes = try XCTUnwrap(data.data())
        XCTAssertEqual(WidgetFeed.read(bytes), data)
        XCTAssertNil(WidgetFeed.read(nil))
        XCTAssertNil(WidgetFeed.read(Data("{".utf8)))
        XCTAssertNil(WidgetFeed.read(Data(count: WidgetFeed.limit + 1)))
        XCTAssertLessThan(bytes.count, 4096)
    }
}
