import Foundation

/// The calendar of the chosen city. The source writes its days and hours in the
/// time of that city, so they are never read in the time zone of this Mac.
enum PlaceDay {
    static func zone(_ answer: [String: Any]) -> TimeZone? {
        if let name = answer["timezone"] as? String, let zone = TimeZone(identifier: name) { return zone }
        return (answer["utc_offset_seconds"] as? Int).flatMap { TimeZone(secondsFromGMT: $0) }
    }
    /// The day that it is in the city, as midnight in GMT like the days of the source.
    static func today(_ now: Date, in zone: TimeZone?) -> Date? {
        guard let zone else { return nil }
        let wall = now.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: now))
        return Date(timeIntervalSince1970: (wall / 86400).rounded(.down) * 86400)
    }
    /// False once the day in the city has changed since the answer came.
    static func fresh(_ first: Date?, today: Date?) -> Bool {
        guard let first, let today else { return true }
        return first == today
    }
    /// Bugün, Yarın, then the weekday. An answer of yesterday only has weekdays.
    static func name(_ day: Date?, first: Date?, today: Date?, long: Bool = false, format: OrbitFormat = .current) -> String {
        guard let day else { return "–" }
        if let first, fresh(first, today: today) {
            if day == first { return format.english ? "Today" : "Bugün" }
            if day == first.addingTimeInterval(86400) { return format.english ? "Tomorrow" : "Yarın" }
        }
        return format.date(day, zone: .gmt, template: long ? "EEEE" : "EEE")
    }
}

enum PlaceText {
    /// Whole degrees, rounded like the hourly weather card. Never minus zero.
    static func degrees(_ value: Double?, format: OrbitFormat = .current) -> String {
        guard let value, value.isFinite else { return "–" }
        let whole = value.rounded()
        return (whole < 0 ? "−" : "") + format.number(abs(whole)) + "°"
    }
    /// 13:00, or 1 PM on a clock with twelve hours.
    static func hour(_ clock: String, format: OrbitFormat = .current) -> String {
        SourceFormatting.clock(clock, compact: format.twelveHour, format: format)
    }
    /// A small amount keeps its decimals, so nobody takes it for zero.
    static func amount(_ value: Double, format: OrbitFormat = .current) -> String {
        let digits = value < 1 ? 2 : value < 100 ? 1 : 0
        return SourceFormatting.number(value, format: format, digits: 0...digits)
    }
    /// 9:40 AM, ÖS 9:40 or 09:40 as the figures and the short word beside them.
    static func parts(_ time: String) -> (before: String?, figures: String, after: String?) {
        let words = time.split(separator: " ").map(String.init)
        guard words.count == 2, let first = words.first, let last = words.last else { return (nil, time, nil) }
        return first.first?.isNumber == true ? (nil, first, last) : (first, last, nil)
    }
}

/// One hour of a curve, in the time of the city.
struct PlaceHour: Equatable {
    let hour: String
    let value: Double?
}

struct DayOutlook: Equatable {
    /// Midnight in GMT of the day in the city.
    let day: Date?
    let low: Double
    let high: Double
    var rain: Double?
}

extension ForecastLabels {
    /// The sky in a word for a code of the World Meteorological Organization.
    static func sky(_ code: Int?) -> String {
        switch code {
        case 0?: return condition("Clear sky")
        case 1?, 2?: return condition("Partly cloudy")
        case 3?: return condition("Overcast")
        case 45?, 48?: return condition("Fog")
        case let code? where (71...77).contains(code) || code == 85 || code == 86: return condition("Snow")
        case let code? where (95...99).contains(code): return condition("Thunderstorms")
        case let code? where (51...67).contains(code) || (80...82).contains(code): return condition("Rain")
        default: return "–"
        }
    }
}

// MARK: Air

/// One substance of the air card and its next day.
struct PollutantSeries: Equatable {
    /// In the order of the rows. The raw value is the name in the answer.
    enum Substance: String, CaseIterable {
        case fine = "pm2_5", coarse = "pm10", ozone, nitrogen = "nitrogen_dioxide", ultraviolet = "uv_index"

        var symbol: String {
            switch self {
            case .fine: return "PM₂.₅"
            case .coarse: return "PM₁₀"
            case .ozone: return "O₃"
            case .nitrogen: return "NO₂"
            case .ultraviolet: return "UV"
            }
        }
        func name(_ format: OrbitFormat = .current) -> String {
            switch self {
            case .fine: return format.english ? "Fine particles (PM₂.₅)" : "İnce toz (PM₂.₅)"
            case .coarse: return format.english ? "Coarse particles (PM₁₀)" : "Kaba toz (PM₁₀)"
            case .ozone: return format.english ? "Ozone" : "Ozon"
            case .nitrogen: return format.english ? "Nitrogen dioxide" : "Azot dioksit"
            case .ultraviolet: return format.english ? "UV index" : "UV indeksi"
            }
        }
        /// The name alone, where the sign of the substance stands beside it.
        func word(_ format: OrbitFormat = .current) -> String { name(format).components(separatedBy: " (")[0] }
    }
    let substance: Substance
    let value: Double?
    /// From the hour of the measurement on, at most 24. Empty without a usable list.
    var hours: [PlaceHour] = []

    /// The first of the highest hours. A day of zeros has no peak.
    var peak: Int? {
        guard let top = hours.compactMap(\.value).max(), top > 0 else { return nil }
        return hours.firstIndex { $0.value == top }
    }

    /// The hours come with the same answer as the measured values. A list that is
    /// missing, unreadable or too short only leaves out its curve.
    static func read(now: [String: Any], hourly: [String: Any]) -> [PollutantSeries] {
        let times = hourly["time"] as? [String] ?? []
        var start: Int?
        if let current = now["time"] as? String { start = times.lastIndex { $0 <= current } }
        return Substance.allCases.map { substance in
            var series = PollutantSeries(substance: substance, value: OrbitPayload.number(now[substance.rawValue], in: 0...100_000))
            guard let start, let list = hourly[substance.rawValue],
                  let amounts = try? OrbitPayload.optionalNumbers(list, in: 0...100_000), amounts.count == times.count else { return series }
            for index in start..<min(start + 24, times.count) {
                series.hours.append(PlaceHour(hour: String(times[index].suffix(5)), value: amounts[index]))
            }
            return series
        }
    }
}

/// The five steps of the European index. Its words come from the hourly air card,
/// so both cards always agree.
enum AirScale {
    static let room: CGFloat = 288
    static let gap: CGFloat = 4
    static let step: CGFloat = (room - 4 * gap) / 5
    static let marker: CGFloat = 10
    private static let words = ["Good", "Fair", "Moderate", "Poor", "Very poor", "Extremely poor"]

    static func word(_ index: Double) -> String {
        AtmosphereReading(index: Int(index.rounded()), descriptors: [], history: [], ultraviolet: "", pollen: []).description
    }
    static func level(_ index: Double) -> Int { min(4, words.firstIndex(of: word(index)) ?? 4) }

    /// The middle of the marker. Above 100 it stays at the end.
    static func position(_ index: Double?) -> CGFloat? {
        guard let index, index.isFinite else { return nil }
        let steps = level(index)
        let part = min(1, max(0, (index - Double(steps) * 20) / 20))
        let place = CGFloat(steps) * (step + gap) + CGFloat(part) * step
        return min(room - marker / 2, max(marker / 2, place))
    }
    /// The word for a UV index, in the language of `ForecastLabels.quality`.
    static func ultraviolet(_ value: Double) -> String {
        value < 3 ? "Low" : value < 6 ? "Moderate" : value < 8 ? "High" : value < 11 ? "Very high" : "Extreme"
    }
}

// MARK: Pollen

/// The order of the rows and the strength of a cell. The limits differ from plant
/// to plant and the source sends none, so no word calls an amount low or high.
enum PollenTable {
    enum Day: Equatable {
        /// The strongest plants, in the order of the table.
        case top([Int], Double)
        /// All of them are at zero.
        case none
        /// Zero as far as known. At least one plant has no value.
        case partly
        case unknown
    }

    /// The strongest plant first. Equal ones keep the order of the source, those without a value come last.
    static func order(_ plants: [PlantForecast]) -> [Int] {
        let peaks = plants.map { $0.amounts.compactMap(\.self).max() ?? -1 }
        return plants.indices.sorted { peaks[$0] == peaks[$1] ? $0 < $1 : peaks[$0] > peaks[$1] }
    }
    static func largest(_ plants: [PlantForecast]) -> Double {
        plants.flatMap { $0.amounts.compactMap(\.self) }.max() ?? 0
    }
    /// Never so strong that the number in the cell loses its contrast of 4.5 to 1.
    static func strength(_ amount: Double?, largest: Double) -> Double {
        guard let amount, amount > 0, largest > 0 else { return 0 }
        return 0.10 + 0.42 * min(1, amount / largest).squareRoot()
    }
    static func day(_ column: Int, _ plants: [PlantForecast]) -> Day {
        let rows = order(plants)
        let amounts = rows.map { plants[$0].amounts.indices.contains(column) ? plants[$0].amounts[column] : nil }
        guard let top = amounts.compactMap(\.self).max() else { return .unknown }
        if top > 0 { return .top(rows.indices.filter { amounts[$0] == top }.map { rows[$0] }, top) }
        return amounts.contains(nil) ? .partly : .none
    }
    /// The first of the highest days of one plant.
    static func peak(_ plant: PlantForecast) -> (column: Int, amount: Double)? {
        guard let top = plant.amounts.compactMap(\.self).max(), let column = plant.amounts.firstIndex(of: top) else { return nil }
        return (column, top)
    }
    /// The column of the real day in the city. Without one the answer starts at its first day.
    static func column(_ days: [Date], today: Date?) -> Int {
        today.flatMap { days.firstIndex(of: $0) } ?? 0
    }
}

/// The sentence above the table.
struct PollenAnswer: Equatable {
    var caption: String
    /// The plant, or the day while one plant is chosen.
    var name: String?
    /// Used if the whole name does not fit beside the amount.
    var short: String?
    var amount: String?
    /// Stands alone when there is no amount to name.
    var words: String?
    /// All plants that share the first place.
    var help: String?

    static func name(_ plant: PlantForecast, _ format: OrbitFormat) -> String { format.english ? plant.labelEN : plant.labelTR }

    /// The strongest plant of one day.
    static func day(_ column: Int, plants: [PlantForecast], days: [Date], today: Date?, format: OrbitFormat = .current) -> PollenAnswer {
        let highest = format.english ? "Highest" : "En yüksek"
        var day = "", caption = highest
        if days.indices.contains(column) {
            day = PlaceDay.name(days[column], first: days.first, today: today, long: true, format: format)
            if !format.english { caption = day + " en yüksek" }
            else if ["Today", "Tomorrow"].contains(day) { caption = highest + " " + day.lowercased() }
            else { caption = highest + " on " + day }
        }
        switch PollenTable.day(column, plants) {
        case .top(let rows, let amount):
            let names = rows.map { Self.name(plants[$0], format) }
            return PollenAnswer(caption: caption, name: names.first, amount: PlaceText.amount(amount, format: format), help: names.count > 1 ? names.joined(separator: ", ") : nil)
        case .none: return PollenAnswer(caption: day, words: format.english ? "No pollen expected" : "Polen görülmüyor")
        case .partly: return PollenAnswer(caption: day, name: highest, amount: "0")
        case .unknown: return PollenAnswer(caption: day, words: "–")
        }
    }
    /// The highest day of one plant.
    static func plant(_ plant: PlantForecast, days: [Date], today: Date?, format: OrbitFormat = .current) -> PollenAnswer {
        let whole = plant.amounts.count == 3 && days.count == 3
        let peak = format.english ? (whole ? "peak of three days" : "peak") : (whole ? "üç günün en yükseği" : "en yüksek")
        var answer = PollenAnswer(caption: Self.name(plant, format) + " · " + peak)
        guard let top = PollenTable.peak(plant) else {
            answer.words = "–"
            return answer
        }
        answer.amount = PlaceText.amount(top.amount, format: format)
        // The same zero on every day has no day of its own.
        if top.amount > 0, days.indices.contains(top.column) {
            answer.name = PlaceDay.name(days[top.column], first: days.first, today: today, long: true, format: format)
            answer.short = PlaceDay.name(days[top.column], first: days.first, today: today, format: format)
        }
        return answer
    }
}

// MARK: The start

/// What a card says while it has nothing to show.
struct PlaceStart: Equatable {
    enum Step { case choose, outside, ready, loading, failed, empty }
    let step: Step
    let text: String
    private(set) var offline = false

    init(_ kind: Kind, place: ForecastPlace?, busy: Bool, issue: SourceIssue?) {
        let service = Feed.hint(kind).name
        if busy {
            step = .loading
            text = kind == .radar ? orbitText("Radar görüntüleri alınıyor…", "Loading radar frames…") : orbitText("Veri alınıyor…", "Loading data…")
        } else if let place {
            if kind == .radar, !RadarScale.covers(place) {
                step = .outside
                text = orbitText("Bu konum için radar görüntüsü yok.", "No radar frames for this location.")
            } else if let issue {
                if case .input(.noForecast) = issue { step = .empty } else { step = .failed }
                if case .service(.offline) = issue { offline = true }
                text = Self.reason(issue)
            } else {
                step = .ready
                text = orbitText("Bağlanınca seçilen konumun koordinatları \(service) ile paylaşılır.", "Connect to share the selected coordinates with \(service).")
            }
        } else {
            step = .choose
            text = orbitText("Bir şehir seç. Bağlan’a basana kadar kart hiçbir şey göndermez.", "Choose a city. The card sends nothing until you press Connect.")
        }
    }
    /// Nil while the person cannot do anything but choose a city.
    var button: String? {
        switch step {
        case .choose, .outside: return nil
        case .ready, .loading: return orbitText("Bağlan", "Connect")
        case .failed: return orbitText("Tekrar dene", "Retry")
        case .empty: return orbitText("Başka şehir seç", "Choose another city")
        }
    }
    /// What only a developer could use becomes one plain sentence.
    static func reason(_ issue: SourceIssue) -> String {
        switch issue {
        case .service(.server), .service(.status), .service(.malformed), .service(.tooLarge): return SourceProblem.unavailable.localizedDescription
        default: return issue.message
        }
    }
}
