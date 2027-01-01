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
    /// The town that a person chose. Its name counts, not the one of its zone.
    let town:ClockTowns.Town?
    init(date:Date,zone:String?=nil,twelveHour:String?=nil) {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=zone.map(ClockTowns.zone).flatMap(TimeZone.init(identifier:)) ?? .autoupdatingCurrent
        self.init(date:date,calendar:calendar,twelveHour:twelveHour,town:zone.flatMap(ClockTowns.town))
    }
    init(date:Date,calendar:Calendar,twelveHour:String?=nil,town:ClockTowns.Town?=nil) {
        self.town=town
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
        if let town {return town.name}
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

struct ClockDayFace:View {
    typealias C=ClockInk
    @ObservedObject var tile:Tile
    let reading:ClockDayReading
    @State private var showZone=false
    /// Somebody can see the card. It arrives then, and nothing of it moves before.
    @State private var seen=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        Arriving(ready:seen) {run in
            VStack(spacing:0) {
                header.frame(height:16)
                Spacer(minLength:0)
                if reading.hours>0 {
                    HStack(alignment:.bottom,spacing:8) {
                        amount(run).frame(maxWidth:.infinity,alignment:.leading)
                        ClockDayArc(fraction:reading.fraction,run:run)
                            .animation(CardLook.travel(reduced:reduced || !seen),value:reading.fraction)
                    }
                }
            }.padding(.top,-3).frame(height:128).padding(.horizontal,4)
        }
        .background {if !tile.isPreview {MeterVisibility(visible:$seen).accessibilityHidden(true)}}
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.willSleepNotification)) {_ in showZone=false}
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)) {_ in showZone=false}
            .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsLocked"))) {_ in showZone=false}
    }
    private var header:some View {
        HStack(spacing:8) {
            Button {showZone=true} label:{
                HStack(spacing:4) {
                    ViewThatFits(in:.horizontal) {
                        Text(reading.dateLabel).fixedSize()
                        Text(OrbitFormat.current.date(reading.date,zone:reading.calendar.timeZone,template:"EEE d MMM"))
                            .lineLimit(1).minimumScaleFactor(0.78)
                    }
                    Image(systemName:"chevron.down").font(.system(size:9,weight:.medium))
                }.cardText(.label,C.gray).frame(height:26).contentShape(Rectangle())
            }
            .buttonStyle(CardPress())
            .help(orbitText("Saat dilimi","Time zone"))
            .accessibilityHint(orbitText("Saat dilimini değiştir","Change time zone"))
            .popover(isPresented:$showZone) {
                ClockDayChooser(tile:tile,date:reading.date)
            }
            Spacer(minLength:0)
            if let city=reading.zoneName {
                Text(city).cardText(.label,C.gray,minimum:0.74).frame(maxWidth:85,alignment:.trailing)
            }
            Text(reading.time).cardText(.label,C.white).fixedSize()
        }
    }
    private func amount(_ run:Double)->some View {
        VStack(alignment:.leading,spacing:8) {
            CardNumber(run:run,value:Double(reading.roundedPercent),unit:"%",unitFirst:!OrbitFormat.current.english,
                       color:C.white,quiet:C.gray) {OrbitFormat.current.number($0)}
                .accessibilityElement(children:.ignore).accessibilityLabel(reading.summary)
            // The last line of text ends where the arc beside it ends.
            Text(reading.timeLeft).cardText(.label,C.gray).padding(.bottom,-4)
        }
    }
}

/// The day as half a circle, from midnight on the left to midnight on the right, with the mark of now.
struct ClockDayArc:View,Animatable {
    var fraction:Double
    /// The number leads and the day follows it.
    var run=1.0
    static let size=CGSize(width:136,height:72)
    var animatableData:AnimatablePair<Double,Double> {
        get {.init(fraction,run)}
        set {(fraction,run)=(newValue.first,newValue.second)}
    }
    /// How much of the arc is filled. Another time zone lets the mark travel, and it never leaves the day.
    nonisolated static func share(_ fraction:Double,run:Double)->Double {
        min(1,max(0,fraction))*CardArrival.share(run,1,of:3)
    }
    var body:some View {
        let share=Self.share(fraction,run:run),line=StrokeStyle(lineWidth:4,lineCap:.round)
        ZStack {
            HalfCircle().stroke(ClockInk.track,style:line)
            HalfCircle().trim(from:0,to:share).stroke(ClockInk.gray,style:line)
            // The line of the mark crosses the arc towards the middle, its dot lies on it.
            NowMark(value:2,color:ClockInk.mint,line:ClockInk.white).frame(height:16).offset(y:-60)
                .rotationEffect(.degrees(180*share-90)).position(x:68,y:68)
        }.frame(width:Self.size.width,height:Self.size.height).accessibilityHidden(true)
    }
    private struct HalfCircle:Shape {
        func path(in rect:CGRect)->Path {
            var path=Path()
            path.addArc(center:CGPoint(x:rect.midX,y:rect.maxY-4),radius:rect.width/2-2,
                        startAngle:.degrees(180),endAngle:.degrees(360),clockwise:false)
            return path
        }
    }
}

extension ClockDayReading {
    /// Select actual rise/set events falling inside the displayed civil day.
    /// Profile coordinates and the chosen clock can be far apart, even across
    /// the date line. Never infer a city time zone from coordinates.
    func daylight(_ place:ForecastPlace)->(rise:Date?,set:Date?) {
        guard place.isValid,let day=calendar.dateInterval(of:.day,for:date) else{return (nil,nil)}
        let noon=calendar.date(bySettingHour:12,minute:0,second:0,of:date) ?? day.start+day.duration/2
        let solarDate=noon+place.longitude*240
        var rise:Date?,set:Date?
        for offset in -1...1 {
            let sun=ClockSun(solarDate+Double(offset)*86400)
            guard let crossing=sun.interval(place.latitude,place.longitude) else{continue}
            if crossing.start >= day.start && crossing.start < day.end && rise==nil {rise=crossing.start}
            if crossing.end >= day.start && crossing.end < day.end && set==nil {set=crossing.end}
        }
        return (rise,set)
    }
}

extension Tile {
    /// The place whose clock a card follows, empty for the clock of this Mac.
    var dayPlace:Binding<String> {
        Binding(get:{
            let saved=ClockTowns.day(self.options) ?? ""
            return TimeZone(identifier:ClockTowns.zone(saved)) == nil ? "":saved
        },set:{ClockTowns.setDay($0,&self.options)})
    }
}

/// The clock of this Mac and every city, with a search above them.
struct ClockZoneList:View {
    @Binding var zone:String
    let date:Date
    let twelveHour:String?
    let local:String
    @State private var query=""
    var body:some View {
        let ids=OverlapCity.matches(query,excluding:"")
        VStack(alignment:.leading,spacing:12) {
            TextField(orbitText("Şehir ara","Find a city"),text:$query)
                .textFieldStyle(.roundedBorder)
            VStack(spacing:4) {
                choice("",local)
                Divider()
                ScrollView {
                    LazyVStack(spacing:1) {
                        if ids.isEmpty {
                            Text(orbitText("Şehir bulunamadı","No city found"))
                                .foregroundStyle(.secondary).padding(.top,14)
                        }
                        ForEach(ids,id:\.self) {id in choice(id,OverlapCity.label(id))}
                    }.padding(.trailing,8)
                }.frame(height:154)
            }
        }
    }

    private func choice(_ id:String,_ title:String)->some View {
        Button {zone=id} label:{
            HStack(spacing:7) {
                Image(systemName:"checkmark").font(.system(size:11,weight:.bold))
                    .foregroundStyle(Color.accentColor).opacity(id==zone ? 1:0)
                Text(title).lineLimit(1).minimumScaleFactor(0.75)
                Spacer()
                Text(ClockDayReading(date:date,zone:id,twelveHour:twelveHour).time)
                    .monospacedDigit().foregroundStyle(.secondary)
            }.padding(.horizontal,7).frame(height:29)
                .background(.primary.opacity(id==zone ? 0.08:0),in:RoundedRectangle(cornerRadius:7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(id==zone ? .isSelected:[])
    }
}

struct ClockDayChooser:View {
    @ObservedObject var tile:Tile
    let date:Date
    @State private var zone:String
    @Environment(\.dismiss) private var dismiss

    init(tile:Tile,date:Date) {
        self.tile=tile
        self.date=date
        _zone=State(initialValue:tile.dayPlace.wrappedValue)
    }

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Text(orbitText("Saat dilimi","Time zone")).font(.headline)
            ClockZoneList(zone:$zone,date:date,twelveHour:tile.options["12h"],local:orbitText("Yerel saat","Local time"))
            if let place=tile.desktop?.current.savedPlace,place.isValid {
                Divider()
                daylight(place)
            }
            HStack {
                Text(zone.isEmpty ? orbitText("Yerel saat","Local time"):OverlapCity.label(zone))
                    .foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength:8)
                Button(orbitText("Vazgeç","Cancel")) {dismiss()}
                    .keyboardShortcut(.cancelAction)
                Button(orbitText("Uygula","Apply")) {
                    tile.dayPlace.wrappedValue=zone
                    dismiss()
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }.buttonStyle(.automatic).padding(16).frame(width:312)
    }

    private func daylight(_ place:ForecastPlace)->some View {
        let reading=ClockDayReading(date:date,zone:zone,twelveHour:tile.options["12h"])
        let events=reading.daylight(place)
        let timeZone=reading.calendar.timeZone
        func label(_ event:Date)->String {
            ClockSolarDisplay.label(event,relativeTo:date,zone:timeZone,
                                    twelveHour:OrbitFormat.current.usesTwelveHour(tile.options["12h"]))
        }
        return VStack(alignment:.leading,spacing:5) {
            Text(orbitText("Gün ışığı","Daylight")+" · "+place.displayName)
                .font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.middle)
            Text(reading.dateLabel+" · "+(reading.town?.name ?? OverlapCity.label(reading.calendar.timeZone.identifier)))
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            HStack {
                Label(events.rise.map(label) ?? "—",systemImage:"sunrise.fill")
                    .accessibilityLabel(orbitText("Doğuş","Sunrise"))
                    .accessibilityValue(events.rise.map(label) ?? "—")
                Spacer()
                Label(events.set.map(label) ?? "—",systemImage:"sunset.fill")
                    .accessibilityLabel(orbitText("Batış","Sunset"))
                    .accessibilityValue(events.set.map(label) ?? "—")
            }.monospacedDigit().font(.callout.weight(.medium))
            if let offsets=ClockSolarDisplay.offsets(events.rise,events.set,zone:timeZone) {
                Text(offsets).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
