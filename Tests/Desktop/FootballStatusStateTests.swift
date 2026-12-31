import SwiftUI
import XCTest
@testable import Desk

/// Football, website, local servers, network address and battery power beyond
/// their examples. Nothing here is asked from a service or read from this Mac.
extension CardStateTests {
    @MainActor private func card<V: View>(_ view: V, wide: Bool = false) -> AnyView {
        AnyView(view.frame(width: 288, height: wide ? 136 : 288).padding(16).background(InkColor.black)
            .environment(\.colorScheme, .dark).environment(\.workWide, wide))
    }

    @MainActor func testFootballStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let now = Date(timeIntervalSince1970: 1_798_225_200)
        @MainActor func match(_ home: String, _ away: String, _ hours: Double, _ score: String? = nil, finished: Bool = false, postponed: Bool = false) -> LeagueMatch {
            .init(home: home, away: away, time: now + hours * 3600, score: score, postponed: postponed, finished: finished,
                  homeShort: home.count > 14 ? "Gladbach" : nil, awayShort: away.count > 14 ? "Hoffenheim" : nil, matchday: 15)
        }
        let long = match("Borussia Mönchengladbach", "TSG 1899 Hoffenheim", -20, "2 - 1", finished: true)
        let soon = match("Borussia Mönchengladbach", "TSG 1899 Hoffenheim", 4.5), live = match("Atlas", "Bora", -1, "0 - 0")
        let names = ["Mira", "Deniz", "Nova", "Arda", "Ege", "Tuna", "Lale"]
        let later: [LeagueMatch] = names.enumerated().map { place, name in match(name, "Kuzey", Double(place * 24 + 3)) }
        let nine: [LeagueMatch] = [live, long] + later
        for english in [false, true] {
            OrbitLanguage.english = english
            @MainActor func face(_ matches: [LeagueMatch], failed: Bool = false, offline: Bool = false, code: String = "bl1", league: String = "Bundesliga", chosen: MatchKey? = nil, page: Int? = nil) -> AnyView {
                card(FootballFace(matches: matches, code: code, league: league, now: now, read: now - 600, clock: MatchExamples.clock(),
                                  age: { WorkAge(date: now - 600, limit: $0, failed: failed, offline: offline) }, choosing: .constant(false), chosen: chosen, page: page,
                                  refresh: {}) { EmptyView() })
            }
            @MainActor func setup(_ load: ((Kind, String) async throws -> Reading)?, wait: Bool = true) -> AnyView {
                let session = SourceSession()
                if let load { session.refresh(.football, "bl1", load: load) }
                let end = Date.now + 5
                while wait, session.busy, Date.now < end { RunLoop.main.run(until: .now + 0.01) }
                return card(FootballTile(tile: Tile(Record(kind: .football)), session: session))
            }
            try export("football-status-football-" + (english ? "en" : "tr"), columns: 4, cell: .init(width: 320, height: 320), [
                ("Not connected", setup(nil)),
                ("Loading", setup({ _, _ in try await Task.sleep(for: .seconds(30)); throw SourceProblem.missing }, wait: false)),
                ("Offline", setup { _, _ in throw OrbitNetworkError.offline }), ("Empty matchday", setup { _, _ in throw SourceProblem.noMatches }),
                ("Nine, live", face(nine)), ("Long names, page 2", face(nine, chosen: long.key, page: 1)),
                ("One, next", face([soon])), ("Two, started", face([match("Atlas", "Bora", -1), soon])),
                ("Postponed", face([match("Atlas", "Bora", 2, postponed: true), match("Mira", "Deniz", -40, finished: true)])),
                ("Refresh failed", face(nine, failed: true)), ("Offline, old data", face([long], failed: true, offline: true)),
                ("Eighteen, long league", face(nine + nine, code: "xyz", league: "Kreisliga Oberbayern Mitte Nordwest 2026/2027", page: 5))
            ])
        }
    }

    @MainActor func testUptimeStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let now = Date(timeIntervalSince1970: 1_798_225_200)
        /// Healthy checks every five minutes, then the last ones.
        @MainActor func history(_ healthy: Int, _ last: [(Int?, OrbitNetworkError?)] = [], slow: Int? = nil) -> DevSiteHistory {
            var history = DevSiteHistory()
            let total = healthy + last.count
            for i in 0..<total {
                let date = now + Double(i + 1 - total) * 300
                if i < healthy {
                    history.record(.init(date: date, code: 200, latency: i == slow ? 8000 : 96 + i * 37 % 60, failure: nil), period: 5)
                } else {
                    let answer = last[i - healthy]
                    history.record(.init(date: date, code: answer.0, latency: answer.0 == nil ? nil : 140, failure: answer.1), period: 5)
                }
            }
            return history
        }
        var gaps = history(9)
        gaps.record(.init(date: now + 3600, code: 200, latency: 110, failure: nil), period: 5)
        for english in [false, true] {
            OrbitLanguage.english = english
            @MainActor func face(_ history: DevSiteHistory, address: String = "https://example.org/", busy: Bool = false, pointed: Int? = nil) -> AnyView {
                card(SiteFace(address: address, history: history, period: 5, busy: busy, now: now, pointed: pointed, refresh: {}, stop: {}))
            }
            try export("football-status-uptime-" + (english ? "en" : "tr"), columns: 4, cell: .init(width: 320, height: 320), [
                ("Not started", card(DevUptimeTile(tile: Tile(Record(kind: .uptime))))), ("First check", face(.init(), busy: true)),
                ("One check", face(history(1))), ("Healthy, slow answer", face(history(24, slow: 10))),
                ("Server error", face(history(21, [(503, nil), (200, nil), (503, nil)]))), ("Redirect", face(history(20, [(301, nil), (301, nil)]))),
                ("Check refused", face(history(0, [(405, nil), (405, nil), (405, nil)]))), ("Timeout", face(history(20, [(nil, .timeout)]))),
                ("Mac offline", face(history(20, [(nil, .offline), (nil, .offline)]))), ("Gaps after sleep", face(gaps)),
                ("Chosen bar", face(history(24), pointed: 6)),
                ("Long host", face(history(24), address: "https://a-very-long-name-of-a-project-for-the-winter-term.example.org/"))
            ])
        }
    }

    @MainActor func testServerAndNetworkStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        @MainActor func row(_ port: Int, _ program: String, _ address: String = "127.0.0.1") -> SystemReadings.Listener { .init(pid: 501, program: program, port: port, address: address) }
        let four = [row(3000, "Node"), row(5173, "Vite", "*"), row(5432, "Postgres"), row(8080, "Python")]
        let nine = four + [row(8000, "Ruby"), row(8443, "Caddy", "[::1]"), row(4000, "Phoenix"), row(3306, "MySQL"), row(65535, "Orbit-Long-Name-Of-A-Program-For-Testing")]
        var failed = ServerReading()
        failed.take(nil)
        typealias Frame = NetworkTrafficFrame
        @MainActor func traffic(_ down: Double, _ up: Double, link: NetworkLink? = .init(media: [.wifi]), status: Frame.Status = .active) -> Frame {
            var list = [Frame.Reading]()
            for i in 1...60 {
                let wave: Double = 1 + 0.3 * sin(Double(i) / 4)
                list.append(.init(end: Double(i), span: 1, down: down * wave, up: up))
            }
            return Frame(samples: list.filter { $0.end > 30 }, now: 60, status: status, minute: list, link: link)
        }
        @MainActor func network(_ frame: Frame, _ address: String? = "192.168.100.100", _ medium: NetworkLink.Medium? = .wifi) -> AnyView {
            var data = MeterReadings()
            data.traffic = frame
            data.localAddress = address
            data.addressMedium = medium
            return card(NetworkToolFace(data: data), wide: true)
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            @MainActor func servers(_ reading: ServerReading, all: Bool = false, page: Int = 0) -> AnyView {
                card(ServersFace(reading: reading, everything: .constant(all), page: page), wide: true)
            }
            try export("football-status-servers-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), [
                ("First reading", servers(.init())), ("None in development", servers(.init([row(51234, "Music")]))), ("Failed", servers(failed)),
                ("One", servers(.init([four[0]]))), ("One without a page", servers(.init([four[2]]))), ("Two, one open", servers(.init(Array(four.prefix(2))))),
                ("Three", servers(.init(Array(four.dropFirst())))), ("Four", servers(.init(four))), ("Nine, last page", servers(.init(nine), all: true, page: 2))
            ])
            try export("football-status-network-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), [
                ("Usual", network(traffic(8, 2))), ("Measuring", network(.warming)), ("Quiet", network(traffic(0, 0, status: .quiet))),
                ("Fast", network(traffic(3011, 900, link: .init(media: [.ethernet])), "10.0.0.7", .ethernet)),
                ("Several", network(traffic(8, 2, link: .init(media: [.ethernet, .wifi], vpn: true)))), ("No IPv4", network(traffic(8, 2), nil, nil)),
                ("Not connected", network(traffic(8, 2, link: nil, status: .disconnected), nil, nil)),
                ("Failed", network(traffic(8, 2, link: nil, status: .unavailable), nil, nil)), ("60 seconds", network(traffic(8, 2).extended))
            ])
            @MainActor func energy(_ watts: Double?, battery: Bool? = true, historical: Bool = false) -> AnyView {
                var power = SystemReadings.Power()
                power.netWatts = watts
                power.hasBattery = battery
                return card(SensorEnergy(source: power, timeline: SystemPreview.sample.observations, historical: historical), wide: true)
            }
            try export("football-status-energy-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), [
                ("Charging", energy(21.5)), ("On battery", energy(-12)), ("Idle", energy(0)), ("Strong charger", energy(72)),
                ("Last minute", energy(21.5, historical: true)), ("No battery", energy(nil, battery: false)), ("Unknown", energy(nil))
            ])
        }
    }
}
