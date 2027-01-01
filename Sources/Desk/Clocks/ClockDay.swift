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
    @ObservedObject var tile:Tile
    let reading:ClockDayReading
    @State private var showZone=false
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let dark=scheme == .dark
        let ink=Color.rgb(dark ? 0xf7f9fc:0x151920)
        let muted=Color.rgb(dark ? 0xbbc2cf:0x505969)
        let color=Color.rgb(dark ? 0x65e7e1:0x006d72)
        let endColor=Color.rgb(dark ? 0xc0a8ff:0x6b42b9)
        return VStack(alignment:.leading,spacing:11) {
            HStack(spacing:8) {
                Button {showZone=true} label:{
                    HStack(spacing:4) {
                        ViewThatFits(in:.horizontal) {
                            Text(reading.dateLabel).fixedSize()
                            Text(OrbitFormat.current.date(reading.date,zone:reading.calendar.timeZone,template:"EEE d MMM"))
                                .lineLimit(1).minimumScaleFactor(0.78)
                        }
                        Image(systemName:"chevron.down").font(.system(size:9,weight:.bold))
                    }.frame(height:26).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(orbitText("Saat dilimi","Time zone"))
                .accessibilityHint(orbitText("Saat dilimini değiştir","Change time zone"))
                .popover(isPresented:$showZone) {
                    ClockDayChooser(tile:tile,date:reading.date)
                }
                Spacer(minLength:0)
                if let city=reading.zoneName {
                    Text(city).font(.system(size:12,weight:.semibold)).foregroundStyle(color)
                        .lineLimit(1).minimumScaleFactor(0.74).frame(maxWidth:85,alignment:.trailing)
                }
                Text(reading.time).monospacedDigit().fixedSize()
            }.font(.system(size:15,weight:.medium)).foregroundStyle(muted)
            if reading.hours>0 {
            HStack(spacing:10) {
                VStack(alignment:.leading,spacing:1) {
                    Text(reading.percent).font(.system(size:49,weight:.semibold)).tracking(-1.6)
                        .monospacedDigit().foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.74)
                        .accessibilityLabel(reading.summary)
                    Text(reading.timeLeft).font(.system(size:15,weight:.medium)).monospacedDigit()
                        .foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.79)
                }.frame(maxWidth:.infinity,alignment:.leading)
                Canvas {ctx,size in
                    let origin=CGPoint(x:size.width/2,y:size.height-7)
                    let radius=min(size.width/2-7,size.height-14)
                    func point(_ amount:Double)->CGPoint {
                        CGPoint(x:origin.x-radius*cos(amount * .pi),y:origin.y-radius*sin(amount * .pi))
                    }
                    func arc(_ fraction:Double)->Path {
                        var path=Path()
                        path.addArc(center:origin,radius:radius,startAngle:.degrees(180),
                                    endAngle:.degrees(180+180*fraction),clockwise:false)
                        return path
                    }
                    let stroke=StrokeStyle(lineWidth:5,lineCap:.round)
                    ctx.stroke(arc(1),with:.color(muted.opacity(0.27)),style:stroke)
                    if reading.fraction>0 {
                        let gradient=Gradient(colors:[color,endColor])
                        ctx.stroke(arc(reading.fraction),with:.linearGradient(gradient,startPoint:point(0),endPoint:point(1)),style:stroke)
                    }
                    let cursor=point(reading.fraction)
                    let disc=Path(ellipseIn:CGRect(x:cursor.x-5.3,y:cursor.y-5.3,width:10.6,height:10.6))
                    ctx.fill(disc,with:.color(ink))
                    ctx.stroke(disc,with:.color(Color.rgb(dark ? CardLook.ground:0xffffff)),lineWidth:1.5)
                }.frame(width:142,height:82).accessibilityHidden(true)
            }
            }
        }.padding(.horizontal,4)
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.willSleepNotification)) {_ in showZone=false}
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)) {_ in showZone=false}
            .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsLocked"))) {_ in showZone=false}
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
