import Foundation

/// How money is written on a card. The decimal sign and the groups follow the
/// chosen language, a minus is a real minus, and what is not zero never looks
/// like zero.
enum MoneyText {
    /// Three ways to write one value. A card takes the first one that fits, so
    /// a long value loses its decimals before it loses its size.
    struct Steps: Equatable {
        let full: String
        let whole: String
        /// 48,2 Mn | 48.2M
        let short: String

        func map(_ change: (String) -> String) -> Steps { .init(full: change(full), whole: change(whole), short: change(short)) }
    }

    /// A quote. A small one keeps at least four digits that say something.
    static func price(_ value: Double, _ format: OrbitFormat = .current) -> String {
        let size = abs(value)
        if size >= 100 || size == 0 { return text(value, 2...2, format) }
        if size >= 1 { return text(value, 2...4, format) }
        if size >= 0.0001 { return text(value, 2...7, format) }
        return text(value, significant: 4, format)
    }
    /// One currency in another: four decimals below 100 and two from there on.
    static func rate(_ value: Double, _ format: OrbitFormat = .current) -> String {
        let size = abs(value)
        if size >= 100 { return text(value, 2...2, format) }
        if size >= 0.01 || size == 0 { return text(value, 4...4, format) }
        return text(value, significant: 4, format)
    }
    /// The answer of the converter.
    static func result(_ value: Double, _ format: OrbitFormat = .current) -> String {
        let size = abs(value)
        if size >= 1 || size == 0 { return text(value, 2...2, format) }
        if size >= 0.001 { return text(value, 2...5, format) }
        return text(value, significant: 3, format)
    }
    /// For the help and for VoiceOver.
    static func exact(_ value: Double, _ format: OrbitFormat = .current) -> String {
        abs(value) < 0.0001 && value != 0 ? text(value, significant: 8, format) : text(value, 2...8, format)
    }
    static func steps(_ value: Double, _ full: String, _ format: OrbitFormat = .current) -> Steps {
        guard abs(value) >= 1000 else { return Steps(full: full, whole: full, short: full) }
        return Steps(full: full, whole: text(value, 0...0, format), short: compact(value, 0...1, format))
    }

    /// Typed and added amounts are exact. A whole one has no decimals.
    static func amount(_ value: Decimal, _ format: OrbitFormat = .current) -> String {
        signed(value < 0, abs(value).formatted(.number.locale(format.numberLocale).grouping(.automatic).precision(.fractionLength(rounded(value) == value ? 0...0 : 2...8))))
    }
    static func steps(_ value: Decimal, _ format: OrbitFormat = .current) -> Steps {
        let full = amount(value, format)
        guard abs(value) >= 1000 else { return Steps(full: full, whole: full, short: full) }
        return Steps(full: full, whole: amount(rounded(value), format), short: compact(NSDecimalNumber(decimal: value).doubleValue, 0...1, format))
    }
    /// The same amount while it is edited, without groups that would be in the way.
    static func plain(_ value: Decimal, _ format: OrbitFormat = .current) -> String {
        signed(value < 0, abs(value).formatted(.number.locale(format.numberLocale).grouping(.never).precision(.fractionLength(0...8))))
    }
    static func typed(_ input: String, _ format: OrbitFormat = .current) -> Decimal? {
        // 2, on the way to 2,5 still means two.
        let sign = format.numberLocale.decimalSeparator ?? ".", ends = input.count > sign.count && input.hasSuffix(sign)
        return try? WorkMath.number(ends ? String(input.dropLast(sign.count)) : input, format: format)
    }
    /// Ten digits stay on the card at the smallest size of a main value.
    static func isTooLong(_ input: String) -> Bool { input.count > 15 || input.filter(\.isNumber).count > 10 }

    /// The way to a number while its card arrives. Every digit counts in its own place, so the text keeps its width and
    /// nothing beside it moves.
    static func counted(_ text: String, _ share: Double) -> String {
        guard share < 1 else { return text }
        return String(text.map { sign -> Character in
            guard sign.isASCII, let digit = sign.wholeNumberValue else { return sign }
            return Character(String(Int(Double(digit) * max(0, share))))
        })
    }

    /// BTC-USD is priced in USD.
    static func unit(_ pair: String) -> String? {
        let parts = pair.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count > 1, let unit = parts.last, !unit.isEmpty else { return nil }
        return String(unit)
    }
    /// The percent as it is shown, so that the sign, the arrow and the digits agree.
    static func shown(_ percent: Double) -> Double { (percent * 100).rounded() / 100 }
    static func change(_ percent: Double, _ format: OrbitFormat = .current) -> String {
        let value = shown(percent)
        return (value > 0 ? "+" : value < 0 ? "−" : "") + format.percent(abs(value), digits: 2)
    }
    /// The change in words, with what it is measured against.
    static func spoken(_ percent: Double, day: Bool, _ format: OrbitFormat = .current) -> String {
        let value = shown(percent), figure = abs(value).formatted(.number.locale(format.numberLocale).precision(.fractionLength(0...2)))
        if format.english {
            let reference = day ? "in 24 hours" : "since the previous close"
            return value == 0 ? "unchanged " + reference : (value > 0 ? "up " : "down ") + figure + " percent " + reference
        }
        let reference = day ? "son 24 saatte" : "önceki kapanışa göre"
        return value == 0 ? reference + " değişmedi" : reference + " yüzde " + figure + (value > 0 ? " artış" : " düşüş")
    }

    /// The labels of one axis share their decimals. They get more of them while
    /// two different heights would read the same.
    static func axis(_ values: [Double], _ format: OrbitFormat = .current) -> [String] {
        let top = values.map(abs).max() ?? 0, large = top >= 10_000_000
        var digits = large ? 1 : top >= 100_000 ? 0 : 2
        if top > 0, top < 1 { digits = min(10, Int((-log10(top)).rounded(.down)) + 4) }
        func written() -> [String] { values.map { large ? compact($0, digits...digits, format) : text($0, digits...digits, format) } }
        let different = Set(values).count, most = digits + 3
        var labels = written()
        while Set(labels).count < different, digits < most {
            digits += 1
            labels = written()
        }
        return labels
    }

    /// 18 Ara, with the year only when it is another one.
    static func day(_ date: Date, zone: TimeZone = .gmt, now: Date = .now, _ format: OrbitFormat = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let same = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        return format.date(date, zone: zone, template: same ? "d MMM" : "d MMM y")
    }
    /// 18 Ara 16:00 | Dec 18, 4:00 PM. A time of another zone carries its name.
    static func moment(_ date: Date, zone: TimeZone = .autoupdatingCurrent, now: Date = .now, _ format: OrbitFormat = .current) -> String {
        let text = day(date, zone: zone, now: now, format) + (format.english ? ", " : " ") + format.time(date, zone: zone)
        let here = zone.secondsFromGMT(for: date) == TimeZone.autoupdatingCurrent.secondsFromGMT(for: date)
        return here ? text : text + " " + zoneName(zone, date)
    }
    /// The whole moment, for the help.
    static func exact(_ date: Date, zone: TimeZone, _ format: OrbitFormat = .current) -> String {
        format.date(date, zone: zone, template: "d MMMM y") + ", " + format.time(date, zone: zone) + " " + zoneName(zone, date)
    }
    static func zoneName(_ zone: TimeZone, _ date: Date) -> String { zone.abbreviation(for: date) ?? zone.identifier }

    static func compact(_ value: Double, _ digits: ClosedRange<Int> = 0...1, _ format: OrbitFormat = .current) -> String {
        signed(value < 0, abs(value).formatted(.number.locale(format.numberLocale).notation(.compactName).precision(.fractionLength(digits))))
    }
    static func whole(_ value: Double, _ format: OrbitFormat = .current) -> String { text(value, 0...0, format) }

    private static func signed(_ negative: Bool, _ text: String) -> String { negative ? "−" + text : text }
    private static func text(_ value: Double, _ digits: ClosedRange<Int>, _ format: OrbitFormat) -> String {
        guard value.isFinite else { return "—" }
        return signed(value < 0, abs(value).formatted(.number.locale(format.numberLocale).grouping(.automatic).precision(.fractionLength(digits))))
    }
    private static func text(_ value: Double, significant digits: Int, _ format: OrbitFormat) -> String {
        guard value.isFinite else { return "—" }
        return signed(value < 0, abs(value).formatted(.number.locale(format.numberLocale).precision(.significantDigits(1...digits))))
    }
    private static func rounded(_ value: Decimal) -> Decimal {
        var input = value, output = Decimal()
        NSDecimalRound(&output, &input, 0, .plain)
        return output
    }
}

/// The two currencies of the converter. Both choices stay with the card.
struct MoneyPair: Equatable {
    var from: String
    var to: String

    /// `query` has always been the base currency. A stored code that the source
    /// does not list is shown as EUR and stays stored.
    init(_ options: [String: String], codes: [String]) {
        func known(_ key: String) -> String? {
            guard let code = options[key]?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), codes.contains(code) else { return nil }
            return code
        }
        let source = known("query") ?? (codes.contains("EUR") ? "EUR" : codes.first ?? "")
        let target = known("queryTo").flatMap { $0 == source ? nil : $0 }
        from = source
        to = target ?? ["TRY", "USD", "EUR"].first { $0 != source && codes.contains($0) } ?? codes.first { $0 != source } ?? source
    }

    /// The code of the other side turns the pair around instead of standing twice.
    static func choose(from code: String, _ options: [String: String], codes: [String]) -> [String: String] {
        let pair = MoneyPair(options, codes: codes)
        guard code != pair.to else { return turn(options, codes: codes) }
        return options.merging(["query": code]) { _, new in new }
    }
    static func choose(to code: String, _ options: [String: String], codes: [String]) -> [String: String] {
        let pair = MoneyPair(options, codes: codes)
        guard code != pair.from else { return turn(options, codes: codes) }
        return options.merging(["queryTo": code]) { _, new in new }
    }
    static func turn(_ options: [String: String], codes: [String]) -> [String: String] {
        let pair = MoneyPair(options, codes: codes)
        return options.merging(["query": pair.to, "queryTo": pair.from]) { _, new in new }
    }

    /// How far a currency still is from its own line while the pair turns: 1 on the line of the other one, 0 at home. A
    /// second turn in the middle of the first goes on from the same place, because the other currency is always opposite.
    static func shift(_ turn: Double, _ goal: Double) -> Double { (1 - cos((turn - goal) * .pi)) / 2 }
    /// From 0 in one plane to 1 in front of the other currency.
    static func depth(_ turn: Double, _ goal: Double) -> Double { -sin((turn - goal) * .pi) }

    /// EUR · Euro
    static func name(_ code: String, _ format: OrbitFormat = .current) -> String {
        guard let name = format.locale.localizedString(forCurrencyCode: code), name != code else { return "" }
        return name
    }
    static func entry(_ code: String, _ format: OrbitFormat = .current) -> String {
        let name = name(code, format)
        return name.isEmpty ? code : code + " · " + name
    }
}

/// The line at the lower edge of a money card. The reason comes first, then
/// which moment is meant. A price and a rate keep their day and their time,
/// because there the moment is part of the value.
struct MoneyNote: Equatable {
    enum State: Equatable { case example, fresh, old, saved, failed, offline }
    let text: String
    /// Without the name of the service, for a line that has less room.
    let short: String
    let caution: Bool
    let help: String

    /// `word` says what the moment belongs to: Fiyat, ECB kuru. It stands alone
    /// when the moment is empty.
    init(_ state: State, source: String, word: String, moment: String?, help: [String?] = [], _ format: OrbitFormat = .current) {
        let reason: String?
        switch state {
        case .example, .fresh: reason = nil
        case .old: reason = format.english ? "Old data" : "Eski veri"
        case .saved: reason = format.english ? "Cached" : "Son kayıt"
        case .failed: reason = format.english ? "Refresh failed" : "Yenilenemedi"
        case .offline: reason = format.english ? "Offline" : "Çevrimdışı"
        }
        let detail = moment.map { $0.isEmpty ? word : word + " " + $0 }
        if state == .example {
            text = format.english ? "Example data" : "Örnek veri"
            short = text
        } else if let reason {
            text = [reason, detail ?? source].joined(separator: " · ")
            short = detail == nil ? reason : text
        } else if word == source {
            text = [source, moment].compactMap(\.self).joined(separator: " · ")
            short = text
        } else {
            text = [source, detail].compactMap(\.self).joined(separator: " · ")
            short = detail ?? source
        }
        caution = reason != nil
        self.help = help.compactMap(\.self).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Whether a reading that came at this time should be fetched again. An
    /// exchange may be closed, so the age of a price itself says nothing. `day` is
    /// the day of the rates, as midnight in GMT. They often come before the hour
    /// from which they are expected, and nothing newer exists then.
    static func isOld(_ kind: Kind, fetched: Date?, day: Date? = nil, now: Date = .now) -> Bool {
        guard let fetched else { return false }
        switch kind {
        case .currencies:
            let due = published(before: now)
            if let day, let newest = PlaceDay.today(due, in: frankfurt), day >= newest { return false }
            return fetched < due
        case .crypto: return now.timeIntervalSince(fetched) > 2 * 3600
        default: return now.timeIntervalSince(fetched) > 24 * 3600
        }
    }
    private static let frankfurt = TimeZone(identifier: "Europe/Berlin") ?? .gmt
    /// The ECB publishes its rates on working days, around four in Frankfurt.
    static func published(before now: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = frankfurt
        for back in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: -back, to: now), (2...6).contains(calendar.component(.weekday, from: day)),
                  let moment = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: day), moment <= now else { continue }
            return moment
        }
        return .distantPast
    }
}
