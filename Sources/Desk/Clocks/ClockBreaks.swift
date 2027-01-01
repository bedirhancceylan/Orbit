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
    /// A break that was taken needs no second call.
    static func finish(_ reminder:ClockBreakReminder,_ options:inout [String:String]) {
        if reminder.eye {options[keys[0]]=nil}
        if reminder.stand {options[keys[1]]=nil}
    }
    /// A clock that was set back would move the reminder hours away. It comes at once then.
    static func due(_ back:Int,at elapsed:Int)->Bool {elapsed>=back || back-elapsed>length+60}
}

/// What the card says about the next reminder of one kind.
struct ClockBreakWait:Equatable {
    let left:Int
    let length:Int
    let snoozed:Bool
    init(elapsed:Int,period:Int,back:Int?) {
        if let back {
            left=ClockSnooze.due(back,at:elapsed) ? 0:back-elapsed
            length=ClockSnooze.length
        } else {
            left=period-elapsed%period
            length=period
        }
        snoozed=back != nil
    }
    var fraction:Double {min(1,max(0,1-Double(left)/Double(length)))}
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
    /// Everything that is due now, with what already stands on the card.
    let reminder:ClockBreakReminder
    let sound:Bool
    init?(previous:Int?,elapsed:Int,eyes:Int,stand:Int,active:Bool,snooze:ClockSnooze = .init(),
          shown:ClockBreakReminder?=nil,soundEnabled:Bool,studyBreak:@autoclosure ()->Bool) {
        guard active,elapsed>0,eyes>0,stand>0 else{return nil}
        let seen=previous==elapsed-1
        func due(_ period:Int,_ back:Int?)->Bool {
            if let back {return ClockSnooze.due(back,at:elapsed)}
            return seen && elapsed%period==0
        }
        guard let all=ClockBreakReminder(eye:shown?.eye == true || due(eyes,snooze.eye),
                                         stand:shown?.stand == true || due(stand,snooze.stand)),
              all != shown else{return nil}
        reminder=all
        let combined=studyBreak()
        sound=soundEnabled && seen && !combined
    }
}
