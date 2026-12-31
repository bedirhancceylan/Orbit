import Foundation

/// The reading list without its card. No page is asked for its title, so every
/// word on the card comes from the address itself.
enum WorkReadingQueue {
    /// Something that left a list and can come back to its old place.
    struct Removal: Equatable, Identifiable {
        let id = UUID()
        let url: String
        let index: Int
        func restoring(_ current: [String]) -> [String] {
            guard !current.contains(url) else { return current }
            var values = current
            values.insert(url, at: min(index, values.count))
            return values
        }
    }

    /// One link as a person reads it.
    struct Entry: Equatable, Identifiable {
        /// The stored text. It is what opens, with its query and fragment.
        let address: String
        /// Nil for a stored text that is not a web address.
        let url: URL?
        let headline: String
        /// The site, or the path where the site is already the headline. Can be empty.
        let detail: String
        var id: String { address }
    }

    /// What a person did with the links since the card appeared. The stored
    /// order stays as it is.
    struct Turn: Equatable {
        /// Opened or brought back last. It stays on top until it is read.
        private(set) var top: String?
        private(set) var opened: String?

        mutating func open(_ address: String) {
            top = address
            opened = address
        }
        mutating func read(_ address: String, in items: [String]) -> (items: [String], removal: Removal)? {
            guard let index = items.firstIndex(of: address) else { return nil }
            var rest = items
            rest.remove(at: index)
            if top == address { top = nil }
            return (rest, Removal(url: address, index: index))
        }
        mutating func restore(_ removal: Removal, in items: [String]) -> [String] {
            top = removal.url
            return removal.restoring(items)
        }
        /// The link on top and the ones that wait for their turn.
        func order(_ entries: [Entry]) -> (next: Entry, waiting: [Entry])? {
            guard let next = entries.first(where: { $0.address == top }) ?? entries.first else { return nil }
            return (next, entries.filter { $0.id != next.id })
        }
    }

    static func endpoint(_ value: String) -> URL? {
        guard value.count <= 8192, !value.contains(where: \.isWhitespace), !value.contains("\\"),
              let url = URL(string: value, encodingInvalidCharacters: false),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host?.isEmpty == false, url.user == nil, url.password == nil,
              (1...65535).contains(url.port ?? 443) else { return nil }
        return url
    }
    static func subtitle(_ value: String) -> String {
        guard let url = endpoint(value), let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return value }
        let path = components.percentEncodedPath.isEmpty ? "/" : components.percentEncodedPath
        let query = components.percentEncodedQuery.map { "?" + $0 } ?? ""
        let fragment = components.percentEncodedFragment.map { "#" + $0 } ?? ""
        return path + query + fragment
    }

    /// Adds every new address at the end. `known` is one that was there already.
    static func adding(_ values: [String], to items: [String]) -> (items: [String], added: [String], known: String?) {
        var list = items, added = [String](), known: String?
        for value in values where endpoint(value) != nil {
            if list.contains(value) {
                known = value
            } else {
                list.append(value)
                added.append(value)
            }
        }
        return (list, added, known)
    }

    static func entries(_ items: [String], locale: Locale = OrbitFormat.current.locale) -> [Entry] {
        let read = items.map { entry($0, locale: locale) }
        var same = [String: Int]()
        for entry in read { same[entry.headline + "\n" + entry.detail, default: 0] += 1 }
        let told = read.map { entry -> Entry in
            // Two links with the same words are told apart by their paths. The site stays in front of them.
            guard entry.url != nil, same[entry.headline + "\n" + entry.detail, default: 0] > 1 else { return entry }
            let site = entry.detail.hasPrefix("/") ? "" : entry.detail
            return Entry(address: entry.address, url: entry.url, headline: entry.headline, detail: site + subtitle(entry.address).plainAddress)
        }
        var twice = [String: Int]()
        for entry in told { twice[entry.headline + "\n" + entry.detail, default: 0] += 1 }
        return told.map { entry in
            // Only the www or the kind of connection differs. Then the whole address says it.
            guard entry.url != nil, twice[entry.headline + "\n" + entry.detail, default: 0] > 1 else { return entry }
            return Entry(address: entry.address, url: entry.url, headline: entry.headline, detail: entry.address.plainAddress)
        }
    }

    private static func entry(_ value: String, locale: Locale) -> Entry {
        guard let url = endpoint(value), let host = url.host else { return Entry(address: value, url: nil, headline: "—", detail: value.plainAddress) }
        let site = host.lowercased().hasPrefix("www.") ? String(host.dropFirst(4)) : host
        if let words = headline(value, locale: locale) { return Entry(address: value, url: url, headline: words, detail: site) }
        let path = subtitle(value)
        return Entry(address: value, url: url, headline: site, detail: path == "/" ? "" : path.plainAddress)
    }

    private static let endings: Set<String> = ["html", "htm", "xhtml", "shtml", "php", "asp", "aspx", "jsp", "cfm", "pdf", "epub", "md", "txt"]

    /// The last part of the path, read as words. Nil when it holds less than two
    /// of them, because one word rarely names an article. No spelling is guessed.
    static func headline(_ value: String, locale: Locale = OrbitFormat.current.locale) -> String? {
        guard let url = endpoint(value), let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath else { return nil }
        var parts = path.split(separator: "/").map(String.init)
        // index.html stands for the folder above it.
        if let last = parts.last?.lowercased(), last.hasPrefix("index."), endings.contains(String(last.dropFirst(6))) { parts.removeLast() }
        guard let last = parts.last, last.removingPercentEncoding != nil else { return nil }
        var part = last.plainAddress
        if let dot = part.lastIndex(of: "."), endings.contains(part[part.index(after: dot)...].lowercased()) { part = String(part[..<dot]) }
        var words = part.split { "-_+".contains($0) || $0.isWhitespace }.map(String.init)
        // Many sites end an address with a number of their own.
        if let last = words.last, last.count >= 8, last.allSatisfy(\.isHexDigit), last.contains(where: \.isNumber) { words.removeLast() }
        guard words.filter({ $0.contains(where: \.isLetter) }).count > 1 else { return nil }
        let text = String(words.joined(separator: " ").prefix(200))
        return text.prefix(1).uppercased(with: locale) + text.dropFirst()
    }
}

extension String {
    /// An address for a person: without percent codes, and without the marks that
    /// could turn or break the line it stands in.
    var plainAddress: String {
        let hidden = CharacterSet.controlCharacters.union(.newlines)
        return String(String.UnicodeScalarView((removingPercentEncoding ?? self).unicodeScalars.filter { !hidden.contains($0) }))
    }
}
