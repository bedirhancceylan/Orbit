import Foundation

/// One line or one word of a comparison. -1 is removed, 1 is added.
struct WorkDiff: Identifiable, Equatable, Sendable {
    let id: Int
    let token: String
    let change: Int

    static func compare(_ old: String, _ new: String, words: Bool) -> [Self]? {
        func tokens(_ text: String) -> [String] {
            if text.isEmpty { return [] }
            return words ? text.split(whereSeparator: \.isWhitespace).map(String.init)
                // Letter by letter, so that a line with a Windows ending is a line of its own too.
                : text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map { String($0) }
        }
        guard old.utf8.count + new.utf8.count <= 131_072 else { return nil }
        let left = tokens(old), right = tokens(new)
        guard left.count + right.count <= 1600 else { return nil }
        let changes = right.difference(from: left)
        let deleted = Set(changes.removals.compactMap { if case .remove(let offset, _, _) = $0 { return offset }; return nil })
        let inserted = Set(changes.insertions.compactMap { if case .insert(let offset, _, _) = $0 { return offset }; return nil })
        var rows = [Self]()
        var i = 0, j = 0
        while i < left.count || j < right.count {
            if deleted.contains(i) {
                rows.append(Self(id: rows.count, token: left[i], change: -1))
                i += 1
            } else if inserted.contains(j) {
                rows.append(Self(id: rows.count, token: right[j], change: 1))
                j += 1
            } else if i < left.count, j < right.count {
                rows.append(Self(id: rows.count, token: left[i], change: 0))
                i += 1
                j += 1
            } else { return nil }
        }
        return rows
    }

    static func changes(_ rows: [Self]) -> [Int] {
        var starts = [Int]()
        for (i, row) in rows.enumerated() where row.change != 0 && (i == 0 || rows[i - 1].change == 0) {
            starts.append(row.id)
        }
        return starts
    }
}

/// A line with the part that really changed. The part is empty where the whole
/// line is new, gone or the same.
struct WorkDiffText: Equatable, Sendable {
    var start: String
    var mark = ""
    var end = ""
    var whole: String { start + mark + end }

    /// The ending of a Windows line draws nothing. It gets its sign where it is
    /// the change, and is left out elsewhere.
    var readable: Self {
        Self(start: start.replacingOccurrences(of: "\r", with: ""), mark: mark.replacingOccurrences(of: "\r", with: "␍"), end: end.replacingOccurrences(of: "\r", with: ""))
    }

    /// The words between the common start and the common end of two lines.
    static func pair(_ old: String, _ new: String) -> (old: Self, new: Self) {
        let a = Array(old), b = Array(new)
        let shortest = min(a.count, b.count)
        var start = 0, end = 0
        while start < shortest, a[start] == b[start] { start += 1 }
        while end < shortest - start, a[a.count - 1 - end] == b[b.count - 1 - end] { end += 1 }
        // 12 and 16 share their first digit, yet the whole number is what changed.
        while start > 0, letter(a, start - 1), letter(a, start) || letter(b, start) { start -= 1 }
        while end > 0, letter(a, a.count - end), letter(a, a.count - end - 1) || letter(b, b.count - end - 1) { end -= 1 }
        guard start > 0 || end > 0 else { return (Self(start: old), Self(start: new)) }
        return (cut(a, start, end), cut(b, start, end))
    }
    private static func letter(_ text: [Character], _ index: Int) -> Bool {
        text.indices.contains(index) && (text[index].isLetter || text[index].isNumber)
    }
    /// Spaces around a changed word stay unmarked. Changed spaces alone are marked.
    private static func cut(_ text: [Character], _ start: Int, _ end: Int) -> Self {
        var low = start, high = text.count - end
        if text[low..<high].contains(where: { !$0.isWhitespace }) {
            while text[low].isWhitespace { low += 1 }
            while text[high - 1].isWhitespace { high -= 1 }
        }
        return Self(start: String(text[..<low]), mark: String(text[low..<high]), end: String(text[high...]))
    }
}

/// One entry of the list: a line of text, or the place of unchanged lines that are folded away.
struct WorkDiffLine: Identifiable, Equatable, Sendable {
    let id: Int
    /// The change it belongs to, counted from 0.
    var group: Int?
    var change = 0
    var text = WorkDiffText(start: "")
    var folded = 0
}

/// One change inside a sentence.
struct WorkDiffPhrase: Identifiable, Equatable, Sendable {
    let id: Int
    var before = ""
    var removed = ""
    var added = ""
    var after = ""
}

/// A finished comparison with everything that the card draws. All of it is made
/// next to the comparison, away from the main thread.
struct WorkDiffResult: Equatable, Sendable {
    /// Unchanged lines and words that stay visible on each side of a change.
    static let lineContext = 2, wordContext = 6

    let words: Bool
    let count: Int
    let removed: Int
    let added: Int
    let same: Int
    /// Every line reads the same and only ends differently.
    let endings: Bool
    private let lines: [WorkDiffLine]
    private let allLines: [WorkDiffLine]
    private let phrases: [WorkDiffPhrase]
    private let allPhrases: [WorkDiffPhrase]

    static func compare(_ old: String, _ new: String, words: Bool) -> Self? {
        WorkDiff.compare(old, new, words: words).map { Self($0, words: words) }
    }
    init(_ rows: [WorkDiff], words: Bool) {
        let starts = WorkDiff.changes(rows)
        self.words = words
        count = starts.count
        removed = rows.filter { $0.change < 0 }.count
        added = rows.filter { $0.change > 0 }.count
        same = rows.count - removed - added
        func plain(without change: Int) -> [String] {
            rows.filter { $0.change != change }.map { $0.token.hasSuffix("\r") ? String($0.token.dropLast()) : $0.token }
        }
        endings = !words && !starts.isEmpty && plain(without: 1) == plain(without: -1)
        lines = words ? [] : Self.lines(rows, all: starts.isEmpty)
        allLines = words ? [] : Self.lines(rows, all: true)
        phrases = words ? Self.phrases(rows, all: starts.isEmpty) : []
        allPhrases = words ? Self.phrases(rows, all: true) : []
    }
    func lines(all: Bool) -> [WorkDiffLine] { all ? allLines : lines }
    func phrases(all: Bool) -> [WorkDiffPhrase] { all ? allPhrases : phrases }

    /// Every change with its neighbours. Longer runs of equal lines become one folded entry.
    static func lines(_ rows: [WorkDiff], all: Bool) -> [WorkDiffLine] {
        var result: [WorkDiffLine] = []
        var group = 0, i = 0
        while i < rows.count {
            let changed = rows[i].change != 0
            let end = rows[i...].firstIndex { ($0.change != 0) != changed } ?? rows.count
            if changed {
                result += pairs(rows[i..<end], group: group)
                group += 1
            } else {
                let after = i == 0 ? 0 : lineContext, before = end == rows.count ? 0 : lineContext
                let hidden = all ? 0 : end - i - after - before
                let same = rows[i..<end].map { WorkDiffLine(id: $0.id, text: WorkDiffText(start: $0.token).readable) }
                if hidden > 1 {
                    result += same.prefix(after)
                    result.append(WorkDiffLine(id: -1 - rows[i].id, folded: hidden))
                    result += same.suffix(before)
                } else {
                    // One line alone takes no more room than the note that it is folded.
                    result += same
                }
            }
            i = end
        }
        return result
    }
    /// Removed lines stand above added ones. The first of both belong together, then the second.
    private static func pairs(_ rows: ArraySlice<WorkDiff>, group: Int) -> [WorkDiffLine] {
        let gone = rows.filter { $0.change < 0 }, fresh = rows.filter { $0.change > 0 }
        let texts = zip(gone, fresh).map { WorkDiffText.pair($0.token, $1.token) }
        var result: [WorkDiffLine] = []
        for (n, row) in gone.enumerated() {
            let text = n < texts.count ? texts[n].old : WorkDiffText(start: row.token)
            result.append(WorkDiffLine(id: row.id, group: group, change: -1, text: text.readable))
        }
        for (n, row) in fresh.enumerated() {
            let text = n < texts.count ? texts[n].new : WorkDiffText(start: row.token)
            result.append(WorkDiffLine(id: row.id, group: group, change: 1, text: text.readable))
        }
        return result
    }

    /// Every change as a piece of its sentence. Three points stand where words are left out.
    static func phrases(_ rows: [WorkDiff], all: Bool) -> [WorkDiffPhrase] {
        func words(_ part: ArraySlice<WorkDiff>, _ change: Int = 0) -> [String] { part.filter { $0.change == change }.map(\.token) }
        func sentence(_ words: [String]) -> String { words.joined(separator: " ") }
        let starts = WorkDiff.changes(rows)
        guard !starts.isEmpty else { return rows.isEmpty ? [] : [WorkDiffPhrase(id: 0, before: sentence(words(rows[...])))] }
        let ends = starts.map { start in rows[start...].firstIndex { $0.change == 0 } ?? rows.count }
        return starts.indices.map { n in
            let last = n == starts.count - 1
            let head = rows[(n == 0 ? 0 : ends[n - 1])..<starts[n]], tail = rows[ends[n]..<(last ? rows.count : starts[n + 1])]
            let change = rows[starts[n]..<ends[n]]
            // With all words shown, those between two changes stand once, before the second change.
            guard !all else {
                return WorkDiffPhrase(id: n, before: sentence(words(head)), removed: sentence(words(change, -1)), added: sentence(words(change, 1)),
                                      after: last ? sentence(words(tail)) : "")
            }
            let before = head.suffix(wordContext), after = tail.prefix(wordContext)
            return WorkDiffPhrase(id: n, before: sentence((before.startIndex > 0 ? ["…"] : []) + words(before)),
                                  removed: sentence(words(change, -1)), added: sentence(words(change, 1)),
                                  after: sentence(words(after) + (after.endIndex < rows.count ? ["…"] : [])))
        }
    }

    // MARK: Words

    private static func number(_ count: Int) -> String { OrbitFormat.current.number(Double(count), grouping: true) }
    /// 2 fark
    var answer: String {
        guard count > 0 else { return orbitText("Fark yok", "No changes") }
        return Self.number(count) + orbitText(" fark", count == 1 ? " change" : " changes")
    }
    /// 2 satır silindi, 2 satır eklendi
    var summary: String {
        func amount(_ count: Int) -> String {
            Self.number(count) + (words ? orbitText(" sözcük", count == 1 ? " word" : " words") : orbitText(" satır", count == 1 ? " line" : " lines"))
        }
        guard count > 0 else {
            let equal = amount(same) + orbitText(" aynı", same == 1 ? " matches" : " match")
            return words ? equal + orbitText(", boşluklar sayılmadı", ", spaces ignored") : equal
        }
        if endings { return orbitText("Yalnız satır sonları farklı", "Only the line endings differ") }
        return [removed > 0 ? amount(removed) + orbitText(" silindi", " removed") : nil, added > 0 ? amount(added) + orbitText(" eklendi", " added") : nil]
            .compactMap(\.self).joined(separator: ", ")
    }
    static func fold(_ count: Int) -> String { number(count) + orbitText(" aynı satır", count == 1 ? " matching line" : " matching lines") }
    static func tooLong(words: Bool) -> String {
        words ? orbitText("Çok uzun. En çok 1.600 sözcük ve 128 KB.", "Too long. Up to 1,600 words and 128 KB.")
            : orbitText("Çok uzun. En çok 1.600 satır ve 128 KB.", "Too long. Up to 1,600 lines and 128 KB.")
    }
}
