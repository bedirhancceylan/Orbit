import Foundation

struct ClockISOWeek {
    let year:Int
    let week:Int

    init(_ date:Date,zone:TimeZone = .autoupdatingCurrent) {
        var iso=Calendar(identifier:.iso8601)
        iso.timeZone=zone
        year=iso.component(.yearForWeekOfYear,from:date)
        week=iso.component(.weekOfYear,from:date)
    }
    var title:String {orbitText("\(week). hafta · ISO","Week \(week) · ISO")}
    var detail:String {orbitText("\(year) · ISO \(week). hafta","ISO week \(week) of \(year)")}
}

/// Only solar event labels are rounded. The sun's position and daylight
/// state still use the original ephemeris; countdown clocks never use this.
struct ClockSolarDisplay {
    let start:Date
    let end:Date
    var minutes:Int {Int(end.timeIntervalSince(start)/60)}
    init(_ raw:DateInterval) {
        start=Self.rounded(raw.start)
        end=Self.rounded(raw.end)
    }

    static func rounded(_ event:Date)->Date {
        let stamp=event.timeIntervalSinceReferenceDate
        return Date(timeIntervalSinceReferenceDate:floor(stamp/60+0.5)*60)
    }

    static func label(_ event:Date,relativeTo day:Date,zone:TimeZone,twelveHour:Bool?=nil)->String {
        let instant=rounded(event)
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=zone
        let shown=OrbitFormat.current.time(instant,zone:zone,twelveHour:twelveHour)
        if calendar.isDate(instant,inSameDayAs:day) {return shown}
        let delta=calendar.dateComponents([.day],from:calendar.startOfDay(for:day),
                                          to:calendar.startOfDay(for:instant)).day ?? 0
        return shown+(delta>0 ? " +\(delta)":" −\(abs(delta))")
    }

    static func offsets(_ rise:Date?,_ set:Date?,zone:TimeZone)->String? {
        guard let rise,let set else{return nil}
        let a=zone.secondsFromGMT(for:rounded(rise))/60
        let b=zone.secondsFromGMT(for:rounded(set))/60
        guard a != b else{return nil}
        func offset(_ minutes:Int)->String {
            "UTC"+(minutes<0 ? "−":"+")+String(format:"%02d:%02d",abs(minutes)/60,abs(minutes)%60)
        }
        return offset(a)+" → "+offset(b)
    }

    func change(from previous:ClockSolarDisplay)->String {
        let difference=minutes-previous.minutes
        if difference==0 {return orbitText("Aynı","Unchanged")}
        return (difference<0 ? "−":"+")+OrbitFormat.current.minutes(abs(difference))
    }
}

/// What comes next in the sky: the sunset while the Sun is up, otherwise the sunrise, also that of tomorrow.
struct ClockNextSun:Equatable {
    let rises:Bool
    let date:Date
    /// The daylight around this moment while the Sun is up. Near the poles that of yesterday
    /// can last beyond midnight, and that of tomorrow can begin before it.
    let light:DateInterval?
    init?(_ now:Date,yesterday:DateInterval?,today:DateInterval,tomorrow:DateInterval?) {
        light=[yesterday,today,tomorrow].compactMap {$0}.first {$0.start<=now && now<$0.end}
        guard let event=light?.end ?? [today.start,tomorrow?.start].compactMap({$0}).first(where:{now<$0}) else {return nil}
        rises=light==nil
        date=event
    }
    /// The minutes between the two times that stand on the card, so nobody finds another number.
    func minutes(from now:Date)->Int {
        let shown=floor(now.timeIntervalSinceReferenceDate/60)*60
        return max(1,Int((ClockSolarDisplay.rounded(date).timeIntervalSinceReferenceDate-shown)/60))
    }
    func words(from now:Date)->String {
        let wait=OrbitFormat.current.duration(minutes:minutes(from:now))
        return rises ? orbitText("Gün doğumuna ","Sunrise in ")+wait:orbitText("Gün batımına ","Sunset in ")+wait
    }
}
