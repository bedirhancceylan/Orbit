import SwiftUI

struct PersonalDateModel {
    let date: Date
    let target: Date
    let selection: Date
    let calendar: Calendar
    let midnight: DateInterval
    let progress: Double
    let sun: Double
    let arcSymbol:String
    let clock: DateComponents
    let twelve: Bool
    let heading: String

    init(tile:Tile, date: Date) {
        let useFixedDate = tile.isPreview && tile.options["pTarget"] == nil && tile.options["pSelection"] == nil && tile.options["pZone"] == nil
        self.init(date:date,preview:useFixedDate,options:tile.options,place:tile.panel == .day && !tile.isPreview ? tile.desktop?.current.savedPlace:nil)
    }

    init(date: Date, preview: Bool, options: [String:String],place:ForecastPlace?=nil) {
        var cal = Calendar(identifier:.gregorian)
        cal.locale = Locale(identifier:"en_US_POSIX")
        cal.firstWeekday = 2
        cal.timeZone = preview ? PersonalSamples.zone : TimeZone(identifier:options["pZone"] ?? "") ?? .autoupdatingCurrent
        calendar = cal
        let now = preview ? PersonalSamples.now : date
        self.date = now
        let day = cal.dateInterval(of:.day,for:now)!
        midnight = day
        progress = preview ? PersonalSamples.dayProgress : max(0,min(1,now.timeIntervalSince(day.start)/day.duration))
        let parts = cal.dateComponents([.hour,.minute,.second],from:now)
        if preview {
            sun=PersonalSamples.sunPosition
            arcSymbol="sun.max.fill"
        } else if let place,place.isValid {
            // Choose the UTC day of local solar noon, including either
            // side of the date line. No location or weather request is made.
            let noon=now.addingTimeInterval(place.longitude*240)
            let sky=ClockSun(noon)
            if let interval=sky.interval(place.latitude,place.longitude), interval.duration>0,interval.contains(now) {
                sun=min(1,max(0,now.timeIntervalSince(interval.start)/interval.duration))
                arcSymbol="sun.max.fill"
            } else {
                sun=progress
                arcSymbol=ClockSun(now).elevation(place.latitude,place.longitude)>0 ? "sun.max.fill":"moon.stars.fill"
            }
        } else {
            sun=progress
            arcSymbol="clock.fill"
        }
        clock = parts
        twelve = options["12h"] == "1"
        func saved(_ key:String) -> Date? {
            guard let stamp = Double(options[key] ?? ""), (-62135596800 ... 253402300799).contains(stamp) else { return nil }
            return Date(timeIntervalSince1970:stamp)
        }
        let name = options["pHeading"] ?? ""
        heading = name.isEmpty ? "New Year" : name
        target = saved("pTarget") ?? (preview ? PersonalSamples.target : cal.dateInterval(of: .year, for:now)!.end)
        selection = saved("pSelection") ?? now
    }

    var remaining: [Int] {
        let total = max(0, Int(ceil(target.timeIntervalSince(date))))
        return [total / 86400, total / 3600 % 24, total / 60 % 60, total % 60]
    }
    var weekDay: String { calendar.weekdaySymbols[calendar.component(.weekday,from:date)-1] }
    var monthLabel: String { calendar.shortMonthSymbols[calendar.component(.month,from:date)-1] }
    var day: Int { calendar.component(.day,from:date) }
    var dayLeft: String {
        let minutes = max(0, Int(ceil(midnight.end.timeIntervalSince(date)/60)))
        return "\(minutes/60) h \(minutes%60) min left"
    }
    var targetDay: String {
        let d = calendar.dateComponents([.day,.month,.year], from:target)
        return "\(calendar.shortMonthSymbols[d.month!-1]) \(d.day!), \(d.year!)"
    }
    var digital: String {
        let h = clock.hour ?? 0
        return String(format:"%02d:%02d",twelve ? ((h+11)%12)+1 : h, clock.minute ?? 0)
    }
    var title: String {
        let parts = calendar.dateComponents([.month,.year],from:selection)
        return "\(calendar.monthSymbols[parts.month!-1]) \(parts.year!)"
    }
    var first: Date { calendar.dateInterval(of:.month,for:selection)!.start }
    var firstColumn: Int { (calendar.component(.weekday,from:first)+5)%7 }
    var days: Int { calendar.range(of:.day,in:.month,for:first)!.count }
    var selectedDay: Int { calendar.component(.day,from:selection) }
}

struct PersonalDates: View {
    @ObservedObject var tile: Tile
    let id: PanelID

    var body: some View {
        Group {
            if tile.isPreview {
                face(PersonalDateModel(tile:tile,date:.now))
            } else {
                let step = id == .day || id == .calendar ? 60.0 : 1.0
                TimelineView(.periodic(from:Date(timeIntervalSince1970:(Date.now.timeIntervalSince1970/step).rounded(.down)*step),by:step)) { time in
                    face(PersonalDateModel(tile:tile,date:time.date))
                }
            }
        }.onAppear {
            if !tile.isPreview && id == .countdown && tile.options["pTarget"] == nil {
                let target = PersonalDateModel(tile:tile,date:.now).target
                tile.options["pTarget"] = String(target.timeIntervalSince1970)
            }
        }
    }

    @ViewBuilder private func face(_ date:PersonalDateModel) -> some View {
        switch id {
        case .countdown: countdown(date)
        case .clock: clock(date)
        case .day: day(date)
        case .calendar: month(date)
        default: EmptyView()
        }
    }

    private func countdown(_ date:PersonalDateModel) -> some View {
        let counts = date.remaining
        let symbols = ["D","H","M","S"]
        let names = ["gün","saat","dakika","saniye"]
        return ZStack(alignment:.topLeading) {
            Text(date.heading).font(.system(size:14.5,weight:.semibold)).frame(width:82,alignment:.leading).offset(x:11,y:13)
            Circle().fill(Color.rgb(0xf3a6be)).frame(width:7,height:7).position(x:102,y:22)
            ForEach(0..<4,id:\.self) { i in
                let y = 62 + CGFloat(i)*44.6
                Text(symbols[i]).font(.system(size:11,weight:.medium)).opacity(0.78).position(x:18,y:y)
                Text(String(counts[i])).font(.system(size:25,weight:.medium,design:.rounded)).monospacedDigit()
                    .frame(width:70,alignment:.trailing).position(x:67,y:y)
                if i < 3 {
                    Rectangle().fill(.white.opacity(0.10)).frame(width:94,height:0.75).position(x:59,y:y+22)
                }
            }
            Text(date.targetDay).font(.system(size:11.5)).opacity(0.64).position(x:59,y:232)
        }.frame(width:118,height:252)
            .accessibilityElement(children:.ignore).accessibilityLabel(date.heading)
            .accessibilityValue(zip(counts,names).map { "\($0) \($1)" }.joined(separator:" "))
    }

    private func clock(_ date:PersonalDateModel) -> some View {
        ZStack(alignment:.topLeading) {
            PersonalDial(parts:date.clock).frame(width:86,height:86).position(x:69,y:59).accessibilityHidden(true)
            HStack(alignment:.lastTextBaseline,spacing:3) {
                Text(date.digital).font(.system(size:27.5,weight:.medium,design:.rounded)).monospacedDigit()
                if date.twelve { Text((date.clock.hour ?? 0) < 12 ? "AM" : "PM").font(.system(size:10,weight:.medium)) }
            }.frame(width:120,alignment:.leading).position(x:188,y:51)
            Text("\(date.weekDay), \(date.day) \(date.monthLabel)")
                .font(.system(size:12.2,weight:.regular)).opacity(0.82)
                .frame(width:119,alignment:.leading).position(x:187.5,y:75)
        }.frame(width:252,height:118)
    }

    private func day(_ date:PersonalDateModel) -> some View {
        ZStack(alignment:.topLeading) {
            HStack {
                Text(date.weekDay)
                Spacer()
                Text("\(date.monthLabel) \(date.day)")
            }.font(.system(size:13.3,weight:.medium)).frame(width:220).position(x:126,y:26)
            PersonalArc(value:date.sun,symbol:date.arcSymbol).frame(width:220,height:103).position(x:126,y:98)
            HStack(alignment:.lastTextBaseline,spacing:8) {
                Text("\(Int((date.progress*100).rounded())) %")
                    .font(.system(size:41,weight:.bold,design:.rounded)).monospacedDigit().tracking(0.6)
                Text("of the day").font(.system(size:13.2,weight:.medium)).opacity(0.77)
            }.frame(width:222,alignment:.leading).position(x:126,y:195)
            Text(date.dayLeft).font(.system(size:13)).monospacedDigit().opacity(0.75)
                .frame(width:220,alignment:.leading).position(x:126,y:225)
        }.frame(width:252,height:252)
    }

    private func select(_ date:Date?) {
        guard !tile.isPreview, let date else { return }
        tile.options["pSelection"] = String(date.timeIntervalSince1970)
    }

    private func month(_ date:PersonalDateModel) -> some View {
        let cols = ["Mon","Tue","Wed","Thu","Fri","Sat","Sun"]
        return ZStack(alignment:.topLeading) {
            Text(date.title).font(.system(size:16.7,weight:.semibold)).frame(width:154,alignment:.leading).position(x:92,y:29)
            HStack(spacing:3) {
                ForEach([-1,1],id:\.self) { offset in
                    Button {
                        select(date.calendar.date(byAdding:.month,value:offset,to:date.selection))
                    } label: {
                        Image(systemName:offset < 0 ? "chevron.left" : "chevron.right")
                            .font(.system(size:10,weight:.semibold)).frame(width:20,height:20)
                            .background(.white.opacity(0.08),in:Circle())
                    }.accessibilityLabel(offset < 0 ? "Önceki ay" : "Sonraki ay")
                }
            }.position(x:202,y:29)
            ForEach(0..<7,id:\.self) { i in
                Text(cols[i]).font(.system(size:11,weight:.medium)).opacity(0.69)
                    .position(x:30+CGFloat(i)*32,y:55)
            }
            ForEach(1..<(date.days+1),id:\.self) { n in
                let slot = date.firstColumn+n-1
                let selected = n == date.selectedDay
                Button {
                    select(date.calendar.date(byAdding:.day,value:n-1,to:date.first))
                } label: {
                    Text(String(n)).font(.system(size:13.6,weight:selected ? .bold : .regular)).monospacedDigit()
                        .opacity(selected ? 1 : 0.86).frame(width:28,height:26)
                        .background {
                            if selected {
                                Circle().fill(Color.rgb(0x6c58e1).opacity(0.78))
                                    .overlay(Circle().stroke(.white.opacity(0.62),lineWidth:0.85))
                                    .shadow(color:Color.rgb(0x8773f2).opacity(0.65),radius:3)
                                    .frame(width:25,height:25)
                            }
                        }.contentShape(Rectangle())
                }.accessibilityLabel("\(n) \(date.title)").accessibilityAddTraits(selected ? .isSelected : [])
                    .position(x:30 + CGFloat(slot%7)*32, y:79+CGFloat(slot/7)*27)
            }
        }.frame(width:252,height:252)
    }
}

private struct PersonalDial: View {
    let parts:DateComponents
    var body: some View {
        Canvas { context, size in
            let c = size.width/2
            let center = CGPoint(x:c,y:c)
            let circle = Path(ellipseIn: CGRect(origin:.zero,size:size).insetBy(dx:0.5,dy:0.5))
            context.stroke(circle,with:.color(.white.opacity(0.17)),lineWidth:0.8)
            func end(_ mark:Double,_ radius:CGFloat) -> CGPoint {
                let angle = 2 * .pi * mark/60
                return CGPoint(x:c + sin(angle)*radius, y:c - cos(angle)*radius)
            }
            func line(_ a:CGPoint, _ b:CGPoint, _ color:Color, _ width:CGFloat) {
                var p = Path(); p.move(to:a); p.addLine(to:b)
                context.stroke(p,with:.color(color),style:StrokeStyle(lineWidth:width,lineCap:.round))
            }
            for i in 1...11 { line(end(Double(i)*5,32),end(Double(i)*5,36),.white.opacity(0.82),2.0) }
            for x in [c-1.6,c+1.6] {
                line(CGPoint(x:x,y:6.5),CGPoint(x:x,y:14),.white.opacity(0.87),1.55)
            }
            let sec = Double(parts.second ?? 0), min = Double(parts.minute ?? 0) + sec/60
            let hr = Double(parts.hour ?? 0)*5 + min/12
            line(center,end(hr,21),.white.opacity(0.87),2.5)
            line(center,end(min,32),.white.opacity(0.91),1.95)
            line(end(sec,-7),end(sec,34),Color.rgb(0x658bff),1.15)
            context.fill(Path(ellipseIn: CGRect(x:c-3,y:c-3,width:6,height:6)),with:.color(.white.opacity(0.76)))
            context.fill(Path(ellipseIn: CGRect(x:c-1.6,y:c-1.6,width:3.2,height:3.2)),with:.color(Color.rgb(0x6571b7)))
        }
    }
}

private struct PersonalArc:View {
    let value:Double
    let symbol:String
    var body: some View {
        let t = acos(1-2*value) / .pi
        let center = CGPoint(x:8+204*value, y:87.5-65*sin(.pi*t))
        return ZStack {
            Canvas { context, size in
                var base = Path(); base.move(to:CGPoint(x:0,y:87.5)); base.addLine(to:CGPoint(x:220,y:87.5))
                context.stroke(base, with:.color(.white.opacity(0.25)),lineWidth:1.6)
                func arc(_ start:Double, _ stop:Double) -> Path {
                    var line = Path()
                    for i in 0...96 {
                        let a = Double.pi * (start+Double(i)*(stop-start)/96)
                        let pt = CGPoint(x:110 - 102*cos(a), y:87.5 - 65*sin(a))
                        if i == 0 { line.move(to:pt) } else { line.addLine(to:pt) }
                    }
                    return line
                }
                context.stroke(arc(t,1),with:.color(.white.opacity(0.31)),style:StrokeStyle(lineWidth:1.8,lineCap:.round,dash:[1.6,5.4]))
                if t > 0 {
                    let colors = Gradient(colors:[Color.rgb(0x598eff),Color.rgb(0x8cb7ff),Color.rgb(0xffb363)])
                    context.stroke(arc(0,t),with:.linearGradient(colors,startPoint:CGPoint(x:8,y:87.5),endPoint:center),style:StrokeStyle(lineWidth:2.9,lineCap:.round))
                }
            }
            Circle().fill(Color.rgb(0xffbe52).opacity(0.25)).frame(width:37,height:37).position(center)
            Image(systemName:symbol).font(.system(size:22,weight:.semibold)).foregroundStyle(Color.rgb(0xffda48))
                .shadow(color:.orange.opacity(0.75),radius:4).position(center)
        }.accessibilityHidden(true)
    }
}
