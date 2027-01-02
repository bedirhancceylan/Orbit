import SwiftUI

struct ClockMonth {
    let start:Date
    let days:[Date?]
    init(date:Date,offset:Int,calendar:Calendar) {
        let first=calendar.dateInterval(of:.month,for:date)?.start ?? date
        let month=calendar.date(byAdding:.month,value:offset,to:first) ?? first
        let lead=(calendar.component(.weekday,from:month)-calendar.firstWeekday+7)%7
        let count=calendar.range(of:.day,in:.month,for:month)?.count ?? 0
        start=month
        days=(0..<42).map {index in
            guard (0..<count).contains(index-lead) else{return nil}
            return calendar.date(byAdding:.day,value:index-lead,to:month)
        }
    }
    /// A new day begins. Today goes on with it, a day that somebody chose stays.
    static func chosen(_ day:Date,from old:Date,to now:Date,_ calendar:Calendar)->Date {
        calendar.isDate(day,inSameDayAs:old) ? now:day
    }
    /// The present month goes on as well. Another one that is open stays open.
    static func offset(_ offset:Int,from old:Date,to now:Date,_ calendar:Calendar)->Int {
        guard offset != 0,let a=calendar.dateInterval(of:.month,for:old)?.start,let b=calendar.dateInterval(of:.month,for:now)?.start else{return offset}
        return offset-(calendar.dateComponents([.month],from:a,to:b).month ?? 0)
    }
}

/// A month, the day that was chosen in it and the note of that day.
struct ClockMonthFace:View {
    typealias C=ClockInk
    @ObservedObject var tile:Tile
    let now:Date
    /// Only an example stands still at one moment.
    let instant:Date?
    let calendar:Calendar
    /// Somebody can see the card. Its weeks arrive then, once.
    let ready:Bool
    let moving:Bool
    @Binding var offset:Int
    @Binding var selected:Date
    /// Where the next month comes from.
    @State private var way=PageWay()
    @Namespace private var plates
    private static let row:CGFloat=31
    private var date:Date {instant ?? selected}

    var body:some View {
        let month=ClockMonth(date:now,offset:offset,calendar:calendar)
        Arriving(ready:ready) {run in
            VStack(spacing:0) {
                header(month.start).frame(height:16)
                weekdays.frame(height:16).padding(.top,12)
                ZStack {
                    page(month,run).id(month.start).transition(PagePassage(way:way))
                }.frame(height:6*Self.row).padding(.top,4)
                Spacer(minLength:0)
                footer.frame(height:32)
            }.padding(.top,-3).frame(height:280).padding(.horizontal,4)
        }
        // The card lies on the desktop for weeks. Without this its note would belong to the day on which it came there.
        .onChange(of:calendar.startOfDay(for:now)) {old,_ in
            selected=ClockMonth.chosen(selected,from:old,to:now,calendar)
            offset=ClockMonth.offset(offset,from:old,to:now,calendar)
        }
    }

    private func header(_ month:Date)->some View {
        HStack(spacing:0) {
            // The name goes the same way as the days below it.
            ZStack(alignment:.leading) {
                Text(OrbitFormat.current.date(month,template:"MMMM y")).cardText(.title,C.white)
                    .accessibilityAddTraits(.isHeader).id(month).transition(PagePassage(way:way))
            }
            Spacer(minLength:8)
            arrow(-1)
            Button {turn(to:0,choosing:now)} label:{
                Text(orbitText("Bugün","Today")).cardText(.label,C.mint).padding(.horizontal,6).frame(height:28).contentShape(Rectangle())
            }.buttonStyle(CardPress())
            arrow(1).padding(.trailing,-8)
        }
    }
    private func arrow(_ step:Int)->some View {
        let title=step<0 ? orbitText("Önceki ay","Previous month"):orbitText("Sonraki ay","Next month")
        return Button {turn(to:offset+step)} label:{
            Image(systemName:step<0 ? "chevron.left":"chevron.right").font(.system(size:13,weight:.medium)).foregroundStyle(C.gray)
                .frame(width:28,height:28).contentShape(Rectangle())
        }.buttonStyle(CardPress()).accessibilityLabel(title).help(title)
    }
    /// The next month comes from the side of its arrow. A key shows it at once.
    private func turn(to next:Int,choosing day:Date?=nil) {
        way.side=next<offset ? -1:1
        withTransaction(PagePassage.change(still:!moving,after:NSApp?.currentEvent?.type)) {
            offset=next
            if let day {selected=day}
        }
    }

    private var weekdays:some View {
        let all=OrbitLanguage.english ? ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]:["Paz","Pzt","Sal","Çar","Per","Cum","Cmt"]
        let names=(0..<7).map{all[(calendar.firstWeekday-1+$0)%7]}
        return HStack(spacing:0) {
            ForEach(names,id:\.self) {name in Text(name).cardText(.note,C.gray).frame(maxWidth:.infinity)}
        }
    }
    private func page(_ month:ClockMonth,_ run:Double)->some View {
        VStack(spacing:0) {
            ForEach(0..<6,id:\.self) {row in
                HStack(spacing:0) {
                    ForEach(0..<7,id:\.self) {column in
                        if let day=month.days[row*7+column] {dayButton(day,in:month.start)} else {Color.clear.frame(maxWidth:.infinity)}
                    }
                }.frame(height:Self.row).opacity(run).offset(y:6*(1-run))
                    .animation(CardLook.motion(.arrive,reduced:!moving)?.delay(CardLook.wave(row,of:6)),value:run)
            }
        }
    }
    private func dayButton(_ day:Date,in month:Date)->some View {
        let active=calendar.isDate(day,inSameDayAs:date),today=calendar.isDate(day,inSameDayAs:now),weekend=calendar.isDateInWeekend(day)
        let note = !(tile.options[ClockMath.dayKey(day,calendar:calendar)] ?? "").isEmpty
        let ink=active ? C.black:today ? C.mint:weekend ? C.gray:C.white
        return Button {
            withTransaction(PagePassage.change(still:!moving,after:NSApp?.currentEvent?.type)) {selected=day}
        } label:{
            Text("\(calendar.component(.day,from:day))").clockType(15,ink,.medium).frame(width:28,height:28)
                .background {
                    // It slides to the day that is chosen next. Each month has its own.
                    if active {Circle().fill(C.mint).matchedGeometryEffect(id:month,in:plates)}
                }
                .overlay {if today,!active {Circle().strokeBorder(C.mint.opacity(0.6),lineWidth:1)}}
                .overlay(alignment:.bottom) {
                    if note {Circle().fill(active ? C.black:C.mint).frame(width:3,height:3).padding(.bottom,2)}
                }
                .frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())
        }.buttonStyle(CardPress())
            .accessibilityLabel(OrbitFormat.current.date(day,template:"d MMMM y")+(note ? orbitText(" · not var"," · has note"):""))
            .accessibilityAddTraits(active ? .isSelected:[])
    }

    private var footer:some View {
        HStack(spacing:8) {
            Text(OrbitFormat.current.date(date,template:"d MMM")).cardText(.label,C.mint)
            note(ClockMath.dayKey(date,calendar:calendar)).padding(.horizontal,10).frame(height:32)
                .background(C.plate,in:RoundedRectangle(cornerRadius:10,style:.continuous))
                .clockInput(instant==nil)
            ClockAgenda(date:date,preview:tile.isPreview).padding(.trailing,-4)
        }
    }
    /// The prompt of a field is brighter in a picture than in a window. As text an example looks the same in both.
    @ViewBuilder private func note(_ key:String)->some View {
        let prompt=orbitText("Gün notu","Day note"),note=tile.options[key] ?? ""
        if tile.isPreview {
            Text(verbatim:note.isEmpty ? prompt:note).clockType(13,note.isEmpty ? C.white.opacity(0.6):C.white,.regular)
                .frame(maxWidth:.infinity,alignment:.leading)
        } else {
            TextField(prompt,text:Binding(get:{tile.options[key] ?? ""},set:{tile.options[key]=$0}))
                .textFieldStyle(.plain).clockType(13,C.white,.regular)
        }
    }
}

extension ClockTile {
    func month(_ now:Date)->some View {
        ClockMonthFace(tile:tile,now:now,instant:instant,calendar:civilCalendar,ready:visible,moving:moving,
                       offset:$monthDelta,selected:$selectedDay)
    }

    func world(_ now:Date)->some View {
        let cities=ClockTowns.rows(tile.options,preview:tile.isPreview)
        let reference=ClockReference(instant:now,zone:.current)
        let stage:[String]=cities+[notice?.id.uuidString ?? ""]
        return Arriving(ready:visible) {run in
            VStack(spacing:8) {
                worldHeader(cities,reference).frame(height:34)
                if cities.isEmpty {
                    Spacer()
                    ClockWorldChooser(tile:tile,cities:cities,replacing:nil).focused($spot,equals:.add)
                    Spacer()
                } else if cities.count<=4 {
                    zones(cities,reference:reference,run)
                } else {
                    ScrollView {zones(cities,reference:reference,run).scrollTargetLayout()}
                        .frame(maxHeight:.infinity).scrollIndicators(.automatic).scrollTargetBehavior(.viewAligned)
                }
            }.padding(.top,-3).frame(height:280,alignment:.top).padding(.horizontal,4)
        }.keyboardPass($spot,when:stage) {$0.world(cities,notice)}
    }
    private func worldHeader(_ cities:[String],_ reference:ClockReference)->some View {
        ZStack {
            if let notice {
                WorkNoticeLine(notice:notice) {self.notice=nil}.id(notice.id).focused($spot,equals:.undo)
            } else {
                HStack {
                    VStack(alignment:.leading,spacing:2) {
                        Text(orbitText("Dünya saatleri","World clocks")).cardText(.title,C.white)
                        Text(reference.label(twelveHour:twelveHour)).cardText(.note,C.gray).help(reference.zone.identifier)
                    }
                    Spacer()
                    if !cities.isEmpty {ClockWorldChooser(tile:tile,cities:cities,replacing:nil).focused($spot,equals:.add)}
                }
            }
        }
    }

    /// The towns below each other. All days have one length, so the marks show who is ahead.
    private func zones(_ cities:[String],reference:ClockReference,_ run:Double)->some View {
        // A town that comes or goes moves its neighbours. What a key did is there at once.
        let change=NSApp?.currentEvent?.type == .keyDown ? nil:CardLook.travel(reduced:!moving)
        return VStack(spacing:0) {
            ForEach(Array(cities.enumerated()),id:\.element) {index,code in
                row(code,cities:cities,reference:reference,run).frame(height:60)
                    .opacity(run).offset(y:6*(1-run))
                    .animation(CardLook.motion(.arrive,reduced:!moving)?.delay(CardLook.wave(index,of:cities.count)),value:run)
                    .transition(.opacity.combined(with:.scale(scale:0.96)))
            }
        }.animation(change,value:cities)
    }
    private func row(_ code:String,cities:[String],reference:ClockReference,_ run:Double)->some View {
        let city=OverlapCity.label(code),zone=TimeZone(identifier:ClockTowns.zone(code))
        return VStack(spacing:4) {
            HStack(spacing:10) {
                if let zone {
                    town(city,zone,reference,run)
                } else {
                    Text(orbitText("Şehir bulunamadı","City unavailable")).cardText(.label,C.gray)
                    Spacer(minLength:2)
                    ClockWorldChooser(tile:tile,cities:cities,replacing:code)
                }
                // A dash would read like a missing value here.
                button("xmark",orbitText("\(city) şehrini kaldır","Remove \(city)"),color:C.gray,fill:.clear,size:28) {
                    remove(code,city:city)
                }.focused($spot,equals:.city(code)).padding(.trailing,-8)
            }.frame(height:42)
            if let zone {
                let passed=ClockZones.passed(reference.instant,in:zone)
                ClockDayLine(fraction:passed,run:run).animation(CardLook.travel(reduced:!moving),value:passed)
            }
        }
    }
    @ViewBuilder private func town(_ city:String,_ zone:TimeZone,_ reference:ClockReference,_ run:Double)->some View {
        let now=reference.instant,delta=reference.difference(to:zone)
        CityDial(date:now,zone:zone,run:run).frame(width:36,height:36).accessibilityHidden(true)
        VStack(alignment:.leading,spacing:2) {
            Text(city).cardText(.title,C.white,minimum:0.71).help(city)
            Text(delta).cardText(.note,C.gray).help(delta)
                .contentTransition(moving ? .opacity:.identity)
                .animation(CardLook.motion(.change,reduced:!moving),value:delta)
        }
        Spacer(minLength:0)
        ClockFigure(text:time(now,zone:zone),size:24,moving:moving)
    }
}

extension ClockTile {
    private func remove(_ code:String,city:String) {
        let rows=ClockTowns.rows(tile.options)
        guard live,let place=rows.firstIndex(of:code) else{return}
        ClockTowns.setRows(rows.filter{$0 != code},&tile.options)
        notice = .undo(orbitText("\(city) kaldırıldı","\(city) removed")) {
            guard let next=ClockZones.restoring(code,at:place,in:ClockTowns.rows(tile.options)) else{return}
            ClockTowns.setRows(next,&tile.options)
        }
    }
}

private struct ClockWorldChooser:View {
    @ObservedObject var tile:Tile
    let cities:[String]
    let replacing:String?
    @State private var open=false
    @State private var search=""
    var body:some View {
        let title=replacing==nil ? orbitText("Şehir ekle","Add city"):orbitText("Yeniden seç","Choose again")
        return Button {search="";open=true} label:{
            if replacing != nil || cities.isEmpty {
                Text(title).cardText(.label,ClockInk.black).padding(.horizontal,16)
                    .frame(height:36).background(ClockInk.mint,in:RoundedRectangle(cornerRadius:12,style:.continuous))
            } else {
                Image(systemName:"plus").font(.system(size:13,weight:.semibold)).foregroundStyle(ClockInk.mint)
                    .frame(width:28,height:28).background(ClockInk.plate,in:RoundedRectangle(cornerRadius:9,style:.continuous))
            }
        }.buttonStyle(CardPress()).help(title).accessibilityLabel(title)
        .disabled(replacing==nil && cities.count>=12)
        .popover(isPresented:$open) {
            let ids=OverlapCity.matches(search,excluding:"").filter{!cities.contains($0)}
            VStack(alignment:.leading,spacing:11) {
                Text(title).font(.headline)
                TextField(orbitText("Şehir ara","Find a city"),text:$search).textFieldStyle(.roundedBorder)
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:2) {
                        if ids.isEmpty {
                            Text(orbitText("Şehir bulunamadı","City unavailable")).foregroundStyle(.secondary)
                        }
                        ForEach(ids,id:\.self) {id in
                            Button {
                                guard let next=ClockZones.updating(cities,with:id,replacing:replacing) else{return}
                                ClockTowns.setRows(next,&tile.options)
                                open=false
                            } label:{
                                HStack {
                                    Text(OverlapCity.label(id)).lineLimit(1).minimumScaleFactor(0.72)
                                    Spacer()
                                    Image(systemName:"plus").foregroundStyle(.secondary)
                                }.frame(height:28).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }.padding(.trailing,8)
                }.frame(height:219)
            }.clockPanel()
        }
    }
}

// Snapshot once. A time-zone change must not rebase some rows while the
// header still shows the old wall clock.
struct ClockReference {
    let instant:Date
    let zone:TimeZone

    func label(twelveHour:Bool)->String {
        let value=OrbitFormat.current.time(instant,zone:zone,twelveHour:twelveHour)
        return orbitText("Yerel saat","Local time")+" · "+value
    }

    func difference(to destination:TimeZone)->String {
        ClockZones.description(destination,at:instant,relativeTo:zone)
    }
}

enum ClockZones {
    static func names(_ raw:String?,preview:Bool=false)->[String] {
        if preview && raw==nil {return ["Europe/Istanbul","Europe/London","America/New_York","Asia/Tokyo"]}
        var seen=Set<String>()
        return (raw ?? "").split(separator:",").map(String.init).filter{seen.insert($0).inserted}
    }
    static func updating(_ cities:[String],with id:String,replacing:String?)->[String]? {
        guard !cities.contains(id),TimeZone(identifier:ClockTowns.zone(id)) != nil else{return nil}
        if let replacing {
            guard let index=cities.firstIndex(of:replacing) else{return nil}
            var result=cities
            result[index]=id
            return result
        }
        return cities.count>=12 ? nil:cities+[id]
    }
    /// The city stands where it was, also when another one came or went meanwhile.
    static func restoring(_ id:String,at place:Int,in cities:[String])->[String]? {
        guard !cities.contains(id),cities.count<12 else{return nil}
        var result=cities
        result.insert(id,at:min(max(0,place),cities.count))
        return result
    }
    static func description(_ zone:TimeZone,at date:Date,relativeTo reference:TimeZone = .autoupdatingCurrent)->String {
        func day(_ zone:TimeZone)->Int {
            Int(floor((date.timeIntervalSince1970+Double(zone.secondsFromGMT(for:date)))/86400))
        }
        let offset=delta(zone,at:date,relativeTo:reference)
        let difference=day(zone)-day(reference)
        switch difference {
        case 0:return offset
        case -1:return orbitText("Dün","Yesterday")+" · "+offset
        case 1:return orbitText("Yarın","Tomorrow")+" · "+offset
        default:return (difference>0 ? "+":"−")+"\(abs(difference))"+orbitText(" gün"," days")+" · "+offset
        }
    }
    /// How much of its day a town has behind it, in whole minutes. A day can have 23 or 25 hours.
    static func passed(_ date:Date,in zone:TimeZone)->Double {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=zone
        guard let day=calendar.dateInterval(of:.day,for:date),day.duration>0 else{return 0}
        let whole=(date.timeIntervalSince(day.start)/60).rounded(.down)*60
        return min(1,max(0,whole/day.duration))
    }
    static func delta(_ zone:TimeZone,at date:Date,relativeTo reference:TimeZone = .autoupdatingCurrent)->String {
        let shift=(zone.secondsFromGMT(for:date)-reference.secondsFromGMT(for:date))/60
        if shift==0 {return orbitText("Aynı saat","Same time")}
        return String(format:"%@%d:%02d",shift<0 ? "−":"+",abs(shift)/60,abs(shift)%60)
    }
}

/// A small dial, light between six and eighteen and dark at night. Its hands come from twelve with the card.
private struct CityDial:View,Animatable {
    let date:Date
    let zone:TimeZone
    var run=1.0
    var animatableData:Double {
        get {run}
        set {run=newValue}
    }
    var body:some View {
        let p=Calendar.current.dateComponents(in:zone,from:date)
        let h=Double(p.hour ?? 0),m=Double(p.minute ?? 0),time=(h*60+m)*60
        let light=(6..<18).contains(h)
        let ink=light ? Color.rgb(CardLook.onAccent):Color.rgb(CardLook.text)
        let hour=DialArms.turn(.hour,time,run:run,0)*2 * .pi,minute=DialArms.turn(.minute,time,run:run,1)*2 * .pi
        return Canvas {ctx,size in
            let r=size.width/2
            ctx.translateBy(x:r,y:r)
            let face=Path(ellipseIn:CGRect(x:-r,y:-r,width:2*r,height:2*r))
            ctx.fill(face,with:.color(Color.rgb(light ? 0xd9dbdf:CardLook.active)))
            func line(_ angle:Double,_ start:Double,_ end:Double,_ width:Double,_ color:Color) {
                var arm=Path()
                arm.move(to:.init(x:start*sin(angle),y:-start*cos(angle)))
                arm.addLine(to:.init(x:end*sin(angle),y:-end*cos(angle)))
                ctx.stroke(arm,with:.color(color),style:.init(lineWidth:width,lineCap:.round))
            }
            for n in 0..<4 {line(Double(n)*(.pi/2),r-5,r-3,1,ink.opacity(0.5))}
            line(hour,0,r*0.49,2.5,ink)
            line(minute,0,r*0.72,1.6,ink)
        }
    }
}
