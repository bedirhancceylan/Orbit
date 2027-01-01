import Foundation

/// Presentation only. Never advance a reading, replenish a quota, or poll
/// the provider from a card's clock.
enum LimitClock {
    static func remaining(until end:Date?,at now:Date)->String? {
        guard let seconds=end?.timeIntervalSince(now),seconds.isFinite,
              seconds>0,seconds<253_402_300_800 else{return nil}
        let total=Int(ceil(seconds)), days=total/86400
        let clock=String(format:"%02ld:%02ld:%02ld",total/3600%24,total/60%60,total%60)
        return days>0 ? String(days)+orbitText(" g "," d ")+clock:clock
    }

    /// Days and hours, hours and minutes, or minutes alone. Nobody plans a week by its seconds.
    static func span(until end:Date?,at now:Date)->String? {
        guard remaining(until:end,at:now) != nil,let end else {return nil}
        let minutes=Int((end.timeIntervalSince(now)/60).rounded(.up)),days=minutes/1440,hours=minutes/60%24,rest=minutes%60
        func join(_ a:Int,_ first:String,_ b:Int,_ second:String)->String {String(a)+" "+first+(b>0 ? " "+String(b)+" "+second:"")}
        if days>0 {return join(days,orbitText("g","d"),hours,orbitText("sa","h"))}
        if hours>0 {return join(hours,orbitText("sa","h"),rest,orbitText("dk","min"))}
        return String(rest)+orbitText(" dk"," min")
    }

    /// When a period begins anew, as a sentence. A bare time needs a symbol to be understood.
    static func renewal(_ window:LimitWindowDisplay,at now:Date)->String {
        if !window.refreshing,let wait=span(until:window.reset,at:now) {return orbitText(wait+" sonra yenilenir","Resets in "+wait)}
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
        return orbitText(span+" sn önce",span+" s ago")
    }

    static func retry(_ end:Date?,at now:Date)->String? {
        guard let seconds=end?.timeIntervalSince(now),seconds.isFinite,seconds>0 else{return nil}
        // Only the last minute counts its seconds.
        let wait=min(seconds,86400)
        let time=wait<=60 ? String(Int(ceil(wait)))+orbitText(" sn"," s"):span(until:now+wait,at:now) ?? ""
        return orbitText(time+" sonra tekrar","Retry in "+time)
    }
}
