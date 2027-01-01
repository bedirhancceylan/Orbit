import SwiftUI

/// Where a date stands in its year, counted in days.
struct YearReading:Equatable {
    let days:Int
    /// The first of January is 1.
    let today:Int
    /// The empty places before the first day, because every column is a week of this calendar.
    let lead:Int
    /// Whole days after this one. Nothing is left on the last day.
    var left:Int {days-today}
    var weeks:Int {(lead+days+6)/7}

    init?(_ now:Date,calendar:Calendar) {
        guard let year=calendar.dateInterval(of:.year,for:now),let days=calendar.range(of:.day,in:.year,for:now)?.count,
              let today=calendar.ordinality(of:.day,in:.year,for:now),today>=1,today<=days else {return nil}
        self.days=days
        self.today=today
        lead=(calendar.component(.weekday,from:year.start)-calendar.firstWeekday+7)%7
    }
    /// The middle of a day that is counted from nought. The dots of the first and the last week touch the two edges.
    func place(_ day:Int,dot:CGFloat,in width:CGFloat)->CGPoint {
        let slot=day+lead,step=pitch(dot,in:width)
        return CGPoint(x:dot/2+CGFloat(slot/7)*step,y:dot/2+CGFloat(slot%7)*step)
    }
    func pitch(_ dot:CGFloat,in width:CGFloat)->CGFloat {(width-dot)/CGFloat(max(1,weeks-1))}
}

/// The year leads with the days that are left and with a picture of all its days. Month, week and day follow in one line.
/// Every one of the four opens its start, its end and what is left of it.
struct ClockYearFace:View {
    typealias C=ClockInk
    let now:Date
    let calendar:Calendar
    let twelveHour:Bool
    /// Somebody can see the card. It arrives then, and nothing of it moves before.
    let seen:Bool
    let moving:Bool

    var body:some View {
        Arriving(ready:seen) {run in
            VStack(spacing:0) {
                year(run)
                Spacer(minLength:0)
                HStack(spacing:16) {
                    part(.month,orbitText("Ay","Month"),0,run)
                    part(.weekOfYear,orbitText("Hafta","Week"),1,run)
                    part(.day,orbitText("Gün","Day"),2,run)
                }
            }
            // The digits begin seven points below the box of their line.
            .padding(.horizontal,4).padding(.top,-3).padding(.bottom,4)
        }
    }
    private func share(_ span:DateInterval?)->Double? {
        guard let span,span.duration>0 else {return nil}
        return now.timeIntervalSince(span.start)/span.duration
    }
    private func year(_ run:Double)->some View {
        let span=calendar.dateInterval(of:.year,for:now),passed=share(span),label=orbitText("Yıl","Year")
        let reading=YearReading(now,calendar:calendar)
        let unit=orbitText("gün kaldı",reading?.left==1 ? "day left":"days left")
        let count=reading.map {String($0.left)+" "+unit},value=[passed.map(C.percent),count].compactMap {$0}.joined(separator:", ")
        return ClockPeriodButton(label:label,value:value,span:passed==nil ? nil:span,now:now,twelveHour:twelveHour,moving:moving) {over in
            VStack(alignment:.leading,spacing:8) {
                HStack(alignment:.firstTextBaseline,spacing:6) {
                    if let reading {
                        CardNumber(run:run,value:Double(reading.left),unit:unit,color:C.white,quiet:C.gray) {OrbitFormat.current.number($0)}
                    }
                    Spacer(minLength:0)
                    PeriodWords(run:run,index:1,label:label,share:passed,over:over,moving:moving)
                }
                if let reading {YearDays(run:run,reading:reading,moving:moving).frame(height:36)}
            }
        }
    }
    private func part(_ unit:Calendar.Component,_ label:String,_ index:Int,_ run:Double)->some View {
        let span=calendar.dateInterval(of:unit,for:now),passed=share(span)
        return ClockPeriodButton(label:label,value:passed.map(C.percent) ?? "",span:passed==nil ? nil:span,now:now,twelveHour:twelveHour,moving:moving) {over in
            VStack(spacing:8) {
                PeriodWords(run:run,index:index+1,label:label,share:passed,over:over,moving:moving,wide:true).frame(height:16)
                PeriodBar(share:passed ?? 0,run:run,index:index+1).frame(height:4)
                    // In between the end of the bar moves less than a point in a minute.
                    .animation(CardLook.travel(reduced:!moving),value:span)
            }
        }
    }
}

/// The name of a period and how much of it has passed. The digits that differ roll on.
private struct PeriodWords:View,Animatable {
    var run:Double
    let index:Int
    let label:String
    let share:Double?
    let over:Bool
    let moving:Bool
    /// The name stands at the left end of its column and the number at the right one.
    var wide=false
    var animatableData:Double {
        get {run}
        set {run=newValue}
    }
    var body:some View {
        HStack(alignment:.firstTextBaseline,spacing:4) {
            Text(label).cardText(.note,over ? ClockInk.white:ClockInk.gray)
            if wide {Spacer(minLength:0)}
            if let share {
                RollingDigits(text:ClockInk.percent(share),height:16,down:false,still:!moving)
                    .font(CardLook.Role.label.font).monospacedDigit().lineLimit(1).fixedSize().foregroundStyle(ClockInk.white)
            }
        }.opacity(CardArrival.share(run,index,of:4))
    }
}

/// How much of a period has passed. It grows from the left while the card arrives.
private struct PeriodBar:View,Animatable {
    var share:Double
    var run:Double
    let index:Int
    var animatableData:AnimatablePair<Double,Double> {
        get {.init(share,run)}
        set {(share,run)=(newValue.first,newValue.second)}
    }
    var body:some View {
        ZStack {
            Rectangle().fill(ClockInk.track)
            Rectangle().fill(ClockInk.gray).scaleEffect(x:CGFloat(min(1,max(0,share))*CardArrival.share(run,index,of:4)),anchor:.leading)
        }.clipShape(RoundedRectangle(cornerRadius:2,style:.continuous)).accessibilityHidden(true)
    }
}

/// All days of the year, one dot each and one column for every week. They fill once up to today, which then breathes once.
/// It does so again when a new day begins.
struct YearDays:View {
    /// Where the arrival of the card stands.
    let run:Double
    let reading:YearReading
    let moving:Bool
    @State private var breaths=0.0
    var body:some View {
        YearDots(run:run,breaths:breaths,reading:reading)
            .onChange(of:reading) {
                withAnimation(CardLook.motion(.arrive,reduced:!moving)) {breaths+=1}
            }.accessibilityHidden(true)
    }
}

struct YearDots:View,Animatable {
    static let dot:CGFloat=3.5
    var run:Double
    var breaths:Double
    let reading:YearReading
    var animatableData:AnimatablePair<Double,Double> {
        get {.init(run,breaths)}
        set {(run,breaths)=(newValue.first,newValue.second)}
    }
    /// How many of the days before today are filled. The number leads and they follow it.
    nonisolated static func filled(_ passed:Int,run:Double)->Int {
        min(passed,max(0,Int((Double(passed)*CardArrival.share(run,1,of:3)).rounded())))
    }
    /// The size of today. It grows once at the end of an arrival and once with every new day, and it is at rest in between.
    nonisolated static func breath(run:Double,_ breaths:Double)->Double {
        let way=run<1 ? CardArrival.share(run,2,of:3):breaths-breaths.rounded(.down)
        return 1+0.8*sin(.pi*way)
    }
    var body:some View {
        GeometryReader {room in
            let width=room.size.width,dot=Self.dot,passed=reading.today-1,filled=Self.filled(passed,run:run)
            Canvas {context,_ in
                func path(_ days:Range<Int>)->Path {
                    var path=Path()
                    for day in days {
                        let middle=reading.place(day,dot:dot,in:width)
                        path.addEllipse(in:CGRect(x:middle.x-dot/2,y:middle.y-dot/2,width:dot,height:dot))
                    }
                    return path
                }
                context.fill(path(0..<filled),with:.color(ClockInk.gray))
                context.fill(path(filled..<reading.days),with:.color(ClockInk.track))
            }
            Circle().fill(ClockInk.mint).frame(width:dot+1,height:dot+1).scaleEffect(Self.breath(run:run,breaths))
                .opacity(CardArrival.share(run,2,of:3)).position(reading.place(passed,dot:dot,in:width))
        }
    }
}

/// One period of the card. A press opens where it starts, where it ends and what is left of it.
private struct ClockPeriodButton<Face:View>:View {
    let label:String
    let value:String
    /// Nothing for a date without this period.
    let span:DateInterval?
    let now:Date
    let twelveHour:Bool
    let moving:Bool
    @ViewBuilder let face:(Bool)->Face
    @State private var open=false
    @State private var over=false
    var body:some View {
        Button {open=true} label:{face(over || open).contentShape(Rectangle())}
            .disabled(span==nil).onHover {over=$0}
            .animation(CardLook.motion(.press,reduced:!moving),value:over || open)
            .accessibilityLabel(label).accessibilityValue(value)
            .popover(isPresented:$open) {
                if let span {
                    let minutes=max(0,Int(ceil(span.end.timeIntervalSince(now)/60)))
                    VStack(alignment:.leading,spacing:12) {
                        Text(label).font(.headline)
                        LabeledContent(orbitText("Başlangıç","Start"),value:date(span.start))
                        LabeledContent(orbitText("Bitiş","End"),value:date(span.end))
                        Divider()
                        LabeledContent(orbitText("Kalan","Remaining"),value:ClockInk.duration(minutes))
                    }.monospacedDigit().clockPanel(width:310)
                }
            }
    }
    private func date(_ instant:Date)->String {
        OrbitFormat.current.date(instant,template:"d MMM y")+" · "+OrbitFormat.current.time(instant,twelveHour:twelveHour)
    }
}
