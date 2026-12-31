import SwiftUI
import XCTest
@testable import Desk

/// The widgets of the macOS gallery in their sizes and states, for review.
extension CardStateTests {
    @MainActor func testSystemWidgetFaces() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        // Thursday, 31 December 2026 in Istanbul. A counter needs the real time.
        let noon = Date(timeIntervalSince1970: 1_798_714_800), live = Date.now, zone = TimeZone(identifier: "Europe/Istanbul")!
        for english in [false, true] {
            OrbitLanguage.english = english
            let long = WidgetFeed.Topic(name: "Diferansiyel denklemler ve uygulamaları", slot: 4)
            func feed(_ now: Date = noon, _ change: (inout WidgetFeed) -> Void = { _ in }) -> WidgetFeed {
                var feed = WidgetFeed.sample(now)
                change(&feed)
                return feed
            }
            func session(_ topic: WidgetFeed.Topic, left: Double, paused: Bool = false) -> (inout WidgetFeed) -> Void {
                { $0.session = .init(topic: topic, ends: paused ? nil : live + left, left: left, total: 1500) }
            }
            func sheet<V: View>(_ view: V) -> AnyView {
                AnyView(view.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(.white).background(WidgetInk.card)
                    .environment(\.locale, OrbitFormat.current.locale))
            }
            func day(_ hour: Double, _ space: WidgetSpace) -> AnyView {
                let time = noon + (hour - 14) * 3600
                return AnyView(DayWidgetFace(now: time, zone: zone, space: space).padding(16).background { DayWidgetScene(now: time, zone: zone) })
            }
            func study(_ feed: WidgetFeed, _ space: WidgetSpace, at now: Date = noon) -> AnyView { sheet(StudyWidgetFace(feed: feed, now: now, space: space)) }
            func nova(_ feed: WidgetFeed, _ space: WidgetSpace, at now: Date = noon) -> AnyView { sheet(NovaWidgetFace(feed: feed, now: now, space: space)) }
            /// Links instead of buttons. It has to look the same.
            func closed(_ view: AnyView, _ way: WidgetWay) -> AnyView { AnyView(view.environment(\.widgetWay, way)) }
            func tasks(_ feed: WidgetFeed, _ space: WidgetSpace) -> AnyView { sheet(TasksWidgetFace(feed: feed, space: space)) }
            func limits(_ feed: WidgetFeed, _ space: WidgetSpace) -> AnyView { sheet(LimitsWidgetFace(feed: feed, now: live, space: space)) }
            func countdown(_ feed: WidgetFeed, _ space: WidgetSpace, at now: Date = noon) -> AnyView { sheet(CountdownWidgetFace(feed: feed, now: now, space: space)) }

            let a = feed().recent[0], normal = feed(), current = feed(live)
            let bare = feed { $0.days = $0.days.map { .init(start: $0.start) }; $0.recent = [] }
            let done = feed { feed in feed.tasks.indices.forEach { feed.tasks[$0].done = true } }
            let empty = feed { $0.tasks = []; $0.limits = []; $0.targets = [] }
            let wordy = feed { feed in
                feed.tasks[0] = .init(id: UUID(), title: "Doğrusal cebirde özdeğer problemlerini baştan sona tekrar et", course: "Lineer cebir", done: false, own: true)
                feed.tasks[1] = .init(id: UUID(), title: "", course: "", done: false, own: false)
                feed.targets[0].title = "Yüksek lisans tez savunması ve jüri toplantısı"
                feed.days[3].pieces = [.init(topic: long, seconds: 5400), .init(topic: a, seconds: 3000), .init(topic: .init(), seconds: 9000)]
            }
            let old = feed(live) { feed in
                feed.limits = [.init(name: "Claude", windows: [.init(title: orbitText("Oturum", "Session"), left: 4, reset: live + 900), .init(title: orbitText("Haftalık", "Weekly"), left: nil, reset: nil)], read: live - 5400)]
            }
            let over = feed(live) { feed in
                feed.limits[0].read = live - 90_000
                feed.limits[0].windows[0].reset = live - 60
                feed.limits[1].windows[1].title = orbitText("Sonnet · haftalık", "Sonnet · weekly")
            }
            let unread = feed { $0.limits = [.init(name: "Codex", windows: [], read: .distantPast)] }
            let check = feed(noon, { $0.session = .init(topic: $0.recent[0], ends: nil, left: 960, total: 1500, check: true) })
            let chosen = feed { $0.ready = $0.recent[1] }
            let past = feed { $0.targets = [.init(title: $0.targets[0].title, date: noon - 60)] }
            let course = feed { $0.tasks[1].course = "Introduction to Computer Science" }
            let near = feed { $0.targets = [.init(title: $0.targets[0].title, date: live + 5000)] }
            let single = feed { $0.targets = [.init(title: $0.targets[1].title, date: noon + 90000)] }
            let language = english ? "en" : "tr"

            try export("widgets-small-" + language, columns: 6, cell: .init(width: 164, height: 164), [
                ("Study", study(normal, .small)), ("Study, running", study(feed(live, session(a, left: 960)), .small, at: live)), ("Study, long topic", study(feed(live, session(long, left: 960)), .small, at: live)),
                ("Study, nothing yet", study(bare, .small)), ("Study, no goal", study(feed { $0.goal = nil }, .small)), ("Orbit never opened", sheet(WidgetWelcome())), ("Nova, Orbit closed", closed(nova(normal, .small), .whole)),
                ("Nova", nova(normal, .small)), ("Nova, running", nova(feed(live, session(a, left: 960)), .small, at: live)), ("Nova, long topic", nova(feed(live, session(long, left: 960)), .small, at: live)),
                ("Nova, no topic", nova(feed(live, session(.init(), left: 960)), .small, at: live)), ("Nova, paused", nova(feed(noon, session(a, left: 960, paused: true)), .small)), ("Nova, finished", nova(feed(noon, session(a, left: 0)), .small)),
                ("Tasks", tasks(normal, .small)), ("Tasks, long", tasks(wordy, .small)), ("Tasks, all done", tasks(done, .small)), ("Tasks, none", tasks(empty, .small)),
                ("Limits", limits(current, .small)), ("Limits, old and low", limits(old, .small)), ("Limits, none", limits(empty, .small)),
                ("Limits, period over", limits(over, .small)), ("Limits, not read yet", limits(unread, .small)), ("Nova, topic chosen", nova(chosen, .small)), ("Nova, check first", nova(check, .small)), ("Countdown, has come", countdown(past, .small)),
                ("Countdown", countdown(normal, .small)), ("Countdown, one day", countdown(single, .small)), ("Countdown, long", countdown(wordy, .small)), ("Countdown, today", countdown(near, .small, at: live)), ("Countdown, none", countdown(empty, .small)),
                ("Day 07", day(7, .small)), ("Day 10", day(10, .small)), ("Day 14", day(14, .small)), ("Day 18", day(18, .small)), ("Day 21", day(21.5, .small)), ("Day 02", day(2, .small))
            ])
            try export("widgets-medium-" + language, columns: 3, cell: .init(width: 344, height: 164), [
                ("Study", study(normal, .medium)), ("Study, running", study(feed(live, session(a, left: 960)), .medium, at: live)), ("Study, nothing yet", study(bare, .medium)),
                ("Nova", nova(normal, .medium)), ("Nova, running", nova(feed(live, session(a, left: 960)), .medium, at: live)), ("Nova, paused, long topic", nova(feed(noon, session(long, left: 960, paused: true)), .medium)),
                ("Nova, no topics yet", nova(bare, .medium)), ("Tasks", tasks(normal, .medium)), ("Tasks, long", tasks(wordy, .medium)),
                ("Tasks, none", tasks(empty, .medium)), ("Limits", limits(current, .medium)), ("Limits, one account", limits(old, .medium)),
                ("Countdown", countdown(normal, .medium)), ("Countdown, one date", countdown(single, .medium)), ("Countdown, today", countdown(near, .medium, at: live)),
                ("Day 14", day(14, .medium)), ("Day 21", day(21.5, .medium)), ("Orbit never opened", sheet(WidgetWelcome())),
                ("Nova, Orbit closed", closed(nova(normal, .medium), .links)), ("Tasks, Orbit closed", closed(tasks(normal, .medium), .links)),
                ("Tasks, long course", tasks(course, .medium)), ("Limits, period over", limits(over, .medium)), ("Nova, topic chosen", nova(chosen, .medium)), ("Countdown, soon", countdown(feed(live) { $0.targets[1].date = live + 7000; $0.targets[0].date = live + 5000 }, .medium, at: live))
            ])
            try export("widgets-large-" + language, columns: 3, cell: .init(width: 344, height: 344), [
                ("Study", study(normal, .large)), ("Study, long topics", study(wordy, .large)), ("Study, nothing yet, no goal", study(feed { $0.days = $0.days.map { .init(start: $0.start) }; $0.goal = nil }, .large)),
                ("Day 10", day(10, .large)), ("Day 18", day(18, .large)), ("Day 21", day(21.5, .large))
            ])
        }
    }
}
