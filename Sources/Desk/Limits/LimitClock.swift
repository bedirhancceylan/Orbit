import Foundation

/// Presentation only. Never advance a reading, replenish a quota, or poll
/// the provider from a card's clock.
enum LimitClock {
    static func remaining(until end:Date?,at now:Date)->String? {
        guard let seconds=end?.timeIntervalSince(now),seconds.isFinite,
              seconds>0,seconds<253_402_300_800 else{return nil}
        let total=Int(ceil(seconds)), days=total/86400
        let clock=String(format:"%02ld:%02ld:%02ld",total/3600%24,total/60%60,total%60)
        return days>0 ? String(days)+orbitText("g ","d ")+clock:clock
    }

    /// When a period begins anew, as a sentence. A bare time needs a symbol to be understood.
    static func renewal(_ window:LimitWindowDisplay,at now:Date)->String {
        if !window.refreshing,let span=remaining(until:window.reset,at:now) {return orbitText(span+" sonra yenilenir","Resets in "+span)}
        return window.renewal ?? orbitText("Yenilenme zamanı yok","No reset time")
    }

    /// 14:32 today, dün 14:32 and 28 Ara 14:32 later. Without its day an old time looks like one of today.
    static func stamp(_ measured:Date,at now:Date,zone:TimeZone = .autoupdatingCurrent)->String {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=zone
        let time=OrbitFormat.current.time(measured,zone:zone)
        if calendar.isDate(measured,inSameDayAs:now) {return time}
        if let before=calendar.date(byAdding:.day,value:-1,to:now),calendar.isDate(measured,inSameDayAs:before) {return orbitText("dün ","yesterday ")+time}
        return WorkWhen.day(measured,now:now,zone:zone)+" "+time
    }

    static func age(_ measured:Date,at now:Date)->String {
        let seconds=now.timeIntervalSince(measured)
        guard seconds.isFinite,seconds >= -5 else{return "—"}
        if seconds>=900 {return stamp(measured,at:now)}
        let span=String(Int(max(0,seconds)))
        return orbitText(span+" sn önce",span+"s ago")
    }

    static func retry(_ end:Date?,at now:Date)->String? {
        guard let seconds=end?.timeIntervalSince(now),seconds.isFinite,seconds>0 else{return nil}
        let time=String(Int(ceil(min(seconds,86400))))
        return orbitText(time+" sn sonra tekrar","Retry in "+time+"s")
    }
}
