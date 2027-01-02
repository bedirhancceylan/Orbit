import Foundation

/// Wall-clock anchors survive suspension and process restarts without persisting each tick.
struct ClockRun {
    var offset: TimeInterval
    var anchor: TimeInterval?
    var running: Bool { anchor != nil }

    init(_ options: [String: String]) {
        offset = ClockMath.duration(Double(options["elapsed"] ?? "") ?? 0)
        anchor = ClockMath.timestamp(options["anchor"])
    }

    func elapsed(_ now: Date) -> TimeInterval {
        ClockMath.duration(offset + max(0, anchor.map { now.timeIntervalSince1970 - $0 } ?? 0))
    }

    /// Whole seconds for a card that is drawn once a second. The late start of a
    /// tick must not skip one of them, because a reminder can stand on it.
    func seconds(_ now: Date) -> Int { Int(elapsed(ClockMath.second(now))) }

    func toggle(_ now: Date, options: inout [String: String]) {
        options["elapsed"] = String(elapsed(now))
        options["anchor"] = running ? nil : String(now.timeIntervalSince1970)
    }

    /// What a reset took away. It can come back until something else is measured.
    struct Past: Equatable {
        let options: [String: String]
        let elapsed: TimeInterval

        /// The clock goes on as if it had never been reset. Paused, it stands at
        /// the time of the reset, because only one counter may run.
        func restore(_ current: inout [String: String], paused: Bool) -> Bool {
            guard ClockRun.keys.allSatisfy({ current[$0] == nil }) else { return false }
            var next = current.merging(options) { _, old in old }
            if paused, next.removeValue(forKey: "anchor") != nil { next["elapsed"] = String(elapsed) }
            current = next
            return true
        }
    }
    private static let keys = ["elapsed", "anchor", "laps"] + ClockSnooze.keys + ClockBreakStart.keys

    static func reset(_ options: inout [String: String]) {
        for key in keys { options.removeValue(forKey: key) }
    }
    /// The same reset with a way back. Nil if there was nothing to take away.
    static func clear(_ options: inout [String: String], at now: Date) -> Past? {
        let elapsed = ClockRun(options).elapsed(now), old = options.filter { keys.contains($0.key) }
        reset(&options)
        return elapsed > 0 || old["anchor"] != nil || !(old["laps"] ?? "").isEmpty ? Past(options: old, elapsed: elapsed) : nil
    }
}

/// One shared plan drives the card, Nova, alarms and presence.
struct ClockCycle {
    static let roundRange = 1...8
    let rounds: Int
    let segments: [Double]
    let focus: Bool
    let round: Int
    let remaining: Double
    let length: Double
    let step: Int

    init(elapsed: TimeInterval, focusMinutes: Int, restMinutes: Int, longMinutes: Int) {
        self.init(elapsed: elapsed, focusSeconds: focusMinutes*60, restSeconds: restMinutes*60, longSeconds: longMinutes*60)
    }
    init(elapsed: TimeInterval, focusSeconds: Int, restSeconds: Int, longSeconds: Int, rounds requested: Int = 4) {
        let rounds = Self.roundRange.contains(requested) ? requested : 4
        self.rounds = rounds
        let elapsed = ClockMath.duration(elapsed)
        let work = Double(max(1,focusSeconds))
        let rest = Double(max(1,restSeconds))
        let pause = Double(max(1,longSeconds))
        segments = (1...rounds).flatMap { [work, $0 == rounds ? pause : rest] }
        let total = Double(rounds) * work + Double(rounds - 1) * rest + pause
        let within = elapsed.truncatingRemainder(dividingBy: total)
        round = min(rounds - 1, Int(within / (work + rest)))
        let position = within - Double(round) * (work + rest)
        focus = position < work
        length = focus ? work : (round + 1 < rounds ? rest : pause)
        remaining = length - (focus ? position : position - work)
        step = Int(elapsed / total) * rounds * 2 + round * 2 + (focus ? 0 : 1)
    }

    /// How much of the focus of a round is done, from 0 to 1. Its break adds nothing.
    func done(_ index: Int) -> Double {
        guard index == round else { return index < round ? 1 : 0 }
        return focus ? min(1, max(0, 1 - remaining / length)) : 1
    }
}

enum ClockMath {
    static let tr = Locale(identifier: "tr_TR")

    // Layout options are strings. Double accepts "inf", "nan" and values
    // outside Int range even when the layout itself is valid JSON.
    static func duration(_ seconds: TimeInterval) -> TimeInterval {
        (0...1e12).contains(seconds) ? seconds : 0
    }

    /// The start of this second.
    static func second(_ date: Date) -> Date { Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down)) }

    /// Seconds until the next whole second or minute. Nil once the end is reached.
    static func wait(_ now: Date, period: Int, until end: Date?) -> TimeInterval? {
        if let end, now >= end { return nil }
        let step = Double(period)
        return max(0.005, step - now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: step))
    }

    static func timestamp(_ raw: String?) -> TimeInterval? {
        guard let raw, let stamp = Double(raw),
              (-62_135_596_800...253_402_300_799).contains(stamp) else { return nil }
        return stamp
    }

    static func progress(_ component: Calendar.Component, _ date: Date, calendar: Calendar = .autoupdatingCurrent) -> Double {
        guard let interval = calendar.dateInterval(of: component, for: date), interval.duration > 0 else { return 0 }
        return date.timeIntervalSince(interval.start) / interval.duration
    }

    /// Whole hundredths that have passed. A stored 0.29 is 28.999… after the multiplication.
    static func hundredths(_ seconds: TimeInterval) -> Int {
        Int((duration(seconds) * 100 + 0.000_1).rounded(.down))
    }

    static func stopwatch(_ seconds: TimeInterval) -> String {
        let cs = hundredths(seconds)
        return String(format: "%02ld:%02ld.%02ld", cs / 6000, (cs / 100) % 60, cs % 100)
    }

    static func mmss(_ seconds: TimeInterval) -> String {
        let count = Int(ceil(duration(seconds)))
        return String(format: "%02ld:%02ld", count / 60, count % 60)
    }

    static func dayKey(_ date: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "day-\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    static func week(_ date: Date, calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        (-6...0).compactMap { calendar.date(byAdding: .day, value: $0, to: date) }
    }

    static let lunation = 29.530588853 * 86400

    /// The four main phases are moments. They keep their name for half a day on
    /// each side, the rest of the month is a crescent or a gibbous moon.
    static func moonName(_ phase: Double) -> String {
        let place = (phase - floor(phase)) * 4, near = place.rounded()
        let main = abs(place - near) / 4 <= 0.5 * 86400 / lunation
        switch main ? Int(near) % 4 * 2 : min(3, Int(place)) * 2 + 1 {
        case 0: return orbitText("Yeni ay", "New moon")
        case 1: return orbitText("Büyüyen hilal", "Waxing crescent")
        case 2: return orbitText("İlk dördün", "First quarter")
        case 3: return orbitText("Büyüyen şişkin ay", "Waxing gibbous")
        case 4: return orbitText("Dolunay", "Full moon")
        case 5: return orbitText("Küçülen şişkin ay", "Waning gibbous")
        case 6: return orbitText("Son dördün", "Last quarter")
        default: return orbitText("Küçülen hilal", "Waning crescent")
        }
    }

}

/// NOAA fractional-year approximation. Longitudes positive east; no location service needed.
struct ClockSun {
    let declination: Double
    let adjustment: Double
    let utcMidnight: Date
    let date: Date
    static let degree = Double.pi / 180
    init(_ date: Date) {
        self.date = date
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .gmt
        utcMidnight = cal.startOfDay(for: date)
        let days = Double(cal.range(of: .day, in: .year, for: date)?.count ?? 365)
        let ordinal = Double((cal.ordinality(of: .day, in: .year, for: date) ?? 1) - 1)
        let angle = 2 * Double.pi * (ordinal + date.timeIntervalSince(utcMidnight) / 86400 - 0.5) / days
        adjustment = 229.18 * (0.000075 + 0.001868 * cos(angle) - 0.032077 * sin(angle)
                             - 0.014615 * cos(2 * angle) - 0.040849 * sin(2 * angle))
        declination = 0.006918 - 0.399912 * cos(angle) + 0.070257 * sin(angle)
                    - 0.006758 * cos(2 * angle) + 0.000907 * sin(2 * angle)
                    - 0.002697 * cos(3 * angle) + 0.001480 * sin(3 * angle)
    }

    var longitude: Double {
        let degrees = 180 - (date.timeIntervalSince(utcMidnight) / 60 + adjustment) / 4
        return degrees - 360 * floor((degrees + 180) / 360)
    }

    func elevation(_ lat: Double, _ lon: Double) -> Double {
        let phi = lat * Self.degree
        let v = sin(phi) * sin(declination) + cos(phi) * cos(declination) * cos((lon - longitude) * Self.degree)
        return asin(min(1, max(-1, v))) / Self.degree
    }

    func interval(_ lat: Double, _ lon: Double, altitude: Double = -0.833) -> DateInterval? {
        let phi = lat * Self.degree
        let value = (sin(altitude * Self.degree) - sin(phi) * sin(declination)) / (cos(phi) * cos(declination))
        guard abs(value) <= 1 else { return nil }
        let noon = utcMidnight.addingTimeInterval((720 - lon * 4 - adjustment) * 60)
        let halfDay = acos(value) / Self.degree * 240
        return DateInterval(start: noon.addingTimeInterval(-halfDay), duration: halfDay * 2)
    }

    /// For a date without sunrise. The same height as above decides, because
    /// at the edge of the polar day the midnight sun stands just below zero.
    func staysUp(_ lat: Double, _ lon: Double) -> Bool { elevation(lat, lon) > -0.833 }
}

struct ClockBreath {
    enum Rhythm: String, CaseIterable {
        case box = "Kutu", relaxing = "4-7-8", even = "Dengeli"
        var phases: [Double] {
            switch self {
            case .box: return [4, 4, 4, 4]
            case .relaxing: return [4, 7, 8]
            case .even: return [5, 0, 5]
            }
        }
    }

    let phase: Int
    let remaining: Int
    let volume: Double

    init(elapsed: TimeInterval, rhythm: Rhythm) {
        let phases = rhythm.phases
        var position = max(0, elapsed).truncatingRemainder(dividingBy: phases.reduce(0, +))
        var index = 0
        while index < phases.count - 1 && position >= phases[index] {
            position -= phases[index]
            index += 1
        }
        phase = index
        remaining = Int(ceil(phases[index] - position))
        let fraction = position / phases[index]
        volume = [fraction, 1, 1-fraction, 0][index]
    }
}

/// Low-precision lunar ephemeris in ecliptic coordinates, degrees east.
/// Periodic corrections follow the Astronomical Almanac's short series (see Docs/Clock.md).
struct ClockMoon {
    let phase: Double
    let declination: Double
    let meridian: Double
    let threshold: Double

    init(_ date: Date) {
        let days = (date.timeIntervalSince1970 - 946_728_000) / 86400
        let d = ClockSun.degree
        let node = (93.272 + days * 13.229350) * d
        let anomaly = (134.963 + days * 13.064993) * d
        let solarAnomaly = (357.529 + days * 0.98560028) * d
        let separation = (297.850 + days * 12.190749) * d
        let ecliptic = 218.316 + 13.176396 * days
        let correction = 6.289*sin(anomaly) + 1.274*sin(2*separation-anomaly)
            + 0.658*sin(2*separation) + 0.214*sin(2*anomaly) - 0.186*sin(solarAnomaly) - 0.114*sin(2*node)
        let lon = (ecliptic + correction) * d
        let lat = (5.128*sin(node) + 0.281*sin(node+anomaly) + 0.278*sin(anomaly-node)
                   + 0.173*sin(2*separation-node)) * d
        let tilt = (23.43928 - 0.000000356 * days) * d
        let x = cos(lon)*cos(lat)
        let y = sin(lon)*cos(lat)
        let z = sin(lat)
        let rightAscension = atan2(y*cos(tilt) - z*sin(tilt), x)
        declination = asin(y*sin(tilt) + z*cos(tilt))
        meridian = rightAscension - (280.46061837 + 360.98564736629*days)*d
        let parallax = 0.9508 + 0.0518*cos(anomaly) + 0.0095*cos(2*separation-anomaly)
        threshold = sin((0.7275*parallax - 0.5667)*d)
        let solarCorrection = 1.915*sin(solarAnomaly) + 0.020*sin(2*solarAnomaly)
        let cycles = (separation/d + correction - solarCorrection) / 360
        phase = cycles - floor(cycles)
    }

    static func next(_ fraction: Double, after date: Date) -> Date {
        let delta = fraction - ClockMoon(date).phase
        var estimate = date.addingTimeInterval((delta > 0 ? delta : 1 + delta)*ClockMath.lunation)
        for _ in 0..<6 {
            let error = fraction - ClockMoon(estimate).phase
            estimate = estimate.addingTimeInterval((error - error.rounded()) * ClockMath.lunation)
        }
        return estimate
    }

    static func horizon(during day: DateInterval, lat: Double, lon: Double) -> (rise: Date?, set: Date?) {
        func height(_ date: Date) -> Double {
            let sky = ClockMoon(date)
            let phi = lat * ClockSun.degree
            let vertical = sin(sky.declination)*sin(phi)
            let horizontal = cos(sky.declination)*cos(phi)*cos(sky.meridian - lon*ClockSun.degree)
            return vertical + horizontal - sky.threshold
        }
        var rise: Date?, set: Date?
        var t = day.start
        var last = height(t)
        while t < day.end {
            let next = min(day.end, t.addingTimeInterval(600))
            let current = height(next)
            if (current >= 0) != (last >= 0) {
                let fraction = abs(last) / (abs(last) + abs(current))
                let crossing = t.addingTimeInterval(next.timeIntervalSince(t) * fraction)
                if last < 0 { rise = crossing } else { set = crossing }
            }
            t = next
            last = current
        }
        return (rise, set)
    }
}
