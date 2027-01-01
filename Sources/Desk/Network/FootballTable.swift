import Foundation

/// A league that is offered by name. Every other league of the service is
/// reached with its code.
struct FootballLeague: Identifiable {
    let code: String
    let name: String
    var id: String { code }

    static let known = [FootballLeague(code: "bl1", name: "Bundesliga"), FootballLeague(code: "bl2", name: "2. Bundesliga"),
                        FootballLeague(code: "bl3", name: "3. Liga")]

    /// What a card has stored, in the form in which it is sent.
    static func code(_ stored: String?) -> String {
        let text = (stored ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return text.isEmpty ? known[0].code : text
    }
    /// The short name of a known league, otherwise the name that came with the matches.
    static func title(_ code: String, name: String) -> String {
        if let league = known.first(where: { $0.code == code }) { return league.name }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? code.uppercased() : name
    }
}

enum MatchPhase {
    case live, final, upcoming, postponed
    /// The match was running when it was read and must be over by now.
    case last
    /// The kick-off has passed and no score has come.
    case started
    /// Neither a time nor a score is known.
    case open
}

/// The same match after a refresh, also when the order has changed.
struct MatchKey: Hashable {
    let home: String
    let away: String
    let time: Date?
}

extension LeagueMatch {
    /// No match lasts longer, extra time and penalties included.
    static let longest: TimeInterval = 4 * 3600

    var key: MatchKey { .init(home: home, away: away, time: time) }

    var goals: (home: Int, away: Int)? {
        let parts = (score ?? "").split { !$0.isNumber }.compactMap { Int($0) }
        return parts.count == 2 ? (parts[0], parts[1]) : nil
    }

    /// An answer grows old. What was running when it was read is not called
    /// running for ever, and its score is not called final either.
    func phase(now: Date, read: Date?) -> MatchPhase {
        if postponed { return .postponed }
        if finished { return .final }
        guard let time else { return score == nil ? .open : .live }
        if now < time { return .upcoming }
        guard score != nil else { return .started }
        let end = time + Self.longest
        // The service sometimes forgets to close a match.
        if let read, read >= end { return .final }
        return now < end ? .live : .last
    }
}

/// Which match is shown large and which three stand in the list.
enum FootballTable {
    static let rows = 3

    static func pages(_ count: Int) -> Int { (count + rows - 1) / rows }
    static func page(of index: Int) -> Int { index / rows }
    static func range(_ page: Int, of count: Int) -> Range<Int> {
        let start = min(max(0, page) * rows, count)
        return start..<min(start + rows, count)
    }
    /// The side from which another page comes: 1 is the right, -1 the left. After the last page the first one follows.
    static func side(from page: Int, to next: Int, of count: Int) -> CGFloat {
        if page == count - 1, next == 0 { return 1 }
        if count > 2, page == 0, next == count - 1 { return -1 }
        return next < page ? -1 : 1
    }

    /// A match in progress, also in its first minutes without a score.
    static func runs(_ match: LeagueMatch, now: Date, read: Date?) -> Bool {
        let phase = match.phase(now: now, read: read)
        return phase == .live || phase == .started && now < (match.time ?? .distantPast) + LeagueMatch.longest
    }

    /// The choice of the person comes first. Then a match in progress, the next
    /// kick-off within a day, the latest result and the first match to come.
    static func main(_ matches: [LeagueMatch], chosen: MatchKey?, now: Date, read: Date?) -> Int? {
        if let chosen, let index = matches.firstIndex(where: { $0.key == chosen }) { return index }
        let phases = matches.map { $0.phase(now: now, read: read) }
        func time(_ index: Int) -> Date { matches[index].time ?? .distantPast }
        if let live = phases.firstIndex(of: .live) ?? matches.firstIndex(where: { runs($0, now: now, read: read) }) { return live }
        let next = matches.indices.filter { phases[$0] == .upcoming }.min { time($0) < time($1) }
        if let next, time(next).timeIntervalSince(now) <= 86_400 { return next }
        let latest = matches.indices.filter { phases[$0] == .final || phases[$0] == .last }.max { time($0) < time($1) }
        return latest ?? next ?? matches.indices.first
    }

    /// One number for all matches, or none when they belong to different days.
    static func matchday(_ matches: [LeagueMatch]) -> Int? {
        let days = Set(matches.compactMap(\.matchday))
        return days.count == 1 ? days.first : nil
    }
}

/// Writes the times of the matches. The example has a wall clock of its own.
struct MatchClock {
    var format = OrbitFormat.current
    var zone = TimeZone.autoupdatingCurrent
    var twelveHour: Bool?

    func time(_ date: Date) -> String { format.time(date, zone: zone, twelveHour: twelveHour) }

    /// The number and, on a 12-hour clock, the half of the day. Turkish writes it in front.
    func parts(_ date: Date) -> (number: String, half: String?, first: Bool) {
        let words = time(date).split(separator: " ").map(String.init)
        guard words.count == 2 else { return (time(date), nil, false) }
        return format.english ? (words[0], words[1], false) : (words[1], words[0], true)
    }
    /// Bugün, Yarın, 25 Ara Cum.
    func day(_ date: Date, now: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        if abs(days) < 2 { return WorkWhen.day(date, now: now, format: format, zone: zone) }
        return format.date(date, zone: zone, template: "EEE d MMM")
    }
    /// Cum 19:30. A matchday runs over several days, so a bare time says too little.
    func short(_ date: Date) -> String { format.date(date, zone: zone, template: "EEE") + " " + time(date) }
    func long(_ date: Date) -> String { format.date(date, zone: zone, template: "EEEE d MMMM") + ", " + time(date) }
}

enum FootballWords {
    /// The line above the large match.
    static func state(_ match: LeagueMatch, _ phase: MatchPhase, now: Date, clock: MatchClock) -> String {
        let day = match.time.map { " · " + clock.day($0, now: now) } ?? ""
        switch phase {
        case .live: return orbitText("Oynanıyor", "In progress")
        case .last: return orbitText("Son bilinen skor", "Last known score") + day
        case .final: return orbitText("Bitti", "Final") + day
        case .upcoming: return orbitText("Sıradaki", "Upcoming") + day
        case .started: return orbitText("Başladı · skor gelmedi", "Started · no score yet")
        case .postponed: return orbitText("Ertelendi", "Postponed")
        case .open: return orbitText("Saati henüz belli değil", "No kick-off time yet")
        }
    }

    /// The middle of a row.
    static func middle(_ match: LeagueMatch, _ phase: MatchPhase, clock: MatchClock) -> String {
        switch phase {
        case .live, .last, .final: return match.goals.map { "\($0.home) – \($0.away)" } ?? "–"
        case .upcoming: return match.time.map(clock.short) ?? "–"
        case .postponed: return orbitText("Ertelendi", "Postponed")
        case .started, .open: return "–"
        }
    }

    /// Atlas 2, Bora 1, bitti. Nova ile Arda, 25 Aralık Cuma, 19:30.
    static func spoken(_ match: LeagueMatch, _ phase: MatchPhase, clock: MatchClock) -> String {
        let end: String
        switch phase {
        case .live: end = orbitText("oynanıyor", "in progress")
        case .last: end = orbitText("son bilinen skor", "last known score")
        case .final: end = orbitText("bitti", "final")
        case .upcoming: end = match.time.map(clock.long) ?? ""
        case .started: end = orbitText("başladı, skor gelmedi", "started, no score yet")
        case .postponed: end = orbitText("ertelendi", "postponed")
        case .open: end = orbitText("saati henüz belli değil", "no kick-off time yet")
        }
        if let goals = match.goals, [.live, .last, .final].contains(phase) {
            return "\(match.home) \(goals.home), \(match.away) \(goals.away), " + end
        }
        return orbitText("\(match.home) ile \(match.away)", "\(match.home) against \(match.away)") + ", " + end
    }

    /// Both full names and the exact kick-off, for the tooltip.
    static func help(_ match: LeagueMatch, clock: MatchClock) -> String {
        match.home + " – " + match.away + (match.time.map { "\n" + clock.long($0) } ?? "")
    }
}
