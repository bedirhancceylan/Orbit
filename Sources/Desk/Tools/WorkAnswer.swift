import Foundation

/// The nine questions. The raw value is the exact command. There is no shell and
/// no free argument, so nothing else can run.
enum WorkLocalCommand: String, CaseIterable {
    case date = "date", uptime = "uptime", system = "sw_vers", arch = "uname -m", disk = "df -h /"
    case vm = "vm_stat", cpu = "sysctl hw.ncpu", power = "pmset -g batt", calendar = "cal"

    var executable: String {
        switch self {
        case .date: return "/bin/date"
        case .uptime: return "/usr/bin/uptime"
        case .system: return "/usr/bin/sw_vers"
        case .arch: return "/usr/bin/uname"
        case .disk: return "/bin/df"
        case .vm: return "/usr/bin/vm_stat"
        case .cpu: return "/usr/sbin/sysctl"
        case .power: return "/usr/bin/pmset"
        case .calendar: return "/usr/bin/cal"
        }
    }
    /// What it answers, in plain words.
    var name: String {
        switch self {
        case .date: return orbitText("Tarih ve saat", "Date and time")
        case .uptime: return orbitText("Açık kalma süresi", "Uptime")
        case .system: return orbitText("macOS sürümü", "macOS version")
        case .arch: return orbitText("İşlemci türü", "Processor type")
        case .disk: return orbitText("Disk alanı", "Disk space")
        case .vm: return orbitText("Bellek durumu", "Memory")
        case .cpu: return orbitText("Çekirdek sayısı", "Core count")
        case .power: return orbitText("Pil durumu", "Battery")
        case .calendar: return orbitText("Takvim", "Calendar")
        }
    }
    var symbol: String {
        switch self {
        case .date: return "clock"
        case .uptime: return "power"
        case .system: return "macwindow"
        case .arch: return "cpu"
        case .disk: return "internaldrive"
        case .vm: return "memorychip"
        case .cpu: return "square.grid.2x2"
        case .power: return "battery.75percent"
        case .calendar: return "calendar"
        }
    }
}

/// The output of a command as one value, a caption and a few facts. A reader knows
/// only what its command really prints. It returns nil for everything else, and
/// the card then shows the output itself. A wrong guess is never shown.
struct WorkAnswer: Equatable {
    struct Row: Equatable {
        let label: String
        let value: String
        var unit = ""
    }
    /// Empty if no single value comes first. The rows are large then.
    var value = ""
    var unit = ""
    var caption = ""
    var rows: [Row] = []

    static func read(_ command: WorkLocalCommand, _ output: String) -> Self? {
        // No answer is longer than a page. A long text is read by the person.
        guard output.utf8.count <= 16_384 else { return nil }
        switch command {
        case .date: return date(output)
        case .uptime: return uptime(output)
        case .system: return system(output)
        case .arch: return arch(output)
        case .disk: return disk(output)
        case .vm: return memory(output)
        case .cpu: return cores(output)
        case .power: return power(output)
        case .calendar: return nil
        }
    }

    // MARK: One reader for each command

    /// Thu Dec 31 19:11:29 +03 2026
    private static func date(_ output: String) -> Self? {
        let part = words(output)
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        guard part.count == 6, let month = months.firstIndex(of: part[1]), let day = Int(part[2]), let year = Int(part[5]) else { return nil }
        let clock = part[3].split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        guard clock.count == 3, let hour = clock[0], let minute = clock[1], let second = clock[2],
              (0..<24).contains(hour), (0..<60).contains(minute), (0..<60).contains(second) else { return nil }
        // The command has turned the moment into local time. Any fixed zone shows it unchanged.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let wanted = DateComponents(year: year, month: month + 1, day: day, hour: hour, minute: minute, second: second)
        // The 31st of a short month would silently become the first of the next one.
        guard let moment = calendar.date(from: wanted), calendar.component(.day, from: moment) == day else { return nil }
        let format = OrbitFormat.current
        return Self(value: format.time(moment, zone: .gmt, seconds: true), caption: format.date(moment, zone: .gmt, template: "EEEE d MMMM y"))
    }

    /// 19:11  up 3 days,  4:12, 2 users, load averages: 1.52 1.47 1.55
    private static func uptime(_ output: String) -> Self? {
        guard let start = output.range(of: " up ") else { return nil }
        var fields = output[start.upperBound...].split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }[...]
        var days = 0, seconds = 0, known = false
        while let field = fields.first, !field.hasSuffix("user"), !field.hasSuffix("users") {
            let part = words(field), clock = field.split(separator: ":", omittingEmptySubsequences: false)
            if part.count == 2, let count = Int(part[0]), count >= 0 {
                switch part[1] {
                case "day", "days": days = count
                case "hr", "hrs": seconds += count * 3600
                case "min", "mins": seconds += count * 60
                case "sec", "secs": seconds += count
                default: return nil
                }
            } else if clock.count == 2, let hours = Int(clock[0]), let minutes = Int(clock[1]), (0..<24).contains(hours), (0..<60).contains(minutes) {
                seconds += hours * 3600 + minutes * 60
            } else {
                return nil
            }
            known = true
            fields.removeFirst()
        }
        guard known, fields.count >= 2 else { return nil }
        let loads = fields.dropFirst().joined(separator: " ")
        guard loads.hasPrefix("load averages:") else { return nil }
        let load = words(String(loads.dropFirst(14))).map { Double($0) }
        guard load.count == 3, load.allSatisfy({ $0.map { $0.isFinite && $0 >= 0 } == true }) else { return nil }
        let format = OrbitFormat.current
        let shown = load.map { format.number($0 ?? 0, digits: 2) }.joined(separator: " · ")
        return Self(value: span(days: days, seconds: seconds), caption: orbitText("son açılıştan beri", "since the last start"),
                    rows: [Row(label: orbitText("Yük, 1 · 5 · 15 dk", "Load, 1 · 5 · 15 min"), value: shown)])
    }

    /// ProductName:  macOS, ProductVersion:  15.2, BuildVersion:  24C101
    private static func system(_ output: String) -> Self? {
        let fields = pairs(output)
        guard let name = fields["ProductName"], let version = fields["ProductVersion"], let build = fields["BuildVersion"],
              version.first?.isNumber == true else { return nil }
        // Rapid updates carry a letter of their own, for example 13.4.1 (a).
        let extra = fields["ProductVersionExtra"].map { " " + $0 } ?? ""
        return Self(value: name + " " + version + extra, rows: [Row(label: orbitText("Yapı", "Build"), value: build)])
    }

    /// arm64 or x86_64
    private static func arch(_ output: String) -> Self? {
        let name = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let plain = ["arm64": "Apple silicon", "x86_64": "Intel"][name] else { return nil }
        return Self(value: plain, rows: [Row(label: orbitText("Mimari", "Architecture"), value: name)])
    }

    /// Filesystem  Size  Used  Avail Capacity iused ifree %iused  Mounted on
    private static func disk(_ output: String) -> Self? {
        let lines = output.split(whereSeparator: \.isNewline).map { words(String($0)) }
        guard lines.count == 2, lines[0].suffix(2) == ["Mounted", "on"], lines[1].last == "/",
              let size = lines[0].firstIndex(of: "Size"), let free = lines[0].firstIndex(of: "Avail") else { return nil }
        // A name can contain spaces. Counted from the right every column is certain.
        // "Mounted on" are two words of the heading above one word of the row.
        let extra = lines[1].count - (lines[0].count - 1)
        guard extra >= 0, let total = amount(lines[1][size + extra]), let rest = amount(lines[1][free + extra]) else { return nil }
        // The used share is left out on purpose. On APFS it covers one volume of the
        // disk only and would look like far too little.
        let name = lines[1][0...extra].joined(separator: " ").replacingOccurrences(of: "/dev/", with: "")
        return Self(value: rest.number, unit: rest.unit, caption: orbitText("boş alan, başlangıç diski", "free on the startup disk"),
                    rows: [Row(label: orbitText("Toplam", "Total"), value: total.number, unit: total.unit), Row(label: "Disk", value: name)])
    }

    /// Mach Virtual Memory Statistics: (page size of 16384 bytes), then Pages free:  5231.
    private static func memory(_ output: String) -> Self? {
        guard let start = output.range(of: "(page size of "), let end = output.range(of: " bytes)", range: start.upperBound..<output.endIndex),
              let page = Int(output[start.upperBound..<end.lowerBound]), page > 0, page <= 1 << 20 else { return nil }
        let fields = pairs(output)
        let wanted = [(orbitText("Etkin", "Active"), "Pages active"), (orbitText("Sabit", "Wired"), "Pages wired down"),
                      (orbitText("Sıkıştırılmış", "Compressed"), "Pages occupied by compressor"), (orbitText("Boş", "Free"), "Pages free")]
        var rows: [Row] = []
        for (label, key) in wanted {
            guard let text = fields[key], text.hasSuffix("."), let count = Int(text.dropLast()), count >= 0, count < 1 << 40 else { return nil }
            let amount = size(Double(count) * Double(page))
            rows.append(Row(label: label, value: amount.number, unit: amount.unit))
        }
        return Self(rows: rows)
    }

    /// hw.ncpu: 10
    private static func cores(_ output: String) -> Self? {
        guard let text = pairs(output)["hw.ncpu"], let count = Int(text), (1...1024).contains(count) else { return nil }
        #if arch(x86_64)
        // An Intel core counts twice here, once for each of its threads.
        let caption = orbitText("mantıksal işlemci çekirdeği", count == 1 ? "logical processor core" : "logical processor cores")
        #else
        let caption = orbitText("işlemci çekirdeği", count == 1 ? "processor core" : "processor cores")
        #endif
        return Self(value: String(count), caption: caption)
    }

    /// Now drawing from 'AC Power', then -InternalBattery-0 (id=…)  87%; charging; 0:18 remaining present: true
    private static func power(_ output: String) -> Self? {
        let lines = output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let source = lines.first, source.hasPrefix("Now drawing from '") else { return nil }
        guard let line = lines.dropFirst().first(where: { $0.hasPrefix("-InternalBattery") }) else {
            // A desktop Mac names its source and nothing else.
            guard lines.count == 1, source.hasSuffix("'AC Power'") else { return nil }
            return Self(value: orbitText("Pil yok", "No battery"), caption: orbitText("Prize bağlı", "Plugged in"))
        }
        guard let start = line.firstIndex(of: ")") else { return nil }
        let fields = line[line.index(after: start)...].split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
        guard fields.count >= 3, fields[0].hasSuffix("%"), let level = Int(fields[0].dropLast()), (0...100).contains(level) else { return nil }
        let caption: String
        switch fields[1] {
        case "charging", "finishing charge": caption = orbitText("Şarj oluyor", "Charging")
        case "discharging": caption = orbitText("Pilden çalışıyor", "On battery")
        case "charged": caption = orbitText("Dolu", "Full")
        case "AC attached" where fields[2].hasPrefix("not charging"): caption = orbitText("Prize bağlı, şarj olmuyor", "Plugged in, not charging")
        default: return nil
        }
        let format = OrbitFormat.current
        var answer = Self(value: format.percent(Double(level)), caption: caption)
        // Without an estimate the command says so in words. The row is left out then.
        let left = words(fields[2])
        if left.count > 1, left[1] == "remaining" {
            let clock = left[0].split(separator: ":").map { Int($0) }
            guard clock.count == 2, let hours = clock[0], let minutes = clock[1], hours >= 0, (0..<60).contains(minutes) else { return nil }
            if hours * 60 + minutes > 0 {
                answer.rows = [Row(label: orbitText("Kalan süre", "Time left"), value: format.duration(minutes: hours * 60 + minutes))]
            }
        }
        return answer
    }

    // MARK: Small pieces

    private static func words(_ text: String) -> [String] { text.split(whereSeparator: \.isWhitespace).map(String.init) }

    /// Lines of the form name: value.
    private static func pairs(_ text: String) -> [String: String] {
        var found: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            guard let colon = line.firstIndex(of: ":") else { continue }
            found[line[..<colon].trimmingCharacters(in: .whitespaces)] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        return found
    }

    private static func span(days: Int, seconds: Int) -> String {
        let hours = seconds / 3600, minutes = seconds / 60
        guard days > 0 else { return minutes > 0 ? OrbitFormat.current.duration(minutes: minutes) : orbitText("\(seconds) sn", "\(seconds) s") }
        let head = orbitText("\(days) gün", days == 1 ? "1 day" : "\(days) days")
        if hours > 0 { return head + orbitText(" \(hours) sa", " \(hours) h") }
        return minutes > 0 ? head + " " + OrbitFormat.current.minutes(minutes) : head
    }

    /// 460Gi, 1.8Ti or 0B in the units of the interface.
    private static func amount(_ text: String) -> (number: String, unit: String)? {
        let digits = text.prefix { $0.isNumber || $0 == "." }, suffix = String(text.dropFirst(digits.count))
        guard let value = Double(digits), value >= 0,
              let unit = ["B": "B", "Bi": "B", "Ki": "KiB", "Mi": "MiB", "Gi": "GiB", "Ti": "TiB", "Pi": "PiB"][suffix] else { return nil }
        return (OrbitFormat.current.number(value, digits: digits.contains(".") ? 1 : 0), unit)
    }

    private static func size(_ bytes: Double) -> (number: String, unit: String) {
        let gibi = bytes / 1_073_741_824
        if gibi >= 1 { return (OrbitFormat.current.number(gibi, digits: 1), "GiB") }
        return (OrbitFormat.current.number(bytes / 1_048_576), "MiB")
    }
}

/// The exact output, as large as the room of the card allows. A calendar fills the
/// card, a wide table stays readable and scrolls.
struct WorkOutputPage: Equatable {
    static let room = CGSize(width: 288, height: 208)
    static let sizes = 12...20
    /// Without tabs and without spaces at the end of a line, so that columns stand
    /// exactly as in a terminal.
    let text: String
    let points: CGFloat
    /// False if even the smallest text needs more room.
    let fits: Bool

    init(_ output: String) {
        let lines = output.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { Self.plain($0) }
        text = lines.joined(separator: "\n")
        (points, fits) = Self.fit(columns: lines.map(\.count).max() ?? 0, lines: lines.count)
    }
    /// A letter of the system’s fixed width font is 0.602 of its size wide, a line 1.2 high.
    static func fit(columns: Int, lines: Int) -> (points: CGFloat, fits: Bool) {
        for size in sizes.reversed() {
            let points = CGFloat(size)
            if CGFloat(columns) * points * 0.602 <= room.width, CGFloat(lines) * points * 1.2 <= room.height { return (points, true) }
        }
        return (CGFloat(sizes.lowerBound), false)
    }
    private static func plain(_ line: Substring) -> String {
        var result = ""
        var column = 0
        for letter in line {
            if letter == "\t" {
                let step = 8 - column % 8
                result += String(repeating: " ", count: step)
                column += step
            } else {
                result.append(letter)
                column += 1
            }
        }
        while result.last == " " { result.removeLast() }
        return result
    }
}
