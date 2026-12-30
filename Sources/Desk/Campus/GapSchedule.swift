import Foundation

/// A user's selection is specific to one departure, not to the next bus.
/// No location, calendar title, account identifier or timetable name is stored.
struct GapDeparture:Codable,Equatable {
    let card:UUID
    let route:String
    let outbound:Bool
    let departure:Date
    let leave:Date
    private let minutes:[Int]

    init?(card:UUID,plan:CampusPlan,at now:Date) {
        let trip=plan.window(at:now)
        guard let selection=plan.current,let ride=trip.departures.first,
              let leave=trip.leave,leave>now else {return nil}
        let day=CampusClock.istanbul.startOfDay(for:ride)
        self.card=card
        route=selection.id
        outbound=selection.outbound
        departure=ride
        self.leave=leave
        minutes=Array(Set(selection.times(day))).sorted()
    }

    private init(card:UUID,route:String,outbound:Bool,departure:Date,leave:Date,minutes:[Int]) {
        self.card=card
        self.route=route
        self.outbound=outbound
        self.departure=departure
        self.leave=leave
        self.minutes=minutes
    }

    func checked(in plan:CampusPlan,at now:Date) -> Self? {
        guard departure.timeIntervalSinceReferenceDate.isFinite,leave.timeIntervalSinceReferenceDate.isFinite,
              now<departure,let current=plan.current,current.id==route,current.outbound==outbound,
              (0...180).contains(plan.walk),(0...120).contains(plan.buffer),
              current.first.timeIntervalSinceReferenceDate.isFinite,current.last.timeIntervalSinceReferenceDate.isFinite,
              !current.station.isEmpty,!current.name.isEmpty else {return nil}
        let cal=CampusClock.istanbul,day=cal.startOfDay(for:departure)
        let revised=Array(Set(current.times(day))).sorted()
        let minute=Int(departure.timeIntervalSince(day)/60)
        guard let index=minutes.firstIndex(of:minute),
              revised.allSatisfy({(0..<1440).contains($0)}) else {return nil}
        let value:Int
        if revised.contains(minute) {value=minute}
        else {
            // Accept a single retime in an otherwise identical timetable.
            // A cancellation, insertion or ambiguous edit drops the link.
            guard revised.count==minutes.count,
                  revised.indices.allSatisfy({$0==index || revised[$0]==minutes[$0]}) else {return nil}
            value=revised[index]
        }
        let ride=day+Double(value*60)
        guard ride>now else {return nil}
        return Self(card:card,route:route,outbound:outbound,departure:ride,
                    leave:ride-Double((plan.walk+plan.buffer)*60),minutes:revised)
    }
}

/// Supplemental geometry only. The timer owns remaining time, and FocusStore
/// owns the actual study spans. A missing sidecar is a supported legacy run.
struct GapRun:Codable,Equatable {
    let widget:UUID
    let id:UUID
    let started:Date?
    var target:TimeInterval
    let originalLeave:Date?
    var departure:GapDeparture?
    var departureLost=false
    var safeEnd:Date?
    var pausedAt:Date?
    var needsReview=false
    var withoutPlan=false
    var stoppedEarly:Bool?
    var unknownGoal:Bool?

    func belongs(to tile:Tile) -> Bool {
        tile.inkDesign == .gap && widget==tile.id && id==tile.timer.runID &&
        target.isFinite && target>0 && target<=Double(tile.timer.activeDuration) &&
        started?.timeIntervalSinceReferenceDate.isFinite != false
    }

    func origin(at now:Date,fallback:Date) -> Date {
        let start=started ?? fallback
        guard now>=start else {return now}
        let pages=floor(now.timeIntervalSince(start)/GapPlan.horizon)
        return start+pages*GapPlan.horizon
    }
}

extension Tile {
    var gapDeparture:GapDeparture? {
        get { personalData(GapDeparture.self,"gapDeparture") }
        set {
            if let newValue {savePersonalData(newValue,"gapDeparture")}
            else { options["gapDeparture"]=nil }
        }
    }

    var gapRun:GapRun? {
        get {
            guard let run=personalData(GapRun.self,"gapRun"),run.belongs(to:self) else {return nil}
            return run
        }
        set {
            if let newValue,newValue.belongs(to:self) {savePersonalData(newValue,"gapRun")}
            else { options["gapRun"]=nil }
        }
    }
}

struct GapManualTime {
    let day:Date
    let minute:Int
    let calendar:Calendar

    /// Nonexistent spring-forward times have no candidate. In a repeated hour
    /// both real instants remain independently selectable.
    var choices:[Date] {
        guard (0..<1440).contains(minute) else {return []}
        let start=calendar.startOfDay(for:day)
        let match=DateComponents(hour:minute/60,minute:minute%60,second:0)
        let dates:[Date]=[Calendar.RepeatedTimePolicy.first,.last].compactMap { policy in
            guard let candidate=calendar.nextDate(after:start-1,matching:match,matchingPolicy:.strict,
                                                    repeatedTimePolicy:policy,direction:.forward),
                  calendar.isDate(candidate,inSameDayAs:start) else {return nil}
            return candidate
        }
        return Array(Set(dates)).sorted()
    }

    static func nextHalfHour(after date:Date,calendar:Calendar) -> Date {
        let minute=calendar.component(.minute,from:date)
        let start=calendar.dateInterval(of:.minute,for:date)?.start ?? date
        return start+Double((30-minute%30)*60)
    }
}

extension CampusAgenda {
    var localBusyTimes:[CampusEvent] {
        saved.filter{$0.source=="manual"}.sorted{$0.start<$1.start}
    }

    @discardableResult mutating func setBusy(from start:Date,to end:Date,zone:TimeZone,editing original:CampusEvent?) -> Bool {
        guard start.timeIntervalSinceReferenceDate.isFinite,end.timeIntervalSinceReferenceDate.isFinite,start<end else {return false}
        if let original {
            guard original.source=="manual",let i=saved.firstIndex(of:original) else {return false}
            saved[i].start=start
            saved[i].end=end
            saved[i].timeZone=zone.identifier
            saved[i].allDay=false
        } else {
            guard saved.count<CampusICS.maximum else {return false}
            saved.append(.init(title:"",kind:.meeting,start:start,end:end,timeZone:zone.identifier))
        }
        return true
    }

    @discardableResult mutating func removeBusy(_ row:CampusEvent) -> Bool {
        guard row.source=="manual",let i=saved.firstIndex(of:row) else {return false}
        saved.remove(at:i)
        return true
    }
    @discardableResult mutating func undoBusyRemoval(_ row:CampusEvent) -> Bool {
        guard row.source=="manual",saved.count<CampusICS.maximum,!saved.contains(where:{$0.id==row.id}) else {return false}
        saved.append(row)
        return true
    }
}

struct GapBusyDraft {
    let original:CampusEvent?
    let format:OrbitFormat
    let calendar:Calendar
    let today:Date
    var day:Date
    var dayIndex:Int
    var nextDay:Bool
    var starts:String
    var ends:String
    var startFold=0
    var endFold=0
    var length:Int?

    init(at now:Date,editing original:CampusEvent?=nil,format:OrbitFormat = .current,calendar:Calendar = .current) {
        self.original=original
        self.format=format
        self.calendar=calendar
        today=calendar.startOfDay(for:now)
        let from=original?.start ?? GapManualTime.nextHalfHour(after:now,calendar:calendar)
        let to=original?.end ?? from+1800
        day=calendar.startOfDay(for:from)
        let days=calendar.dateComponents([.day],from:today,to:day).day
        dayIndex=days==0 ? 0:days==1 ? 1:2
        nextDay = !calendar.isDate(from,inSameDayAs:to)
        starts=format.time(from,zone:calendar.timeZone)
        ends=format.time(to,zone:calendar.timeZone)
        length=original==nil ? 30:nil
        startFold=choices(true).firstIndex(of:from) ?? 0
        endFold=choices(false).firstIndex(of:to) ?? 0
    }
    static func minute(_ string:String) -> Int? {
        let value=string.trimmingCharacters(in:.whitespacesAndNewlines).uppercased()
        let pm=value.hasSuffix(" PM") || value.hasPrefix("ÖS ")
        let am=value.hasSuffix(" AM") || value.hasPrefix("ÖÖ ")
        guard !pm || !am else {return nil}
        let raw=pm || am ? (value.hasPrefix("Ö") ? String(value.dropFirst(3)):String(value.dropLast(3))):value
        let parts=raw.split(separator:":",omittingEmptySubsequences:false)
        guard parts.count==2,(1...2).contains(parts[0].count),parts[1].count==2,
              parts.allSatisfy({$0.allSatisfy{$0.isASCII && $0.isNumber}}),
              let h=Int(parts[0]),let m=Int(parts[1]),m<60,h<24 else {return nil}
        if am || pm {
            guard (1...12).contains(h) else {return nil}
            return (h%12+(pm ? 12:0))*60+m
        }
        return h*60+m
    }
    func choices(_ start:Bool) -> [Date] {
        guard let minute=Self.minute(start ? starts:ends),
              let date=calendar.date(byAdding:.day,value:!start && nextDay ? 1:0,to:day) else {return []}
        return GapManualTime(day:date,minute:minute,calendar:calendar).choices
    }
    func instant(_ start:Bool)->Date? {
        let values=choices(start)
        guard !values.isEmpty else {return nil}
        return values[min(values.count-1,start ? startFold:endFold)]
    }
    var interval:DateInterval? {
        guard let start=instant(true),let end=instant(false),end>start else {return nil}
        return .init(start:start,end:end)
    }
    mutating func selectDay(_ index:Int) {
        dayIndex=index
        if index<2,let date=calendar.date(byAdding:.day,value:index,to:today) {day=date}
    }
    mutating func setLength(_ minutes:Int) {
        guard let start=instant(true) else {return}
        let end=start+Double(minutes*60)
        // The preset owns the end, including the day it falls on.
        nextDay = !calendar.isDate(start,inSameDayAs:end)
        ends=format.time(end,zone:calendar.timeZone)
        endFold=choices(false).firstIndex(of:end) ?? 0
        length=minutes
    }
    mutating func shift(_ by:Int,start:Bool) {
        guard let minute=Self.minute(start ? starts:ends) else {return}
        let value=min(1439,max(0,minute+by))
        // Use a full 24-hour day to format a wall time; the selected day may
        // skip or repeat that hour and must be validated separately.
        let zone=TimeZone(secondsFromGMT:0)!
        let text=format.time(Date(timeIntervalSince1970:Double(value*60)),zone:zone)
        if start {starts=text} else {ends=text}
        length=nil
    }
}
