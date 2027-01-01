import Foundation

/// A part of an answer that did not arrive.
struct DevListProblem: Equatable {
    enum Part { case whole, summary, list }
    let part: Part
    let failure: DevFailure

    func text(_ kind: Kind, now: Date = .now, format: OrbitFormat = .current) -> String {
        let reason = failure.sentence(kind, now: now, format: format)
        switch part {
        case .whole: return reason
        case .summary: return orbitText("Özet", "Summary") + " · " + reason
        case .list: return orbitText("Liste", "List") + " · " + reason
        }
    }
}

/// The answer behind a news, repository or pull request card. What was read
/// stays visible when a refresh fails, together with the time of its reading.
struct DevListState {
    enum Phase: Equatable { case setup, failed, empty, open }
    /// Headlines and lists of a day ago are called old.
    static let limit: TimeInterval = 86_400

    let kind: Kind
    private(set) var session: DevSession
    /// The summary of a repository is an answer of its own.
    private(set) var summary: Date?
    /// Why there is still nothing to show. It stays while the next try runs.
    private(set) var broken: [DevListProblem] = []

    init(_ kind: Kind, example: DevSession? = nil) {
        self.kind = kind
        session = example ?? DevSession()
        summary = session.result?.repo == nil ? nil : session.updated
    }

    var source: String { session.source }
    var busy: Bool { session.busy }
    var entries: [DevEntry] { session.result?.entries ?? [] }
    var repo: DevService.Repo? { session.result?.repo }
    /// The list was read at least once, even if it was empty.
    var listed: Bool { session.updated != nil }
    var bare: Bool { !listed && repo == nil }

    var phase: Phase {
        if bare { return broken.isEmpty ? .setup : .failed }
        // A repository still has its summary to show.
        return entries.isEmpty && kind != .github ? .empty : .open
    }
    /// The older one of the parts that are shown.
    var read: Date? { [session.updated, repo == nil ? nil : summary].compactMap { $0 }.min() }

    var problems: [DevListProblem] {
        if let failure = session.failure { return [.init(part: .whole, failure: failure)] }
        let first = session.result?.metadataError, second = session.result?.listError
        // Without a network both parts fail for one reason. Say it once.
        if let first, let second, first.cause == second.cause { return [.init(part: .whole, failure: second)] }
        let list = second.map { DevListProblem(part: kind == .github ? .list : .whole, failure: $0) }
        return [first.map { DevListProblem(part: .summary, failure: $0) }, list].compactMap { $0 }
    }
    /// Something on the card is older than the last try.
    var stale: Bool {
        if session.failure != nil { return !bare }
        if session.result?.metadataError != nil, repo != nil { return true }
        return session.result?.listError != nil && listed
    }
    func age(example: Bool = false, now: Date = .now) -> WorkAge {
        var age = WorkAge(date: read, limit: Self.limit, example: example)
        guard stale else { return age }
        let problems = problems
        age.failed = true
        age.offline = !problems.isEmpty && problems.allSatisfy { $0.failure.cause == .offline }
        age.reason = problems.map { $0.text(kind, now: now) }.joined(separator: "\n")
        return age
    }

    mutating func start(_ source: String) {
        self = Self(kind)
        session.start(source)
    }
    mutating func refresh() { session.refresh() }
    mutating func stop() { self = Self(kind) }
    mutating func begin(_ token: UUID) { session.begin(token) }
    mutating func finish(_ token: UUID, response: DevService.Result?, error: DevFailure?, date: Date) {
        guard session.id == token else { return }
        var answer = response
        // The rows that stay keep their own limit.
        if answer?.listError != nil { answer?.pageFull = session.result?.pageFull ?? false }
        session.finish(token, kind: kind, response: answer, error: error, date: date, period: 0)
        if response?.repo != nil { summary = date }
        broken = bare ? problems : []
    }
}

/// The name in the header and where it comes from.
struct DevListName: Equatable {
    let title: String
    /// The owner of a repository or the host of a feed. Nil when the title says it.
    let origin: String?
    let full: String

    init(_ kind: Kind, source: String, feed: String?) {
        if kind == .news {
            let host = (try? DevService.endpoint(source))?.host ?? source
            title = feed ?? host
            origin = feed == nil || feed == host ? nil : host
            full = [feed, source].compactMap { $0 }.joined(separator: "\n")
        } else {
            let parts = source.split(separator: "/", maxSplits: 1).map(String.init)
            title = parts.last ?? source
            origin = parts.count == 2 ? parts[0] : nil
            full = source
        }
    }
}

/// Open pull requests by what can be done with them.
struct DevListTally: Equatable {
    let ready: Int
    let drafts: Int
    let fresh: Int
    /// The first page was full, so nobody knows how many there are.
    let full: Bool

    init(_ entries: [DevEntry], fresh: Set<Int64>, full: Bool) {
        drafts = entries.filter(\.draft).count
        ready = entries.count - drafts
        self.fresh = entries.filter { entry in entry.stableID.map { fresh.contains($0) } ?? false }.count
        self.full = full
    }
    private var count: Int { ready + drafts }
    var total: String { full ? "\(count)+" : "\(count)" }
    var name: String { orbitText("açık PR", count == 1 && !full ? "open PR" : "open PRs") }
    var added: String? { fresh > 0 ? orbitText("\(fresh) yeni", "\(fresh) new") : nil }
    var parts: [String] {
        [ready > 0 ? orbitText("\(ready) hazır", "\(ready) ready") : nil,
         drafts > 0 ? orbitText("\(drafts) taslak", drafts == 1 ? "1 draft" : "\(drafts) drafts") : nil].compactMap { $0 }
    }
    var detail: String { (full ? orbitText("İlk \(count): ", "First \(count): ") : "") + parts.joined(separator: " · ") }
    var spoken: String { ([total + " " + name] + parts + [added].compactMap { $0 }).joined(separator: ", ") }
}

enum DevListText {
    /// Today and yesterday by name. A day that is still to come is printed as a date.
    static func day(_ date: Date, now: Date = .now, format: OrbitFormat = .current, zone: TimeZone = .autoupdatingCurrent) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard date > now, !calendar.isDate(date, inSameDayAs: now) else { return WorkWhen.day(date, now: now, format: format, zone: zone) }
        let same = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        return format.date(date, zone: zone, template: same ? "d MMM" : "d MMM y")
    }
    static func stars(_ count: Int, format: OrbitFormat = .current) -> String {
        format.number(Double(count), grouping: true) + (format.english ? (count == 1 ? " star" : " stars") : " yıldız")
    }
    /// Five digits do not fit beside the stars. The exact number is in the help.
    static func forks(_ count: Int, exact: Bool = false, format: OrbitFormat = .current) -> String {
        let short = !exact && count > 9_999
        let number = short ? count.formatted(.number.notation(.compactName).locale(format.locale)) : format.number(Double(count), grouping: true)
        return number + (format.english && count != 1 ? " forks" : " fork")
    }
    /// Pull requests are taken out of the page of issues, so the rest of a full
    /// page is only a lower bound.
    static func count(_ shown: Int, full: Bool) -> String { full ? "\(shown)+" : "\(shown)" }
    /// A full page can hold only pull requests. Then the issues behind it are unknown.
    static func none(full: Bool) -> String {
        full ? orbitText("İlk 30 kayıtta issue yok", "No issues in the first 30 records") : orbitText("Açık issue yok", "No open issues")
    }
}

/// How a list card shares its room of 288 points. The rows stand at the lower
/// edge and end whole. What stands above them takes the rest.
struct DevListLayout: Equatable {
    static let room: CGFloat = 288
    /// The header with the distances above and below it.
    static let above: CGFloat = 44
    let rows: Int
    let row: CGFloat
    /// The line between both parts with its distances, and the label of the list.
    let seam: CGFloat
    /// The rows, or the sentence that stands in their place.
    let list: CGFloat
    var top: CGFloat { Self.room - Self.above - seam - list }

    private init(rows: Int, row: CGFloat, seam: CGFloat, list: CGFloat? = nil) {
        self.rows = rows
        self.row = row
        self.seam = seam
        self.list = list ?? row * CGFloat(rows)
    }
    /// The first headline stands above the list.
    static func news(_ count: Int) -> Self {
        let rows = min(3, max(0, count - 1))
        return .init(rows: rows, row: 44, seam: rows > 0 ? 9 : 0)
    }
    static func repository(_ count: Int) -> Self {
        count > 0 ? .init(rows: min(3, count), row: 56, seam: 28) : .init(rows: 0, row: 56, seam: 14, list: 52)
    }
    static func pulls(_ count: Int) -> Self { .init(rows: min(3, max(0, count)), row: 56, seam: 8) }

    /// The piece of the branch in one row. It starts at the first station and
    /// ends at the last one, also while the list scrolls.
    static func branch(_ place: Int, of count: Int) -> (up: Bool, down: Bool) { (place > 0, place < count - 1) }
}

/// A row keeps its name while others come and go, so it can travel to its new place. A feed can repeat an entry. Then
/// the number of the copy tells them apart.
struct DevListRow: Identifiable, Equatable {
    struct Name: Hashable {
        let entry: String
        let copy: Int
    }
    let id: Name
    let place: Int
    let entry: DevEntry

    static func all(_ entries: [DevEntry]) -> [Self] {
        var seen: [String: Int] = [:]
        return entries.enumerated().map { (place: Int, entry: DevEntry) -> Self in
            let key = entry.stableID.map { "#\($0)" } ?? (entry.url?.absoluteString ?? "") + "\n" + entry.title
            let copy = seen[key] ?? 0
            seen[key] = copy + 1
            return Self(id: Name(entry: key, copy: copy), place: place, entry: entry)
        }
    }
}

extension DevFailure {
    /// The address itself can be the reason, so trying again is not enough.
    var wrongAddress: Bool {
        switch cause {
        case .empty, .malformed, .denied, .status: return true
        default: return false
        }
    }
    /// The reason as a sentence for the person who typed the address.
    func sentence(_ kind: Kind, now: Date = .now, format: OrbitFormat = .current) -> String {
        let feed = kind == .news
        switch cause {
        case .empty, .malformed:
            if feed { return orbitText("Bu adreste okunabilir bir RSS veya Atom akışı bulunamadı.", "No readable RSS or Atom feed at this address.") }
            if cause == .malformed { return orbitText("GitHub’ın yanıtı okunamadı.", "GitHub’s answer could not be read.") }
            return orbitText("Depo bulunamadı veya herkese açık değil.", "Repository not found or not public.")
        case .denied where !feed:
            return orbitText("GitHub isteği geri çevirdi. Saatlik sınır dolmuş olabilir.", "GitHub refused the request. The hourly limit may be used up.")
        case .limited:
            let full = feed ? orbitText("İstek sınırı doldu.", "Rate limit reached.") : orbitText("GitHub sınırı doldu.", "GitHub limit reached.")
            guard let retry else { return full + " " + orbitText("Bir süre sonra yeniden dene.", "Try again later.") }
            let today = Calendar.autoupdatingCurrent.isDate(retry, inSameDayAs: now)
            let time = (today ? "" : format.date(retry, template: "d MMM") + " ") + format.time(retry)
            return full + " " + orbitText("\(time) sonrasında yeniden dene.", "Try again after \(time).")
        case .server:
            return feed ? orbitText("Yayıncının sunucusu şu anda yanıt veremiyor.", "The publisher’s server can’t answer right now.")
                : orbitText("GitHub şu anda yanıt veremiyor.", "GitHub can’t answer right now.")
        case .status(let code) where (300...399).contains(code):
            return feed ? orbitText("Bu adres başka bir yere yönlendiriyor. Son adresi gir.", "This address redirects. Enter the final address.")
                : orbitText("Depo taşınmış. Yeni adını gir.", "The repository has moved. Enter its new name.")
        case .status: return orbitText("İstek karşılanamadı.", "The request failed.")
        case .offline, .timeout, .connection, .denied, .tooLarge:
            return cause.errorDescription ?? orbitText("Yüklenemedi.", "Couldn’t load.")
        }
    }
}
