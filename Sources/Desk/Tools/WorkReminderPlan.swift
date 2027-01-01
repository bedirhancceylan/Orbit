import Foundation

struct WorkReminderPlan:Equatable {
    let target:DateComponents

    init?(now:Date,original:DateComponents?,local:Calendar = .autoupdatingCurrent) {
        var calendar=original?.calendar ?? local
        calendar.timeZone=original?.timeZone ?? local.timeZone
        guard let next=calendar.date(byAdding:.day,value:1,to:calendar.startOfDay(for:now)) else{return nil}
        var target=calendar.dateComponents([.era,.year,.month,.day],from:next)
        target.calendar=calendar
        target.timeZone=original?.timeZone
        target.hour=original?.hour
        target.minute=original?.minute
        target.second=original?.second
        // A skipped wall-clock hour is not silently shifted to another time.
        guard let actual=calendar.date(from:target) else{return nil}
        let parts=calendar.dateComponents([.hour,.minute,.day],from:actual)
        guard parts.day==target.day,target.hour==nil || target.hour==parts.hour,
              target.minute==nil || target.minute==parts.minute else{return nil}
        self.target=target
    }

    /// False for a reminder that is due tomorrow already. A move would save the
    /// same date again.
    static func moves(_ due:DateComponents?,at now:Date,local:Calendar = .autoupdatingCurrent)->Bool {
        guard let due,let plan=WorkReminderPlan(now:now,original:due,local:local),
              let old=time(due,calendar:local),let next=time(plan.target,calendar:local) else{return true}
        return old != next
    }

    static func time(_ components:DateComponents,calendar:Calendar = .autoupdatingCurrent)->Date? {
        var zone=components.calendar ?? calendar
        zone.timeZone=components.timeZone ?? calendar.timeZone
        return zone.date(from:components)
    }
    static func label(_ parts:DateComponents,format:OrbitFormat = .current)->String? {
        guard let value=time(parts) else{return nil}
        let zone=parts.timeZone ?? .autoupdatingCurrent
        var label=format.date(value,zone:zone,template:"d MMM y")
        if parts.hour != nil {
            label+=" · "+format.time(value,zone:zone)
            if zone.secondsFromGMT(for:value) != TimeZone.current.secondsFromGMT(for:value) {
                label+=" "+(zone.abbreviation(for:value) ?? zone.identifier)
            }
        }
        return label
    }
    static func late(_ parts:DateComponents,at now:Date,local:Calendar = .autoupdatingCurrent)->Bool {
        guard let value=time(parts,calendar:local) else{return false}
        var cal=parts.calendar ?? local
        cal.timeZone=parts.timeZone ?? local.timeZone
        return value < (parts.hour==nil ? cal.startOfDay(for:now):now)
    }
}
