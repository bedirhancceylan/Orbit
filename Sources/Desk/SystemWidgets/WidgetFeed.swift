import Foundation

/// What the widgets of macOS may know. Orbit writes this small file beside its
/// own data and the widgets can only read it. It never leaves this Mac.
struct WidgetFeed: Codable, Equatable {
    /// Below the home folder. The sandbox of the widgets opens only this place.
    static let folder = "Library/Application Support/KiyiDesktop/Widgets"
    static let file = "feed.json"
    static let limit = 256 * 1024

    struct Topic: Codable, Equatable {
        /// Nothing for time without a topic.
        var name: String?
        var slot: Int?
    }
    struct Piece: Codable, Equatable {
        var topic: Topic
        var seconds: Double
    }
    struct Day: Codable, Equatable {
        var start: Date
        /// In the order in which they were studied.
        var pieces: [Piece] = []
        var study: Double { pieces.reduce(0) { $0 + $1.seconds } }
    }
    struct Session: Codable, Equatable {
        var topic: Topic
        /// The moment of its end. Nothing while it is paused.
        var ends: Date?
        var left: Double
        var total: Double
    }
    struct Task: Codable, Equatable, Identifiable {
        var id: UUID
        /// Empty for a linked reminder. Its name stays in Reminders.
        var title: String
        var course: String
        var done: Bool
        /// Reminders ask before they change, so only own tasks have a button.
        var own: Bool
    }
    struct Limit: Codable, Equatable {
        struct Window: Codable, Equatable {
            var minutes: Int?
            /// Percent. Nothing if the service did not report it.
            var left: Double?
            var reset: Date?
        }
        /// A younger reading counts as new. An older one shows its time. macOS
        /// allows only so many new pictures a day, so this is not shorter.
        static let fresh: TimeInterval = 1800
        var name: String
        var windows: [Window]
        var read: Date
    }
    struct Target: Codable, Equatable {
        var title: String
        var date: Date
    }

    var written = Date.distantPast
    var language = OrbitLanguageChoice.system
    var zone = TimeZone.current.identifier
    /// Minutes a day.
    var goal: Int?
    var days: [Day] = []
    var session: Session?
    /// How long the next session of Nova lasts.
    var minutes = 25
    /// Topics that were studied lately, the newest first.
    var recent: [Topic] = []
    var tasks: [Task] = []
    var limits: [Limit] = []
    var targets: [Target] = []
    /// Orbit has quit. Nobody hears a button then, so a widget has links instead.
    var closed: Bool?

    static func read(_ data: Data?) -> WidgetFeed? {
        guard let data, data.count <= limit else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
    func data() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(self)
    }
}

extension WidgetFeed {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .current
        calendar.firstWeekday = 2
        return calendar
    }
    /// The seven days from Monday, empty where nothing is known.
    private func week(of date: Date) -> [Day] {
        let calendar = calendar, today = calendar.startOfDay(for: date)
        let back = (calendar.component(.weekday, from: today) + 5) % 7
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0 - back, to: today) }.map { start in
            days.first { calendar.isDate($0.start, inSameDayAs: start) } ?? Day(start: start)
        }
    }
    func today(_ now: Date) -> Day {
        days.first { calendar.isDate($0.start, inSameDayAs: now) } ?? Day(start: calendar.startOfDay(for: now))
    }

    /// The same feed at a later moment, without asking Orbit again. A running
    /// session adds to its day, midnight starts a day and Monday a week.
    func at(_ now: Date) -> WidgetFeed {
        var next = self
        let calendar = calendar
        if let session, let ends = session.ends {
            var from = written
            let until = min(now, ends)
            while from < until {
                let day = calendar.startOfDay(for: from)
                let midnight = calendar.date(byAdding: .day, value: 1, to: day) ?? until, to = min(until, midnight)
                if !next.days.contains(where: { calendar.isDate($0.start, inSameDayAs: day) }) { next.days.append(Day(start: day)) }
                if let index = next.days.firstIndex(where: { calendar.isDate($0.start, inSameDayAs: day) }) {
                    let more = to.timeIntervalSince(from)
                    if let last = next.days[index].pieces.indices.last, next.days[index].pieces[last].topic == session.topic {
                        next.days[index].pieces[last].seconds += more
                    } else { next.days[index].pieces.append(.init(topic: session.topic, seconds: more)) }
                }
                from = to
            }
            next.session?.left = max(0, ends.timeIntervalSince(now))
        }
        // A finished task belongs to the day on which it was finished.
        if !calendar.isDate(written, inSameDayAs: now) { next.tasks.removeAll(where: \.done) }
        next.days = next.week(of: now)
        next.written = max(written, now)
        return next
    }

    /// Share of the daily goal, up to a full ring.
    func share(_ now: Date) -> Double? {
        goal.map { min(1, today(now).study / Double(max(1, $0) * 60)) }
    }
}

/// Room inside a system widget. macOS decides the exact points of each family.
enum WidgetSpace: String, CaseIterable { case small, medium, large }

/// One widget in the gallery of macOS.
enum SystemWidget: String, CaseIterable, Codable {
    case study, nova, tasks, limits, countdown, day

    /// The same name in the gallery of macOS and in the catalog of Orbit.
    var title: String {
        switch self {
        case .study: return orbitText("Bugünkü çalışma", "Study Today")
        case .nova: return "Nova"
        case .tasks: return orbitText("Bugünün Üçü", "Today’s Three")
        case .limits: return orbitText("AI limitleri", "AI Limits")
        case .countdown: return orbitText("Geri sayım", "Countdown")
        case .day: return orbitText("Günün akışı", "Day Progress")
        }
    }
    /// A click beside the buttons brings Orbit forward with this address. macOS
    /// hands it to the app of the widget. No other app can open it.
    var link: URL { Self.link(rawValue) }
    init?(link: URL) {
        guard let kind = Self.words(link).flatMap(Self.init(rawValue:)) else { return nil }
        self = kind
    }
    /// Where a click beside the buttons leads. A small widget has room for one
    /// link only, so while Orbit is closed all of it stands for the button of Nova.
    func address(_ feed: WidgetFeed?, _ space: WidgetSpace) -> URL {
        guard self == .nova, space == .small, let feed, feed.closed == true, let order = WidgetOrder.all(feed).first else { return link }
        return order.link
    }
    static func link(_ words: String) -> URL { URL(string: "orbit-widget:" + words)! }
    static func words(_ link: URL) -> String? {
        let text = link.absoluteString
        return text.hasPrefix("orbit-widget:") ? String(text.dropFirst("orbit-widget:".count)) : nil
    }

    /// Whether it would draw the same picture from both feeds. Two readings of a
    /// clock differ by moments, that alone is no reason for a new picture.
    func same(_ old: WidgetFeed?, _ new: WidgetFeed) -> Bool {
        guard let old, old.language == new.language, old.zone == new.zone else { return false }
        func near(_ a: Double, _ b: Double, _ range: Double = 3) -> Bool { abs(a - b) <= range }
        func same(_ a: WidgetFeed.Day, _ b: WidgetFeed.Day) -> Bool {
            a.start == b.start && a.pieces.count == b.pieces.count && zip(a.pieces, b.pieces).allSatisfy { $0.topic == $1.topic && near($0.seconds, $1.seconds) }
        }
        var session: Bool {
            guard let a = old.session, let b = new.session else { return old.session == nil && new.session == nil }
            return a.topic == b.topic && a.total == b.total && near(a.left, b.left) && (a.ends == nil) == (b.ends == nil)
        }
        switch self {
        case .study: return old.goal == new.goal && session && old.days.count == new.days.count && zip(old.days, new.days).allSatisfy(same)
        case .nova: return (old.closed == true) == (new.closed == true) && old.minutes == new.minutes && old.recent == new.recent && session && same(old.today(new.written), new.today(new.written))
        case .tasks: return (old.closed == true) == (new.closed == true) && old.tasks == new.tasks
        case .limits:
            return old.limits.count == new.limits.count && zip(old.limits, new.limits).allSatisfy { a, b in
                // An unchanged reading only has to prove from time to time that it is new.
                a.name == b.name && near(a.read.timeIntervalSince(b.read), 0, WidgetFeed.Limit.fresh - 300) && a.windows.count == b.windows.count && zip(a.windows, b.windows).allSatisfy {
                    $0.minutes == $1.minutes && $0.left.map { $0.rounded() } == $1.left.map { $0.rounded() } &&
                        ($0.reset == $1.reset || near($0.reset?.timeIntervalSince($1.reset ?? .distantPast) ?? .infinity, 0, 60))
                }
            }
        case .countdown: return old.targets == new.targets
        case .day: return true
        }
    }

    /// Moments at which it looks different by itself. The first one is now.
    func moments(_ feed: WidgetFeed?, from now: Date) -> [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = feed.map(\.calendar.timeZone) ?? .current
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now + 86400
        let ends = feed?.session?.ends.flatMap { $0 > now ? $0 : nil }
        var later: [Date] = []
        switch self {
        case .study:
            // A bar grows by one step in five minutes, that is less than a point.
            if let ends { later = Array(stride(from: 300, to: ends.timeIntervalSince(now), by: 300)).prefix(60).map { now + $0 } + [ends] }
            later.append(midnight)
        case .nova: later = ends.map { [$0] } ?? []
        case .tasks: later = [midnight]
        case .limits:
            for limit in feed?.limits ?? [] { later += limit.windows.compactMap(\.reset) + [limit.read + WidgetFeed.Limit.fresh] }
        case .countdown:
            let next = (feed?.targets ?? []).filter { $0.date > now }
            later = next.prefix(1).map(\.date) + (1...24).compactMap { calendar.date(byAdding: .hour, value: $0, to: now) }
        case .day: later = (1...36).map { now + Double($0) * 600 } + [midnight]
        }
        return [now] + Set(later.filter { $0 > now + 1 }).sorted().prefix(80)
    }
}

/// Buttons of the widgets. Their sandbox opens no file for writing and no
/// network, so an order is only a name that Orbit listens for. Orbit accepts the
/// names that belong to what it has shown last and decides what they do.
enum WidgetOrder: Equatable {
    /// The place of the topic in the feed, or nothing for a plain start.
    case start(Int?)
    case pause, resume
    case task(UUID)

    private var words: String {
        switch self {
        case .start(let topic): return "start" + (topic.map { ".\($0)" } ?? "")
        case .pause: return "pause"
        case .resume: return "resume"
        case .task(let id): return "task." + id.uuidString
        }
    }
    var name: String { "local.kiyi.desktop.widget." + words }
    /// Follows every order. A running Orbit always answers it, also when the
    /// order came too late to change anything.
    static let call = "local.kiyi.desktop.widget.hello"
    /// The same order as an address, for an Orbit that has to be started first.
    var link: URL { SystemWidget.link(words) }
    init?(link: URL) {
        guard let words = SystemWidget.words(link) else { return nil }
        let parts = words.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        switch (parts[0], parts.count) {
        case ("start", 1): self = .start(nil)
        case ("start", 2):
            guard let index = Int(parts[1]), index >= 0 else { return nil }
            self = .start(index)
        case ("pause", 1): self = .pause
        case ("resume", 1): self = .resume
        case ("task", 2):
            guard let id = UUID(uuidString: parts[1]) else { return nil }
            self = .task(id)
        default: return nil
        }
    }
    /// Everything a feed offers.
    static func all(_ feed: WidgetFeed) -> [WidgetOrder] {
        let session: [WidgetOrder]
        if let current = feed.session { session = [current.ends == nil ? .resume : .pause] }
        else { session = [.start(nil)] + feed.recent.indices.map { .start($0) } }
        return session + feed.tasks.filter(\.own).map { .task($0.id) }
    }
}
