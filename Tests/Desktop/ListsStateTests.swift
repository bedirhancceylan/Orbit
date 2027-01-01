import SwiftUI
import XCTest
@testable import Desk

/// The reminders, news, repository and pull request cards in the states that the
/// catalog does not show.
extension CardStateTests {
    /// The room, the background and the colours of the desktop card.
    @MainActor private func listCard<V: View>(_ face: V, _ finish: Finish = .dusk) -> AnyView {
        let room = WidgetSize.square.content
        return AnyView(face.frame(width: room.width, height: room.height).padding(WidgetSize.inset)
            .background { GlassFinish(style: finish, demo: true) }.background { if finish != .dusk { OrbitBackdrop() } }
            .environment(\.colorScheme, finish == .pearl ? .light : .dark))
    }

    @MainActor func testReminderStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        // Thursday, 31 December 2026 at 10:00.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        let now = try XCTUnwrap(calendar.date(from: .init(year: 2026, month: 12, day: 31, hour: 10)))
        for english in [false, true] {
            OrbitLanguage.english = english
            let sample = CardSamples.reminders(now: now, calendar: calendar)
            @MainActor func item(_ id: String, _ title: String, day: Int?, hour: Int? = nil, list: String = "Üniversite", priority: Int = 0, readOnly: Bool = false) -> WorkReminderItem {
                var due: DateComponents?
                if let day, let date = calendar.date(byAdding: .day, value: day, to: now) {
                    var parts = calendar.dateComponents([.year, .month, .day], from: date)
                    parts.hour = hour
                    parts.minute = hour == nil ? nil : 30
                    due = parts
                }
                return .init(id: id, title: title, due: due, list: list, priority: priority, readOnly: readOnly)
            }
            @MainActor func card(_ items: [WorkReminderItem], phase: ReminderFace.Phase = .open, example: Bool = false, loading: Bool = false, question: ReminderQuestion? = nil,
                      chosen: String? = nil, notice: WorkNotice? = nil, finish: Finish = .dusk) -> AnyView {
                listCard(ReminderFace(phase: phase, items: items, now: now, example: example, loading: loading, question: question, chosen: .constant(chosen),
                                      byPriority: .constant(false), notice: .constant(notice)) { _ in }, finish)
            }
            let long = orbitText("Diferansiyel denklemler ödevinin son iki sorusunu kontrol edip derse yükle",
                                 "Check the last two questions of the differential equations homework and upload it")
            let late = item("late", orbitText("Kulüp aidatını öde", "Pay the club fee"), day: -2, hour: 12, priority: 1)
            let wordy = item("long", long, day: 0, hour: 12, list: orbitText("Bahar dönemi ödev ve proje teslimleri", "Spring homework and project deadlines"), priority: 5)
            let bare = item("bare", long, day: nil)
            let locked = item("locked", orbitText("Ortak listedeki kayıt", "Entry of a shared list"), day: 9, hour: 18, readOnly: true)
            let first = sample[0]
            // The first of the example is due tomorrow, so another one moves.
            let today = item("today", first.title, day: 0, hour: 16)
            let move = ReminderQuestion(identifier: today.id, title: today.title, old: today.due, change: .tomorrow, plan: WorkReminderPlan(now: now, original: today.due))
            let done = ReminderQuestion(identifier: first.id, title: first.title, old: first.due, change: .complete, plan: nil)
            let many = [late, wordy, locked, bare] + sample
            let language = english ? "en" : "tr"
            try export("lists-reminders-" + language, columns: 4, cell: WidgetSize.square.size, [
                ("Example", card(sample, example: true)), ("One", card([first])), ("Two", card(Array(sample.prefix(2)))), ("Many, one late", card(many)),
                ("Long title", card([wordy, locked, bare])), ("No date", card([bare] + sample, chosen: "bare")), ("Read only, next year", card([locked] + sample, chosen: "locked")),
                ("Move", card([today] + sample, question: move)), ("Complete", card(sample, question: done)), ("Not saved", card(sample, notice: .failed(WorkReminders.Issue.write.message))),
                ("Refresh", card(sample, loading: true)), ("Pearl", card(many, finish: .pearl))
            ])
            try export("lists-reminders-closed-" + language, columns: 4, cell: WidgetSize.square.size, [
                ("Setup", card([], phase: .closed(.undecided))), ("Hidden", card([], phase: .closed(.granted))), ("Denied", card([], phase: .closed(.denied))),
                ("First load", card([], phase: .closed(.granted), loading: true)), ("Nothing open", card([])), ("Unreadable", card([], phase: .unreadable))
            ])
        }
    }

    @MainActor func testSourceListStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let now = Date(timeIntervalSince1970: 1_798_714_800)
        for english in [false, true] {
            OrbitLanguage.english = english
            let language = english ? "en" : "tr"
            @MainActor func answer(_ entries: [DevEntry], repo: DevService.Repo? = nil, title: String? = nil, full: Bool = false) -> DevService.Result {
                var result = DevService.Result()
                result.entries = entries
                result.repo = repo
                result.feedTitle = title
                result.pageFull = full
                return result
            }
            /// Each answer belongs to one refresh. Nil is a request that failed as a whole.
            @MainActor func state(_ kind: Kind, _ source: String, _ answers: [DevService.Result?], failure: OrbitNetworkError = .offline, busy: Bool = false, age: Double = 1200) -> DevListState {
                var state = DevListState(kind)
                state.start(source)
                for (place, answer) in answers.enumerated() {
                    if place > 0 { state.refresh() }
                    guard let token = state.session.id else { break }
                    state.finish(token, response: answer, error: answer == nil ? .init(cause: failure) : nil, date: now - age + Double(place) * 60)
                }
                if busy, !answers.isEmpty { state.refresh() }
                return state
            }
            @MainActor func card(_ state: DevListState, example: Bool = false, address: String = "", saved: Bool = false, error: String? = nil, forgotten: Bool = false, finish: Finish = .dusk) -> AnyView {
                listCard(DevListFace(state: state, now: now, example: example, address: .constant(address), saved: saved, error: error, forgotten: forgotten) { _ in }, finish)
            }
            @MainActor func failed(_ part: WritableKeyPath<DevService.Result, DevFailure?>, _ cause: OrbitNetworkError, _ entries: [DevEntry] = [], repo: DevService.Repo? = nil) -> DevService.Result {
                var result = answer(entries, repo: repo)
                result[keyPath: part] = .init(cause: cause, retry: cause == .limited ? now + 1800 : nil)
                return result
            }

            let feed = "https://example.org/feed", titled = orbitText("Kampüs Bülteni", "Campus Bulletin")
            let sample = CardSamples.source(.news, now: now).result?.entries ?? []
            @MainActor func story(_ title: String, days: Double? = nil, link: Bool = true) -> DevEntry {
                .init(title: title, url: link ? URL(string: "https://example.org/") : nil, publicationDate: days.map { now - $0 * 86_400 })
            }
            let three = orbitText("Öğrenci işleri bahar dönemi ders kayıtlarının başlangıç gününü bir hafta öne aldı",
                                  "The registrar moved the start of spring course registration forward by one week")
            let endless = Array(repeating: three, count: 6).joined(separator: ". ")
            let news = answer(sample, title: titled)
            try export("lists-news-" + language, columns: 4, cell: WidgetSize.square.size, [
                ("Example", card(state(.news, feed, [news]), example: true)), ("Long headlines", card(state(.news, feed, [answer([story(three, days: 0), story(three, days: 1), story(three, days: 400), story(three, days: 9)], title: titled + " · " + titled)]))),
                ("400 characters", card(state(.news, feed, [answer([story(endless, days: 1)] + sample)]))), ("One", card(state(.news, feed, [answer([story(three, days: 2)], title: titled)]))),
                ("Two", card(state(.news, feed, [answer(Array(sample.prefix(2)), title: titled)]))), ("No dates, no links, no title", card(state(.news, "https://student-newspaper.campus.example.org/feed", [answer(["1", "2", "3", "4"].map { story(titled + " " + $0, link: false) })]))),
                ("Refresh", card(state(.news, feed, [news], busy: true))), ("Old, offline", card(state(.news, feed, [news, nil]))),
                ("Two days old", card(state(.news, feed, [news], age: 172_800))), ("Empty", card(state(.news, feed, [answer([])]))),
                ("First load failed", card(state(.news, feed, [nil]))), ("Not a feed", card(state(.news, feed, [nil], failure: .malformed)))
            ])

            let atlas = "studio/atlas", repo = DevService.Repo(stargazers_count: 128, forks_count: 16, default_branch: "main")
            let great = DevService.Repo(stargazers_count: 1_245_318, forks_count: 123_456, default_branch: "release/2026-winter-maintenance")
            let owner = "a-very-long-organization-name-of-39-abc", project = String(repeating: "timetable-", count: 9) + "2026"
            @MainActor func record(_ number: Int, _ title: String, draft: Bool = false) -> DevEntry {
                .init(title: title, url: URL(string: "https://example.org/"), stableID: Int64(number), number: number, author: number.isMultiple(of: 2) ? owner : "mira", draft: draft)
            }
            let issues = CardSamples.source(.github, now: now).result?.entries ?? [], pulls = CardSamples.source(.pulls, now: now).result?.entries ?? []
            let page = (1...22).map { record(500 - $0, three, draft: $0.isMultiple(of: 4)) }
            let loaded = answer(issues, repo: repo)
            try export("lists-github-" + language, columns: 4, cell: WidgetSize.square.size, [
                ("Example", card(state(.github, atlas, [loaded]), example: true)), ("No issues", card(state(.github, atlas, [answer([], repo: .init(stargazers_count: 7, forks_count: 1, default_branch: "main"))]))),
                ("One", card(state(.github, atlas, [answer(Array(issues.prefix(1)), repo: repo)]))), ("Two", card(state(.github, atlas, [answer(Array(issues.prefix(2)), repo: repo)]))),
                ("Full page, long names", card(state(.github, owner + "/" + project, [answer(page, repo: great, full: true)]))), ("One new", card(state(.github, atlas, [answer(Array(issues.dropFirst()), repo: repo), loaded]))),
                ("Old, offline", card(state(.github, atlas, [loaded, nil]))), ("Summary failed later", card(state(.github, atlas, [loaded, failed(\.metadataError, .limited, issues)]))),
                ("Summary never came", card(state(.github, atlas, [failed(\.metadataError, .limited, issues)]))), ("List never came", card(state(.github, atlas, [failed(\.listError, .timeout, repo: repo)]))),
                ("Not found", card(state(.github, atlas, [nil], failure: .empty))), ("Pearl", card(state(.github, atlas, [loaded]), finish: .pearl))
            ])
            let open = answer(pulls)
            try export("lists-pulls-" + language, columns: 4, cell: WidgetSize.square.size, [
                ("Example", card(state(.pulls, atlas, [open]), example: true)), ("None", card(state(.pulls, atlas, [answer([])]))), ("One", card(state(.pulls, atlas, [answer(Array(pulls.prefix(1)))]))),
                ("Only drafts", card(state(.pulls, atlas, [answer([record(8, titled, draft: true), record(7, titled, draft: true)])]))),
                ("Full page, long names", card(state(.pulls, owner + "/" + project, [answer(page + (1...8).map { record($0, titled) }, full: true)]))), ("One new", card(state(.pulls, atlas, [answer(Array(pulls.dropFirst())), open]))),
                ("Old, limit reached", card(state(.pulls, atlas, [open, failed(\.listError, .limited)]))), ("Refresh", card(state(.pulls, atlas, [open], busy: true))),
                ("First load failed", card(state(.pulls, atlas, [failed(\.listError, .server(503))]))), ("Pearl", card(state(.pulls, atlas, [open]), finish: .pearl)),
                ("Clear", card(state(.pulls, atlas, [open]), finish: .clear)), ("Liquid", card(state(.pulls, atlas, [open]), finish: .liquid))
            ])
            let new = [Kind.news, .github, .pulls].map { ("New \($0.rawValue)", card(DevListState($0))) }
            try export("lists-setup-" + language, columns: 4, cell: WidgetSize.square.size, new + [
                ("Saved address", card(DevListState(.news), address: feed, saved: true)), ("Wrong address", card(DevListState(.github), address: "atlas", error: DevSourceError.invalidRepo.errorDescription)),
                ("Address forgotten", card(DevListState(.pulls), forgotten: true)), ("First load", card(state(.news, feed, []), address: feed, saved: true)), ("Pearl", card(DevListState(.news), finish: .pearl))
            ])
        }
    }
}
