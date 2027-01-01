import XCTest
@testable import Desk

final class StudyStatusTests: XCTestCase {
    private func paired(_ name: String, _ status: OrbitPeerCircle.Kind? = nil, sharing: Bool = false) -> OrbitPeerCircle.Person {
        .init(id: UUID(), alias: name, sharing: sharing, status: status)
    }
    private func hosted(_ name: String, _ state: FriendState, _ seconds: Int? = nil) -> StudyPeer {
        .init(code: "CODE" + name, name: name, relation: .friend, state: state, seconds: seconds)
    }

    func testFriendsFromBothSourcesStandTogether() {
        let near = [paired("Deniz", .study), paired("Mira", .rest)], far = [hosted("Ada", .study, 600), hosted("Can", .away)]
        let people = StudyStatus.people(near, far, after: [], stale: false)
        XCTAssertEqual(people.map(\.name), ["Deniz", "Mira", "Ada", "Can"])
        XCTAssertEqual(people.map(\.state), [.study, .rest, .study, .away])
        XCTAssertEqual(people.map(\.hosted), [false, false, true, true])
        XCTAssertNil(people[0].duration)
        XCTAssertNotNil(people[2].duration)
    }

    func testRowsKeepTheirPlaceWhenAStatusChanges() {
        let first = StudyStatus.people([], [hosted("Ada", .away), hosted("Can", .away), hosted("Ece", .away)], after: [], stale: false)
        let next = StudyStatus.people([], [hosted("Ece", .study), hosted("Can", .rest), hosted("Ada", .away)], after: first.map(\.id), stale: false)
        XCTAssertEqual(next.map(\.name), ["Ada", "Can", "Ece"])
    }

    func testPagesHoldThreeFriends() {
        var status = StudyStatus()
        XCTAssertEqual(status.pages, 1)
        status.people = (1...7).map { .init(id: "\($0)", name: "\($0)") }
        XCTAssertEqual(status.pages, 3)
        XCTAssertEqual(status.visible(0).map(\.name), ["1", "2", "3"])
        XCTAssertEqual(status.visible(2).map(\.name), ["7"])
        XCTAssertEqual(status.visible(9).map(\.name), ["7"], "A shorter list never leaves an empty page")
        status.people.removeLast(4)
        XCTAssertEqual(status.pages, 1)
    }

    func testAnOldStatusOfTheServerIsNotShownAsPresent() {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            let person = StudyStatus.people([], [hosted("Ada", .study, 600)], after: [], stale: true)[0]
            XCTAssertEqual(person.label, english ? "Out of date" : "Güncel değil")
            XCTAssertNil(person.duration)
            XCTAssertEqual(StudyStatus.Person(id: "", name: "Mira", state: .rest).spoken, english ? "Mira, on a break" : "Mira, molada")
        }
    }

    func testFootTellsWhatMattersMost() {
        var status = StudyStatus()
        XCTAssertEqual(status.foot, .add)
        status.requests = 2
        XCTAssertEqual(status.foot, .requests(2))
        status.requests = 0
        status.people = [.init(id: "a", name: "Ada")]
        XCTAssertEqual(status.foot, .sharing(StudyStatus.permission(0), on: false, hosted: false))
        status.allowed = 1
        XCTAssertEqual(status.foot, .sharing(StudyStatus.permission(1), on: true, hosted: false))
        status.offline = true
        XCTAssertEqual(status.foot, .offline)
        status.offline = false
        status.allowed = 0
        status.server = .init(sharing: true, offline: false)
        guard case .sharing(_, on: true, hosted: true) = status.foot else { return XCTFail("The server shares the status") }
        status.people = [.init(id: "b", name: "Can", state: .study, hosted: true)]
        status.server = .init(sharing: false, offline: false)
        XCTAssertEqual(status.foot, .sharing(StudyStatus.permission(0), on: false, hosted: true))
        status.server?.offline = true
        XCTAssertEqual(status.foot, .offline)
    }

    func testBarsAddUpToTheSum() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var status = StudyStatus()
        status.days = [0, 1200, 0, 5400, 90_000, 60, 3540].enumerated().map { .init(date: start + Double($0.offset) * 86_400, seconds: $0.element, today: $0.offset == 6) }
        XCTAssertEqual(status.week, 100_200)
        XCTAssertNotEqual(StudyStatus.duration(status.week), FriendState.duration(status.week), "A week is not cut at 25 hours")
        XCTAssertTrue(status.showsWeek && status.showsBars)
    }

    /// The bars and the sum of the study history describe the same seven days.
    func testBarsUseTheStudyHistory() {
        let now = Date(timeIntervalSince1970: 1_800_000_000), store = FocusStore()
        store.now = { now }
        for back in [0, 2, 6, 7] {
            let id = UUID(), start = now - Double(back) * 86_400 - 7200
            store.archive.sessions[id] = FocusEntry(id: id, widget: id, label: "Fizik", started: start, spans: [.init(start: start, end: start + 1800)], completed: true)
        }
        let week = store.week(containing: now)
        XCTAssertEqual(week.dates.count, 7)
        XCTAssertEqual(week.dates.last, week.today)
        let bars = week.dates.reduce(0) { $0 + store.day($1).values.reduce(0, +) }
        XCTAssertGreaterThan(bars, 0)
        XCTAssertEqual(bars, store.summary().week.values.reduce(0, +), accuracy: 1)
    }

    func testTheDaysGrowFromTheirFeetOneAfterTheOther() {
        XCTAssertEqual((0..<7).map { StudyStatusBar.shown(40, 1, $0) }, .init(repeating: 40, count: 7))
        XCTAssertEqual((0..<7).map { StudyStatusBar.shown(40, 0, $0) }, .init(repeating: 0, count: 7))
        let half = (0..<7).map { StudyStatusBar.shown(40, 0.4, $0) }
        XCTAssertEqual(half, half.sorted(by: >))
        XCTAssertGreaterThan(half[0], half[6])
        XCTAssertEqual(StudyStatusBar.shown(-2, 1, 0), 0, "A spring may shoot over its goal")
    }

    func testRedrawsFollowTheShownNumber() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func ticks(_ schedule: StudyTicks, _ count: Int) -> [Double] {
            schedule.entries(from: start, mode: .normal).prefix(count).map { $0.timeIntervalSince(start) }
        }
        XCTAssertEqual(ticks(.init(live: false, seconds: 5, counting: true), 3), [0])
        XCTAssertEqual(ticks(.init(live: true, seconds: 57, counting: true), 5), [0, 1, 2, 3, 63])
        XCTAssertEqual(ticks(.init(live: true, seconds: 5700, counting: true), 3), [0, 60, 120])
        XCTAssertEqual(ticks(.init(live: true, seconds: 5710, counting: true), 3), [0, 50, 110])
        XCTAssertEqual(ticks(.init(live: true, seconds: 5710, counting: false), 3), [0, 60, 120])
    }
}
