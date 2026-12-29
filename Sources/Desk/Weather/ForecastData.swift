import Foundation
import SwiftUI

struct ForecastDay {
    let name: String
    let icon: Int
    let low: Int
    let high: Int
}

struct ForecastHour {
    let name: String
    let icon: Int
    let degrees: Int
    var feels: Int?
    var night = false
}

struct WeatherReading {
    let place: String, condition: String, now: Int, currentCode: Int, feels: Int, minimum: Int, maximum: Int
    let rainMessage: String, intensities: [Double], hours: [ForecastHour], days: [ForecastDay]
    let times: [String], temperatures: [Double], rise: String, set: String, sun: Double?
    // Interval start in the forecast location, paired with the following hour’s total.
    var hourlyRain: [(hour:String, mm:Double)] = []
}

struct AtmosphereReading {
    let index: Int, descriptors: [String], history: [Double?], ultraviolet: String, pollen: [String]
    var description: String {
        switch index {
        case ...20: return "Good"
        case 21...40: return "Fair"
        case 41...60: return "Moderate"
        case 61...80: return "Poor"
        case 81...100: return "Very poor"
        default: return "Extremely poor"
        }
    }
}

struct RegionRain {
    let place: String
    let captions: [String]
    let frames: [Data]
    var dates:[Date]=[]
    var mask:Data?
    var covered:Bool?
}

enum ForecastExamples {
    static let coordinates = "47.57, 10.29"
    static let radarCoordinates = "48.14, 11.58"
    static let weather = WeatherReading(
        place: "Rettenberg", condition: "Rain", now: 28, currentCode: 61, feels: 26, minimum: 22, maximum: 31,
        rainMessage: "Rain stops in 75 min", intensities: [1,0.97,0.84,0.77,0.66,0.55,0.44,0.42,0.36,0.25,0.20,0.12,0.07,0,0,0,0,0],
        hours: zip(["Now","10","11","12","13"], zip([61,63,51,3,3], [28,29,30,30,29])).map {
            ForecastHour(name: $0, icon: $1.0, degrees: $1.1)
        },
        days: [
            .init(name: "Tue", icon: 61, low: 22, high: 31),
            .init(name: "Wed", icon: 61, low: 21, high: 29),
            .init(name: "Thu", icon: 3, low: 23, high: 32),
            .init(name: "Fri", icon: 2, low: 20, high: 27),
            .init(name: "Sat", icon: 3, low: 22, high: 30),
            .init(name: "Sun", icon: 61, low: 19, high: 26),
            .init(name: "Mon", icon: 3, low: 21, high: 29)
        ],
        times: ["Now","11","13","15","17","19"],
        temperatures: [28,29.4,30,29.8,29.5,28.7,28.6,27.8,27.3,26.6,26.2,26,25.1,24.9,24.5,24,23,22.9],
        rise: "06:30", set: "20:45", sun: 0.26)
    static let air = AtmosphereReading(
        index: 34, descriptors: ["10","16","71","14"],
        history: [34,33,33,32,32,31,30,29,30,33,38,43,47,45,42,38,36,34,32,31,31,30,29,28],
        ultraviolet: "4.2 · Moderate", pollen: ["38","6","0"])
    static let radar = RegionRain(place: "München", captions: Array(stride(from: -120, through: 0, by: 10)).map {
        $0 == 0 ? "Now" : "\($0) min"
    }, frames: [])
}

enum ForecastResult {
    case weather(WeatherReading)
    case air(AtmosphereReading)
    case radar(RegionRain)

    static func example(_ id: PanelID) -> Self {
        switch id {
        case .air: return .air(ForecastExamples.air)
        case .radar: return .radar(ForecastExamples.radar)
        default: return .weather(ForecastExamples.weather)
        }
    }
}

protocol ForecastProviding {
    func read(_ id: PanelID, at coordinates: String) async throws -> ForecastResult
}

struct ForecastSampleProvider: ForecastProviding {
    func read(_ id: PanelID, at coordinates: String) async throws -> ForecastResult { .example(id) }
}

/// Only called after explicit opt-in. The location comes from the selected place.
struct ForecastWebProvider: ForecastProviding {
    var network:OrbitNetwork = .shared
    let radarSource=ForecastRadarSource()
    typealias Object = [String: Any]

    static func url(_ id: PanelID, coordinates: String) throws -> URL {
        let base = try Feed.address(id == .weather ? .weather : .air, input: coordinates)
        guard var parts = URLComponents(url: base, resolvingAgainstBaseURL: false) else { throw SourceProblem.coords }
        var items = (parts.queryItems ?? []).filter { ["latitude", "longitude", "timezone"].contains($0.name) }
        let fields: [(String,String)]
        if id == .air {
            let measures = "european_aqi,pm2_5,pm10,ozone,nitrogen_dioxide,uv_index,birch_pollen,grass_pollen,alder_pollen"
            fields = [("current",measures),("hourly","european_aqi"),("forecast_days","2")]
        } else {
            fields = [("current","temperature_2m,weather_code,apparent_temperature,is_day"),
                      ("hourly","temperature_2m,weather_code,precipitation,apparent_temperature,is_day"),
                      ("daily","temperature_2m_max,temperature_2m_min,weather_code,sunrise,sunset"),
                      ("forecast_days","8")]
        }
        items += fields.map { URLQueryItem(name:$0.0,value:$0.1) }
        parts.queryItems = items
        guard let result = parts.url else { throw SourceProblem.coords }
        return result
    }

    func read(_ id: PanelID, at coordinates: String) async throws -> ForecastResult {
        if id == .radar {
            return .radar(try await radarSource.read(coordinates,network:network))
        }
        let payload = try await network.data(Self.url(id,coordinates:coordinates),as:.json)
        try Task.checkCancellation()
        return try Self.parse(id, at: coordinates, payload)
    }

    static func parse(_ id: PanelID, at coordinates: String, _ bytes: Data) throws -> ForecastResult {
        guard let root = try OrbitPayload.json(bytes) as? Object,
              let now = root["current"] as? Object, let hours = root["hourly"] as? Object,
              let times = hours["time"] as? [String], let local = now["time"] as? String,
              !times.isEmpty, times.count <= 1000, times.allSatisfy({ $0.utf8.count == 16 }),
              zip(times,times.dropFirst()).allSatisfy({ $0 <= $1 }),
              let index = times.lastIndex(where: { $0 <= local }) else { throw SourceProblem.missing }
        let day = DateFormatter()
        day.timeZone = .gmt
        day.locale = Locale(identifier:"en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd'T'HH:mm"
        guard let instant = day.date(from:local), let selected = day.date(from:times[index]),
              (0..<3600).contains(instant.timeIntervalSince(selected)) else { throw OrbitNetworkError.malformed }
        func number(_ x: Any?) -> Int? {
            guard let v = OrbitPayload.number(x,in:-100_000...100_000) else { return nil }
            return Int(v.rounded())
        }
        func quantity(_ key:String) -> String {
            guard let x = OrbitPayload.number(now[key],in:0...100_000) else { return "–" }
            return String(Int(x.rounded()))
        }
        if id == .air {
            guard let aqi = number(now["european_aqi"]), (0...10000).contains(aqi) else { throw SourceProblem.missing }
            let hourly = try OrbitPayload.optionalNumbers(hours["european_aqi"],in:0...10000)
            guard hourly.count == times.count else { throw OrbitNetworkError.malformed }
            let curve = Array(hourly.dropFirst(index).prefix(24))
            var uv = "–"
            if let v = OrbitPayload.number(now["uv_index"],in:0...100) {
                let label = v < 3 ? "Low" : v < 6 ? "Moderate" : v < 8 ? "High" : v < 11 ? "Very high" : "Extreme"
                uv = String(format:"%.1f",v) + " · " + label
            }
            return .air(.init(index: aqi, descriptors: ["pm2_5","pm10","ozone","nitrogen_dioxide"].map(quantity),
                              history: curve, ultraviolet: uv, pollen: ["birch_pollen","grass_pollen","alder_pollen"].map(quantity)))
        }
        guard let daily = root["daily"] as? Object, let dates = daily["time"] as? [String],
              let code = now["weather_code"] as? Int, OrbitPayload.number(now["weather_code"],in:0...99) != nil,
              let current = number(now["temperature_2m"]), let feels = number(now["apparent_temperature"]),
              (-130...130).contains(current), (-160...160).contains(feels),
              let rise = (daily["sunrise"] as? [Any])?.first, let set = (daily["sunset"] as? [Any])?.first
        else { throw SourceProblem.missing }
        func codes(_ raw:Any?) throws -> [Int] {
            let values = try OrbitPayload.numbers(raw,in:0...99)
            guard values.allSatisfy({ $0.rounded() == $0 }) else { throw OrbitNetworkError.malformed }
            return values.map { Int($0) }
        }
        let lows = try OrbitPayload.numbers(daily["temperature_2m_min"],in:-130...130)
        let highs = try OrbitPayload.numbers(daily["temperature_2m_max"],in:-130...130)
        let weather = try codes(daily["weather_code"])
        let temp = try OrbitPayload.numbers(hours["temperature_2m"],in:-130...130)
        let icons = try codes(hours["weather_code"])
        let precipitation = try OrbitPayload.numbers(hours["precipitation"],in:0...10000)
        guard dates.count >= 8, dates.count == highs.count, lows.count == dates.count, weather.count == dates.count,
              times.count >= index+11, times.count == temp.count, times.count == icons.count, times.count == precipitation.count,
              zip(lows,highs).allSatisfy({ $0 <= $1 }), dates.first == String(local.prefix(10)),
              zip(dates,dates.dropFirst()).allSatisfy({ $0 < $1 }) else { throw OrbitNetworkError.malformed }
        day.dateFormat = "yyyy-MM-dd"
        let fmt = DateFormatter()
        fmt.timeZone = .gmt
        fmt.locale = day.locale
        fmt.dateFormat = "EEE"
        let week = try (1...7).map { i -> ForecastDay in
            guard let when = day.date(from: dates[i]), let lo = number(lows[i]), let hi = number(highs[i]) else { throw SourceProblem.missing }
            return .init(name: fmt.string(from: when),icon: weather[i],low: lo,high: hi)
        }
        guard let lo = number(lows[0]), let hi = number(highs[0]) else { throw SourceProblem.missing }
        var period = Array(temp[index..<(index+11)])
        period[0]=Double(current)
        let apparent = hours["apparent_temperature"] as? [Any]
        let daylight = hours["is_day"] as? [Any]
        let names = (index..<(index+11)).map { $0 == index ? "Now" : String(times[$0].dropFirst(11).prefix(2)) }
        let temperatures = try (0..<5).map { i -> ForecastHour in
            guard let t = number(period[i]) else { throw SourceProblem.missing }
            let perceived = apparent?.count == times.count ? number(apparent?[index+i]) : nil
            let dayFlag = i == 0 ? number(now["is_day"]) : (daylight?.count == times.count ? number(daylight?[index+i]) : nil)
            return .init(name:names[i],icon:i == 0 ? code : icons[index+i],degrees:i == 0 ? current : t,
                         feels:i == 0 ? feels : perceived,night:dayFlag == 0)
        }
        // Each hourly precipitation value covers the preceding hour.
        let precip = Array(precipitation.dropFirst(index+1).prefix(11))
        let total = precip.reduce(0,+)
        let maximum = max(0.1,precip.max() ?? 0)
        let message = String(format: "%d h · %.1f mm",precip.count,total)
        day.dateFormat = "yyyy-MM-dd'T'HH:mm"
        var sun: Double?
        if let start = day.date(from: rise as? String ?? ""), let end = day.date(from: set as? String ?? ""),
           end > start {
            let part = instant.timeIntervalSince(start)/end.timeIntervalSince(start)
            if (0...1).contains(part) { sun = part }
        }
        let condition: String
        switch code {
        case 0: condition = "Clear sky"
        case 1,2: condition = "Partly cloudy"
        case 3: condition = "Overcast"
        case 45,48: condition = "Fog"
        case 71...77,85,86: condition = "Snow"
        case 95...99: condition = "Thunderstorms"
        case 51...67,80...82: condition = "Rain"
        default: condition = "–"
        }
        return .weather(.init(place:coordinates, condition:condition,now:current,currentCode:code,feels:feels,
                              minimum:lo, maximum:hi,rainMessage:message,intensities:precip.map { $0/maximum },
                              hours:temperatures, days:week, times:stride(from:0,through:10,by:2).map { names[$0] },
                              temperatures:period, rise:(rise as? String).map { String($0.suffix(5)) } ?? "–",
                              set:(set as? String).map { String($0.suffix(5)) } ?? "–",sun:sun,
                              hourlyRain:precip.enumerated().map{(String(times[index+$0.offset].suffix(5)),$0.element)}))
    }
}
