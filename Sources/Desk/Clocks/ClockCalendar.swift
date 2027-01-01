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
}

extension ClockTile {
    func month(_ now:Date)->some View {
        let cal=civilCalendar
        let month=ClockMonth(date:now,offset:monthDelta,calendar:cal)
        let date=instant ?? selectedDay
        let key=ClockMath.dayKey(date,calendar:cal)
        let weekdays=OrbitLanguage.english ? ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]:["Paz","Pzt","Sal","Çar","Per","Cum","Cmt"]
        let names=(0..<7).map{weekdays[(cal.firstWeekday-1+$0)%7]}
        return VStack(spacing:6) {
            HStack(spacing:4) {
                Text(OrbitFormat.current.date(month.start,template:"MMMM y"))
                    .clockType(21,C.white,.semibold,minimum:0.68)
                Spacer(minLength:3)
                button("chevron.left",orbitText("Önceki ay","Previous month"),size:29){monthDelta-=1}
                Button(orbitText("Bugün","Today")) {monthDelta=0;selectedDay=now}
                    .clockType(13,C.mint).frame(width:50,height:29)
                button("chevron.right",orbitText("Sonraki ay","Next month"),size:29){monthDelta+=1}
            }.frame(height:33)
            Grid(horizontalSpacing:1,verticalSpacing:1) {
                GridRow {
                    ForEach(names,id:\.self) {name in
                        Text(name).clockType(12,C.gray).frame(maxWidth:.infinity).frame(height:18)
                    }
                }
                ForEach(0..<6,id:\.self) {row in
                    GridRow {
                        ForEach(0..<7,id:\.self) {column in
                            if let day=month.days[row*7+column] {
                                dayButton(day,cal:cal,selected:date,now:now,weekend:cal.isDateInWeekend(day))
                            } else {Color.clear.frame(maxWidth:.infinity).frame(height:29)}
                        }
                    }
                }
            }
            HStack(spacing:8) {
                Text(OrbitFormat.current.date(date,template:"d MMM")).clockType(14,C.mint)
                dayNote(key).padding(.horizontal,10).frame(height:32)
                    .background(C.plate,in:RoundedRectangle(cornerRadius:10))
                    .clockInput(instant==nil)
                ClockAgenda(date:date,preview:tile.isPreview)
            }.frame(height:34)
        }
    }
    /// The prompt of a field is brighter in a picture than in a window. As text an example looks the same in both.
    @ViewBuilder private func dayNote(_ key:String)->some View {
        let prompt=orbitText("Gün notu","Day note"),note=tile.options[key] ?? ""
        if tile.isPreview {
            Text(verbatim:note.isEmpty ? prompt:note).clockType(14,note.isEmpty ? C.white.opacity(0.55):C.white,.regular)
                .frame(maxWidth:.infinity,alignment:.leading)
        } else {
            TextField(prompt,text:value(key,"")).textFieldStyle(.plain).clockType(14,C.white,.regular)
        }
    }
    private func dayButton(_ date:Date,cal:Calendar,selected:Date,now:Date,weekend:Bool)->some View {
        let active=cal.isDate(date,inSameDayAs:selected),today=cal.isDate(date,inSameDayAs:now)
        let note = !(tile.options[ClockMath.dayKey(date,calendar:cal)] ?? "").isEmpty
        return Button {selectedDay=date} label:{
            Text("\(cal.component(.day,from:date))")
                .clockType(15,active ? C.black:weekend ? C.gray:C.white,active || today ? .bold:.medium)
                .frame(width:28,height:28)
                .background(active ? C.mint:Color.clear,in:Circle())
                .overlay(Circle().strokeBorder(today ? C.mint:.clear,lineWidth:1.35))
                .overlay(alignment:.bottom) {
                    if note {Circle().fill(active ? C.black:C.ice).frame(width:3,height:3).padding(.bottom,2)}
                }
                .frame(maxWidth:.infinity).frame(height:29).contentShape(Rectangle())
        }.accessibilityLabel(OrbitFormat.current.date(date,template:"d MMMM y") +
                    (note ? orbitText(" · not var"," · has note"):""))
        .accessibilityAddTraits(active ? .isSelected:[])
    }

    func world(_ now:Date)->some View {
        let cities=ClockTowns.rows(tile.options,preview:tile.isPreview)
        let reference=ClockReference(instant:now,zone:.current)
        let stage:[String]=cities+[notice?.id.uuidString ?? ""]
        return VStack(spacing:6) {
            ZStack {
                if let notice {
                    WorkNoticeLine(notice:notice) {self.notice=nil}.id(notice.id).focused($spot,equals:.undo)
                } else {
                    HStack {
                        VStack(alignment:.leading,spacing:1) {
                            Text(orbitText("Dünya saatleri","World clocks")).clockType(18)
                            Text(reference.label(twelveHour:twelveHour))
                                .clockType(13,C.gray,.medium).help(reference.zone.identifier)
                        }
                        Spacer()
                        if !cities.isEmpty {ClockWorldChooser(tile:tile,cities:cities,replacing:nil).focused($spot,equals:.add)}
                    }
                }
            }.frame(height:36)
            if cities.isEmpty {
                Spacer()
                ClockWorldChooser(tile:tile,cities:cities,replacing:nil).focused($spot,equals:.add)
                Spacer()
            } else if cities.count<=4 {
                zones(cities,reference:reference)
            } else {
                ScrollView {zones(cities,reference:reference).scrollTargetLayout()}
                    .frame(maxHeight:.infinity).scrollIndicators(.automatic).scrollTargetBehavior(.viewAligned)
            }
        }.frame(maxHeight:.infinity,alignment:.top)
            .keyboardPass($spot,when:stage) {$0.world(cities,notice)}
    }

    private func zones(_ cities:[String],reference:ClockReference)->some View {
        let now=reference.instant
        return VStack(spacing:0) {
            ForEach(cities,id:\.self) {code in
                let zone=TimeZone(identifier:ClockTowns.zone(code))
                let city=OverlapCity.label(code)
                HStack(spacing:7) {
                    if let zone {
                        let delta=reference.difference(to:zone)
                        CityDial(date:now,zone:zone).frame(width:42,height:42).accessibilityHidden(true)
                        VStack(alignment:.leading,spacing:4) {
                            Text(city).clockType(16,C.white,.semibold,minimum:0.71).help(city)
                            Text(delta).clockType(13,C.gray,.medium).help(delta)
                                .contentTransition(moving ? .opacity:.identity)
                                .animation(moving ? .easeOut(duration:0.18):nil,value:delta)
                        }
                        Spacer(minLength:0)
                        Text(time(now,zone:zone)).clockType(23,C.white,.medium,minimum:0.59)
                            .frame(width:twelveHour ? 92:70,alignment:.trailing)
                    } else {
                        Text(orbitText("Şehir bulunamadı","City unavailable")).clockType(15,C.gray)
                        Spacer(minLength:2)
                        ClockWorldChooser(tile:tile,cities:cities,replacing:code)
                    }
                    // A dash would read like a missing value here.
                    button("xmark",orbitText("\(city) şehrini kaldır","Remove \(city)"),color:C.gray,fill:.clear,size:28) {
                        remove(code,city:city)
                    }.focused($spot,equals:.city(code))
                }.frame(height:60)
                .overlay(alignment:.bottom){if cities.last != code {Divider()}}
            }
        }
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
                Text(title).clockType(14,ClockInk.black).padding(.horizontal,16)
                    .frame(height:34).background(ClockInk.ice,in:Capsule())
            } else {
                Image(systemName:"plus").clockType(16,ClockInk.black)
                    .frame(width:31,height:31).background(ClockInk.ice,in:Circle())
            }
        }.help(title).accessibilityLabel(title)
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
    static func delta(_ zone:TimeZone,at date:Date,relativeTo reference:TimeZone = .autoupdatingCurrent)->String {
        let shift=(zone.secondsFromGMT(for:date)-reference.secondsFromGMT(for:date))/60
        if shift==0 {return orbitText("Aynı saat","Same time")}
        return String(format:"%@%d:%02d",shift<0 ? "−":"+",abs(shift)/60,abs(shift)%60)
    }
}

private struct CityDial:View {
    let date:Date
    let zone:TimeZone
    var body:some View {
        let p=Calendar.current.dateComponents(in:zone,from:date)
        let h=Double(p.hour ?? 0),m=Double(p.minute ?? 0)
        let light=(6..<18).contains(h)
        let ink=light ? Color.rgb(0x151920):.white
        return Canvas {ctx,size in
            let r=size.width/2
            ctx.translateBy(x:r,y:r)
            let face=Path(ellipseIn:CGRect(x:-r,y:-r,width:2*r,height:2*r))
            ctx.fill(face,with:.color(light ? Color.rgb(0xffde9c):Color.rgb(0x28304a)))
            func line(_ angle:Double,_ start:Double,_ end:Double,_ width:Double,_ color:Color) {
                var arm=Path()
                arm.move(to:.init(x:start*sin(angle),y:-start*cos(angle)))
                arm.addLine(to:.init(x:end*sin(angle),y:-end*cos(angle)))
                ctx.stroke(arm,with:.color(color),style:.init(lineWidth:width,lineCap:.round))
            }
            for n in 0..<12 {
                line(Double(n)*(.pi/6),r-5,r-3,n%3==0 ? 1.8:1,ink.opacity(n%3==0 ? 1:0.5))
            }
            line((h+m/60)*(.pi/6),0,r*0.49,2.8,ink)
            line(m*(.pi/30),0,r*0.68,1.9,ink)
        }
    }
}
