import SwiftUI
import XCTest
@testable import Desk

final class FootballTableTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_798_106_400)
    private func match(_ home: String, _ hours: Double?, _ score: String? = nil, finished: Bool = false, postponed: Bool = false, day: Int? = 15) -> LeagueMatch {
        .init(home: home, away: "Guest", time: hours.map { now + $0 * 3600 }, score: score, postponed: postponed, finished: finished, matchday: day)
    }
    private func main(_ matches: [LeagueMatch], chosen: MatchKey? = nil) -> String? {
        FootballTable.main(matches, chosen: chosen, now: now, read: now).map { matches[$0].home }
    }

    func testPhasesDoNotCallAnOldAnswerLive() {
        func phase(_ match: LeagueMatch, read: Date?) -> MatchPhase { match.phase(now: now, read: read) }
        XCTAssertEqual(phase(match("a", 2), read: now), .upcoming)
        XCTAssertEqual(phase(match("a", -1, "0 - 0"), read: now), .live)
        XCTAssertEqual(phase(match("a", -1), read: now), .started)
        XCTAssertEqual(phase(match("a", -2, "0 - 0", finished: true), read: now), .final)
        XCTAssertEqual(phase(match("a", -2, finished: true), read: now), .final)
        XCTAssertEqual(phase(match("a", 2, postponed: true), read: now), .postponed)
        XCTAssertEqual(phase(match("a", nil), read: now), .open)
        // Read while it ran, looked at a day later.
        XCTAssertEqual(phase(match("a", -26, "1 - 0"), read: now - 25 * 3600), .last)
        XCTAssertEqual(phase(match("a", -26, "1 - 0"), read: now), .final)
    }

    func testLargeMatchFollowsTheMomentUntilAPersonChooses() {
        let old = match("old", -50, "1 - 1", finished: true), late = match("late", -20, "2 - 1", finished: true)
        let soon = match("soon", 5), far = match("far", 60), live = match("live", -1, "1 - 0"), begun = match("begun", -0.2)
        XCTAssertEqual(main([old, late, soon, far, live]), "live")
        XCTAssertEqual(main([old, late, soon, begun]), "begun")
        XCTAssertEqual(main([old, late, far, soon]), "soon")
        XCTAssertEqual(main([old, late, far]), "late")
        XCTAssertEqual(main([match("later", 80), far]), "far")
        XCTAssertEqual(main([match("moved", 3, postponed: true)]), "moved")
        XCTAssertNil(main([]))
        // The choice stays with its match when a refresh brings another order.
        XCTAssertEqual(main([live, old, late], chosen: old.key), "old")
        XCTAssertEqual(main([late, live, old], chosen: old.key), "old")
        XCTAssertEqual(main([late, live], chosen: old.key), "live")
    }

    func testPagesHoldWholeRows() {
        XCTAssertEqual([0, 1, 3, 4, 9, 18].map(FootballTable.pages), [0, 1, 1, 2, 3, 6])
        XCTAssertEqual(FootballTable.page(of: 8), 2)
        XCTAssertEqual(FootballTable.range(1, of: 4), 3..<4)
        XCTAssertEqual(FootballTable.range(9, of: 4), 4..<4)
        XCTAssertEqual(FootballTable.matchday([match("a", 1), match("b", 2)]), 15)
        XCTAssertNil(FootballTable.matchday([match("a", 1), match("b", 2, day: 16)]))
        XCTAssertNil(FootballTable.matchday([match("a", 1, day: nil)]))
    }

    func testAnotherPageComesFromTheSideOfItsWay() {
        XCTAssertEqual([FootballTable.side(from: 0, to: 1, of: 3), FootballTable.side(from: 1, to: 2, of: 3), FootballTable.side(from: 2, to: 0, of: 3)], [1, 1, 1])
        XCTAssertEqual([FootballTable.side(from: 2, to: 1, of: 3), FootballTable.side(from: 1, to: 0, of: 3), FootballTable.side(from: 0, to: 2, of: 3)], [-1, -1, -1])
        // With two pages the arrow always goes on.
        XCTAssertEqual([FootballTable.side(from: 0, to: 1, of: 2), FootballTable.side(from: 1, to: 0, of: 2)], [1, 1])
    }

    @MainActor func testTheCardKeepsItsDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let size = WidgetSize.square.size, room = WidgetSize.square.content, inset = CardLook.inset, now = MatchExamples.now
        for english in [false, true] {
            OrbitLanguage.english = english
            let face = FootballFace(matches: MatchExamples.matches, code: "bl1", league: "Bundesliga", now: now, read: now, clock: MatchExamples.clock(),
                                    age: { WorkAge(limit: $0, example: true) }, choosing: .constant(false), refresh: {}) { EmptyView() }
            let card = face.frame(width: room.width, height: room.height).padding(WidgetSize.inset).background(InkColor.hex(CardLook.ground))
                .environment(\.colorScheme, .dark)
            let ink = try CardMotionTests.ink(card, size)
            XCTAssertEqual(ink.minX, inset, accuracy: 2, "left \(english)")
            XCTAssertEqual(size.width - ink.maxX, inset, accuracy: 2, "right \(english)")
            // The plate of the button is the highest part. It is nearly as dark as the ground.
            XCTAssertGreaterThanOrEqual(ink.minY, inset - 1, "top \(english)")
            XCTAssertLessThanOrEqual(ink.maxY, size.height - inset + 2, "bottom \(english)")
        }
    }

    func testStoredLeagueAndItsName() {
        XCTAssertEqual(FootballLeague.code(nil), "bl1")
        XCTAssertEqual(FootballLeague.code("  BL2 "), "bl2")
        XCTAssertEqual(FootballLeague.code("dfb"), "dfb")
        XCTAssertEqual(FootballLeague.title("bl1", name: "1. Fußball-Bundesliga 2026/2027"), "Bundesliga")
        XCTAssertEqual(FootballLeague.title("dfb", name: "DFB-Pokal"), "DFB-Pokal")
        XCTAssertEqual(FootballLeague.title("dfb", name: " "), "DFB")
    }

    func testShortNamesAndMatchdayAreOptional() throws {
        func game(_ short: Any?, _ group: [String: Any]?) -> [String: Any] {
            var home: [String: Any] = ["teamName": "Borussia Mönchengladbach"], game: [String: Any] = ["team2": ["teamName": "Away", "shortName": "AWY"]]
            home["shortName"] = short
            game["team1"] = home
            game["group"] = group
            return game
        }
        let body = try JSONSerialization.data(withJSONObject: [
            game("Gladbach", ["groupName": "15. Spieltag", "groupOrderID": 15]), game(" ", ["groupName": "Achtelfinale", "groupOrderID": 3]), game(nil, nil)
        ])
        let matches = try Feed.parse(.football, input: "bl1", body).matches
        XCTAssertEqual(matches.map(\.homeShort), ["Gladbach", nil, nil])
        XCTAssertEqual(matches.map(\.awayShort), ["AWY", "AWY", "AWY"])
        XCTAssertEqual(matches.map(\.matchday), [15, nil, nil])
    }

    func testWordsInBothLanguages() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        for english in [false, true] {
            OrbitLanguage.english = english
            let clock = MatchExamples.clock(), matches = MatchExamples.matches
            XCTAssertEqual(FootballWords.state(matches[2], .upcoming, now: matches[2].time ?? now, clock: clock), english ? "Upcoming · Today" : "Sıradaki · Bugün")
            XCTAssertEqual(FootballWords.middle(matches[0], .final, clock: clock), "2 – 1")
            XCTAssertEqual(FootballWords.spoken(matches[0], .final, clock: clock), english ? "Atlas 2, Bora 1, final" : "Atlas 2, Bora 1, bitti")
            XCTAssertTrue(FootballWords.spoken(matches[2], .upcoming, clock: clock).hasPrefix(english ? "Nova against Arda, Friday" : "Nova ile Arda, "))
            XCTAssertEqual(FootballWords.middle(match("a", -1), .started, clock: clock), "–")
            XCTAssertEqual(clock.parts(matches[2].time ?? now).number, english ? "7:30" : "19:30")
            XCTAssertEqual(clock.parts(matches[2].time ?? now).half, english ? "PM" : nil)
        }
    }
}
