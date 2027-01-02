import Foundation

enum ClockBreakReminder {
    case eye,stand,both
    init?(eye:Bool,stand:Bool) {
        guard eye || stand else{return nil}
        self=eye && stand ? .both:eye ? .eye:.stand
    }
    var eye:Bool {self != .stand}
    var stand:Bool {self != .eye}
    var title:String {
        switch self {
        case .eye:return orbitText("Göz molası","Eye break")
        case .stand:return orbitText("Ayağa kalkma vakti","Time to stand up")
        case .both:return orbitText("Göz ve hareket molası","Eye and movement break")
        }
    }
}

/// The second of the session at which a put off reminder comes back. It is kept
/// with the session, so sleep and a restart of the app do not lose it.
struct ClockSnooze:Equatable {
    static let length=300
    static let keys=["eyeSnooze","standSnooze"]
    let eye:Int?
    let stand:Int?

    init(_ options:[String:String]=[:]) {
        func read(_ key:String)->Int? {options[key].flatMap(Int.init).flatMap{(1...Int(Int32.max)).contains($0) ? $0:nil}}
        eye=read(Self.keys[0])
        stand=read(Self.keys[1])
    }
    static func postpone(_ reminder:ClockBreakReminder,at elapsed:Int,_ options:inout [String:String]) {
        let back=String(max(0,elapsed)+length)
        if reminder.eye {options[keys[0]]=back}
        if reminder.stand {options[keys[1]]=back}
    }
    /// A clock that was set back would move the reminder hours away. It comes at once then.
    static func due(_ back:Int,at elapsed:Int)->Bool {elapsed>=back || back-elapsed>length+60}
}

/// The second of the session at which the present interval of each kind began. A break that was
/// taken starts the next one, whenever that was. It is kept like a reminder that was put off.
struct ClockBreakStart:Equatable {
    static let keys=["eyeFrom","standFrom"]
    let eye:Int
    let stand:Int

    init(_ options:[String:String]=[:]) {
        func read(_ key:String)->Int {options[key].flatMap(Int.init).flatMap{(1...Int(Int32.max)).contains($0) ? $0:nil} ?? 0}
        eye=read(Self.keys[0])
        stand=read(Self.keys[1])
    }
    /// The other kind goes on as it was. What was put off of this one is over with it.
    static func take(_ reminder:ClockBreakReminder,at elapsed:Int,_ options:inout [String:String]) {
        for (kind,index) in [(reminder.eye,0),(reminder.stand,1)] where kind {
            options[keys[index]]=String(max(0,elapsed))
            options[ClockSnooze.keys[index]]=nil
        }
    }
    /// The seconds of one interval, from a minute to two hours.
    static func period(_ options:[String:String],_ key:String,_ fallback:Int)->Int {
        let minutes=options[key].flatMap(Int.init).flatMap{(0...Int(Int32.max)).contains($0) ? $0:nil} ?? fallback
        return min(120,max(1,minutes))*60
    }
    /// A break was taken between the two. A reset goes back to the first second and is none.
    static func taken(_ old:Self,_ new:Self)->Bool {new.eye>old.eye || new.stand>old.stand}
    /// Seconds since then. The card can still show the second before the break, and a clock is set right by a few of them:
    /// the interval has just begun then. One that was set back further would hold it for hours, so it counts from the start.
    static func passed(_ elapsed:Int,since from:Int)->Int {from-elapsed>60 ? elapsed:max(0,elapsed-from)}
}

/// What the card says about the next reminder of one kind.
struct ClockBreakWait:Equatable {
    let left:Int
    let length:Int
    let snoozed:Bool
    init(elapsed:Int,period:Int,from:Int=0,back:Int?) {
        if let back {
            left=ClockSnooze.due(back,at:elapsed) ? 0:back-elapsed
            length=ClockSnooze.length
        } else {
            left=period-ClockBreakStart.passed(elapsed,since:from)%period
            length=period
        }
        snoozed=back != nil
    }
    var fraction:Double {min(1,max(0,1-Double(left)/Double(length)))}
    /// A wait that began counts its first minute too, so nobody waits longer than the card said.
    static func minutes(_ left:Int)->String {OrbitFormat.current.duration(minutes:(max(0,left)+59)/60)}
    /// The break that comes first leads the card. The eyes lead when both come together.
    static func eyeLeads(_ eye:Self,_ stand:Self)->Bool {eye.left<=stand.left}
    static func every(_ minutes:Int)->String {
        orbitText("\(minutes) dakikada bir",minutes==1 ? "Every minute":"Every \(minutes) minutes")
    }
}

/// A boundary prompts only when it was witnessed in real time. Late wakeups,
/// option changes and already visible prompts must not replay a sound. What was
/// put off is owed: it waits for its own moment and comes, silently, even late.
struct ClockBreakCue {
    /// The longest step between two looks at the clock, in seconds. A busy Mac can skip some of them, and a boundary
    /// among those still counts. An alarm may come a minute late, but the shortest interval here is only a minute.
    static let late=10
    /// Everything that is due now, with what already stands on the card.
    let reminder:ClockBreakReminder
    let sound:Bool
    init?(previous:Int?,elapsed:Int,eyes:Int,stand:Int,active:Bool,from:ClockBreakStart = .init(),snooze:ClockSnooze = .init(),
          shown:ClockBreakReminder?=nil,soundEnabled:Bool,studyBreak:@autoclosure ()->Bool) {
        guard active,elapsed>0,eyes>0,stand>0 else{return nil}
        let before=previous.flatMap{(1...Self.late).contains(elapsed-$0) ? $0:nil}
        func due(_ period:Int,_ from:Int,_ back:Int?)->Bool {
            if let back {return ClockSnooze.due(back,at:elapsed)}
            guard let before else{return false}
            return ClockBreakStart.passed(elapsed,since:from)/period>ClockBreakStart.passed(before,since:from)/period
        }
        guard let all=ClockBreakReminder(eye:shown?.eye == true || due(eyes,from.eye,snooze.eye),
                                         stand:shown?.stand == true || due(stand,from.stand,snooze.stand)),
              all != shown else{return nil}
        reminder=all
        let combined=studyBreak()
        sound=soundEnabled && before != nil && !combined
    }
}
