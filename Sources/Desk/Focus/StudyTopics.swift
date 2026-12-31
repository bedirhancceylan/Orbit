import Foundation

extension StudyTopic {
    /// Names that a card uses when the person has not written one. They stay
    /// unclassified and keep the blue of the chart.
    private static let unnamed: Set<String> = Set(["", "Odak", "Focus", "Nova", "Boşluğum", "Focus Window", "Serbest odak", "Free focus",
                                                   "Sınıflandırılmamış", "Unclassified"].map(key))

    static func named(_ label: String) -> String? {
        let name = clean(label)
        return unnamed.contains(key(name)) ? nil : name
    }
    static var unclassified: String { orbitText("Sınıflandırılmamış", "Unclassified") }
    static func title(_ topic: String?) -> String { topic ?? unclassified }
    /// What a list shows for a recorded label.
    static func shown(_ label: String) -> String { title(named(label)) }
    /// One topic, whatever its capital letters. Every other difference in the
    /// text, also a single space, makes another topic.
    static func id(_ topic: String?) -> String { topic.map(key) ?? "" }
    /// Recent names that fit what is being typed. The current one is left out.
    static func suggestions(_ recent: [String], typed: String, current: String?) -> [String] {
        let part = key(clean(typed)), own = id(current)
        let others = recent.filter { key($0) != own }
        return Array((part.isEmpty || part == own ? others : others.filter { key($0).contains(part) }).prefix(8))
    }
}

/// One stretch of a day that belongs to one topic. Pauses inside it do not
/// count, and another topic ends it.
struct StudyPiece: Equatable {
    let topic: String?
    let start: Date
    var end: Date
    var seconds: Double

    /// Orders the day, counts every moment once and joins neighbours of the
    /// same topic. The parts keep the order in which they were studied.
    static func pieces(_ spans: [(span: StudySpan, topic: String?)], from start: Date, to end: Date) -> [StudyPiece] {
        let ordered = spans.filter { $0.span.start < end && $0.span.end > start }.sorted {
            ($0.span.start, $0.topic ?? "", $0.span.end) < ($1.span.start, $1.topic ?? "", $1.span.end)
        }
        var cursor = start, result: [StudyPiece] = []
        for (span, topic) in ordered {
            let from = max(cursor, span.start), to = min(end, span.end)
            guard from < to else { continue }
            cursor = to
            if let last = result.last, StudyTopic.id(last.topic) == StudyTopic.id(topic) {
                result[result.count - 1].end = to
                result[result.count - 1].seconds += to.timeIntervalSince(from)
            } else {
                result.append(.init(topic: topic, start: from, end: to, seconds: to.timeIntervalSince(from)))
            }
        }
        return result
    }
}

extension FocusEntry {
    var pieces: [StudyPiece] {
        guard let first = spans.map(\.start).min(), let last = spans.map(\.end).max() else { return [] }
        return StudyPiece.pieces(spans.indices.map { (spans[$0], StudyTopic.named(topic(at: $0))) }, from: first, to: last)
    }
}

/// A topic gets its colour the first time it is studied and keeps it. A new
/// topic takes the first colour that is free or whose topic has rested for two
/// months, so the clearest colours stay with the work of these weeks.
struct StudyPalette: Equatable {
    /// Eight hues, then the same eight as frames.
    static let size = 16
    static let rest: TimeInterval = 60 * 86400
    private var slots: [String: Int] = [:]
    private var owners: [Int: String] = [:]
    private var used: [Int: Date] = [:]

    init(_ archive: FocusArchive = FocusArchive()) {
        // A long history repeats few names.
        var names: [String: String] = [:]
        func id(_ label: String) -> String {
            if let known = names[label] { return known }
            let made = StudyTopic.id(StudyTopic.named(label))
            names[label] = made
            return made
        }
        var seen: [(start: Date, end: Date, id: String)] = [], waiting: [(id: String, time: Date)] = []
        for row in archive.sessions.values {
            for index in row.spans.indices {
                let topic = id(row.topic(at: index))
                if !topic.isEmpty { seen.append((row.spans[index].start, row.spans[index].end, topic)) }
            }
            // A topic that was only chosen sees its colour, but it takes none before it is studied.
            let topic = id(row.label), last = row.spans.last?.end ?? row.started
            if !row.completed, !topic.isEmpty, row.spans.indices.last.map({ id(row.topic(at: $0)) }) != topic { waiting.append((topic, last)) }
        }
        for item in seen.sorted(by: { ($0.start, $0.id) < ($1.start, $1.id) }) {
            let slot = slot(item.id, at: item.start)
            slots[item.id] = slot
            owners[slot] = item.id
            used[slot] = max(used[slot] ?? .distantPast, item.end)
        }
        for item in waiting { slots[item.id] = slot(item.id, at: item.time) }
    }
    private func slot(_ id: String, at time: Date) -> Int {
        // Somebody else may have received the colour during a long rest.
        if let own = slots[id], owners[own] == id { return own }
        let open = (0..<Self.size).first { slot in used[slot].map { time.timeIntervalSince($0) >= Self.rest } ?? true }
        return open ?? used.min { ($0.value, $0.key) < ($1.value, $1.key) }!.key
    }
    subscript(_ topic: String?) -> Int? { topic.flatMap { slots[StudyTopic.key($0)] } }
    /// The colour of a name that is being typed or was just chosen.
    func preview(_ topic: String?, at now: Date) -> Int? { topic.map { slot(StudyTopic.key($0), at: now) } }
}

/// Sum of one topic, for the legend.
struct StudyShare: Equatable, Identifiable {
    var id: String { StudyTopic.id(topic) }
    let topic: String?
    var seconds: Double

    /// In the order in which the topics first appear.
    static func of(_ pieces: [StudyPiece]) -> [StudyShare] {
        var result: [StudyShare] = []
        for piece in pieces {
            let id = StudyTopic.id(piece.topic)
            if let index = result.firstIndex(where: { $0.id == id }) { result[index].seconds += piece.seconds }
            else { result.append(.init(topic: piece.topic, seconds: piece.seconds)) }
        }
        return result
    }
    /// Labels show whole minutes below their sum. Rounding each one down would
    /// lose a minute or two, so the parts closest to a full minute receive them.
    static func rounded(_ shares: [StudyShare]) -> [StudyShare] {
        var minutes = shares.map { Int(max(0, $0.seconds)) / 60 }
        let missing = Int(shares.reduce(0) { $0 + max(0, $1.seconds) }) / 60 - minutes.reduce(0, +)
        let rest = shares.indices.map { shares[$0].seconds - Double(minutes[$0] * 60) }
        for index in shares.indices.sorted(by: { (rest[$1], $0) < (rest[$0], $1) }).prefix(max(0, missing)) { minutes[index] += 1 }
        return shares.indices.map { minutes[$0] > 0 ? .init(topic: shares[$0].topic, seconds: Double(minutes[$0] * 60)) : shares[$0] }
    }
    /// The labels of a day. Without any topic there is nothing to tell apart.
    static func labels(_ pieces: [StudyPiece]) -> [StudyShare] { pieces.contains { $0.topic != nil } ? rounded(of(pieces)) : [] }
    /// A chosen topic stands out as long as its label is in sight. It returns
    /// with the next day that shows it, so nothing stays dim without a way back.
    static func shown(_ chosen: String?, in labels: [StudyShare]) -> String? { labels.contains { $0.id == chosen } ? chosen : nil }
}

extension Tile {
    /// The topic that Nova offers for the next start. It stays while the work
    /// goes on and is forgotten after a break of two hours, so yesterday's
    /// subject never names today's time.
    static let gapTopicRest: TimeInterval = 2 * 3600

    func gapTopic(at now: Date) -> String? {
        // What was chosen after its last minute never belonged to an ended session.
        if timer.phase == .finished || timer.ringing, let row = desktop?.focus.gapEntry(self) { return StudyTopic.named(row.label) }
        // Before this field existed, a name written in the settings was used.
        guard timer.phase == .ready, let stamp = gapTopicStamp else { return StudyTopic.named(label) }
        guard (-60...Self.gapTopicRest).contains(now.timeIntervalSince1970 - stamp) else { return nil }
        return options["gapTopic"].flatMap(StudyTopic.named)
    }
    /// The moment of the last choice, also of the choice to have no topic.
    private var gapTopicStamp: Double? { options["gapTopicAt"].flatMap(Double.init) }
    func rememberGapTopic(_ topic: String?, at now: Date) {
        options["gapTopic"] = topic
        options["gapTopicAt"] = String(now.timeIntervalSince1970)
    }
    /// The next session offers the last choice, also one that was made after the
    /// last minute. An older one gives way to the record, which may have been
    /// corrected since.
    func keepGapTopic(of record: FocusEntry?, at now: Date) {
        let end = record?.spans.last?.end ?? now
        if (gapTopicStamp ?? 0) < end.timeIntervalSince1970 { rememberGapTopic(gapTopic(at: now), at: end) }
    }
}

extension Desktop {
    /// Works before the start, during a session and right after it. A running
    /// session is split at this moment, and the time before keeps its name.
    @MainActor @discardableResult func setGapTopic(_ tile: Tile, _ text: String) -> Bool {
        guard writable, !quitting, !tile.isPreview, tile.inkDesign == .gap, tile.desktop === self, item(tile.id) === tile else { return false }
        let topic = StudyTopic.named(text)
        var chosen = focus.now()
        if tile.timer.running || tile.timer.paused {
            focus.setTopic(topic ?? InkDesign.gap.name, for: tile)
        } else if tile.timer.phase == .ready {
            // The choice waits in the options. An older Orbit would give a label
            // to every later session.
            tile.label = ""
        } else {
            guard let run = tile.timer.runID, focus.rename(run, to: topic ?? InkDesign.gap.name) else { return false }
            tile.label = topic ?? InkDesign.gap.name
            // From here on the record holds the name, also after a correction.
            chosen = Date(timeIntervalSince1970: 0)
        }
        tile.rememberGapTopic(topic, at: chosen)
        if hasStarted { save() }
        return true
    }
}
