import Foundation
import SwiftUI

struct ForecastDay {
    let name: String
    let icon: Int
    let low: Int
    let high: Int
}

struct ForecastCityTime {
    let instant:Date
    let zone:TimeZone
    let day:String

    func label(year:Bool=false,format:OrbitFormat = .current)->String {
        let date=format.date(instant,zone:zone,template:year ? "d MMM yyyy":"d MMM")
        return date+" · "+format.time(instant,zone:zone)
    }
}

struct ForecastHour {
    let name: String
    let icon: Int
    let degrees: Int
    var feels: Int?
    var night = false
    var cityTime:ForecastCityTime?
    var dayRange:ClosedRange<Int>?
}

struct WeatherReading {
    let place: String, condition: String, now: Int, currentCode: Int, feels: Int, minimum: Int, maximum: Int
    let hours: [ForecastHour], days: [ForecastDay]
    let rise: String, set: String, sun: Double?
    // Interval start in the forecast location, paired with the following hour’s total.
    var hourlyRain: [(hour:String, mm:Double?)] = []
    /// The sun stays up, or down, for the whole day and has no times. Nil on every other day.
    var sunStaysUp: Bool?

    var measured:ForecastCityTime? {hours.first?.cityTime}

    func range(at index:Int)->ClosedRange<Int>? {
        guard hours.indices.contains(index) else{return nil}
        // Undated, single-day examples have no provider timestamps.
        if measured == nil && minimum<=maximum {return minimum...maximum}
        return hours[index].dayRange
    }

    func hourLabel(at index:Int,stale:Bool=false,format:OrbitFormat = .current)->String {
        guard hours.indices.contains(index) else{return "–"}
        let hour=hours[index]
        if let city=hour.cityTime,city.day != measured?.day || (index == 0 && stale) {return city.label(format:format)}
        return ForecastLabels.clock(hour.name,format:format)
    }

    /// A place in the hours of the rain.
    var calmHour:Int? {
        if let measured,!RainCalm.steady(measured.zone,from:measured.instant,hours:hourlyRain.count) {return nil}
        return RainCalm.hour(hourlyRain.map(\.mm))
    }

    func rain(at index:Int)->Double? {
        guard hours.indices.contains(index),hourlyRain.indices.contains(index) else{return nil}
        return hourlyRain[index].mm
    }
}

struct AtmosphereReading {
    let index: Int, descriptors: [String], history: [Double?], ultraviolet: String, pollen: [String]
    var uvValue: Double?
    var hours: [(hour:String,particles:Double?)] = []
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
    static let weather = WeatherReading(
        place: "Rettenberg", condition: "Overcast", now: 28, currentCode: 3, feels: 26, minimum: 22, maximum: 31,
        hours: zip(["Now","11","12","13","14","15","16","17","18","19","20"],
                   zip([3,3,3,61,63,63,63,61,61,61,61], [28,29,30,30,29,30,31,30,29,27,26])).map {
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
        rise: "06:30", set: "20:45", sun: 0.26,
        hourlyRain: zip((10...20).map {String($0)+":00"}, [0,0,0,0.4,1.2,2.1,3.2,1.8,1.1,0.5,0.2]).map {($0,$1)})
    static let air = AtmosphereReading(
        index: 34, descriptors: ["10","16","71","14"],
        history: [34,33,33,32,32,31,30,29,30,33,38,43,47,45,42,38,36,34,32,31,31,30,29,28],
        ultraviolet: "4.2 · Moderate", pollen: ["38","6","0"],uvValue:4.2,
        hours: [10,11,13,16,15,14,15,15,16,18,16,12,11,9,6,6,8,9,9,10,11,12,12,10].enumerated().map {
            (String(format:"%02d:00",($0.offset+10)%24),Double($0.element))
        })
    static var radar:RegionRain { RegionRain(place: RadarExamples.panelCity, captions: Array(stride(from: -120, through: 0, by: 10)).map {
        $0 == 0 ? "Now" : "\($0) min"
    }, frames: []) }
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
            fields = [("current",measures),("hourly","european_aqi,pm2_5"),("forecast_days","2")]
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
            let particles=try hours["pm2_5"].map {try OrbitPayload.optionalNumbers($0,in:0...100000)}
            guard particles == nil || particles?.count == times.count else {throw OrbitNetworkError.malformed}
            let slots=(index..<(index + curve.count)).map { i in
                (String(times[i].suffix(5)), particles?[i])
            }
            let uvValue = OrbitPayload.number(now["uv_index"],in:0...100)
            var uv = "–"
            if let v = uvValue {
                let label = v < 3 ? "Low" : v < 6 ? "Moderate" : v < 8 ? "High" : v < 11 ? "Very high" : "Extreme"
                uv = String(format:"%.1f",v) + " · " + label
            }
            return .air(.init(index: aqi, descriptors: ["pm2_5","pm10","ozone","nitrogen_dioxide"].map(quantity),
                              history: curve, ultraviolet: uv, pollen: ["birch_pollen","grass_pollen","alder_pollen"].map(quantity),uvValue:uvValue,hours:slots))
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
        let precipitation = try OrbitPayload.optionalNumbers(hours["precipitation"],in:0...10000)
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
        // Open-Meteo's hourly and daily keys already refer to the requested
        // city's calendar. Match the dates, never a fixed 24-hour offset.
        let city=DateFormatter()
        city.locale=day.locale
        city.calendar=Calendar(identifier:.gregorian)
        city.timeZone=(root["timezone"] as? String).flatMap { TimeZone(identifier:$0) }
            ?? (root["utc_offset_seconds"] as? Int).flatMap { TimeZone(secondsFromGMT:$0) }
            ?? .gmt // Preserve the supplied wall time when no zone was sent.
        city.dateFormat="yyyy-MM-dd'T'HH:mm"
        let ahead = try (0..<11).map { i -> ForecastHour in
            guard let t = number(period[i]) else { throw SourceProblem.missing }
            let perceived = apparent?.count == times.count ? number(apparent?[index+i]) : nil
            let dayFlag = i == 0 ? number(now["is_day"]) : (daylight?.count == times.count ? number(daylight?[index+i]) : nil)
            let stamp=i == 0 ? local:times[index+i]
            // An hour that the clocks of the city skip has no moment. Only the measured one has to have it.
            let date=city.date(from:stamp).flatMap {city.string(from:$0)==stamp ? $0:nil}
            guard i>0 || date != nil else {throw OrbitNetworkError.malformed}
            let key=String(stamp.prefix(10))
            let bounds=dates.firstIndex(of:key).map { Int(lows[$0].rounded())...Int(highs[$0].rounded()) }
            return .init(name:names[i],icon:i == 0 ? code : icons[index+i],degrees:i == 0 ? current : t,
                         feels:i == 0 ? feels : perceived,night:dayFlag == 0,
                         cityTime:date.map {ForecastCityTime(instant:$0,zone:city.timeZone,day:key)},dayRange:bounds)
        }
        // Each hourly precipitation value covers the preceding hour.
        day.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let rain = try (index..<(index+11)).map { i -> (hour:String,mm:Double?) in
            guard let start=day.date(from:times[i]) else {throw OrbitNetworkError.malformed}
            let hour=String(times[i].suffix(5))
            guard times.indices.contains(i+1),let finish=day.date(from:times[i+1]),
                  finish.timeIntervalSince(start)==3600 else {return (hour,nil)}
            return (hour,precipitation[i+1])
        }
        // Where the sun does not rise or set that day, the source sends the year 1970.
        func moment(_ raw: Any) -> Date? {
            guard let text = raw as? String, let date = day.date(from: text), abs(date.timeIntervalSince(instant)) < 172_800 else { return nil }
            return date
        }
        func clock(_ raw: Any) -> String { moment(raw) == nil ? "–" : (raw as? String).map { String($0.suffix(5)) } ?? "–" }
        let stays = moment(rise) == nil && moment(set) == nil ? number(now["is_day"]).map { $0 > 0 } : nil
        var sun: Double?
        if let start = moment(rise), let end = moment(set), end > start {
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
                              minimum:lo, maximum:hi,
                              hours:ahead, days:week, rise:clock(rise), set:clock(set),sun:sun,
                              hourlyRain:rain,sunStaysUp:stays))
    }
}

// Open-Meteo supplies local wall times for the requested city. Changing the
// display format must not reinterpret them in the Mac's time zone.
enum ForecastLabels {
    static func clock(_ input:String, compact:Bool = false, format:OrbitFormat = .current) -> String {
        SourceFormatting.clock(input,compact:compact,format:format)
    }

    static func weekday(_ name:String,format:OrbitFormat = .current) -> String {
        guard !format.english, let i=["Mon","Tue","Wed","Thu","Fri","Sat","Sun"].firstIndex(of:name) else {return name}
        return ["Pzt","Sal","Çar","Per","Cum","Cmt","Paz"][i]
    }

    static func condition(_ name:String) -> String {
        let labels=["Clear sky":"Açık","Partly cloudy":"Parçalı bulutlu","Overcast":"Kapalı",
                    "Fog":"Sis","Snow":"Kar","Thunderstorms":"Gök gürültülü","Rain":"Yağmur"]
        return orbitText(labels[name] ?? name,name)
    }

    static func quality(_ name:String) -> String {
        let labels=["Good":"İyi","Fair":"Makul","Moderate":"Orta","Poor":"Kötü","Very poor":"Çok kötü",
                    "Extremely poor":"Son derece kötü","Low":"Düşük","High":"Yüksek","Very high":"Çok yüksek","Extreme":"Aşırı"]
        return orbitText(labels[name] ?? name,name)
    }
}

/// The labels already refer to the forecast city's wall clock. Missing amounts
/// stay missing, including when an earlier hour might have been wet. The source
/// counts snow too, so an amount is never called rain.
enum RainWindow {
    static func amount(_ mm:Double?) -> String {mm.map {figure($0)+" mm"} ?? "–"}
    static func figure(_ mm:Double) -> String {SourceFormatting.number(mm,format:.current,digits:0...6)}

    /// The rain of one hour in words: how strong it is and how much falls.
    static func hour(_ mm:Double?) -> String {
        guard let mm else {return orbitText("Yağış bilgisi yok","No rain data")}
        guard let strength=RainScale.strength(mm) else {return orbitText("Bu saatte yağmur yok","No rain this hour")}
        return strength.name+orbitText(" yağış"," precipitation")+" · "+amount(mm)
    }

    /// One sentence about the rain ahead. It promises only those hours that are known to stay dry.
    /// The first hour is only this hour while the values are fresh. Old ones name their time.
    static func summary(hours:[String],amounts:[Double?],stale:Bool=false) -> String {
        let unknown=orbitText("Yağış bilgisi eksik","Rain data incomplete")
        guard !hours.isEmpty,amounts.count==hours.count else {return unknown}
        let gap=amounts.firstIndex {$0 == nil}
        if let wet=amounts.firstIndex(where:{($0 ?? 0)>0}) {
            let time=ForecastLabels.clock(hours[wet])
            guard time != "–" else {return unknown}
            if wet==0,!stale {return orbitText("Bu saatte yağış","Precipitation this hour")+" · "+amount(amounts[wet])}
            // Before a rain behind a gap there may be another one.
            let name=(gap ?? wet)<wet ? orbitText("Yağış ","Precipitation "):orbitText("İlk yağış ","First precipitation ")
            return name+time+" · "+amount(amounts[wet])
        }
        guard gap != 0 else {return unknown}
        return dry(until:hours[gap ?? hours.count-1]) ?? unknown
    }
    /// 22:00’ye kadar yağmur yok, No rain until 10:00 PM. The label is a wall time of the chosen place.
    private static func dry(until hour:String)->String? {
        let parts=hour.split(separator:":",omittingEmptySubsequences:false).map {Int($0) ?? -1}
        guard parts.count==2,(0...23).contains(parts[0]),(0...59).contains(parts[1]) else {return nil}
        let date=Date(timeIntervalSince1970:Double(parts[0]*3600+parts[1]*60)),format=OrbitFormat.current
        return format.english ? "No rain until "+format.time(date,zone:.gmt):format.until(date,zone:.gmt)+" yağmur yok"
    }

    /// The chosen hour after a refresh. The new list starts at the present hour,
    /// so the same place in it would mean another hour. The first place stands
    /// for now and stays the first.
    static func follow(_ index:Int,from old:[String],to new:[String]) -> Int {
        guard index>0,old.indices.contains(index),!new.isEmpty else {return 0}
        // The lists overlap. A repeated hour of a clock change keeps its turn.
        if let shift=old.indices.first(where:{old[$0...].elementsEqual(new.prefix(old.count-$0))}) {return max(0,index-shift)}
        return new.firstIndex(of:old[index]) ?? 0
    }

    /// A forecast of eleven hours still says something after a failed refresh,
    /// but not when its last hours have begun.
    static func usable(_ received:Date?,at now:Date) -> Bool {
        received.map {(0..<36_000).contains(now.timeIntervalSince($0))} ?? false
    }

    static func tick(_ hour:String) -> String {
        let label=ForecastLabels.clock(hour,compact:true)
        return label.replacingOccurrences(of:" AM",with:"A").replacingOccurrences(of:" PM",with:"P")
    }
}
