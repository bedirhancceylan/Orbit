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
        /// Stands for the name in an order. A place in a list could mean another
        /// topic by the time the order arrives.
        var mark: String {
            String((name ?? "").utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }, radix: 36)
        }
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
        /// Orbit wants to look at the free time again before it goes on.
        var check: Bool?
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
        /// Compare the number and its warning without formatting text on every save.
        struct Gauge: Equatable {
            enum Warning { case critical, caution }
            private enum Amount: Equatable { case whole(Double), tenths(Double), belowTenth }
            private let amount: Amount
            let warning: Warning?

            init(_ left: Double) {
                warning = left <= 10 ? .critical : left <= 30 ? .caution : nil
                // Keep rounding down, but reserve zero for an exhausted allowance.
                if left == 0 || left >= 1 { amount = .whole(left.rounded(.down)) }
                else {
                    // The feed carries 100 - used, which can put an exact tenth just below its boundary.
                    let tenths = min(9, ((left + 100.0.ulp / 2) * 10).rounded(.down))
                    amount = tenths > 0 ? .tenths(tenths) : .belowTenth
                }
            }

            func text(_ format: OrbitFormat = .current) -> String {
                switch amount {
                case .whole(let value): return format.percent(value)
                case .tenths(let value): return format.percent(value / 10, digits: 1)
                case .belowTenth: return "<" + format.percent(0.1, digits: 1)
                }
            }
        }
        struct Window: Codable, Equatable {
            /// As on the card, for example "Oturum".
            var title: String
            /// Percent. Nothing if the service did not report it.
            var left: Double?
            var reset: Date?
            /// The period of this reading is over. What the next one holds is not known yet.
            func ended(_ now: Date) -> Bool { reset.map { $0 <= now } ?? false }
            func gauge(at now: Date) -> Gauge? {
                guard !ended(now), let left, (0...100).contains(left) else { return nil }
                return Gauge(left)
            }
        }
        /// A younger reading counts as new. An older one shows its time. macOS
        /// allows only so many new pictures a day, so this is not shorter.
        static let fresh: TimeInterval = 1800
        var name: String
        /// Empty until the account has been read for the first time.
        var windows: [Window]
        var read: Date
    }
    struct Target: Codable, Equatable {
        var title: String
        var date: Date
    }

    var written = Date.distantPast
    var language = OrbitLanguageChoice.system
    /// The language of the words in this file. "System" can mean another one later.
    var english = false
    var zone = TimeZone.current.identifier
    /// Minutes a day.
    var goal: Int?
    var days: [Day] = []
    var session: Session?
    /// How long the next session of Nova lasts.
    var minutes = 25
    /// The topic that a plain start gets, and how long Orbit keeps it.
    var ready: Topic?
    var readyUntil: Date?
    /// Topics that were studied lately, the newest first.
    var recent: [Topic] = []
    var tasks: [Task] = []
    var limits: [Limit] = []
    /// Dates of the countdown cards, also one that came today.
    var targets: [Target] = []
    /// The time zone that a person chose on the Day Progress card.
    var place: String?
    /// Widgets with a cover, while private cards are covered in Orbit.
    var covered: [SystemWidget]?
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
    /// Keep the finished session for Nova's checkmark, but offer a new start.
    var unfinishedSession: Session? {
        guard let session, session.left > 0 else { return nil }
        return session
    }

    func covers(_ kind: SystemWidget) -> Bool { covered?.contains(kind) == true }
    /// What no widget shows is not in the file either.
    mutating func cover(_ kinds: [SystemWidget]) {
        covered = kinds.isEmpty ? nil : kinds
        if covers(.tasks) { tasks = [] }
        if covers(.limits) { limits = [] }
        if covers(.countdown) { targets = [] }
        if covers(.day) { place = nil }
        if covers(.nova) { ready = nil; readyUntil = nil; recent = [] }
        guard covers(.study) else { return }
        goal = nil
        // Nova shows the time of today. The rest of the week belongs to the other one.
        let calendar = calendar
        days = covers(.nova) ? [] : days.filter { calendar.isDate($0.start, inSameDayAs: written) }
        if covers(.nova) { session = nil }
    }
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .current
        calendar.firstWeekday = 2
        return calendar
    }
    /// The study days keep the zone of their archive. Everything else follows
    /// this Mac.
    static var here: TimeZone = .autoupdatingCurrent
    static func calendar(_ zone: TimeZone = here) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }
    /// The zone of Day Progress.
    var dayZone: TimeZone { place.flatMap(TimeZone.init(identifier:)) ?? Self.here }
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
        if !Self.calendar().isDate(written, inSameDayAs: now) { next.tasks.removeAll(where: \.done) }
        if let until = readyUntil, until <= now { next.ready = nil }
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
        guard self == .nova, space == .small, let feed, feed.closed == true, !feed.covers(.nova), let order = WidgetOrder.all(feed).first else { return link }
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
        guard let old, old.language == new.language, old.english == new.english, old.zone == new.zone, old.covers(self) == new.covers(self) else { return false }
        if new.covers(self) { return true }
        func near(_ a: Double, _ b: Double, _ range: Double = 3) -> Bool { abs(a - b) <= range }
        func same(_ a: WidgetFeed.Day, _ b: WidgetFeed.Day) -> Bool {
            a.start == b.start && a.pieces.count == b.pieces.count && zip(a.pieces, b.pieces).allSatisfy { $0.topic == $1.topic && near($0.seconds, $1.seconds) }
        }
        var session: Bool {
            guard let a = old.session, let b = new.session else { return old.session == nil && new.session == nil }
            return a.topic == b.topic && a.total == b.total && a.check == b.check && near(a.left, b.left) && (a.ends == nil) == (b.ends == nil)
        }
        switch self {
        case .study: return old.goal == new.goal && session && old.days.count == new.days.count && zip(old.days, new.days).allSatisfy(same)
        case .nova:
            return (old.closed == true) == (new.closed == true) && old.minutes == new.minutes && old.ready == new.ready && old.recent == new.recent &&
                (old.unfinishedSession == nil) == (new.unfinishedSession == nil) && session && same(old.today(new.written), new.today(new.written))
        case .tasks: return (old.closed == true) == (new.closed == true) && old.tasks == new.tasks
        case .limits:
            return old.limits.count == new.limits.count && zip(old.limits, new.limits).allSatisfy { a, b in
                // An unchanged reading only has to prove from time to time that it is new.
                a.name == b.name && near(a.read.timeIntervalSince(b.read), 0, WidgetFeed.Limit.fresh - 300) && a.windows.count == b.windows.count && zip(a.windows, b.windows).allSatisfy {
                    $0.title == $1.title && $0.gauge(at: new.written) == $1.gauge(at: new.written) &&
                        ($0.reset == $1.reset || near($0.reset?.timeIntervalSince($1.reset ?? .distantPast) ?? .infinity, 0, 60))
                }
            }
        case .countdown: return old.targets == new.targets
        case .day: return old.place == new.place
        }
    }

    /// Moments at which it looks different by itself. The first one is now. macOS
    /// asks for the next list soon after the last one.
    func moments(_ feed: WidgetFeed?, from now: Date) -> [Date] {
        func midnight(_ zone: TimeZone) -> Date {
            let calendar = WidgetFeed.calendar(zone)
            return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now + 86400
        }
        var later: [Date] = [], horizon = Date.distantFuture
        /// Even steps. What lies behind the last one belongs to the next list.
        func steps(_ every: TimeInterval, _ count: Int, until end: Date) {
            let all = (1...count).map { now + Double($0) * every }.filter { $0 < end }
            later += all
            if all.count == count { horizon = min(horizon, all[count - 1]) }
        }
        let study = midnight(feed.map(\.calendar.timeZone) ?? WidgetFeed.here)
        switch self {
        case .study, .nova:
            // A bar grows by one step in five minutes, that is less than a point.
            if let ends = feed?.session?.ends, ends > now {
                steps(300, 60, until: ends)
                later.append(ends)
            }
            later.append(study)
            if self == .nova, let until = feed?.readyUntil { later.append(until) }
        case .tasks: later = [midnight(WidgetFeed.here)]
        case .limits:
            for limit in feed?.limits ?? [] { later += limit.windows.compactMap(\.reset) + [limit.read + WidgetFeed.Limit.fresh] }
            later.append(midnight(WidgetFeed.here))
        case .countdown:
            let ahead = (feed?.targets ?? []).map(\.date).filter { $0 > now }
            if let first = ahead.min() {
                // The words change when a full hour is left, not when the clock strikes.
                let part = first.timeIntervalSince(now).truncatingRemainder(dividingBy: 3600)
                later = (0..<24).map { now + part + 1 + Double($0) * 3600 }
                let day: TimeInterval = 86400
                horizon = now + day + 1
                // The other rows lose a day at their own time. Below a day the timer runs by itself.
                for index in ahead.indices.dropFirst() {
                    let left = ahead[index].timeIntervalSince(now)
                    guard left >= day else { continue }
                    let change = now + left.truncatingRemainder(dividingBy: day) + 1
                    // Dates are in order. A fifth row can enter the visible four when the first expires.
                    if index < 4 || ahead[index - 4] <= change { later.append(change) }
                }
            }
            later += ahead + [midnight(WidgetFeed.here)]
        case .day:
            steps(600, 36, until: .distantFuture)
            later.append(midnight(feed?.dayZone ?? WidgetFeed.here))
        }
        let cutoff = self == .countdown ? now : now + 1
        return [now] + Set(later.filter { $0 > cutoff && $0 <= horizon }).sorted().prefix(80)
    }
    static func again(after moments: [Date]) -> Date { (moments.last ?? .now) + 60 }
}

/// Buttons of the widgets. Their sandbox opens no file for writing and no
/// network, so an order is only a name that Orbit listens for. Orbit accepts the
/// names that belong to what it has shown last and decides what they do.
enum WidgetOrder: Equatable {
    /// The mark of a topic, or nothing for a plain start.
    case start(String?)
    case pause, resume
    /// With the result that was wanted, so a second click changes nothing back.
    case task(UUID, done: Bool)

    private var words: String {
        switch self {
        case .start(let topic): return "start" + (topic.map { ".\($0)" } ?? "")
        case .pause: return "pause"
        case .resume: return "resume"
        case .task(let id, let done): return "task." + id.uuidString + (done ? ".done" : ".open")
        }
    }
    /// Every program on this Mac shares these names. Tests take a channel of their
    /// own, so they neither hear each other nor give orders to a running Orbit.
    nonisolated(unsafe) static var channel = "local.kiyi.desktop.widget."
    var name: String { Self.channel + words }
    /// The widget with this button.
    var widget: SystemWidget {
        if case .task = self { return .tasks }
        return .nova
    }
    /// Follows every order. A running Orbit always answers it, also when the
    /// order came too late to change anything.
    static var call: String { channel + "hello" }
    /// The same order as an address, for an Orbit that has to be started first.
    var link: URL { SystemWidget.link(words) }
    init?(link: URL) {
        guard let words = SystemWidget.words(link) else { return nil }
        let parts = words.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        switch (parts[0], parts.count) {
        case ("start", 1): self = .start(nil)
        case ("start", 2):
            guard (1...13).contains(parts[1].count), parts[1].allSatisfy({ $0.isASCII && ($0.isLowercase || $0.isNumber) }) else { return nil }
            self = .start(parts[1])
        case ("pause", 1): self = .pause
        case ("resume", 1): self = .resume
        case ("task", 3):
            guard let id = UUID(uuidString: parts[1]), ["done", "open"].contains(parts[2]) else { return nil }
            self = .task(id, done: parts[2] == "done")
        default: return nil
        }
    }
    /// Everything a feed offers.
    static func all(_ feed: WidgetFeed) -> [WidgetOrder] {
        let session: [WidgetOrder]
        if let current = feed.unfinishedSession { session = [current.ends == nil ? .resume : .pause] }
        else { session = [.start(nil)] + feed.recent.map { .start($0.mark) } }
        // A widget with a cover has no buttons.
        return (session + feed.tasks.filter(\.own).map { .task($0.id, done: !$0.done) }).filter { !feed.covers($0.widget) }
    }
}
