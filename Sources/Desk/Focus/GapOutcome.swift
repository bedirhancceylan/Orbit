import Foundation

/// The archive, not the confirmation time or the timer's configured duration,
/// defines the result. Round the sum of all work intervals only for display.
struct GapOutcome {
    let seconds:Double
    let goal:Double?
    let ended:Date
    let intervals:[DateInterval]
    let early:Bool

    init?(entry:FocusEntry,run:GapRun?) {
        guard entry.completed,entry.seconds.isFinite,entry.seconds>0,
              let end=entry.spans.last?.end,entry.spans.allSatisfy(\.valid) else {return nil}
        let verified=run.flatMap{$0.widget==entry.widget && $0.id==entry.id ? $0:nil}
        seconds=entry.seconds
        let target:Double?=verified.flatMap{$0.unknownGoal==true || !$0.target.isFinite || $0.target<=0 ? nil:$0.target}
        goal=target
        intervals=entry.spans.map{DateInterval(start:$0.start,end:$0.end)}
        ended=end
        early=verified?.stoppedEarly ?? (entry.seconds<(target ?? .infinity))
    }

    /// Keep the unworked part of the accepted goal. Neither a confirmation
    /// delay nor a pause after the last work interval extends this outline.
    var selectedEnd:Date {
        guard early,let goal else {return ended}
        return ended+max(0,goal-seconds)
    }

    static func amount(_ seconds:Double,precise:Bool=false) -> String {
        guard seconds.isFinite,seconds>0,seconds<Double(Int.max) else {return ""}
        let whole=Int(seconds)
        if whole==0 {return orbitText("<1 sn","<1 sec")}
        if whole<60 {return orbitText("\(whole) sn","\(whole) sec")}
        let minutes=OrbitFormat.current.minutes(whole/60),tail=whole%60
        if precise && tail>0 {return minutes+orbitText(" \(tail) sn"," \(tail) sec")}
        return minutes
    }

    static func confirm(_ seconds:Double) -> String {
        let value=amount(seconds)
        guard !value.isEmpty else {return orbitText("Bitir","End")}
        return orbitText("\(value) kaydet","Save \(value)")
    }

    var title:String {
        let value=Self.amount(seconds)
        if early {return orbitText("\(value) odak","\(value) focus")}
        return orbitText("\(value) tamamlandı","\(value) complete")
    }

    var goalLabel:String {
        guard let goal else {return ""}
        let value=Self.amount(goal,precise:true)
        return orbitText("Hedef \(value)","Goal \(value)")
    }

    func details(twelveHour:Bool)->[String] {
        let format=OrbitFormat.current
        func range(_ a:Date,_ b:Date)->String {
            format.time(a,twelveHour:twelveHour,seconds:true)+" – "+format.time(b,twelveHour:twelveHour,seconds:true)
        }
        let focus=orbitText("Odak ","Focus ")+Self.amount(seconds,precise:true)
        var lines=[range(intervals[0].start,ended),[goalLabel,focus].filter{!$0.isEmpty}.joined(separator:" · ")]
        for (a,b) in zip(intervals,intervals.dropFirst()) where b.start>a.end {
            lines.append(orbitText("Duraklama ","Pause ")+range(a.end,b.start))
        }
        return lines
    }
}
