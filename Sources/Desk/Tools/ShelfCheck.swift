import Foundation

/// What a submission asks for. A rule that is not set is not checked. The rules
/// live with the card, the files only ever get read.
struct ShelfRules: Codable, Equatable, Sendable {
    static let key = "shelfRules"
    /// Endings in lower case without the dot, like pdf.
    var formats: [String] = []
    /// How many files the submission has.
    var count: Int?
    /// The largest size of one file, in bytes.
    var limit: Int64?

    init(formats: [String] = [], count: Int? = nil, limit: Int64? = nil) {
        self.formats = formats
        self.count = count
        self.limit = limit
    }
    /// Nothing for a card without rules and for a value that cannot be read.
    init?(stored: String?) {
        guard let stored, let rules = try? JSONDecoder().decode(Self.self, from: Data(stored.utf8)),
              !rules.isEmpty, rules.count ?? 1 > 0, rules.limit ?? 1 > 0 else { return nil }
        self = rules
    }
    var stored: String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard !isEmpty, let data = try? encoder.encode(self) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
    var isEmpty: Bool { formats.isEmpty && count == nil && limit == nil }

    /// A Turkish keyboard writes ZİP, a file is called zip.
    static func ending(_ text: String) -> String {
        text.replacingOccurrences(of: "İ", with: "i").replacingOccurrences(of: "ı", with: "i").lowercased()
    }
    /// 10, 2,5 or 1,25. The limit never shows rounded.
    static func megabytes(_ bytes: Int64, format: OrbitFormat = .current) -> String {
        var rest = bytes % 1_000_000, digits = rest == 0 ? 0 : 6
        while rest > 0, rest % 10 == 0 {
            rest /= 10
            digits -= 1
        }
        return format.number(Double(bytes) / 1_000_000, digits: digits)
    }
    private static let twins = ["jpeg": "jpg", "tiff": "tif", "htm": "html", "yaml": "yml"]
    private static func plain(_ ending: String) -> String { twins[ending] ?? ending }
    func accepts(_ ending: String) -> Bool { formats.contains { Self.plain($0) == Self.plain(ending) } }
}

/// The three fields of the rules as somebody types them.
struct ShelfRuleDraft: Equatable {
    var formats = "", count = "", limit = ""

    init(_ rules: ShelfRules? = nil, format: OrbitFormat = .current) {
        guard let rules else { return }
        formats = rules.formats.joined(separator: ", ")
        count = rules.count.map(String.init) ?? ""
        limit = rules.limit.map { Self.written($0, format: format) } ?? ""
    }
    /// Empty rules for empty fields, nothing while a field cannot be understood.
    var rules: ShelfRules? {
        func filled(_ text: String) -> String? {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }
        var rules = ShelfRules()
        if let text = filled(formats) {
            let words = ["veya", "ya", "da", "ve", "or", "and"]
            for part in text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
                let ending = ShelfRules.ending(String(part))
                if !words.contains(ending), !rules.formats.contains(ending) { rules.formats.append(ending) }
            }
            guard (1...12).contains(rules.formats.count) else { return nil }
        }
        if let text = filled(count) {
            guard let value = Int(text), (1...999).contains(value) else { return nil }
            rules.count = value
        }
        if let text = filled(limit) {
            guard let size = Self.size(text) else { return nil }
            rules.limit = size
        }
        return rules
    }
    /// The size as it can be read back in every number format. 10,125 is ten thousand in some, so it ends with a zero: 10,1250.
    static func written(_ limit: Int64, format: OrbitFormat = .current) -> String {
        let whole = String(limit / 1_000_000)
        var rest = String(format: "%06d", Int(limit % 1_000_000))
        while rest.hasSuffix("0") { rest.removeLast() }
        guard !rest.isEmpty else { return whole }
        // Only these digits and marks can be read, whatever the region writes.
        return whole + (format.numberLocale.decimalSeparator == "," ? "," : ".") + rest + (rest.count == 3 && whole != "0" ? "0" : "")
    }
    /// 2,5 and 2.5 are the same size. Only a mark before three digits can mean two things. The one that
    /// the number format puts before decimals does so here too, 10,125 in Turkish and 10.125 in English.
    /// The other one parts thousands. Nobody writes three zeros as decimals, so 1.000 and 1,000 are a thousand.
    private static func megabytes(_ text: String, _ format: OrbitFormat) -> Double? {
        var text = text
        if text.uppercased().hasSuffix("MB") { text = String(text.dropLast(2)).trimmingCharacters(in: .whitespaces) }
        // The decimals are still to come.
        if let end = text.last, end == "," || end == "." { text.removeLast() }
        let marks = text.filter { $0 == "," || $0 == "." }, parts = text.split(omittingEmptySubsequences: false) { $0 == "," || $0 == "." }
        guard parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        guard let last = marks.last else { return Double(text) }
        /// 1.234 or 1.234.567, never 0.125 or 1234.567.
        func grouped(_ parts: ArraySlice<Substring>) -> Bool {
            guard let first = parts.first, first.count < 4, !first.hasPrefix("0") else { return false }
            return parts.dropFirst().allSatisfy { $0.count == 3 }
        }
        // Both marks: the last one stands before the decimals, 1.234,5 and 1,234.5.
        if marks.contains(where: { $0 != last }) {
            guard marks.filter({ $0 == last }).count == 1, grouped(parts.dropLast()) else { return nil }
            return Double(parts.dropLast().joined() + "." + parts[parts.count - 1])
        }
        if marks.count > 1 { return grouped(parts[...]) ? Double(parts.joined()) : nil }
        let decimal: Character = format.numberLocale.decimalSeparator == "," ? "," : "."
        return grouped(parts[...]) && (last != decimal || parts[1] == "000") ? Double(parts.joined()) : Double(parts.joined(separator: "."))
    }
    /// The size that stands beside the field: = 10,125 MB, = 10,125 GB. Nothing while there is no size.
    var understood: String? { Self.size(limit).map { Self.shown($0) } }
    private static func shown(_ bytes: Int64) -> String {
        let (unit, name): (Int64, String) = bytes < 1_000_000 ? (1_000, "KB") : bytes < 1_000_000_000 ? (1_000_000, "MB") : (1_000_000_000, "GB")
        // Three decimals are enough to tell sizes apart. What they leave out is said.
        let thousandths = (Double(bytes) / Double(unit) * 1_000).rounded(), exact = Int64(thousandths) * (unit / 1_000) == bytes
        let steps: [Int64] = [1_000, 100, 10, 1], digits = steps.firstIndex { Int64(thousandths) % $0 == 0 } ?? 3
        return (exact ? "= " : "≈ ") + OrbitFormat.current.number(thousandths / 1_000, digits: digits) + " " + name
    }
    /// The bytes that a typed limit stands for.
    private static func size(_ text: String) -> Int64? {
        guard let value = megabytes(text.trimmingCharacters(in: .whitespacesAndNewlines), .current), (0.001...1_000_000).contains(value) else { return nil }
        return Int64((value * 1_000_000).rounded())
    }
}

/// What the first bytes of a file say about it, whatever its name is.
enum ShelfInside: Equatable, Sendable {
    /// These endings belong to what is inside.
    case known(Set<String>)
    case text, other, nothing
    /// Finder’s pointer to a file, a few hundred bytes that open nothing elsewhere.
    case alias

    /// The place of a mark, the mark and the endings it stands for.
    private static let marks: [(at: Int, bytes: [UInt8], endings: Set<String>)] = [
        (0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], ["png"]),
        (0, [0xFF, 0xD8, 0xFF], ["jpg", "jpeg"]),
        (0, Array("GIF8".utf8), ["gif"]),
        (0, [0x49, 0x49, 0x2A, 0x00], ["tif", "tiff"]), (0, [0x4D, 0x4D, 0x00, 0x2A], ["tif", "tiff"]),
        (8, Array("WEBP".utf8), ["webp"]), (8, Array("WAVE".utf8), ["wav"]),
        (4, Array("ftyphe".utf8), ["heic", "heif"]), (4, Array("ftypmif1".utf8), ["heic", "heif", "avif"]), (4, Array("ftypmsf1".utf8), ["heic", "heif", "avif"]),
        (4, Array("ftypavif".utf8), ["avif"]), (4, Array("ftypqt".utf8), ["mov"]), (4, Array("ftyp".utf8), ["mp4", "m4v", "m4a", "mov"]),
        (0, Array("ID3".utf8), ["mp3"]),
        (0, Array("{\\rtf".utf8), ["rtf", "doc"]),
        (0, [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1], ["doc", "xls", "ppt"]),
        (0, [0x50, 0x4B, 0x03, 0x04], archives), (0, [0x50, 0x4B, 0x05, 0x06], archives),
        (0, [0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C], ["7z"]), (0, Array("Rar!".utf8), ["rar"]), (0, [0x1F, 0x8B], ["gz", "tgz"])
    ]
    private static let archives: Set<String> = ["zip", "pages", "numbers", "key", "odt", "ods", "odp", "epub"]
    static let office = ["docx": "word/", "xlsx": "xl/", "pptx": "ppt/"]
    /// A file with one of these endings always begins with its mark.
    private static let marked: Set<String> = Set(office.keys).union(archives).union([
        "pdf", "png", "jpg", "jpeg", "gif", "tif", "tiff", "webp", "heic", "heif", "mp4", "rtf", "doc", "xls", "ppt", "7z", "rar", "gz"
    ])
    private static let written: Set<String> = [
        "txt", "md", "csv", "tsv", "json", "xml", "html", "htm", "css", "tex", "bib", "svg", "yml", "yaml", "sql", "ipynb",
        "py", "java", "c", "h", "cpp", "hpp", "cs", "js", "swift", "kt", "go", "rs", "rb", "php", "r", "m", "sh"
    ]

    init(_ head: [UInt8]) {
        func has(_ bytes: [UInt8], at place: Int) -> Bool { head.count >= place + bytes.count && head[place..<(place + bytes.count)].elementsEqual(bytes) }
        if head.isEmpty {
            self = .nothing
        } else if has(Array("book".utf8), at: 0), has(Array("mark".utf8), at: 8) {
            self = .alias
        } else if let mark = Data(head.prefix(1024)).range(of: Data("%PDF-".utf8)) {
            // Some programs write a few bytes before it. Then it can also be a text about such files.
            self = .known(mark.lowerBound == 0 ? ["pdf", "ai"] : Self.written.union(["pdf"]))
        } else if let mark = Self.marks.first(where: { has($0.bytes, at: $0.at) }) {
            self = .known(mark.endings)
        } else {
            let wide = has([0xFF, 0xFE], at: 0) || has([0xFE, 0xFF], at: 0)
            self = wide || !head.contains(0) ? .text : .other
        }
    }
    /// Only says no when the mark of the ending is known. Every other ending counts by its name.
    func fits(_ ending: String) -> Bool {
        switch self {
        case .known(let endings): return endings.contains(ending) || !Self.marked.contains(ending) && !Self.written.contains(ending)
        case .text: return !Self.marked.contains(ending)
        case .other: return !Self.marked.contains(ending) && !Self.written.contains(ending)
        case .nothing, .alias: return false
        }
    }
}

/// What the disk says about one file. It knows no rules, so new rules need no second look.
struct ShelfFacts: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case read, missing, folder
        /// Only its name lies on this Mac. Reading it would download it.
        case away
        /// Another file has taken the place of the one that was read.
        case replaced
        /// Nobody was at the card yet, so nothing has looked inside.
        case waiting
        /// The disk or the server it lies on does not answer.
        case unreachable
        case unreadable
    }
    struct Stamp: Equatable, Sendable {
        let number: UInt64, size: Int64, seconds: Int, parts: Int, status: Int, statusParts: Int
    }
    var state: State
    var ending: String
    var size: Int64?
    var inside = ShelfInside.other
    var stamp: Stamp?
    /// The number of the file that Orbit last tried to open. macOS has asked about it then, if it asks at all.
    var opened: UInt64?

    /// The disk gave no answer. What was known may not be true any more, only which file was opened.
    static func unanswered(_ path: String, known: ShelfFacts?, _ state: State) -> ShelfFacts {
        ShelfFacts(state: state, ending: ending(path), opened: known?.opened)
    }
    private static func ending(_ path: String) -> String { ShelfRules.ending(URL(fileURLWithPath: path, isDirectory: false).pathExtension) }
    /// The ways in which macOS says that the other side of a network has gone.
    static func isGone(_ reason: Int32) -> Bool {
        [ETIMEDOUT, EHOSTDOWN, EHOSTUNREACH, ENETDOWN, ENETUNREACH, ENOTCONN, ESTALE].contains(reason)
    }
    /// Looks at the size each time, but into a file only when it has changed.
    /// macOS may ask before a file opens that nobody has given to Orbit since it started,
    /// and a replaced file is such a one too. So these wait until the person is at the card.
    static func read(_ path: String, known: ShelfFacts? = nil, atHand: Bool = true) -> ShelfFacts {
        var facts = ShelfFacts(state: .unreadable, ending: ending(path))
        guard path.hasPrefix("/") else { return facts }
        // A disk that comes back still has the same file.
        facts.opened = known?.opened
        var info = stat()
        guard stat(path, &info) == 0 else {
            let reason = errno
            if reason == ENOENT || reason == ENOTDIR { facts.state = .missing }
            if isGone(reason) { facts.state = .unreachable }
            return facts
        }
        let form = info.st_mode & S_IFMT
        guard form != S_IFDIR else {
            facts.state = .folder
            return facts
        }
        facts.size = Int64(info.st_size)
        let stamp = Self.stamp(info)
        facts.stamp = stamp
        if Self.isAway(info) {
            facts.state = .away
            return facts
        }
        // Neither a pipe nor a device.
        guard form == S_IFREG else { return facts }
        // Nothing is inside, and nobody has to open it to know that.
        if info.st_size == 0 {
            facts.state = .read
            facts.inside = .nothing
            return facts
        }
        if !atHand, facts.opened != stamp.number {
            facts.state = facts.opened == nil ? .waiting : .replaced
            return facts
        }
        if let known, known.stamp == stamp, known.state == .read || known.state == .unreadable && !atHand { return known }
        facts.opened = stamp.number
        // Without O_NONBLOCK a file that has just become a pipe would never open.
        let file = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard file >= 0 else {
            if isGone(errno) { facts.state = .unreachable }
            return facts
        }
        let handle = FileHandle(fileDescriptor: file, closeOnDealloc: true)
        defer { try? handle.close() }
        // The size and the content have to come from the same file.
        guard fstat(file, &info) == 0, let inside = look(handle, size: Int64(info.st_size), ending: facts.ending) else { return facts }
        facts.size = Int64(info.st_size)
        facts.stamp = Self.stamp(info)
        facts.opened = facts.stamp?.number
        facts.inside = inside
        facts.state = .read
        return facts
    }
    private static func stamp(_ info: stat) -> Stamp {
        #if os(macOS)
        let content = info.st_mtimespec, status = info.st_ctimespec
        #else
        let content = info.st_mtim, status = info.st_ctim
        #endif
        return Stamp(number: UInt64(info.st_ino), size: Int64(info.st_size), seconds: Int(content.tv_sec), parts: Int(content.tv_nsec),
                     status: Int(status.tv_sec), statusParts: Int(status.tv_nsec))
    }
    private static func isAway(_ info: stat) -> Bool {
        #if os(macOS)
        // SF_DATALESS, set by iCloud and by the other services that keep files elsewhere.
        return info.st_flags & 0x4000_0000 != 0
        #else
        return false
        #endif
    }

    // MARK: Content

    /// Nothing when the content cannot be read or judged. Reads a few thousand bytes, also of a huge file.
    private static func look(_ handle: FileHandle, size: Int64, ending: String) -> ShelfInside? {
        guard size > 0 else { return .nothing }
        guard let head = try? handle.read(upToCount: 4096), !head.isEmpty else { return nil }
        let inside = ShelfInside([UInt8](head))
        guard case .known(let endings) = inside else { return inside }
        if endings.contains("zip") { return pack(handle, size: size, ending: ending) }
        // A Word file with a password is packed like an old one. Nobody can tell them apart from here.
        return endings.contains("xls") && ShelfInside.office[ending] != nil ? nil : inside
    }
    /// The list at the end of an archive. Without it the archive was cut off and opens nowhere.
    private static func pack(_ handle: FileHandle, size: Int64, ending: String) -> ShelfInside? {
        func number(_ bytes: [UInt8], _ place: Int, _ length: Int) -> Int { (0..<length).reduce(0) { $0 | Int(bytes[place + $1]) << (8 * $1) } }
        func bytes(at place: Int64, _ length: Int) -> [UInt8]? {
            guard place >= 0, (try? handle.seek(toOffset: UInt64(place))) != nil, let data = try? handle.read(upToCount: length), data.count == length else { return nil }
            return [UInt8](data)
        }
        // The list ends with 22 bytes and a comment of at most 65535.
        let tail = Int(min(size, 65_557))
        guard tail >= 22, let end = bytes(at: size - Int64(tail), tail),
              let last = (0...(tail - 22)).reversed().first(where: { end[$0..<($0 + 4)].elementsEqual([0x50, 0x4B, 0x05, 0x06]) }) else { return nil }
        let count = number(end, last + 10, 2), length = number(end, last + 12, 4)
        if count == 0, length == 0 { return .nothing }
        guard ShelfInside.office[ending] != nil else { return ShelfInside([0x50, 0x4B, 0x03, 0x04]) }
        guard length <= 8 * 1024 * 1024, let list = bytes(at: size - Int64(tail - last) - Int64(length), length) else { return nil }
        var place = 0
        while place + 46 <= list.count, list[place..<(place + 4)].elementsEqual([0x50, 0x4B, 0x01, 0x02]) {
            let name = place + 46, next = name + number(list, place + 28, 2)
            guard next <= list.count else { return nil }
            let text = String(decoding: list[name..<next], as: UTF8.self).lowercased()
            if let kind = ShelfInside.office.first(where: { text.hasPrefix($0.value) }) { return .known([kind.key, "zip"]) }
            place = next + number(list, place + 30, 2) + number(list, place + 32, 2)
        }
        return ShelfInside([0x50, 0x4B, 0x03, 0x04])
    }
}

/// One thing that stands against a file, or the reason why it was not checked.
enum ShelfNote: Equatable, Sendable {
    case missing, empty, alias
    case format(String), content(String), size(Int64)
    case unread, away, folder, replaced, waiting, unreachable

    /// The others only say that nobody knows. Such a file has not passed either.
    var isProblem: Bool {
        switch self {
        case .missing, .empty, .alias, .format, .content, .size: return true
        case .unread, .away, .folder, .replaced, .waiting, .unreachable: return false
        }
    }
}

extension ShelfRules {
    /// What speaks against a file, the most important first. Empty means that it passed.
    func notes(_ facts: ShelfFacts) -> [ShelfNote] {
        guard facts.state != .missing else { return [.missing] }
        var notes = [ShelfNote]()
        let read = facts.state == .read
        if facts.size == 0 || read && facts.inside == .nothing { notes.append(.empty) }
        if read, facts.inside == .alias { notes.append(.alias) }
        if !formats.isEmpty {
            if !accepts(facts.ending) {
                notes.append(.format(facts.ending))
            } else if read, notes.isEmpty, !facts.inside.fits(facts.ending) {
                notes.append(.content(facts.ending))
            }
        }
        if let limit, let size = facts.size, size > limit { notes.append(.size(size)) }
        switch facts.state {
        case .read, .missing: break
        case .unreadable: notes.append(.unread)
        case .away: notes.append(.away)
        case .folder: notes.append(.folder)
        case .replaced: notes.append(.replaced)
        case .waiting: notes.append(.waiting)
        case .unreachable: notes.append(.unreachable)
        }
        return notes
    }
}

/// One sentence about the whole shelf. Nothing while a file has not been looked at yet.
struct ShelfVerdict: Equatable {
    enum Tone { case good, bad, open }
    let total: Int
    /// Files with a problem, and files that could not be checked and show no problem.
    let wrong: Int, open: Int
    /// The open files whose disk does not answer.
    let unreachable: Int
    /// All other open files only wait for a new look.
    let replaced: Bool
    /// All other open files wait to be looked at, some of them for the first time.
    let waits: Bool
    /// Below zero when files are missing, above when there are too many.
    let difference: Int

    init?(_ rules: ShelfRules, _ files: [ShelfFacts?]) {
        let known = files.compactMap { $0 }
        guard !files.isEmpty, known.count == files.count else { return nil }
        let notes = known.map(rules.notes), waiting = notes.filter { !$0.isEmpty && !$0.contains(where: \.isProblem) }
        total = files.count
        wrong = notes.filter { $0.contains(where: \.isProblem) }.count
        open = waiting.count
        let others = waiting.filter { $0 != [.unreachable] }
        unreachable = waiting.count - others.count
        replaced = others.allSatisfy { $0 == [.replaced] }
        waits = others.allSatisfy { $0 == [.replaced] || $0 == [.waiting] }
        difference = rules.count.map { files.count - $0 } ?? 0
    }
    var tone: Tone { wrong > 0 || difference != 0 ? .bad : open > 0 ? .open : .good }
    /// The most important first. The title says the first one, the line below it the others.
    private var remarks: [String] {
        var list = [String]()
        if wrong > 0 {
            if total == 1 {
                list.append(orbitText("Dosya sorunlu", "The file has a problem"))
            } else if wrong == total {
                list.append(orbitText("Tüm dosyalar sorunlu", "All files have problems"))
            } else {
                list.append(orbitText("\(total) dosyadan \(wrong)’\(Self.ending(wrong)) sorunlu", "\(wrong) of \(total) \(wrong == 1 ? "has a problem" : "have problems")"))
            }
        }
        let gap = abs(difference), files = gap == 1 ? "1 file" : "\(gap) files"
        if difference < 0 { list.append(orbitText("\(gap) dosya eksik", files + " missing")) }
        if difference > 0 { list.append(orbitText("\(gap) dosya fazla", files + " too many")) }
        if unreachable > 0 {
            list.append(orbitText("\(unreachable) dosyaya ulaşılamıyor", (unreachable == 1 ? "1 file" : "\(unreachable) files") + " can’t be reached"))
        }
        let rest = open - unreachable
        if rest > 0 {
            let files = rest == 1 ? "1 file" : "\(rest) files"
            list.append(replaced ? orbitText("\(rest) dosya değişti", files + " changed")
                        : waits ? orbitText("\(rest) dosya kontrol bekliyor", files + " waiting for a check")
                        : orbitText("\(rest) dosya kontrol edilemedi", files + " not checked"))
        }
        return list
    }
    var title: String {
        remarks.first ?? (total == 1 ? orbitText("Dosya uygun", "The file passes") : orbitText("\(total) dosya uygun", "All \(total) files pass"))
    }
    var detail: String? { remarks.count > 1 ? remarks.dropFirst().joined(separator: " · ") : nil }

    /// 1’i, 2’si, 3’ü. A Turkish ending follows the number that is spoken last.
    static func ending(_ number: Int) -> String {
        let ones = ["", "i", "si", "ü", "ü", "i", "sı", "si", "i", "u"], tens = ["", "u", "si", "u", "ı", "si", "ı", "i", "i", "ı"]
        if number % 10 > 0 { return ones[number % 10] }
        if number / 10 % 10 > 0 { return tens[number / 10 % 10] }
        return number % 1000 > 0 ? "ü" : "i"
    }
}

// MARK: Words

extension ShelfRules {
    /// PDF · 3 dosya · en fazla 10 MB
    var summary: String { line(formats.count > 3 ? 2 : 3) }
    var fullSummary: String { line(formats.count) }
    private func line(_ most: Int) -> String {
        var parts = [String]()
        if !formats.isEmpty {
            let more = formats.count - most
            parts.append(formats.prefix(most).map { $0.uppercased() }.joined(separator: ", ") + (more > 0 ? " +\(more)" : ""))
        }
        if let count { parts.append(orbitText("\(count) dosya", count == 1 ? "1 file" : "\(count) files")) }
        if let limit { parts.append(orbitText("en fazla ", "up to ") + Self.megabytes(limit) + " MB") }
        return parts.joined(separator: " · ")
    }
    /// Stands under the icon, so it has to fit into a dozen letters.
    func short(_ note: ShelfNote) -> String {
        switch note {
        case .missing: return orbitText("Bulunamadı", "Not found")
        case .empty: return orbitText("Boş dosya", "Empty file")
        case .alias: return orbitText("Kısayol", "Alias")
        case .format:
            guard formats.count == 1 else { return orbitText("Biçimi farklı", "Wrong format") }
            return orbitText("\(formats[0].uppercased()) değil", "Not \(formats[0].uppercased())")
        case .content(let ending):
            guard ending.count < 5 else { return orbitText("İçi farklı", "Other content") }
            return orbitText("İçi \(ending.uppercased()) değil", "Not \(ending.uppercased()) inside")
        case .size(let size): return WorkFileIndex.size(size) + orbitText(", büyük", ", too big")
        case .unread: return orbitText("Okunamadı", "Can’t read")
        case .away: return orbitText("İndirilmemiş", "Not downloaded")
        case .folder: return orbitText("Klasör", "Folder")
        case .replaced: return orbitText("Değişti", "Changed")
        case .waiting: return orbitText("Bekliyor", "Waiting")
        case .unreachable: return orbitText("Ulaşılamıyor", "Out of reach")
        }
    }
    /// For the pointer and for VoiceOver.
    func full(_ note: ShelfNote) -> String {
        switch note {
        case .missing, .empty: return short(note)
        case .alias: return orbitText("Kısayol, dosyanın kendisi değil", "An alias, not the file itself")
        case .format(let ending):
            let wanted = formats.map { $0.uppercased() }.joined(separator: ", ")
            guard !ending.isEmpty else { return orbitText("Uzantısı yok, beklenen ", "No ending, expected ") + wanted }
            return orbitText("Biçimi \(ending.uppercased()), beklenen ", "Format \(ending.uppercased()), expected ") + wanted
        case .content(let ending):
            return orbitText("Adı \(ending.uppercased()), içi başka bir biçim", "Named \(ending.uppercased()), but it holds another format")
        case .size(let size):
            guard let limit else { return WorkFileIndex.size(size) }
            func line(_ size: String, _ limit: String) -> String { size + orbitText(", sınır ", ", limit ") + limit }
            guard WorkFileIndex.size(size) == WorkFileIndex.size(limit) else { return line(WorkFileIndex.size(size), Self.megabytes(limit) + " MB") }
            // A little over the limit still rounds to it. Then only the bytes tell them apart.
            func bytes(_ size: Int64) -> String { OrbitFormat.current.number(Double(size), grouping: true) + orbitText(" bayt", " bytes") }
            return line(bytes(size), bytes(limit))
        case .unread: return orbitText("Okunamadı, kontrol edilemedi", "Couldn’t be read, not checked")
        case .away: return orbitText("Bu Mac’e indirilmemiş, kontrol edilemedi", "Not downloaded to this Mac, not checked")
        case .folder: return orbitText("Klasör, kontrol edilemedi", "A folder, not checked")
        case .replaced: return orbitText("Kontrolden sonra değişti", "Changed since the check")
        case .waiting: return orbitText("Kontrol bekliyor", "Waiting for a check")
        case .unreachable: return orbitText("Dosyanın diski yanıt vermiyor, kontrol edilemedi", "The disk of the file doesn’t answer, not checked")
        }
    }
}
