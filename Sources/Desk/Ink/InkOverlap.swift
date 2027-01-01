import Foundation

/// A civil schedule is a pair of local clock readings. If the end precedes
/// the start the shift spans midnight. Intervals include start and exclude end.
struct OverlapHours: Equatable, Hashable {
    let start: Int
    let end: Int
    init?(_ start: Int, _ end: Int) {
        guard (0..<1440).contains(start), (0..<1440).contains(end), start != end else { return nil }
        self.start = start
        self.end = end
    }
    static let standard = OverlapHours(9*60, 18*60)!
    func active(_ minute: Int) -> Bool {
        start < end ? start <= minute && minute < end : minute >= start || minute < end
    }
    static func parse(_ value: String) -> Int? {
        let pair = value.split(separator: ":", omittingEmptySubsequences: false)
        guard pair.count == 2, (1...2).contains(pair[0].count), pair[1].count == 2,
              pair.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
              let h = Int(pair[0]), let m = Int(pair[1]), h < 24, m < 60 else { return nil }
        return h * 60 + m
    }
    static func text(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}

struct OverlapCity: Equatable, Hashable {
    /// A zone, or a zone with one of its towns.
    let id: String
    let zone: TimeZone
    let hours: OverlapHours

    static let identifiers = Set(TimeZone.knownTimeZoneIdentifiers.filter {
        $0.contains("/") && !$0.hasPrefix("Etc/")
    }).union(["UTC", "Europe/Istanbul", "Europe/London", "Asia/Kathmandu", "Asia/Kolkata", "Europe/Kyiv"])

    static let featured = ["Europe/Istanbul", "Europe/London", "America/New_York", "Europe/Berlin",
                           "Europe/Paris", "America/Los_Angeles", "Asia/Tokyo", "Asia/Dubai",
                           "Asia/Singapore", "Australia/Sydney", "Asia/Kolkata", "UTC"]
    private static let turkish: [String: String] = [
        "Istanbul":"İstanbul", "London":"Londra", "Athens":"Atina", "Vienna":"Viyana",
        "Lisbon":"Lizbon", "Rome":"Roma", "Brussels":"Brüksel", "Zurich":"Zürih",
        "Prague":"Prag", "Budapest":"Budapeşte", "Warsaw":"Varşova", "Moscow":"Moskova",
        "Kyiv":"Kiev", "Cairo":"Kahire", "Riyadh":"Riyad",
        "Shanghai":"Şanghay", "Seoul":"Seul", "Baku":"Bakü",
        "Tehran":"Tahran", "Copenhagen":"Kopenhag", "Bucharest":"Bükreş", "Nicosia":"Lefkoşa"
    ]
    private static func plain(_ id: String) -> String {
        String(id.split(separator: "/").last ?? "").replacingOccurrences(of: "_", with: " ")
    }
    static func label(_ id: String) -> String {
        if let town = ClockTowns.town(id) { return town.name }
        let base = plain(ClockTowns.zone(id))
        return orbitText(turkish[base] ?? base, base)
    }

    /// Every row of a search with its letters folded once, not at each key.
    private struct Row {
        let id: String
        let name: String
        /// A space stands before every word, also the first.
        let words: String
    }
    private static let turkishRows = rows(english: false)
    private static let englishRows = rows(english: true)
    private static func rows(english: Bool) -> [Row] {
        var found = [(id: String, name: String, words: String)]()
        for id in identifiers where !["Asia/Calcutta", "Asia/Katmandu", "Europe/Kiev"].contains(id) {
            let base = plain(id), other = turkish[base] ?? base
            let path = id.replacingOccurrences(of: "_", with: " ")
            found.append((id, english ? base : other,
                          [base, other, path, path.replacingOccurrences(of: "/", with: " ")].joined(separator: " ")))
        }
        // A town does not answer to the city that names its zone, only to the region.
        for town in ClockTowns.all {
            found.append((town.place, english ? town.english : town.turkish,
                          town.words + " " + String(town.zone.prefix { $0 != "/" })))
        }
        let locale = Locale(identifier: english ? "en_US" : "tr_TR")
        let order = Dictionary(uniqueKeysWithValues: featured.enumerated().map { ($1, $0) })
        return found.sorted {
            let a = order[$0.id] ?? featured.count, b = order[$1.id] ?? featured.count
            if a != b { return a < b }
            let names = $0.name.compare($1.name, options: .caseInsensitive, range: nil, locale: locale)
            return names == .orderedSame ? $0.id < $1.id : names == .orderedAscending
        }.map { Row(id: $0.id, name: PanelID.normalized($0.name), words: " " + PanelID.normalized($0.words)) }
    }
    static func matches(_ query: String, excluding other: String) -> [String] {
        let key = PanelID.normalized(query.trimmingCharacters(in: .whitespacesAndNewlines))
        let other = ClockTowns.zone(other)
        // The whole name first, so Bali never stands below Balıkesir, then names that begin with
        // the query, then other words that do, like Napoli for Naples, then the rows that contain it.
        var ranks = [[String]](repeating: [], count: 4)
        for row in OrbitLanguage.english ? englishRows : turkishRows where ClockTowns.zone(row.id) != other {
            if key.isEmpty { ranks[0].append(row.id); continue }
            guard row.words.contains(key) else { continue }
            ranks[row.name == key ? 0 : row.name.hasPrefix(key) ? 1 : row.words.contains(" " + key) ? 2 : 3].append(row.id)
        }
        return ranks.flatMap { $0 }
    }
    init?(_ id: String, hours: OverlapHours = .standard) {
        let name = ClockTowns.zone(id)
        guard Self.identifiers.contains(name) || ClockTowns.town(id) != nil, let zone = TimeZone(identifier: name) else { return nil }
        self.id = id
        self.zone = zone
        self.hours = hours
    }
    var title: String { Self.label(id) }
    var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = zone
        return result
    }

    /// Convert the same instant independently for each zone. In particular
    /// never apply the *current* UTC offset to all minutes of a future day.
    func localMinute(_ instant: Date) -> Int {
        let local = Int(floor(instant.timeIntervalSince1970)) + zone.secondsFromGMT(for: instant)
        return (local % 86400 + 86400) % 86400 / 60
    }
    func time(_ instant: Date, format: OrbitFormat = .current) -> String {
        format.time(instant, zone: zone)
    }
    func timeRange(_ span: DateInterval, format: OrbitFormat = .current) -> String {
        let start = time(span.start, format: format), end = time(span.end, format: format)
        if format.twelveHour, localMinute(span.start) / 720 == localMinute(span.end) / 720 {
            // Preserve the common AM/PM marker once, on its regional side.
            let a = start.components(separatedBy: " "), b = end.components(separatedBy: " ")
            if a.count == 2, b.count == 2 {
                return format.english ? a[0] + "–" + end : start + "–" + b[1]
            }
        }
        return start + "–" + end
    }
    func dayName(_ instant: Date, year: Bool = false, format: OrbitFormat = .current) -> String {
        format.date(instant, zone: zone, template: year ? "d MMM y" : "d MMM")
    }

    // Both occurrences of a repeated wall time need their UTC offset, including
    // shorter backward transitions such as the half hour on Lord Howe Island.
    func repeated(_ instant: Date) -> Bool {
        guard let boundary = zone.nextDaylightSavingTimeTransition(after: instant - 86400) else { return false }
        let length = Double(zone.secondsFromGMT(for: boundary - 1) - zone.secondsFromGMT(for: boundary))
        return length > 0 && instant >= boundary - length && instant < boundary + length
    }
    func needsOffsets(_ span: DateInterval) -> Bool {
        zone.secondsFromGMT(for: span.start) != zone.secondsFromGMT(for: span.end) ||
        repeated(span.start) || repeated(span.end)
    }
    func localRange(_ span: DateInterval, format: OrbitFormat = .current) -> String {
        func moment(_ stamp: Date) -> String {
            dayName(stamp, year: true, format: format) + " " + time(stamp, format: format) + " (" + offset(stamp) + ")"
        }
        return title + " · " + moment(span.start) + " – " + moment(span.end)
    }
    func offset(_ instant: Date) -> String {
        let minutes = zone.secondsFromGMT(for: instant) / 60
        return "UTC" + (minutes < 0 ? "−" : "+") + OverlapHours.text(abs(minutes))
    }
    func stamp(_ instant: Date) -> String {
        "\(title) · \(dayName(instant, year: true)) \(time(instant)) (\(offset(instant)))"
    }
}

struct OverlapPair: Hashable {
    var left: OverlapCity
    var right: OverlapCity

    init(_ options: [String: String] = [:]) {
        func city(_ side: String, fallback: String) -> OverlapCity {
            let key = "overlap." + side
            let span = OverlapHours(Int(options[key + ".from"] ?? "") ?? -1, Int(options[key + ".until"] ?? "") ?? -1)
            return OverlapCity(ClockTowns.read(options, key, key + ".city") ?? fallback, hours: span ?? .standard) ?? OverlapCity(fallback)!
        }
        left = city("a", fallback: "Europe/Istanbul")
        let b = city("b", fallback: "Europe/London")
        let zone = ClockTowns.zone(left.id)
        right = ClockTowns.zone(b.id) == zone ? OverlapCity(zone == "Europe/London" ? "Europe/Istanbul" : "Europe/London")! : b
    }
    func updating(_ options: [String: String]) -> [String: String] {
        var result = options
        for (key, city) in [("overlap.a", left), ("overlap.b", right)] {
            ClockTowns.write(city.id, &result, key, key + ".city")
            result[key + ".from"] = String(city.hours.start)
            result[key + ".until"] = String(city.hours.end)
        }
        return result
    }
    func relativeDay(_ date: Date) -> Int {
        let a = date.timeIntervalSince1970 + Double(left.zone.secondsFromGMT(for: date))
        let b = date.timeIntervalSince1970 + Double(right.zone.secondsFromGMT(for: date))
        return Int(floor(b / 86400) - floor(a / 86400))
    }
    func copied(_ span: DateInterval) -> String {
        left.localRange(span) + "\n" + right.localRange(span)
    }
    func copied(_ date: Date) -> String { left.stamp(date) + "\n" + right.stamp(date) }
}

/// The axis is real elapsed time in the first city's calendar day. Scanning
/// one short, cached day preserves missing and repeated minutes, 30-minute
/// transitions and split overnight intervals in either city.
struct OverlapDay {
    struct Minute {
        let a: Int
        let b: Int
        let left: Bool
        let right: Bool
        var shared: Bool { left && right }
    }
    let pair: OverlapPair
    let bounds: DateInterval
    let minutes: [Minute]
    let slots: [Range<Int>]
    var total: Int { slots.reduce(0) { $0 + $1.count } }
    var label: String {
        let length = total
        if length == 0 { return orbitText("Ortak saat yok", "No overlap") }
        let h = length / 60, m = length % 60
        if h == 0 { return orbitText("\(m) dk ortak", "\(m) min overlap") }
        if m == 0 { return orbitText("\(h) sa ortak", "\(h) h overlap") }
        return orbitText("\(h) sa \(m) dk", "\(h) h \(m) min")
    }
    init(pair: OverlapPair, at date: Date) {
        self.pair = pair
        let cal = pair.left.calendar
        let interval = cal.dateInterval(of: .day, for: date) ?? DateInterval(start: cal.startOfDay(for: date), duration: 86400)
        bounds = interval
        let count = max(1, Int(interval.duration / 60))
        var spans = [Range<Int>](), values = [Minute](), began: Int?
        values.reserveCapacity(count)
        for i in 0..<count {
            let instant = interval.start + Double(i * 60)
            let a = pair.left.localMinute(instant), b = pair.right.localMinute(instant)
            let sample = Minute(a: a, b: b, left: pair.left.hours.active(a), right: pair.right.hours.active(b))
            values.append(sample)
            if sample.shared && began == nil { began = i }
            if !sample.shared, let start = began { spans.append(start..<i); began = nil }
        }
        if let start = began { spans.append(start..<count) }
        self.minutes = values
        self.slots = spans
    }
    func contains(_ date: Date) -> Bool { date >= bounds.start && date < bounds.end }
    func index(_ date: Date) -> Int { min(minutes.count - 1, max(0, Int(date.timeIntervalSince(bounds.start) / 60))) }
    func instant(_ index: Int) -> Date { bounds.start + Double(min(minutes.count - 1, max(0, index)) * 60) }
    func selected(_ fraction: Double) -> Date {
        let bounded = fraction.isFinite ? min(max(fraction, 0), 1) : 0
        return instant(Int((bounded * Double(minutes.count)).rounded()))
    }
    func fraction(_ date: Date) -> Double { Double(index(date)) / Double(minutes.count) }
    func shifted(_ date: Date, days: Int) -> Date {
        pair.left.calendar.date(byAdding: .day, value: days, to: date) ?? date
    }
    func suggestion(after date: Date) -> Date? {
        let current = index(date)
        guard let first = slots.first else { return nil }
        let next = slots.first { $0.lowerBound > current } ?? first
        return instant(next.lowerBound)
    }
    static let lengths = [15, 30, 60]

    /// The upper bound is exclusive. Never fold the end of a day into its
    /// final minute, and never add duration to a local wall-clock reading.
    func firstSlot(length: Int, now: Date, after: Date? = nil) -> DateInterval? {
        guard Self.lengths.contains(length) else { return nil }
        let start = max(bounds.start, now, after ?? bounds.start)
        guard start < bounds.end else { return nil }
        let earliest = Int(ceil(start.timeIntervalSince(bounds.start) / 60))
        for slot in slots {
            let minute = max(slot.lowerBound, earliest)
            guard minute + length <= slot.upperBound else { continue }
            return DateInterval(start: instant(minute), duration: Double(length * 60))
        }
        return nil
    }

    var summary: String {
        if slots.isEmpty { return label }
        return slots.map { span in
            let first = instant(span.lowerBound)
            let last = bounds.start + Double(span.upperBound * 60)
            return [pair.left, pair.right].map { city in
                city.title + " " + city.time(first) + "–" + city.time(last)
            }.joined(separator: " · ")
        }.joined(separator: "\n")
    }
}

/// Selection and navigation are transient. A saved or duplicated widget
/// always starts at the current instant, with only its two schedules restored.
struct OverlapCursor {
    private(set) var day: OverlapDay
    private(set) var date: Date
    private(set) var live = true
    private(set) var length = 30
    private(set) var selectedSlot: DateInterval?
    private(set) var noSlot = false
    var copyText: String? {
        if noSlot { return nil }
        if let selectedSlot { return day.pair.copied(selectedSlot) }
        return day.pair.copied(date)
    }

    init(pair: OverlapPair, date: Date) {
        day = OverlapDay(pair: pair, at: date)
        self.date = date
    }

    mutating func select(_ instant: Date, live: Bool = false) {
        if !day.contains(instant) { day = OverlapDay(pair: day.pair, at: instant) }
        self.live = live
        selectedSlot = nil
        noSlot = false
        date = instant
    }

    mutating func update(_ pair: OverlapPair) {
        guard pair != day.pair else { return }
        day = OverlapDay(pair: pair, at: date)
        selectedSlot = nil
        noSlot = false
    }

    mutating func advance(_ days: Int) { select(day.shifted(date, days: days)) }
    mutating func find(length: Int, now: Date, next: Bool = false) {
        guard OverlapDay.lengths.contains(length) else { return }
        let after = next ? selectedSlot?.end : nil
        self.length = length
        live = false
        selectedSlot = day.firstSlot(length: length, now: now, after: after)
        noSlot = selectedSlot == nil
        if let selectedSlot { date = selectedSlot.start }
    }
    mutating func tomorrow(now: Date) {
        advance(1)
        find(length: length, now: now)
    }
    mutating func refresh(_ now: Date) { if live { select(now, live: true) } }
}
