import SwiftUI

/// The entries of today on one line. It begins with the first of them, or with now, and holds six hours at least.
struct CampusDayLine:Equatable {
    struct Part:Identifiable,Equatable {
        let id:String
        /// Shares of the line.
        let start:Double
        let end:Double
        let kind:CampusCategory
        let over:Bool
    }
    let from:Date
    let to:Date
    let parts:[Part]

    /// Nothing for a day without an entry that has a time.
    init?(_ events:[CampusEvent],at now:Date,calendar:Calendar = .autoupdatingCurrent) {
        guard let day=calendar.dateInterval(of:.day,for:now) else {return nil}
        var seen=Set<String>()
        let today=events.filter {!$0.allDay && day.start<=$0.start && $0.start<day.end && seen.insert($0.id).inserted}.sorted {$0.start<$1.start}
        guard let first=today.first else {return nil}
        let last=min(day.end,today.map(\.end).max() ?? now)
        let low=floor(min(now,first.start).timeIntervalSince(day.start)/3600)
        let high=ceil(max(now,last).timeIntervalSince(day.start)/3600)
        let length=min(day.duration,max(6,high-low)*3600)
        let start=min(day.end-length,day.start+low*3600)
        from=start
        to=start+length
        parts=today.map {event in
            func share(_ date:Date) -> Double {min(1,max(0,date.timeIntervalSince(start)/length))}
            return Part(id:event.id,start:share(event.start),end:share(max(event.start,event.end)),kind:event.kind,over:!event.active(at:now))
        }
    }
    func place(_ date:Date) -> Double {min(1,max(0,date.timeIntervalSince(from)/to.timeIntervalSince(from)))}
}

/// The line draws itself from left to right. Then only the mark of now goes on.
struct CampusDayBand:View,Animatable {
    let line:CampusDayLine
    var now:Double
    var run=1.0
    var animatableData:AnimatablePair<Double,Double> {
        get {.init(now,run)}
        set {(now,run)=(newValue.first,newValue.second)}
    }
    var body:some View {
        VStack(spacing:4) {
            GeometryReader {room in
                let width=room.size.width
                ZStack(alignment:.leading) {
                    Capsule().fill(.white.opacity(0.1)).frame(height:2)
                    ForEach(line.parts) {part in
                        RoundedRectangle(cornerRadius:3,style:.continuous).fill(part.kind.accent.opacity(part.over ? 0.35:1))
                            .frame(width:max(4,width*CGFloat(part.end-part.start)),height:12)
                            .offset(x:min(width-4,width*CGFloat(part.start)))
                    }
                    NowMark(value:room.size.height/2).offset(x:width*CGFloat(now)-4)
                }.frame(height:room.size.height)
                    .mask {PartShape(share:CardArrival.share(run,1,of:3)).fill(.black).padding(.horizontal,-4)}
            }.frame(height:20)
            HStack(spacing:0) {
                hour(line.from)
                Spacer(minLength:0)
                hour(line.from+line.to.timeIntervalSince(line.from)/2)
                Spacer(minLength:0)
                hour(line.to)
            }
        }.accessibilityHidden(true)
    }
    private func hour(_ date:Date) -> some View {
        Text(OrbitFormat.current.time(date)).cardText(.note,InkColor.hex(CardLook.quiet))
    }
}
