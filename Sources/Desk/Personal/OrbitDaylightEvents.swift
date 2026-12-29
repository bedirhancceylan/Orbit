import Foundation

/// Presentation of a pair of solar crossings. Never feed the rounded
/// instants back to sky calculations, day progress, alarms or timers.
struct OrbitDaylightEvents {
    let start: Date
    let end: Date
    let minutes: Int
    let sunrise: String
    let sunset: String
    let offsets: String?
    private let english: Bool

    static func roundedMinute(_ date: Date) -> Date {
        // A tie always advances, including dates before the reference epoch.
        let seconds = date.timeIntervalSinceReferenceDate
        let minute = floor(seconds / 60) * 60
        return Date(timeIntervalSinceReferenceDate: seconds - minute >= 30 ? minute + 60 : minute)
    }

    init?(_ interval: DateInterval?, calendar: Calendar, english: Bool, twelve: Bool) {
        guard let interval, interval.duration > 0,
              interval.start.timeIntervalSinceReferenceDate.isFinite,
              interval.end.timeIntervalSinceReferenceDate.isFinite else { return nil }
        self.english = english
        let a = Self.roundedMinute(interval.start)
        let b = Self.roundedMinute(interval.end)
        start = a
        end = b
        minutes = Int(b.timeIntervalSince(a) / 60)
        // The start can itself advance to the next local calendar day.
        func label(_ event: Date) -> String {
            let clock = calendar.dateComponents([.hour,.minute], from: event)
            let hour = clock.hour ?? 0, minute = clock.minute ?? 0
            let time: String
            if twelve {
                let suffix = english ? (hour < 12 ? "AM" : "PM") : (hour < 12 ? "ÖÖ" : "ÖS")
                time = String(format: "%d:%02d", (hour + 11) % 12 + 1, minute) + " " + suffix
            } else {
                time = String(format: "%02d:%02d", hour, minute)
            }
            return calendar.isDate(event, inSameDayAs: interval.start) ? time : time + (english ? " next day" : " ertesi gün")
        }
        sunrise = label(a)
        sunset = label(b)
        func utc(_ seconds: Int) -> String {
            "UTC" + (seconds < 0 ? "−" : "+") + String(format: "%02d:%02d", abs(seconds)/3600, abs(seconds)/60%60)
        }
        let first = calendar.timeZone.secondsFromGMT(for: a)
        let last = calendar.timeZone.secondsFromGMT(for: b)
        offsets = first == last ? nil : utc(first) + " → " + utc(last)
    }

    var durationText: String {
        english ? "\(minutes/60) h \(minutes%60) min" : "\(minutes/60) sa \(minutes%60) dk"
    }

    func change(from previous: Self?) -> String? {
        guard let previous else { return nil }
        let delta = minutes - previous.minutes
        if delta == 0 { return english ? "Unchanged" : "Aynı" }
        return (delta < 0 ? "−" : "+") + String(abs(delta)) + (english ? " min" : " dk")
    }
}
