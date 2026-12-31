import SwiftUI

/// The day of a moment in one word where there is one.
enum WorkWhen {
    static func day(_ date: Date, now: Date = .now, format: OrbitFormat = .current, zone: TimeZone = .autoupdatingCurrent) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case 0: return format.english ? "Today" : "Bugün"
        case -1: return format.english ? "Yesterday" : "Dün"
        case 1: return format.english ? "Tomorrow" : "Yarın"
        default:
            let same = calendar.component(.year, from: date) == calendar.component(.year, from: now)
            return format.date(date, zone: zone, template: same ? "d MMM" : "d MMM y")
        }
    }
    /// 10:00 today, 25 Ara on another day.
    static func short(_ date: Date, now: Date = .now, format: OrbitFormat = .current) -> String {
        Calendar.autoupdatingCurrent.isDate(date, inSameDayAs: now) ? format.time(date) : day(date, now: now, format: format)
    }
    static func exact(_ date: Date, format: OrbitFormat = .current) -> String { format.date(date, template: "d MMMM y") + ", " + format.time(date) }
}

/// How old the data of a card is, in the same words everywhere. Old values stay
/// visible. They are marked with gold, never with the colour of a failure.
struct WorkAge {
    enum Kind { case fetched, loaded, price, rate, file, checked, counted }
    var kind = Kind.fetched
    var date: Date?
    /// Older than this many seconds is called old.
    var limit: TimeInterval?
    /// The last refresh failed. The reason goes into the help.
    var failed = false
    var offline = false
    var reason: String?
    var example = false

    private var word: String {
        switch kind {
        case .fetched: return orbitText("Alındı", "Fetched")
        case .loaded: return orbitText("Yüklendi", "Loaded")
        case .price: return orbitText("Fiyat", "Price")
        case .rate: return orbitText("Kur", "Rate")
        case .file: return orbitText("Dosya okundu", "File read")
        case .checked: return orbitText("Son kontrol", "Last check")
        case .counted: return orbitText("Son sayım", "Last count")
        }
    }
    func caution(_ now: Date) -> Bool {
        guard !example else { return false }
        if failed { return true }
        guard let limit, let date else { return false }
        return now.timeIntervalSince(date) > limit
    }
    /// `short` leaves out the reason, for a line that shares its place with a link.
    func text(_ now: Date = .now, short: Bool = false) -> String {
        if example { return orbitText("Örnek veri", "Example data") }
        guard let date else { return failed ? (offline ? orbitText("Çevrimdışı", "Offline") : orbitText("Yenilenemedi", "Refresh failed")) : "" }
        let time = WorkWhen.short(date, now: now)
        if failed, !short { return (offline ? orbitText("Çevrimdışı", "Offline") : orbitText("Yenilenemedi", "Refresh failed")) + " · " + word + " " + time }
        if caution(now) { return orbitText("Eski veri", "Old data") + " · " + time }
        return word + " " + time
    }
    func help(_ now: Date = .now) -> String {
        [reason, date.map { word + " " + WorkWhen.exact($0) }].compactMap(\.self).joined(separator: "\n")
    }
}

/// The line at the lower edge: 11 points, how old the data is and who made it.
struct WorkFooter: View {
    let age: WorkAge
    /// Opens only a fixed address of ours, never one that came with data.
    var credit: (title: String, url: URL)?
    var body: some View {
        TimelineView(.everyMinute) { line in
            let old = age.caution(line.date)
            HStack(spacing: 5) {
                if old { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(WorkInk.gold).accessibilityHidden(true) }
                Text(verbatim: age.text(line.date, short: credit != nil)).workType(11, old ? WorkInk.gold : WorkInk.gray, minimum: 0.92).monospacedDigit().layoutPriority(1)
                Spacer(minLength: 6)
                if let credit {
                    Link(destination: credit.url) { Text(verbatim: credit.title).font(.system(size: 11, weight: .medium)).underline().lineLimit(1).frame(height: 20) }
                        .foregroundStyle(WorkInk.gray).buttonStyle(.plain).widgetInput()
                }
            }.help(age.help(line.date)).accessibilityElement(children: credit == nil ? .combine : .contain)
        }.frame(height: 20)
    }
}
