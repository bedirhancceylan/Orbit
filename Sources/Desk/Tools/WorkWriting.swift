import Foundation

/// The rules of the note card. The stored text is plain. Its looks follow from
/// the text and never become part of it.
enum WorkNotePage {
    static let sizes = [14, 18, 24, 32]
    /// The longest first line that is still a headline.
    static let limit = 60
    /// The colour of a note on a dark card and on a light one. The stored number is the place in this list.
    static let inks: [(dark: Int, light: Int)] = [(0xffdc87, 0x7a5200), (0xc6e4fc, 0x1f5f8f), (0xb5efd2, 0x096b58), (0xffc6dc, 0xa3305f), (0xe6e9ef, 0x505969)]

    /// A stored number, or the first choice if it is missing or unknown.
    static func choice(_ stored: String?, of count: Int) -> Int {
        guard let value = Int(stored ?? ""), (0..<count).contains(value) else { return 0 }
        return value
    }
    static func size(_ stored: String?) -> Int {
        let value = Int(stored ?? "") ?? 18
        return sizes.contains(value) ? value : 18
    }
    static func headline(_ size: Int) -> Int { max(28, size + 4) }

    /// The length of the headline with its line break in UTF-16 units. A longer
    /// first line is running text, then there is no headline at all.
    static func headline(in text: String) -> Int {
        guard let line = first(text), !line.isEmpty else { return 0 }
        return line.utf16.count + (line.endIndex < text.endIndex ? String(text[line.endIndex]).utf16.count : 0)
    }
    /// The next letter at this place belongs to the headline.
    static func writesHeadline(at place: Int, in text: String) -> Bool { first(text).map { place <= $0.utf16.count } ?? false }
    private static func first(_ text: String) -> Substring? {
        let line = text.prefix { !$0.isNewline }
        return line.prefix(limit + 1).count > limit ? nil : line
    }

    /// What a list calls a note: its first line with words, or its number.
    static func title(_ text: String, at index: Int, limit: Int = 40) -> String {
        var title = ""
        text.enumerateLines { line, stop in
            title = line.trimmingCharacters(in: .whitespaces)
            stop = !title.isEmpty
        }
        guard !title.isEmpty else { return orbitText("Not ", "Note ") + String(index + 1) }
        return title.count > limit ? title.prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "…" : title
    }
    /// Names the note, because the others look the same behind the question.
    static func question(_ text: String, at index: Int) -> String {
        let name = title(text, at: index)
        return orbitText("“\(name)” silinsin mi?", "Delete “\(name)”?")
    }
    /// Without one note. The one before it is shown next.
    static func removing(_ index: Int, from notes: [String]) -> (notes: [String], index: Int) {
        guard notes.indices.contains(index) else { return (notes, 0) }
        var rest = notes
        rest.remove(at: index)
        return (rest, max(0, index - 1))
    }
}

/// Which sentence stands on the quote card.
enum WorkQuotePage {
    static func values(_ text: String, english: Bool) -> [String] {
        let items = text.split(whereSeparator: \.isNewline).map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if !items.isEmpty { return items }
        return english ? [
            "What could you understand a little better today?",
            "What can you make time for today?",
            "When did you last try something new?",
            "How does the question look after a short walk?",
            "Which detail stands out when you step back?",
            "What did you discover today?"
        ] : [
            "Bugün neyi biraz daha iyi anlayabilirsin?",
            "Bugün neye zaman ayırabilirsin?",
            "En son ne zaman bir şeyi ilk kez denedin?",
            "Kısa bir yürüyüşten sonra aynı soruya nasıl bakarsın?",
            "Uzaklaşınca hangi ayrıntıyı fark ettin?",
            "Bugünün küçük keşfi neydi?"
        ]
    }
    static func index(period: String, offset: Int, count: Int, now: Date, calendar: Calendar = .autoupdatingCurrent) -> Int {
        guard count > 0 else { return 0 }
        let day = calendar.ordinality(of: .day, in: .era, for: now) ?? 0
        let step = period == "Elle" ? 0 : period == "Saatlik" ? day * 24 + calendar.component(.hour, from: now) : day
        return (step % count + max(0, offset) % count) % count
    }
    /// The personal shift after a turn from one sentence to another.
    static func offset(_ offset: Int, from index: Int, to target: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return ((max(0, offset) % count + target - index) % count + count) % count
    }
    /// Says how long the sentence stays.
    static func name(_ period: String) -> String {
        switch period {
        case "Elle": return orbitText("Sabit söz", "Pinned quote")
        case "Saatlik": return orbitText("Bu saatin sözü", "Quote of the hour")
        default: return orbitText("Günün sözü", "Quote of the day")
        }
    }
}
