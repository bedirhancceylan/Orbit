import SwiftUI

struct ClockPlace:Identifiable {
    let name: String
    let zone: TimeZone
    let lat: Double
    let lon: Double
    var id: String { name }
    private static let names=[
        "İstanbul":"Istanbul","İzmir":"Izmir","Londra":"London","Roma":"Rome","Kahire":"Cairo",
        "Yeni Delhi":"New Delhi","Seul":"Seoul","Singapur":"Singapore","Sidney":"Sydney"
    ]
    var title:String {
        guard let preset=Self.places.first(where:{$0.zone==zone && $0.lat==lat && $0.lon==lon}),
              name==preset.name || name==Self.names[preset.name] else{return name}
        return orbitText(preset.name,Self.names[preset.name] ?? preset.name)
    }
    var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        return cal
    }

    init(_ name: String, _ zone: String, _ lat: Double, _ lon: Double) {
        self.name = name
        self.zone = TimeZone(identifier: zone) ?? .gmt
        self.lat = lat
        self.lon = lon
    }

    static let places = [
        ClockPlace("İstanbul","Europe/Istanbul",41.01,28.98),
        ClockPlace("Ankara","Europe/Istanbul",39.93,32.86),
        ClockPlace("İzmir","Europe/Istanbul",38.42,27.14),
        ClockPlace("Antalya","Europe/Istanbul",36.89,30.71),
        ClockPlace("Bursa","Europe/Istanbul",40.19,29.06),
        ClockPlace("Trabzon","Europe/Istanbul",41.0,39.72),
        ClockPlace("Londra","Europe/London",51.51,-0.12),
        ClockPlace("Paris","Europe/Paris",48.86,2.35),
        ClockPlace("Berlin","Europe/Berlin",52.52,13.4),
        ClockPlace("Roma","Europe/Rome",41.9,12.5),
        ClockPlace("New York","America/New_York",40.71,-74.01),
        ClockPlace("San Francisco","America/Los_Angeles",37.77,-122.42),
        ClockPlace("São Paulo","America/Sao_Paulo",-23.55,-46.63),
        ClockPlace("Kahire","Africa/Cairo",30.04,31.24),
        ClockPlace("Cape Town","Africa/Johannesburg",-33.92,18.42),
        ClockPlace("Dubai","Asia/Dubai",25.2,55.27),
        ClockPlace("Yeni Delhi","Asia/Kolkata",28.61,77.21),
        ClockPlace("Tokyo","Asia/Tokyo",35.68,139.69),
        ClockPlace("Seul","Asia/Seoul",37.57,126.98),
        ClockPlace("Singapur","Asia/Singapore",1.35,103.82),
        ClockPlace("Sidney","Australia/Sydney",-33.87,151.21)
    ]
    static func resolve(_ options:[String:String])->ClockPlace? {
        if options["skyZone"] != nil || options["skyCoordinates"] != nil {
            guard let id=options["skyZone"],TimeZone(identifier:id) != nil,
                  let point=ForecastPlace.parse(options["skyCoordinates"] ?? "",name:options["city"] ?? ""),
                  point.isValid else{return nil}
            return ClockPlace(point.displayName,id,point.latitude,point.longitude)
        }
        guard let legacy=options["city"] else{return places.first}
        return places.first{$0.name==legacy || names[$0.name]==legacy}
    }
    static func selecting(_ match:PlaceMatch,in current:[String:String])->[String:String]? {
        guard let zone=match.zone,TimeZone(identifier:zone) != nil,match.place.isValid else{return nil}
        var updated=current
        updated["city"]=match.place.displayName
        updated["skyZone"]=zone
        updated["skyCoordinates"]=match.place.coordinates
        return updated
    }
}

// Project the same instant onto each civil calendar. Subtracting the UTC
// offsets alone cannot determine whether either city has crossed midnight.
struct ClockMapDay {
    let difference:Int
    let fullDate:String

    init(at instant:Date,in zone:TimeZone,relativeTo local:TimeZone) {
        func day(_ location:TimeZone)->Int {
            let offset=Double(location.secondsFromGMT(for:instant))
            return Int(floor((instant.timeIntervalSince1970+offset)/86_400))
        }
        difference=day(zone)-day(local)
        fullDate=OrbitFormat.current.date(instant,zone:zone,template:"EEEE d MMMM y")
    }

    var badge:String? {
        switch difference {
        case 0:return nil
        case -1:return orbitText("Dün","Yesterday")
        case 1:return orbitText("Yarın","Tomorrow")
        default:return (difference>0 ? "+":"−")+String(abs(difference))+orbitText(" gün"," days")
        }
    }
}

/// Around midnight the daylight on the arc can belong to the preceding or following solar day.
struct ClockSolarReading {
    let next:ClockNextSun?
    let span:DateInterval
    let previous:DateInterval?
    let day:DateInterval?
    let twilight:DateInterval?
    var shown:ClockSolarDisplay {ClockSolarDisplay(span)}

    init?(_ now:Date,sky:ClockSun,city:ClockPlace) {
        guard let today=sky.interval(city.lat,city.lon) else{return nil}
        let yesterday=ClockSun(sky.date-86_400),tomorrow=ClockSun(sky.date+86_400)
        let before=yesterday.interval(city.lat,city.lon),after=tomorrow.interval(city.lat,city.lon)
        next=ClockNextSun(now,yesterday:before,today:today,tomorrow:after)
        span=next?.light ?? today

        let selected:ClockSun
        if span==before {
            selected=yesterday
            previous=ClockSun(yesterday.date-86_400).interval(city.lat,city.lon)
        } else if span==after {
            selected=tomorrow
            previous=today
        } else {
            selected=sky
            previous=before
        }
        day=selected.interval(city.lat,city.lon,altitude:6)
        twilight=selected.interval(city.lat,city.lon,altitude:-4)
    }
}

extension ClockTile {
    @ViewBuilder func skyCard(_ now:Date)->some View {
        if let city=ClockPlace.resolve(tile.options) {
            switch tile.kind {
            case .sun:Arriving(ready:true) {run in sun(now,city:city,run:run)}
            case .moon:Arriving(ready:true) {run in moon(now,city:city,run:run)}
            case .map:map(now,city:city)
            default:EmptyView()
            }
        } else {
            VStack(spacing:14) {
                Image(systemName:"location.slash").font(.system(size:34)).foregroundStyle(C.gray)
                Text(orbitText("Şehir bulunamadı","City unavailable")).clockType(18)
                placeMenu(nil)
            }
        }
    }

    private func placeMenu(_ city:ClockPlace?)->some View {
        // The same sign, name and arrow as on every card of a place.
        Button {showOptions=true} label:{
            HStack(spacing:6) {
                Image(systemName:"location.fill").font(.system(size:12,weight:.semibold)).foregroundStyle(C.ice)
                Text(city?.title ?? orbitText("Şehir seç","Choose city")).clockType(15,C.white,.semibold,minimum:0.9)
                Image(systemName:"chevron.down").font(.system(size:11,weight:.semibold)).foregroundStyle(C.gray)
            }.frame(height:32).contentShape(Rectangle())
        }
        .help(orbitText("Bu kart için şehir seç","Choose the city for this card"))
        .popover(isPresented:$showOptions) {
            let current=city.map{ForecastPlace(name:$0.title,latitude:$0.lat,longitude:$0.lon)}
            let shortcuts=ClockPlace.places.map {
                PlaceMatch(place:.init(name:$0.title,latitude:$0.lat,longitude:$0.lon),
                           region:$0.zone.identifier,zone:$0.zone.identifier)
            }
            VStack(alignment:.leading,spacing:0) {
                Text(orbitText("Bu kart","This card")).font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary).padding(.horizontal,17).padding(.top,13)
                PlaceBrowser(current:current,shortcuts:shortcuts,needsZone:true) {match in
                    guard live,let next=ClockPlace.selecting(match,in:tile.options) else{return}
                    tile.options=next
                    showOptions=false
                } close:{showOptions=false}
            }.buttonStyle(.automatic)
        }
    }

    private func sun(_ now:Date,city:ClockPlace,run:Double)->some View {
        let noon=city.calendar.date(bySettingHour:12,minute:0,second:0,of:now) ?? now
        let solarDate=noon.addingTimeInterval(city.lon*240)
        func event(_ value:Date)->String {
            ClockSolarDisplay.label(value,relativeTo:now,zone:city.zone,twelveHour:twelveHour)
        }
        let sky=ClockSun(solarDate)
        return VStack(alignment:.leading,spacing:0) {
            HStack {
                placeMenu(city)
                Spacer(minLength:8)
                Text(time(now,zone:city.zone)).cardText(.label,C.gray).fixedSize().help(orbitText("Şehirdeki saat","Time in the city"))
            }.frame(height:32)
            if let reading=ClockSolarReading(now,sky:sky,city:city) {
                let next=reading.next,span=reading.span,shown=reading.shown
                let up=next?.light != nil
                Text(next?.words(from:now) ?? orbitText("Güneş battı","The Sun has set")).cardText(.figure,C.white,minimum:0.7).frame(height:34).padding(.top,6)
                SunWay(fraction:up ? now.timeIntervalSince(span.start)/max(1,span.duration):0,up:up,run:run)
                    .animation(CardLook.travel(reduced:!moving),value:[now,span.start]).frame(height:88).padding(.vertical,2)
                HStack(spacing:6) {
                    Image(systemName:"sunrise.fill").foregroundStyle(C.gold)
                    Text(event(span.start))
                    Spacer()
                    Text(event(span.end))
                    Image(systemName:"sunset.fill").foregroundStyle(C.gold)
                }.cardText(.title,C.white).frame(height:20).accessibilityElement(children:.ignore)
                    .accessibilityLabel(orbitText("Gün doğumu \(event(span.start)), gün batımı \(event(span.end))",
                                                  "Sunrise \(event(span.start)), sunset \(event(span.end))"))
                VStack(spacing:0) {
                    skyRow(orbitText("Gündüz","Daylight"),C.duration(shown.minutes),reading.previous.map {shown.change(from:ClockSolarDisplay($0))})
                        .help(orbitText("Bir önceki güne göre gündüz süresi farkı","Change in daylight from the preceding day")).skyPart(run,1,of:4)
                    if let day=reading.day,let twilight=reading.twilight {
                        skyRow(orbitText("Sabah altın saati","Morning golden hour"),event(twilight.start)+" – "+event(day.start)).skyPart(run,2,of:4)
                        skyRow(orbitText("Akşam altın saati","Evening golden hour"),event(day.end)+" – "+event(twilight.end)).skyPart(run,3,of:4)
                    }
                }.padding(.top,10)
                Spacer(minLength:0)
                Text(ClockSolarDisplay.offsets(span.start,span.end,zone:city.zone) ?? orbitText("Yaklaşık yerel saatler","Approximate local times"))
                    .cardText(.note,C.gray)
            } else {
                Spacer()
                let up=sky.staysUp(city.lat,city.lon)
                VStack(spacing:14) {
                    Image(systemName:up ? "sun.max.fill":"moon.stars.fill")
                        .font(.system(size:62)).foregroundStyle(up ? C.gold:C.gray)
                    Text(orbitText("Bu tarihte Güneş ufku geçmiyor","No sunrise or sunset on this date"))
                        .font(.system(size:15,weight:.medium)).foregroundStyle(C.gray).multilineTextAlignment(.center)
                }.frame(maxWidth:.infinity)
                Spacer()
            }
        }
    }

    /// One question and its answer. Every row of the sky cards stands on the same two edges.
    private func skyRow(_ title:String,_ value:String,_ extra:String?=nil)->some View {
        HStack(alignment:.firstTextBaseline,spacing:8) {
            Text(title).cardText(.label,C.gray)
            Spacer(minLength:4)
            Text(value).cardText(.label,C.white)
            if let extra {Text(extra).cardText(.label,C.gray)}
        }.frame(height:22).accessibilityElement(children:.combine)
    }

    private func moon(_ now:Date,city:ClockPlace,run:Double)->some View {
        let phase=ClockMoon(now).phase
        let lit=0.5*(1-cos(2 * .pi*phase))
        let day=city.calendar.dateInterval(of:.day,for:now) ?? DateInterval(start:now,duration:86400)
        let crossing=ClockMoon.horizon(during:day,lat:city.lat,lon:city.lon)
        let amount=OrbitFormat.current.percent(lit*100,digits:1)
        return VStack(alignment:.leading,spacing:0) {
            placeMenu(city).frame(height:32)
            HStack(spacing:16) {
                ClockMoonDisk(fraction:phase,south:city.lat<0,run:run).frame(width:108,height:108)
                    .accessibilityHidden(true)
                VStack(alignment:.leading,spacing:4) {
                    // Two lines: the longest names do not fit beside the Moon in one.
                    Text(ClockMath.moonName(phase)).font(CardLook.Role.figure.font).tracking(CardLook.Role.figure.tracking).foregroundStyle(C.white)
                        .lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal:false,vertical:true)
                    Text(amount+orbitText(" aydınlık"," illuminated")).cardText(.label,C.gray)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.padding(.top,8)
            VStack(spacing:0) {
                skyRow(orbitText("Ay doğuşu","Moonrise"),Self.crossing(crossing.rise.map {time($0,zone:city.zone)})).skyPart(run,1,of:5)
                skyRow(orbitText("Ay batışı","Moonset"),Self.crossing(crossing.set.map {time($0,zone:city.zone)})).skyPart(run,2,of:5)
                skyRow(orbitText("Sonraki dolunay","Next full moon"),monthDay(ClockMoon.next(0.5,after:now),city)).skyPart(run,3,of:5)
                skyRow(orbitText("Sonraki yeni ay","Next new moon"),monthDay(ClockMoon.next(0,after:now),city)).skyPart(run,4,of:5)
            }.padding(.top,16)
            Spacer(minLength:0)
            Text(orbitText("Yaklaşık yerel saatler","Approximate local times")).cardText(.note,C.gray)
        }
    }
    /// About once a month the Moon skips a rise or a set. The row says so in words.
    static func crossing(_ time:String?)->String {time ?? orbitText("Bugün yok","None today")}
    private func monthDay(_ date:Date,_ city:ClockPlace)->String {OrbitFormat.current.date(date,zone:city.zone,template:"d MMMM")}

    private func map(_ now:Date,city:ClockPlace)->some View {
        let sky=ClockSun(now)
        let daylight=sky.elevation(city.lat,city.lon)>0
        let local=TimeZone.current
        let selectedDay=ClockMapDay(at:now,in:city.zone,relativeTo:local)
        let clock=time(now,zone:city.zone),light=daylight ? orbitText("gündüz","daytime"):orbitText("gece","night")
        let spoken=[city.title,selectedDay.fullDate,clock,light].joined(separator:" · ")
        // The chosen city leads. This Mac and UTC stand below, because the Mac shows its own time anyway.
        return Arriving(ready:visible) {run in
            VStack(alignment:.leading,spacing:0) {
                HStack(alignment:.top,spacing:8) {
                    placeMenu(city)
                    Spacer(minLength:0)
                    mapClock(clock,daylight:daylight,badge:selectedDay.badge).accessibilityElement(children:.ignore).accessibilityLabel(spoken)
                }.frame(height:46,alignment:.top)
                ClockEarth(sky:sky,place:city,accent:C.mint,run:run).frame(width:280,height:140)
                    .background(C.plate,in:RoundedRectangle(cornerRadius:16,style:.continuous)).accessibilityHidden(true)
                mapTowns(now,local,run).padding(.top,12)
                Spacer(minLength:0)
                Text(orbitText("Bu Mac ","This Mac ")+time(now,zone:local)+" · UTC "+time(now,zone:.gmt)).cardText(.note,C.gray)
            }
        // The card already leaves 16 points around its content.
        }.padding(.horizontal,CardLook.inset-WidgetSize.inset)
    }
    /// The minutes roll on. With another city every digit that differs does.
    private func mapClock(_ clock:String,daylight:Bool,badge:String?)->some View {
        VStack(alignment:.trailing,spacing:0) {
            HStack(spacing:8) {
                Image(systemName:daylight ? "sun.max.fill":"moon.stars.fill").font(.system(size:13,weight:.medium)).foregroundStyle(C.gray)
                RollingDigits(text:clock,height:28,down:false,still:!moving).cardText(.figure,C.white,minimum:1)
            }.frame(height:30)
            Text(badge ?? "").cardText(.note,C.gray).frame(height:14)
        }.fixedSize()
    }
    private func mapTowns(_ now:Date,_ local:TimeZone,_ run:Double)->some View {
        HStack(alignment:.top,spacing:4) {
            ForEach([6,10,17],id:\.self) {i in
                let city=ClockPlace.places[i],clock=time(now,zone:city.zone)
                let day=ClockMapDay(at:now,in:city.zone,relativeTo:local)
                VStack(spacing:1) {
                    Text(city.title).cardText(.label,C.gray).frame(height:17)
                    Text(clock).cardText(.title,C.white).frame(height:22)
                    Text(day.badge ?? "").cardText(.note,C.gray).frame(height:15)
                }.frame(maxWidth:.infinity).accessibilityElement(children:.ignore)
                    .accessibilityLabel(city.title+" · "+day.fullDate+" · "+clock)
                    .sourceArrival(run,[6:1,10:2,17:3][i] ?? 1,of:4)
            }
        }
    }
}

/// One part of a card that comes in with the others as a wave. It rises by a few points while it appears.
struct SkyPart:ViewModifier,Animatable {
    var run:Double
    let index:Int,count:Int
    var animatableData:Double {get{run} set{run=newValue}}
    func body(content:Content)->some View {
        let share=CardArrival.share(run,index,of:count)
        return content.opacity(share).offset(y:6*(1-share))
    }
}
extension View {
    func skyPart(_ run:Double,_ index:Int,of count:Int)->some View {modifier(SkyPart(run:run,index:index,count:count))}
}

/// The way of the Sun over one day. It climbs to the present moment once, and a line says "now" as in every chart.
struct SunWay:View,Animatable {
    var fraction:Double
    /// The Sun stands on its way only while it is up.
    let up:Bool
    var run=1.0
    var animatableData:AnimatablePair<Double,Double> {
        get {.init(fraction,run)}
        set {
            fraction=newValue.first
            run=newValue.second
        }
    }
    /// From the sunrise at the left end of the horizon to the sunset at the right one.
    nonisolated static func point(_ place:Double,in size:CGSize)->CGPoint {
        let side=8.0,tall=Double(size.height)-side-1,wide=Double(size.width)-2*side
        return CGPoint(x:side+wide*place,y:side+tall*(1-sin(place * .pi)))
    }
    nonisolated static func path(to end:Double,in size:CGSize)->Path {
        var path=Path()
        path.move(to:point(0,in:size))
        for step in 1...90 {path.addLine(to:point(end*Double(step)/90,in:size))}
        return path
    }
    var body:some View {
        Canvas {ctx,size in
            let now=min(1,max(0,fraction*CardArrival.share(run)))
            let line=StrokeStyle(lineWidth:3,lineCap:.round)
            var ground=Path()
            ground.move(to:CGPoint(x:0,y:size.height-0.5))
            ground.addLine(to:CGPoint(x:size.width,y:size.height-0.5))
            ctx.stroke(ground,with:.color(ClockInk.track),lineWidth:1)
            ctx.stroke(Self.path(to:1,in:size),with:.color(ClockInk.track),style:line)
            guard up else {return}
            let sun=Self.point(now,in:size)
            var mark=Path()
            mark.move(to:sun)
            mark.addLine(to:CGPoint(x:sun.x,y:size.height))
            ctx.stroke(mark,with:.color(ClockInk.white.opacity(0.35)),lineWidth:1)
            if now>0 {ctx.stroke(Self.path(to:now,in:size),with:.color(ClockInk.gold),style:line)}
            let disc=Path(ellipseIn:CGRect(x:sun.x-7,y:sun.y-7,width:14,height:14))
            ctx.stroke(disc,with:.color(ClockInk.black),lineWidth:4)
            ctx.fill(disc,with:.color(ClockInk.gold))
        }.accessibilityHidden(true)
    }
}

struct ClockMoonDisk: View, Animatable {
    let fraction: Double
    let south: Bool
    /// Where the arrival of the card stands.
    var run = 1.0
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    /// The light comes once, from the side on which it stands today: the first half of the month grows out of the
    /// new Moon behind it, the second half out of the one that follows.
    nonisolated static func light(_ fraction: Double, share: Double) -> Double {
        let dark = fraction > 0.5 ? 1.0 : 0.0
        return dark + (fraction - dark) * share
    }
    var body: some View {
        let phase = Self.light(fraction, share: CardArrival.share(run))
        Canvas { context, size in
            let r = size.width / 2 - 1
            context.translateBy(x: size.width/2, y: size.height/2)
            if (fraction > 0.5) != south { context.scaleBy(x: -1, y: 1) }
            let disk = Path(ellipseIn: CGRect(x: -r,y: -r,width: 2*r,height: 2*r))
            context.fill(disk, with: .color(Color(red: 0.14,green: 0.16,blue: 0.26)))
            var lit = Path()
            lit.move(to: CGPoint(x: 0,y: -r))
            lit.addArc(center: .zero, radius: r, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            for n in 0...60 {
                let a = Double(n) * .pi / 60
                lit.addLine(to: CGPoint(x: r * sin(a) * cos(phase * 2 * .pi), y: r*cos(a)))
            }
            lit.closeSubpath()
            context.fill(lit, with: .linearGradient(Gradient(colors: [.white, Color(red:0.82,green:0.8,blue:0.68)]),
                                                    startPoint: CGPoint(x:r,y:-r),endPoint: CGPoint(x:0,y:r)))
            context.clip(to: lit)
            for i in 1...23 {
                let x = sin(Double(i*41)) * r, y = cos(Double(i*7)) * r
                let radius = Double(i%6+1) * 1.5
                context.fill(Path(ellipseIn: CGRect(x:x-radius,y:y-radius,width: 2*radius,height:2*radius)),with: .color(.gray.opacity(0.14)))
            }
        }
    }
}

struct ClockEarth: View {
    let sky: ClockSun
    let place: ClockPlace
    /// The mark of the chosen city. The land itself is neither good nor bad.
    let accent: Color
    /// Where the arrival of the card stands. The land appears from the west to the east.
    var run = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduced

    // Hand sketched continent outlines. The tile is a time display, not navigation data.
    static let land: [(Int,Int)] = {
        let shapes: [[(Int,Int)]] = [
            [(-170,66),(-154,72),(-127,69),(-109,75),(-93,72),(-79,78),(-65,70),(-83,58),(-78,52),(-65,62),(-53,48),(-75,40),(-81,26),(-98,28),(-89,20),(-77,8),(-85,8),(-105,20),(-117,33),(-126,52),(-143,59),(-169,55)],
            [(-74,79),(-28,84),(-17,74),(-42,59),(-53,66)],
            [(-80,8),(-70,12),(-58,7),(-50,0),(-34,-6),(-48,-24),(-54,-31),(-68,-55),(-74,-48),(-74,-18),(-82,-5)],
            [(-17,15),(-8,35),(10,37),(35,31),(43,11),(51,12),(40,-4),(35,-23),(27,-34),(15,-34),(10,-4),(3,5),(-12,6)],
            [(44,-13),(50,-15),(46,-26),(43,-25)],
            [(-10,36),(-9,44),(2,49),(15,55),(6,61),(24,71),(43,67),(64,70),(91,77),(115,73),(143,72),(177,67),(166,55),(155,50),(145,57),(129,35),(119,21),(107,11),(101,3),(94,20),(86,23),(77,8),(68,23),(57,25),(46,13),(36,32),(24,37),(21,43),(16,39),(8,44),(2,42)],
            [(-8,50),(-6,58),(2,55),(0,50)], [(-24,64),(-17,67),(-14,64)],
            [(130,31),(140,41),(145,44),(140,35)],
            [(99,5),(107,-5),(122,-8),(120,6),(113,7),(109,0)],
            [(130,-2),(153,-5),(145,-10),(135,-7)],
            [(112,-22),(114,-35),(129,-31),(141,-39),(154,-30),(150,-16),(142,-11),(138,-18),(131,-12)],
            [(166,-47),(172,-39),(178,-36),(175,-44)]
        ]
        var dots: [(Int,Int)] = []
        for lat in stride(from:-80,through:80,by:4) {
            for lon in stride(from:-176,through:176,by:4) where shapes.contains(where:{ holds($0,lat,lon) }) {
                dots.append((lat,lon))
            }
        }
        return dots
    }()
    /// Counts the sides to the right of the point. A corner on the row of the point belongs
    /// to one of its two sides only. A path of the system drew such rows across the oceans.
    static func holds(_ polygon: [(Int,Int)], _ lat: Int, _ lon: Int) -> Bool {
        var inside = false
        for (i,a) in polygon.enumerated() {
            let b = polygon[(i+1)%polygon.count]
            guard (a.1 > lat) != (b.1 > lat) else { continue }
            if Double(lon) < Double(a.0)+Double(lat-a.1)*Double(b.0-a.0)/Double(b.1-a.1) { inside.toggle() }
        }
        return inside
    }

    var body: some View {
        Canvas { context, size in
            func xy(_ lat: Double, _ lon: Double) -> CGPoint {
                CGPoint(x:(lon+180)/360*size.width, y:(90-lat)/180*size.height)
            }
            let poleY=sky.declination>=0 ? size.height:0
            let tangent=tan(sky.declination)
            var night=Path()
            night.move(to:CGPoint(x:0,y:poleY))
            for n in 0...720 {
                let lon=Double(n)*0.5-180
                let h=(lon-sky.longitude)*ClockSun.degree
                let angle=atan(-cos(h)/(tangent==0 ? 1e-12:tangent))
                night.addLine(to:xy(angle/ClockSun.degree,lon))
            }
            night.addLine(to:CGPoint(x:size.width,y:poleY))
            night.closeSubpath()
            context.fill(night,with:.color(Color.rgb(0x091021).opacity(0.78)))
            var dayDots=Path(),nightDots=Path()
            for (lat,lon) in Self.land {
                let p=xy(Double(lat),Double(lon))
                let area=CGRect(x:p.x-1.13,y:p.y-1.13,width:2.26,height:2.26)
                if sky.elevation(Double(lat),Double(lon))>0 {dayDots.addEllipse(in:area)}
                else {nightDots.addEllipse(in:area)}
            }
            context.fill(dayDots,with:.color(ClockInk.white.opacity(0.85)))
            context.fill(nightDots,with:.color(Color.rgb(0xa3add1).opacity(0.64)))
            let sun=xy(sky.declination/ClockSun.degree,sky.longitude)
            // Wrap the marker at the date line to keep both edge halves visible.
            for shift in [-size.width,0,size.width] {
                let c=CGPoint(x:sun.x+shift,y:sun.y)
                let disk=Path(ellipseIn:CGRect(x:c.x-5,y:c.y-5,width:10,height:10))
                context.fill(disk,with:.color(.rgb(0xffcf75)))
                context.stroke(disk,with:.color(.rgb(0x401905)),lineWidth:1)
            }
        }
        .mask(alignment:.leading) {Rectangle().scaleEffect(x:run,y:1,anchor:.leading)}
        .overlay {
            // With another city the mark travels there, also in the middle of its way.
            GeometryReader {room in
                NowMark(value:(90-place.lat)/180*room.size.height,color:accent)
                    .position(x:(place.lon+180)/360*room.size.width,y:room.size.height/2)
            }.opacity(run).animation(CardLook.travel(reduced:reduced),value:[place.lat,place.lon])
        }
        .clipShape(RoundedRectangle(cornerRadius:16,style:.continuous))
    }
}
