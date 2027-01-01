import Foundation

/// The visible part of a reminder. The view never edits this copy.
struct WorkReminderItem: Identifiable, Equatable {
    let id: String
    let title: String
    let due: DateComponents?
    let list: String
    let priority: Int
    let readOnly: Bool

    func late(_ now: Date, local: Calendar = .autoupdatingCurrent) -> Bool {
        due.map { WorkReminderPlan.late($0, at: now, local: local) } ?? false
    }
}

/// What a person can do with a reminder. Both ask once more before they save.
enum ReminderChange: Equatable {
    case complete, tomorrow
    var name: String { self == .tomorrow ? orbitText("Yarına taşı", "Move to tomorrow") : orbitText("Bitir", "Complete") }
    var symbol: String { self == .tomorrow ? "calendar.badge.clock" : "checkmark" }

    /// Only what would change the reminder.
    static func offered(_ item: WorkReminderItem, now: Date, local: Calendar = .autoupdatingCurrent) -> [ReminderChange] {
        if item.readOnly { return [] }
        return WorkReminderPlan.moves(item.due, at: now, local: local) ? [.complete, .tomorrow] : [.complete]
    }
}

/// A change that waits for an answer. It keeps what the person saw, so that a
/// record that changed meanwhile is noticed.
struct ReminderQuestion: Equatable {
    let id = UUID()
    let identifier: String
    let title: String
    let old: DateComponents?
    let change: ReminderChange
    let plan: WorkReminderPlan?
}

/// The date of a reminder in a few words.
struct ReminderDue: Equatable {
    enum Naming {
        /// Yesterday, today and tomorrow go by their names.
        case near
        /// Always a date, with the year when it is another one.
        case date
        /// The day that follows. It needs no year, and no name either, because
        /// midnight can pass before the answer.
        case next
    }
    let day: String
    /// Nil when only the day is due.
    let time: String?
    /// Set while the clock of its time zone differs from the one of this Mac.
    let zone: String?
    /// The day carries a year. The large line then has no room for the time.
    let far: Bool

    init?(_ parts: DateComponents, now: Date, naming: Naming = .near, format: OrbitFormat = .current, local: Calendar = .autoupdatingCurrent) {
        guard let date = WorkReminderPlan.time(parts, calendar: local) else { return nil }
        let place = parts.timeZone ?? local.timeZone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = place
        let otherYear = calendar.component(.year, from: date) != calendar.component(.year, from: now)
        switch naming {
        case .near: day = WorkWhen.day(date, now: now, format: format, zone: place)
        case .date: day = format.date(date, zone: place, template: otherYear ? "d MMM y" : "d MMM")
        case .next: day = format.date(date, zone: place, template: "d MMM")
        }
        far = otherYear && naming != .next && day.contains { $0.isNumber }
        time = parts.hour == nil ? nil : format.time(date, zone: place)
        let foreign = place.secondsFromGMT(for: date) != local.timeZone.secondsFromGMT(for: date)
        zone = parts.hour != nil && foreign ? place.abbreviation(for: date) ?? place.identifier : nil
    }

    /// For the large line.
    var large: String { [day, far ? nil : time].compactMap { $0 }.joined(separator: " ") }
    /// What the large line leaves out.
    var rest: String? {
        let parts = [far ? time : nil, zone].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
    /// For a row, where the date is small.
    var short: String { [day, time].compactMap { $0 }.joined(separator: " ") }
    var full: String { [day, time, zone].compactMap { $0 }.joined(separator: " ") }
}

enum ReminderOrder {
    /// By date, or by priority and then by date. What has neither stands last
    /// and equal entries keep their order.
    static func sorted(_ items: [WorkReminderItem], byPriority: Bool, local: Calendar = .autoupdatingCurrent) -> [WorkReminderItem] {
        struct Key { let item: WorkReminderItem, rank: Int, date: Date, place: Int }
        var keys = [Key]()
        for (place, item) in items.enumerated() {
            let date = item.due.flatMap { WorkReminderPlan.time($0, calendar: local) } ?? .distantFuture
            keys.append(Key(item: item, rank: byPriority ? (item.priority == 0 ? 10 : item.priority) : 0, date: date, place: place))
        }
        keys.sort { a, b in
            if a.rank != b.rank { return a.rank < b.rank }
            return a.date == b.date ? a.place < b.place : a.date < b.date
        }
        return keys.map(\.item)
    }
    /// The next time of day at which one of them becomes late.
    static func nextMoment(_ items: [WorkReminderItem], after now: Date, local: Calendar = .autoupdatingCurrent) -> Date? {
        items.compactMap { item -> Date? in
            guard let due = item.due, due.hour != nil, let date = WorkReminderPlan.time(due, calendar: local), date > now else { return nil }
            return date
        }.min()
    }
}

/// The one reminder that stands large, and the ones below it.
struct ReminderStage: Equatable {
    let item: WorkReminderItem
    let rows: [WorkReminderItem]
    /// False when the person chose another one than the first.
    let first: Bool

    /// A choice that no longer exists falls back to the first.
    init?(_ sorted: [WorkReminderItem], chosen: String?) {
        guard !sorted.isEmpty else { return nil }
        let place = sorted.firstIndex { $0.id == chosen } ?? 0
        item = sorted[place]
        rows = Array(sorted[..<place] + sorted[(place + 1)...])
        first = place == 0
    }

    static func priority(_ value: Int) -> String {
        switch value {
        case 1...4: return orbitText("Yüksek öncelik", "High priority")
        case 5: return orbitText("Orta öncelik", "Medium priority")
        case 6...9: return orbitText("Düşük öncelik", "Low priority")
        default: return orbitText("Öncelik yok", "No priority")
        }
    }
}

/// Everything the stage says, about the chosen reminder or about a question.
struct ReminderWords: Equatable {
    var status: String
    var late = false
    var flagged = false
    /// Follows the status. The name of the list stands last, so that only it is
    /// cut when it is long.
    var beside: [String] = []
    /// Nil without a date. The title is then the large line.
    var value: String?
    /// The value is where a move leads to.
    var arrow = false
    let title: String
    let spoken: String

    init(_ stage: ReminderStage, byPriority: Bool, now: Date, format: OrbitFormat = .current, local: Calendar = .autoupdatingCurrent) {
        let item = stage.item
        let due = item.due.flatMap { ReminderDue($0, now: now, format: format, local: local) }
        late = item.late(now, local: local)
        if late { status = orbitText("Gecikti", "Overdue") }
        else if !stage.first { status = orbitText("Seçili", "Selected") }
        else if byPriority { status = ReminderStage.priority(item.priority) }
        else if due == nil { status = orbitText("Tarihsiz", "No date") }
        else { status = orbitText("Sıradaki", "Next") }
        flagged = item.priority > 0
        beside = [due?.rest, item.list.isEmpty ? nil : item.list].compactMap { $0 }
        value = due?.large
        title = item.title
        let priority = item.priority > 0 ? ReminderStage.priority(item.priority) : nil
        let words = [status, item.title, due?.full, item.list.isEmpty ? nil : item.list, priority == status ? nil : priority]
        spoken = words.compactMap { $0 }.joined(separator: ", ")
    }

    init(_ question: ReminderQuestion, now: Date, format: OrbitFormat = .current, local: Calendar = .autoupdatingCurrent) {
        title = question.title
        if let target = question.plan?.target, let next = ReminderDue(target, now: now, naming: .next, format: format, local: local) {
            let old = question.old.flatMap { ReminderDue($0, now: now, naming: .date, format: format, local: local) }
            status = old == nil ? orbitText("Tarihsiz", "No date") : orbitText("Eski tarih", "Current date")
            beside = [old?.short, next.zone].compactMap { $0 }
            value = next.large
            arrow = true
        } else {
            status = orbitText("Anımsatıcılar’a kaydedilir", "Saved to Reminders")
            value = orbitText("Bitirilsin mi?", "Mark complete?")
        }
        spoken = ([question.change.name, question.title, status] + beside + [value].compactMap { $0 }).joined(separator: ", ")
    }

    var kicker: String { beside.isEmpty ? "" : " · " + beside.joined(separator: " · ") }
}

/// How the room of 288 points is shared. The rows below take what they need,
/// the chosen reminder gets the rest, so no strip stays empty.
struct ReminderLayout: Equatable {
    static let room: CGFloat = 288, header: CGFloat = 36, gap: CGFloat = 6, button: CGFloat = 32, row: CGFloat = 32
    let rows: Int
    init(count: Int) { rows = min(3, max(0, count - 1)) }
    var list: CGFloat { Self.row * CGFloat(rows) }
    /// The line between the buttons and the rows with its distances.
    var seam: CGFloat { rows > 0 ? 14 : 0 }
    var stage: CGFloat { Self.room - Self.header - 2 * Self.gap - Self.button - seam - list }
    var buttons: CGFloat { Self.header + 2 * Self.gap + stage }
}
