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

extension ClockTile {
    @ViewBuilder func skyCard(_ now:Date)->some View {
        if let city=ClockPlace.resolve(tile.options) {
            switch tile.kind {
            case .sun:sun(now,city:city)
            case .moon:moon(now,city:city)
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
        Button {showOptions=true} label:{
            HStack(spacing:7) {
                Image(systemName:"magnifyingglass").clockType(13,C.ice)
                Text(city?.title ?? orbitText("Şehir seç","Choose city")).clockType(14,C.white,.medium)
                Spacer(minLength:1)
                Image(systemName:"chevron.down").clockType(10,C.gray)
            }.padding(.horizontal,12).frame(width:170,height:32)
                .background(C.plate,in:Capsule()).contentShape(Capsule())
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

    private func sun(_ now:Date,city:ClockPlace)->some View {
        let noon=city.calendar.date(bySettingHour:12,minute:0,second:0,of:now) ?? now
        let solarDate=noon.addingTimeInterval(city.lon*240)
        func event(_ value:Date)->String {
            ClockSolarDisplay.label(value,relativeTo:now,zone:city.zone,twelveHour:twelveHour)
        }
        let sky=ClockSun(solarDate)
        let yesterday=ClockSun(solarDate.addingTimeInterval(-86400))
        let interval=sky.interval(city.lat,city.lon)
        let previous=yesterday.interval(city.lat,city.lon)
        let day=sky.interval(city.lat,city.lon,altitude:6)
        let twilight=sky.interval(city.lat,city.lon,altitude:-4)
        return VStack(spacing:12) {
            HStack {
                placeMenu(city)
                Spacer()
                Text(time(now,zone:city.zone)).clockType(23)
            }
            if let interval {
                let shown=ClockSolarDisplay(interval)
                let progress=min(1,max(0,now.timeIntervalSince(interval.start)/max(1,interval.duration)))
                ClockArc(fraction:progress,solar:true).frame(height:92)
                    .opacity(interval.contains(now) ? 1:0.54)
                HStack {
                    Label(event(interval.start),systemImage:"sunrise.fill").clockType(19,C.gold)
                    Spacer()
                    Label(event(interval.end),systemImage:"sunset.fill").clockType(19,C.ember)
                }
                Divider()
                HStack {
                    Text(orbitText("Gündüz  ","Daylight  ")+C.duration(shown.minutes)).clockType(15,C.white,.medium)
                    Spacer()
                    if let previous {
                        Text(shown.change(from:ClockSolarDisplay(previous))).clockType(14,C.gray,.medium)
                            .help(orbitText("Düne göre","Since yesterday"))
                            .accessibilityLabel(orbitText("Düne göre","Since yesterday"))
                            .accessibilityValue(shown.change(from:ClockSolarDisplay(previous)))
                    }
                }
                if let day,let twilight {
                    Text(orbitText("Altın saatler","Golden hours")).clockType(13,C.gray)
                    HStack(spacing:4) {
                        Text("\(event(twilight.start)) – \(event(day.start))")
                        Spacer(minLength:3)
                        Image(systemName:"sun.max.fill").foregroundStyle(C.gold).accessibilityHidden(true)
                        Spacer(minLength:3)
                        Text("\(event(day.end)) – \(event(twilight.end))")
                    }.clockType(16,C.white,.medium)
                }
                let offsets=ClockSolarDisplay.offsets(interval.start,interval.end,zone:city.zone)
                Text(offsets ?? orbitText("Yaklaşık yerel saatler","Approximate local times")).clockType(12,C.gray,.regular)
            } else {
                Spacer()
                let up=sky.elevation(city.lat,city.lon)>0
                Image(systemName:up ? "sun.max.fill":"moon.stars.fill")
                    .font(.system(size:62)).foregroundStyle(up ? C.gold:C.violet)
                Text(orbitText("Bu tarihte Güneş ufku geçmiyor.","No sunrise or sunset on this date."))
                    .font(.system(size:15,weight:.medium)).foregroundStyle(C.gray).multilineTextAlignment(.center)
                Spacer()
            }
        }.frame(width:303)
    }

    private func moon(_ now:Date,city:ClockPlace)->some View {
        let phase=ClockMoon(now).phase
        let lit=0.5*(1-cos(2 * .pi*phase))
        let names=OrbitLanguage.english
            ? ["New moon","Waxing crescent","First quarter","Waxing gibbous","Full moon","Waning gibbous","Last quarter","Waning crescent"]
            : ["Yeni ay","Büyüyen hilal","İlk dördün","Büyüyen şişkin ay","Dolunay","Küçülen şişkin ay","Son dördün","Küçülen hilal"]
        let day=city.calendar.dateInterval(of:.day,for:now) ?? DateInterval(start:now,duration:86400)
        let crossing=ClockMoon.horizon(during:day,lat:city.lat,lon:city.lon)
        let amount=OrbitFormat.current.percent(lit*100,digits:1)
        return VStack(spacing:12) {
            HStack {
                placeMenu(city)
                Spacer()
                Text(orbitText("Ay takvimi","Moon phases")).clockType(14,C.gray,.medium)
            }
            HStack(spacing:16) {
                ClockMoonDisk(fraction:phase,south:city.lat<0).frame(width:114,height:114)
                    .accessibilityHidden(true)
                VStack(alignment:.leading,spacing:6) {
                    Text(names[Int((phase*8).rounded())%8]).clockType(21,C.white,.semibold,minimum:0.68)
                    Text(amount+orbitText(" aydınlık"," illuminated"))
                        .clockType(15,C.violet,.medium)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            HStack {
                Label(crossing.rise.map{time($0,zone:city.zone)} ?? "—",systemImage:"moonrise.fill")
                Spacer()
                Label(crossing.set.map{time($0,zone:city.zone)} ?? "—",systemImage:"moonset.fill")
            }.clockType(19,C.violet)
            Divider()
            ForEach([0.5,0.0],id:\.self) {target in
                let date=ClockMoon.next(target,after:now)
                HStack {
                    Text(target==0.5 ? orbitText("Sonraki dolunay","Next full moon"):orbitText("Sonraki yeni ay","Next new moon"))
                        .clockType(14,C.gray,.medium)
                    Spacer()
                    Text(OrbitFormat.current.date(date,zone:city.zone,template:"d MMMM"))
                        .clockType(15)
                }
            }
            Text(orbitText("Yaklaşık yerel saatler","Approximate local times")).clockType(12,C.gray,.regular)
        }.frame(width:303)
    }

    private func map(_ now:Date,city:ClockPlace)->some View {
        let sky=ClockSun(now)
        let daylight=sky.elevation(city.lat,city.lon)>0
        let local=TimeZone.current
        let selectedDay=ClockMapDay(at:now,in:city.zone,relativeTo:local)
        return VStack(spacing:9) {
            HStack {
                VStack(alignment:.leading,spacing:1) {
                    Text(orbitText("Dünya","World")).clockType(18)
                    Text(orbitText("Yerel saat","Local time")+" · "+time(now,zone:local))
                        .clockType(13,C.gray,.medium)
                }
                Spacer()
                Text("UTC  "+time(now,zone:.gmt)).clockType(16,C.gray,.medium)
            }
            ClockEarth(sky:sky,place:city,accent:C.ice).frame(width:306,height:153)
                .background(C.plate,in:RoundedRectangle(cornerRadius:15)).accessibilityHidden(true)
            HStack(spacing:6) {
                placeMenu(city)
                Spacer(minLength:3)
                Image(systemName:daylight ? "sun.max.fill":"moon.stars.fill").foregroundStyle(daylight ? C.gold:C.violet)
                VStack(alignment:.trailing,spacing:0) {
                    Text(time(now,zone:city.zone)).clockType(22)
                    if let badge=selectedDay.badge {Text(badge).clockType(12,C.ice,.medium)}
                }.accessibilityElement(children:.ignore)
                    .accessibilityLabel(city.title+" · "+selectedDay.fullDate+" · "+time(now,zone:city.zone))
            }
            HStack(spacing:2) {
                ForEach([6,10,17],id:\.self) {i in
                    let city=ClockPlace.places[i]
                    let day=ClockMapDay(at:now,in:city.zone,relativeTo:local)
                    VStack(spacing:1) {
                        Text(city.title).clockType(13,C.gray,.medium)
                        Text(time(now,zone:city.zone)).clockType(19)
                        Text(day.badge ?? "").clockType(12,C.ice,.medium).frame(height:15)
                    }.frame(maxWidth:.infinity).accessibilityElement(children:.ignore)
                        .accessibilityLabel(city.title+" · "+day.fullDate+" · "+time(now,zone:city.zone))
                }
            }
        }.frame(width:306)
    }

    func stars(_ now:Date)->some View {
        let paused=tile.motionPaused
        let title=paused ? orbitText("Hareketi sürdür","Resume motion"):orbitText("Hareketi durdur","Pause motion")
        return Button {
            guard live,!reduceMotion else{return}
            tile.motionPaused.toggle()
        } label:{
            AnimatedSky(running:moving && !paused,accent:tile.tint)
        }.help(title).accessibilityLabel(title)
        .onAppear {
            guard live,!restoredStarChoice else{return}
            if int("pause",0)==1 {tile.motionPaused=true}
            restoredStarChoice=true
        }
        .onChange(of:reduceMotion,initial:true) {_,reduced in
            if live {tile.motionAvailable = !reduced}
        }
    }
}

/// This is presentation time only. A hidden or paused animation has no
/// elapsed catch-up; the first visible frame continues from the last pose.
struct ClockStarMotion {
    private(set) var anchor:Date?
    private(set) var offset=4.0
    func time(_ now:Date)->Double {
        offset+max(0,anchor.map{now.timeIntervalSince($0)} ?? 0)
    }
    mutating func setRunning(_ running:Bool,at now:Date) {
        guard running != (anchor != nil) else{return}
        offset=time(now)
        anchor=running ? now:nil
    }
}

private struct AnimatedSky:View {
    let running:Bool
    let accent:Color
    @State private var motion=ClockStarMotion()
    var body:some View {
        TimelineView(.animation(minimumInterval:1/60,paused:!running)) {frame in
            SkyField(time:motion.time(frame.date),accent:accent)
        }.onChange(of:running,initial:true) {_,active in motion.setRunning(active,at:.now)}
    }
}

private struct SkyField:View {
    let time:Double
    let accent:Color
    var body:some View {
        Canvas {context,size in
            let field=Path(roundedRect:CGRect(origin:.zero,size:size),cornerRadius:19,style:.continuous)
            context.clip(to:field)
            context.fill(field,with:.color(.rgb(0x090b1a)))
            let glow=Gradient(colors:[accent.opacity(0.40),Color.rgb(0x544399).opacity(0.26),.clear])
            let center=CGPoint(x:size.width*0.77,y:size.height*1.21)
            context.fill(field,with:.radialGradient(glow,center:center,startRadius:0,endRadius:size.width*0.94))
            for i in 1...149 {
                let x=Double((i*173)%307)/307*size.width
                let y=(sin(Double(i*i*73))*0.49+0.5)*size.height
                let pulse=0.68+0.31*sin(time*Double(i%7+1)/4+Double(i))
                let r=i%11==0 ? 1.5:0.76
                let star=Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
                context.fill(star,with:.color(.white.opacity(pulse)))
                if i%11==0 {
                    let halo=Path(ellipseIn:CGRect(x:x-6,y:y-6,width:12,height:12))
                    context.fill(halo,with:.radialGradient(Gradient(colors:[Color.white.opacity(pulse*0.36),.clear]),
                                                          center:CGPoint(x:x,y:y),startRadius:0,endRadius:6))
                }
            }
            let fly=time.truncatingRemainder(dividingBy:11)
            if fly<1.2 {
                let start=CGPoint(x:size.width-(fly-0.23)*size.width,y:(fly-0.23)*size.height)
                let end=CGPoint(x:size.width-fly*size.width,y:fly*size.height)
                var streak=Path()
                streak.move(to:start)
                streak.addLine(to:end)
                context.stroke(streak,with:.linearGradient(Gradient(colors:[.clear,.white]),startPoint:start,endPoint:end),
                               style:StrokeStyle(lineWidth:1.2,lineCap:.round))
            }
        }.contentShape(Rectangle())
    }
}

private struct ClockMoonDisk: View {
    let fraction: Double
    let south: Bool
    var body: some View {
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
                lit.addLine(to: CGPoint(x: r * sin(a) * cos(fraction * 2 * .pi), y: r*cos(a)))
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
        }.shadow(color: .white.opacity(0.18),radius: 8)
    }
}

private struct ClockEarth: View {
    let sky: ClockSun
    let place: ClockPlace
    let accent: Color

    // Hand sketched continent outlines. The tile is a time display, not navigation data.
    private static let land: [(Int,Int)] = {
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
        var path = Path()
        for polygon in shapes {
            for (i,p) in polygon.enumerated() {
                let xy = CGPoint(x:p.0, y:p.1)
                if i == 0 { path.move(to: xy) } else { path.addLine(to: xy) }
            }
            path.closeSubpath()
        }
        var dots: [(Int,Int)] = []
        for lat in stride(from:-80,through:80,by:4) {
            for lon in stride(from:-176,through:176,by:4) where path.contains(CGPoint(x:lon,y:lat)) {
                dots.append((lat,lon))
            }
        }
        return dots
    }()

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
            context.fill(dayDots,with:.color(accent))
            context.fill(nightDots,with:.color(Color.rgb(0xa3add1).opacity(0.64)))
            let sun=xy(sky.declination/ClockSun.degree,sky.longitude)
            // Wrap the marker at the date line to keep both edge halves visible.
            for shift in [-size.width,0,size.width] {
                let c=CGPoint(x:sun.x+shift,y:sun.y)
                let disk=Path(ellipseIn:CGRect(x:c.x-5,y:c.y-5,width:10,height:10))
                context.fill(disk,with:.color(.rgb(0xffcf75)))
                context.stroke(disk,with:.color(.rgb(0x401905)),lineWidth:1)
                let halo=Path(ellipseIn:CGRect(x:c.x-17,y:c.y-17,width:34,height:34))
                context.fill(halo,with:.radialGradient(Gradient(colors:[Color.rgb(0xffcf75).opacity(0.5),.clear]),
                                                        center:c,startRadius:1,endRadius:17))
            }
            let location=xy(place.lat,place.lon)
            let pin=Path(ellipseIn:CGRect(x:location.x-3.8,y:location.y-3.8,width:7.6,height:7.6))
            context.stroke(pin,with:.color(.black),lineWidth:3)
            context.fill(pin,with:.color(.rgb(0xff765b)))
        }.clipShape(RoundedRectangle(cornerRadius: 15))
    }
}
