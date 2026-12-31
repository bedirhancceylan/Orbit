import Foundation

/// Everything the study status card shows, from plain values. The catalog and
/// the desktop use the same view.
struct StudyStatus: Equatable {
    enum Own { case none, study, rest, paused }
    struct Day: Equatable {
        let date: Date
        let seconds: Int
        var today = false
    }
    struct Person: Identifiable, Equatable {
        let id: String
        let name: String
        var state: FriendState?
        /// Only a friend on the private server sends a daily total.
        var seconds: Int?
        /// From the private server. Others are paired directly.
        var hosted = false
        /// The server does not answer, so the last status counts no longer.
        var stale = false

        var label: String {
            if stale { return orbitText("Güncel değil", "Out of date") }
            if hosted { return state?.label ?? FriendState.away.label }
            switch state {
            case .study: return orbitText("Çalışıyor", "Working")
            case .rest: return orbitText("Molada", "On a break")
            default: return orbitText("Durum yok", "No status")
            }
        }
        var spoken: String {
            [name, label.lowercased(with: OrbitFormat.current.locale), duration].compactMap(\.self).joined(separator: ", ")
        }
        var duration: String? { stale ? nil : seconds.map(FriendState.duration) }
    }
    struct Server: Equatable {
        var sharing = false
        var offline = false
    }
    /// One line at the foot. A request waits for an answer, so it comes first.
    enum Foot: Equatable { case add, requests(Int), offline, sharing(String, on: Bool, hosted: Bool) }

    var own = Own.none
    /// Today with all timers, in seconds.
    var total = 0
    /// The last seven days of Study Focus, the oldest first.
    var days: [Day] = []
    /// The study history has a time zone of its own.
    var zone = TimeZone.autoupdatingCurrent
    var people: [Person] = []
    /// How many paired friends may see the status.
    var allowed = 0
    var server: Server?
    var requests = 0
    /// Paired friends cannot be reached.
    var offline = false

    static let page = 3
    var pages: Int { max(1, (people.count + Self.page - 1) / Self.page) }
    func visible(_ page: Int) -> [Person] {
        let first = min(max(0, page), pages - 1) * Self.page
        return Array(people.dropFirst(first).prefix(Self.page))
    }
    /// What fits below the friends: bars without or with one friend, only the sum with two.
    var showsWeek: Bool { people.count < 3 }
    var showsBars: Bool { people.count < 2 }
    var week: Int { days.reduce(0) { $0 + $1.seconds } }

    var status: String {
        switch own {
        case .none: return orbitText("Sayaç çalışmıyor", "No timer running")
        case .study: return orbitText("Çalışıyorsun", "Studying")
        case .rest: return orbitText("Moladasın", "On break")
        case .paused: return orbitText("Duraklatıldı", "Paused")
        }
    }
    var foot: Foot {
        if requests > 0 { return .requests(requests) }
        if people.isEmpty { return .add }
        if offline || (server?.offline == true && people.contains(where: \.hosted)) { return .offline }
        let paired = people.contains { !$0.hosted }
        if allowed == 0, let server, server.sharing || !paired {
            return .sharing(server.sharing ? orbitText("Paylaşılıyor", "Sharing") : Self.permission(0), on: server.sharing, hosted: true)
        }
        return .sharing(Self.permission(allowed), on: allowed > 0, hosted: false)
    }
    static func permission(_ count: Int) -> String {
        if count == 0 { return orbitText("Paylaşım kapalı", "Sharing off") }
        if count == 1 { return orbitText("1 kişiye izin verdin", "1 person allowed") }
        return orbitText("\(count) kişiye izin verdin", "\(count) people allowed")
    }
    /// A week can be longer than the 25 hours that one day may have.
    static func duration(_ seconds: Int) -> String {
        seconds <= 90_000 ? FriendState.duration(seconds) : OrbitFormat.current.duration(minutes: seconds / 60)
    }

    /// Paired friends first, then the private server in the order they were first seen.
    static func people(_ paired: [OrbitPeerCircle.Person], _ hosted: [StudyPeer], after previous: [String], stale: Bool) -> [Person] {
        var people = paired.map { person -> Person in
            let state: FriendState? = person.status == .study ? .study : person.status == .rest ? .rest : nil
            return Person(id: person.id.uuidString, name: person.alias, state: state)
        }
        for peer in CircleOrder.rows(hosted, after: previous) {
            people.append(Person(id: peer.id, name: peer.name, state: peer.state, seconds: peer.seconds, hosted: true, stale: stale))
        }
        return people
    }

    /// Fictional people for the catalog. Nothing is stored.
    static var example: StudyStatus {
        .init(own: .study, total: 5700, people: [
            .init(id: "deniz", name: "Deniz", state: .study), .init(id: "mira", name: "Mira", state: .rest), .init(id: "ada", name: "Ada")
        ], allowed: 2)
    }
}
