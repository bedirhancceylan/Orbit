import SwiftUI

/// One local civil interval provides the label, progress and remaining time.
/// A clock change can make today's denominator shorter or longer than 24 h.
struct ClockDayReading {
    let date:Date
    let calendar:Calendar
    let fraction:Double
    let remaining:Int
    let hours:Double
    let override:String?
    init(date:Date,zone:String?=nil,twelveHour:String?=nil) {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=zone.flatMap(TimeZone.init(identifier:)) ?? .autoupdatingCurrent
        self.init(date:date,calendar:calendar,twelveHour:twelveHour)
    }
    init(date:Date,calendar:Calendar,twelveHour:String?=nil) {
        self.override=twelveHour
        self.date=date
        self.calendar=calendar
        let day=calendar.dateInterval(of:.day,for:date)
        let duration=day?.duration ?? 0
        let left=max(0,day?.end.timeIntervalSince(date) ?? 0)
        hours=duration/3600
        if let day,duration>0 {
            fraction=min(1,max(0,date.timeIntervalSince(day.start)/duration))
        } else {fraction=0}
        remaining=Int(ceil(left/60))
    }
    var dateLabel:String {OrbitFormat.current.date(date,zone:calendar.timeZone)}
    func clock(_ instant:Date)->String {
        OrbitFormat.current.time(instant,zone:calendar.timeZone,twelveHour:OrbitFormat.current.usesTwelveHour(override))
    }
    var time:String {clock(date)}
    var zoneName:String? {
        let id=calendar.timeZone.identifier
        return id == TimeZone.autoupdatingCurrent.identifier ? nil:OverlapCity.label(id)
    }
    // The final minutes must never read as a completed day.
    var roundedPercent:Int {min(99,Int((fraction*100).rounded()))}
    var percent:String {
        OrbitFormat.current.percent(Double(roundedPercent))
    }
    var summary:String {
        let last=roundedPercent
        let ending:String
        switch last%10 {
        case 1,5,8:ending="i"
        case 2,7:ending="si"
        case 3,4:ending="ü"
        case 6:ending="sı"
        case 9:ending="u"
        default:ending=[0: "ı",10:"u",20:"si",30:"u",40:"ı",50:"si",60:"ı",70:"i",80:"i",90:"ı"][last] ?? "ı"
        }
        return orbitText("Günün \(percent)’\(ending) geçti","\(percent) of the day has passed")
    }
    var timeLeft:String {
        OrbitFormat.current.duration(minutes:remaining)+orbitText(" kaldı"," left")
    }
}
