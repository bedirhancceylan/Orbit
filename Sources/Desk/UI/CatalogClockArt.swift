import SwiftUI

/// A static 320 × 168 composition per catalogue identity. All instants,
/// places and samples are fixtures. No desktop, timer or provider is created.
struct CatalogClockArt:View {
    let entry:CatalogEntry
    @Environment(\.catalogPulse) private var pulse
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewBuilder var body:some View {
        switch entry {
        case .tool(let kind):
            let format=OrbitFormat.current
            let emphasis=kind == .moon && reduceMotion ? 0 : pulse
            Canvas {context,_ in
                ClockIllustration(canvas:context,format:format,pulse:emphasis).draw(kind)
            }.frame(width:320,height:168).accessibilityHidden(true).allowsHitTesting(false)
        default:EmptyView()
        }
    }
}

private struct ClockIllustration {
    let canvas:GraphicsContext
    let format:OrbitFormat
    let pulse:CGFloat
    private let light=Color.rgb(0xf7f9fc),muted=Color.rgb(0xbbc2cf),faint=Color.rgb(0x303645)
    private let aqua=Color.rgb(0x65e7e1),mint=Color.rgb(0x91f5d2),gold=Color.rgb(0xffce74)
    private let coral=Color.rgb(0xff8762),violet=Color.rgb(0xc0a8ff),ink=Color.rgb(0x090b10)
    private func tr(_ turkish:String,_ english:String)->String {format.english ? english:turkish}
    private var calendar:Calendar {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone = .gmt
        cal.firstWeekday=format.firstWeekday
        return cal
    }
    private func fixture(_ day:Int=29,_ hour:Int=14,_ minute:Int=53,_ second:Int=36)->Date {
        calendar.date(from:.init(year:2026,month:12,day:day,hour:hour,minute:minute,second:second))
            ?? Date(timeIntervalSinceReferenceDate:0)
    }
    private func time(_ date:Date)->String {format.time(date,zone:.gmt)}
    private func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:Color,
                       _ weight:Font.Weight = .semibold,_ anchor:UnitPoint = .leading,
                       maxWidth:CGFloat=280,design:Font.Design = .default) {
        let text=Text(text).font(.system(size:size,weight:weight,design:design)).monospacedDigit()
            .tracking(size>=28 ? -size*0.037:0).foregroundColor(color)
        let resolved=canvas.resolve(text)
        let width=resolved.measure(in:CGSize(width:4096,height:120)).width
        let f=min(1,maxWidth/max(1,width))
        var c=canvas
        c.translateBy(x:x,y:y)
        c.scaleBy(x:f,y:f)
        c.draw(resolved,at:.zero,anchor:anchor)
    }
    private func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat,_ color:Color) {
        canvas.fill(Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:r,style:.continuous),with:.color(color))
    }
    private func circle(_ x:Double,_ y:Double,_ r:Double,_ color:Color) {
        canvas.fill(Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r)),with:.color(color))
    }
    private func glow(_ x:Double,_ y:Double,_ r:Double,_ color:Color) {
        let circle=Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
        canvas.fill(circle,with:.radialGradient(Gradient(colors:[color,.clear]),center:.init(x:x,y:y),startRadius:0,endRadius:r))
    }
    private func line(_ a:CGPoint,_ b:CGPoint,_ width:Double,_ color:Color) {
        var p=Path();p.move(to:a);p.addLine(to:b)
        canvas.stroke(p,with:.color(color),style:.init(lineWidth:width,lineCap:.round))
    }
    private func polar(_ center:CGPoint,_ radius:Double,_ degrees:Double)->CGPoint {
        let radians=degrees*Double.pi/180
        return CGPoint(x:center.x+radius*sin(radians),y:center.y-radius*cos(radians))
    }
    private func ring(_ center:CGPoint,_ radius:Double,_ start:Double,_ end:Double,_ width:Double,_ color:Color) {
        guard end>start else{return}
        var p=Path()
        p.addArc(center:center,radius:radius,startAngle:.degrees(start-90),endAngle:.degrees(end-90),clockwise:false)
        canvas.stroke(p,with:.color(color),style:.init(lineWidth:width,lineCap:.round))
    }

    func draw(_ kind:Kind) {
        switch kind {
        case .clock:clock()
        case .simpleClock:simple()
        case .calendar:month()
        case .flip:flip()
        case .word:words()
        case .world:world()
        case .stopwatch:laps()
        case .pomodoro:pomodoro()
        case .countdown:deadline()
        case .year:periods()
        case .day:day()
        case .breaks:breaks()
        case .breathe:breath()
        case .water:water()
        case .map:earth()
        case .moon:moon()
        case .sun:sun()
        case .stars:stars()
        default:break
        }
    }

    private func dial(_ x:Double,_ y:Double,r:Double,at date:Date,day:Bool=false,small:Bool=false) {
        let center=CGPoint(x:x,y:y)
        let fg=day ? ink:light
        let base=day ? Color.rgb(0xffdda0):Color.rgb(0x1d2331)
        circle(x,y,r,base)
        ring(center,r-0.8,0,360,1,fg.opacity(0.13))
        for i in 0..<60 where !small || i%5==0 {
            let angle=Double(i)*6
            let major=i%5==0
            line(polar(center,r-4,angle),polar(center,r-(major ? (small ? 8:11):7),angle),
                 major ? (small ? 1.5:2.4):0.9,major ? (small ? fg:gold):fg.opacity(0.38))
        }
        if !small {
            for h in [3,6,9,12] {
                let p=polar(center,r-23,Double(h)*30)
                label(String(h),p.x,p.y,12,muted,.medium,.center)
            }
        }
        let parts=calendar.dateComponents([.hour,.minute,.second],from:date)
        let m=Double(parts.minute ?? 0),s=Double(parts.second ?? 0),h=Double(parts.hour ?? 0)
        line(polar(center,-3,h*30+m/2),polar(center,r*0.43,h*30+m/2),small ? 3:5,fg)
        line(center,polar(center,r*0.69,m*6+s/10),small ? 2:3,fg)
        if !small {line(polar(center,-11,s*6),polar(center,r-12,s*6),1.6,coral)}
        if !small || day {accent(polar(center,r*0.69,m*6+s/10),fg)}
        circle(x,y,small ? 3.1:4.6,small ? fg:coral)
        circle(x,y,small ? 1:1.7,base)
    }
    private func clock() {
        let d=fixture(29,10,8,37)
        dial(82,84,r:63,at:d)
        label(ClockISOWeek(d,zone:.gmt).title,162,43,14,gold)
        label(time(d),161,82,42,light,.medium,maxWidth:143)
        label(format.date(d,zone:.gmt,template:"EEE d MMM"),162,120,15,muted,.medium,maxWidth:140)
    }
    private func simple() {
        let d=fixture(29,23,58)
        label(time(d),160,83,107,light.opacity(0.9+0.1*Double(pulse)),.light,.center,maxWidth:282,design:.rounded)
    }
    private func month() {
        let date=fixture(29,14,30)
        label(format.date(date,zone:.gmt,template:"d MMMM"),21,30,20,gold,.bold,maxWidth:143)
        label(format.date(date,zone:.gmt,template:"EEEE"),21,61,15,muted,maxWidth:146)
        label(tr("Grup sunumu","Group presentation"),21,98,17,light,.semibold,maxWidth:151)
        label(tr("Salon B","Room B")+" · "+time(date),21,124,14,muted,.medium,maxWidth:147)
        circle(173,31,3,gold)
        accent(.init(x:173,y:31),gold)
        var c=canvas
        c.translateBy(x:195,y:29)
        c.rotate(by:.degrees(5))
        c.fill(Path(roundedRect:.init(x:0,y:6,width:106,height:112),cornerRadius:7),with:.color(.rgb(0x865527)))
        c.fill(Path(roundedRect:.init(x:0,y:0,width:106,height:112),cornerRadius:5),
               with:.linearGradient(Gradient(colors:[.rgb(0xffed90),.rgb(0xeeb54a)]),
                                    startPoint:.zero,endPoint:.init(x:0,y:114)))
        c.fill(Path(CGRect(x:0,y:0,width:106,height:19)),with:.color(.rgb(0xeec555)))
        for n in 0..<5 {
            c.fill(Path(CGRect(x:11,y:32+13*n,width:82,height:1)),with:.color(.rgb(0xa67931).opacity(0.32)))
        }
        var fold=Path()
        fold.move(to:.init(x:82,y:112))
        fold.addLine(to:.init(x:82,y:90))
        fold.addLine(to:.init(x:106,y:90))
        fold.closeSubpath()
        c.fill(fold,with:.color(.rgb(0xffef93)))
        var scribble=Path()
        scribble.move(to:.init(x:16,y:55))
        scribble.addCurve(to:.init(x:46,y:53),control1:.init(x:26,y:40),control2:.init(x:25,y:60))
        scribble.addLine(to:.init(x:62,y:49))
        scribble.move(to:.init(x:16,y:64))
        scribble.addCurve(to:.init(x:55,y:64),control1:.init(x:19,y:74),control2:.init(x:34,y:55))
        c.stroke(scribble,with:.color(.rgb(0xa67a35)),lineWidth:1.7)
        c.translateBy(x:77,y:12)
        c.rotate(by:.degrees(19))
        c.fill(Path(CGRect(x:0,y:0,width:10,height:80)),with:.color(.rgb(0xd9824b)))
        c.fill(Path(CGRect(x:0,y:0,width:3,height:80)),with:.color(.rgb(0xffc073)))
        c.fill(Path(CGRect(x:0,y:0,width:10,height:8)),with:.color(.rgb(0xfa8591)))
        c.fill(Path(CGRect(x:0,y:8,width:10,height:6)),with:.color(.rgb(0xe6dbcb)))
        var lead=Path()
        lead.move(to:.init(x:0,y:80))
        lead.addLine(to:.init(x:5,y:94))
        lead.addLine(to:.init(x:10,y:80))
        lead.closeSubpath()
        c.fill(lead,with:.color(.rgb(0xffde9a)))
        c.fill(Path(ellipseIn:.init(x:4,y:90,width:2,height:4)),with:.color(ink))
    }
    private func flip() {
        let date=fixture(29,23,59,59)
        label(format.date(date,zone:.gmt),23,31,15,muted,.medium,maxWidth:215)
        if format.twelveHour {label(tr("ÖS","PM"),294,31,15,coral,.bold,.trailing)}
        for (i,value) in [format.twelveHour ? "11":"23","59","59"].enumerated() {
            let x=19+Double(i)*96
            let face=Path(roundedRect:CGRect(x:x,y:53,width:89,height:91),cornerRadius:15,style:.continuous)
            canvas.fill(face,with:.linearGradient(Gradient(colors:[.rgb(0x393e4d),.rgb(0x181c25)]),
                                                  startPoint:.init(x:x,y:53),endPoint:.init(x:x,y:144)))
            label(value,x+44.5,98,58,i==2 ? coral:light,.semibold,.center,maxWidth:76)
            if i==2 {canvas.stroke(face,with:.color(coral.opacity(0.65*Double(pulse))),lineWidth:1.5)}
            rect(x,97.6,89,1.4,0,ink)
            for xx in [x+3,x+82] {rect(xx,93,4,11,2,ink);rect(xx+1,95,2,7,1,muted.opacity(0.55))}
        }
    }
    private func words() {
        let slots=format.english
            ? [["IT IS","TEN"],["TWENTY","FIVE"],["PAST","MINUTES"],["TO","ELEVEN"],["TWELVE","ONE"]]
            : [["SAAT","BİRE"],["ON İKİYE","ÜÇE"],["YİRMİ","BEŞ"],["GEÇİYOR","ON"],["VAR","ÇEYREK"]]
        let active:Set<String>=format.english ? ["IT IS","TWENTY","MINUTES","TO","TWELVE"]:["ON İKİYE","YİRMİ","VAR"]
        label(time(fixture(29,11,43)),73,74,34,light,.medium,.center,maxWidth:107)
        accent(.init(x:80,y:108),aqua)
        for i in 0..<4 {circle(50+Double(i)*15,108,3.8,i<3 ? aqua:faint)}
        for (i,row) in slots.enumerated() {
            let y=32+Double(i)*26
            let firstWidth=Double(row[0].count)*11.2
            let lastWidth=Double(row[1].count)*11.2
            let origin=218-(firstWidth+lastWidth+13)/2
            for n in 0...1 {
                let word=row[n]
                label(word,origin+(n==0 ? 0:firstWidth+13),y,17.1,active.contains(word) ? aqua:faint,
                      .bold,.leading,maxWidth:n==0 ? firstWidth:lastWidth,design:.monospaced)
            }
        }
    }
    private func world() {
        let cities=[tr("Londra","London"),tr("Katmandu","Kathmandu"),"Tokyo"]
        let base=fixture(29,22,10)
        for (i,offset) in [0,345,540].enumerated() {
            let date=base+Double(offset)*60
            let x=60+Double(i)*100
            label(cities[i],x,28,14,muted,.medium,.center,maxWidth:92)
            dial(x,77,r:32,at:date,day:i==2,small:true)
            if offset>0 {label("+1",x+38,107,12,muted,.medium,.center)}
            label(time(date),x,137,19,i==2 ? gold:light,.semibold,.center,maxWidth:93)
        }
    }
    private func laps() {
        label(tr("Kronometre","Stopwatch"),23,31,15,muted)
        label("00:31"+(format.numberLocale.decimalSeparator ?? ".")+"00",21,70,43,light,.medium,maxWidth:183)
        for (i,lap) in [10,12,9].enumerated() {
            let x=25+Double(i)*94
            let tint=[aqua,coral,mint][i]
            rect(x,111,83,8,4,faint)
            rect(x,111,83*Double(lap)/12,8,4,tint)
            if i==2 {accent(.init(x:x+83*Double(lap)/12,y:115),tint)}
            label("0\(i+1)",x,137,13,muted,.medium)
            label("\(lap)"+tr(" sn"," s"),x+83,137,14,tint,.semibold,.trailing)
        }
        circle(265,60,26,aqua)
        for i in [257.0,267.0] {rect(i,50,5.4,20,2.3,ink)}
    }
    private func pomodoro() {
        let center=CGPoint(x:82,y:84)
        let fraction=1122.0/1500
        for i in 0..<4 {
            let start=Double(i)*90+4,end=start+82
            ring(center,55,start,end,7,faint)
            ring(center,55,start,min(end,fraction*360),7,coral)
        }
        for i in 0..<60 {
            let a=Double(i)*6
            line(polar(center,44,a),polar(center,i%5==0 ? 39:42,a),1.1,muted.opacity(0.55))
        }
        accent(polar(center,55,266),coral)
        for x in [72.0,85.0] {rect(x,70,7,28,3,coral)}
        label(tr("Odak","Focus"),161,42,17,coral)
        label("18:42",159,84,47,light,.semibold,maxWidth:143)
        for i in 0..<4 {rect(161+Double(i)*35,123,29,6,3,i<=1 ? coral:faint)}
    }
    private func deadline() {
        label(tr("Dönem sonu","End of term"),24,31,16,gold)
        let end=fixture()+Double(12*86400+6*3600+14*60+39)
        label(format.date(end,zone:.gmt,template:"d MMM y"),297,31,13,muted,.medium,.trailing,maxWidth:125)
        let units=format.english ? ["Days","Hours","Minutes","Seconds"]:["Gün","Saat","Dakika","Saniye"]
        for (i,n) in ["12","06","14","39"].enumerated() {
            let x=54+Double(i)*71
            label(n,x,i==0 ? 77:83,i==0 ? 48:32,i==0 ? light:muted,.semibold,.center)
            label(units[i],x,115,13,i==0 ? gold:muted,.medium,.center)
        }
        accent(.init(x:182,y:139),gold)
        for i in 0..<39 {rect(23+Double(i)*7.1,136,4,7,2,i<23 ? gold:faint)}
    }
    private func periods() {
        let units:[Calendar.Component]=[.year,.month,.weekOfYear,.day]
        let names=format.english ? ["Year","Month","Week","Day"]:["Yıl","Ay","Hafta","Gün"]
        for i in units.indices {
            let y=33+Double(i)*34
            let tint=[violet,aqua,mint,gold][i]
            let p=ClockMath.progress(units[i],fixture(),calendar:calendar)
            label(names[i],22,y,14.5,muted,.medium,maxWidth:47)
            for n in 0..<32 {
                let x=81+Double(n)*4.9
                rect(x,y-7,3.2,14,1.6,faint)
                let on=min(1,max(0,p*32-Double(n)))
                if on>0 {rect(x,y-7,3.2*on,14,1.6,tint)}
            }
            if i==3 {accent(.init(x:81+p*156.8,y:y),tint)}
            label(format.percent(p*100,digits:1),298,y,15.5,tint,.semibold,.trailing,maxWidth:57)
        }
    }
    private func day() {
        let data=ClockDayReading(date:fixture(),calendar:calendar)
        label(data.dateLabel,23,33,14.5,muted,.medium,maxWidth:201)
        label(data.time,297,33,14.5,muted,.medium,.trailing,maxWidth:80)
        label(data.percent,21,85,49,light,.semibold)
        label(data.timeLeft,23,129,14,mint,.medium,maxWidth:134)
        let center=CGPoint(x:231,y:124)
        ring(center,60,-90,90,5,faint)
        var arc=Path()
        arc.addArc(center:center,radius:60,startAngle:.degrees(180),endAngle:.degrees(180+180*data.fraction),clockwise:false)
        canvas.stroke(arc,with:.linearGradient(Gradient(colors:[aqua,violet]),startPoint:.init(x:171,y:124),
                                                 endPoint:.init(x:291,y:124)),style:.init(lineWidth:5,lineCap:.round))
        let dot=polar(center,60,180*data.fraction-90)
        accent(dot,aqua)
        circle(dot.x,dot.y,7,ink);circle(dot.x,dot.y,5.4,light)
    }
    private func breaks() {
        let a=CGPoint(x:78,y:70)
        glow(a.x,a.y,76,mint.opacity(0.10))
        var eye=Path()
        eye.move(to:.init(x:19,y:70))
        eye.addCurve(to:.init(x:137,y:70),control1:.init(x:49,y:21),control2:.init(x:107,y:21))
        eye.addCurve(to:.init(x:19,y:70),control1:.init(x:107,y:119),control2:.init(x:49,y:119))
        eye.closeSubpath()
        canvas.fill(eye,with:.color(mint.opacity(0.08)))
        canvas.stroke(eye,with:.color(mint),lineWidth:2)
        // Intervals are fixed. Only the eye follows the attention cue.
        let pupil=CGPoint(x:a.x + 9*pulse,y:a.y - 2*pulse)
        ring(pupil,22,0,360,3,mint.opacity(0.80))
        circle(pupil.x,pupil.y,18,mint.opacity(0.28))
        circle(pupil.x,pupil.y,12,ink)
        circle(pupil.x+5,pupil.y-5,3.2,light)
        label(tr("Göz molası","Eye break"),153,42,16,mint)
        label(CatalogIntervalExample.interval(CatalogIntervalExample.eye,format:format),
              152,76,23,light,.bold,maxWidth:146,design:.rounded)
        rect(26,117,268,1,0,faint)
        label(tr("Ayağa kalk","Stand up"),26,137,16,muted)
        label(CatalogIntervalExample.interval(CatalogIntervalExample.stand,format:format),
              294,137,18,violet,.semibold,.trailing,maxWidth:146,design:.rounded)
    }
    private func breath() {
        let p=CGPoint(x:83,y:84)
        glow(p.x,p.y,82,violet.opacity(0.22))
        let line=Path(ellipseIn:CGRect(x:27,y:28,width:112,height:112))
        canvas.stroke(line,with:.linearGradient(Gradient(colors:[violet,.rgb(0x8dc6fd),aqua]),
                      startPoint:.init(x:29,y:30),endPoint:.init(x:137,y:138)),lineWidth:5+1.5*pulse)
        label("4",p.x,p.y,56,light,.light,.center,design:.rounded)
        label(tr("Kutu nefesi","Box breathing"),161,48,16,muted,maxWidth:141)
        label(tr("Nefes al","Breathe in"),160,82,26,light,.semibold,maxWidth:142)
        for i in 0...3 {
            let x=162+Double(i)*35
            rect(x,116,27,4,2,i==0 ? aqua:faint)
        }
    }
    private func water() {
        var glass=Path()
        glass.move(to:.init(x:29,y:26))
        glass.addLine(to:.init(x:122,y:26))
        glass.addLine(to:.init(x:111,y:132))
        glass.addQuadCurve(to:.init(x:100,y:142),control:.init(x:110,y:142))
        glass.addLine(to:.init(x:51,y:142))
        glass.addQuadCurve(to:.init(x:40,y:132),control:.init(x:41,y:142))
        glass.closeSubpath()
        var c=canvas
        c.clip(to:glass)
        c.fill(glass,with:.color(.rgb(0x10253a)))
        for i in 0...1 {
            var water=Path()
            water.move(to:.init(x:19,y:150))
            for x in 19...129 {
                let y=69.5+3.1*sin(Double(x)/15+Double(i)*2)
                water.addLine(to:.init(x:Double(x),y:y))
            }
            water.addLine(to:.init(x:129,y:150))
            water.closeSubpath()
            let gradient=Gradient(colors:[i==0 ? aqua:Color.rgb(0x47aef4),.rgb(0x2b58b3)])
            c.fill(water,with:.linearGradient(gradient,startPoint:.init(x:64,y:66),endPoint:.init(x:64,y:144)))
        }
        for (x,y,r) in [(64.0,102.0,3.4),(73,82,1.8),(57,120,1.3),(89,93,1.9)] {
            circle(x,y,r,light.opacity(0.5))
        }
        line(.init(x:40,y:36),.init(x:49,y:127),3,light.opacity(0.35))
        canvas.stroke(glass,with:.color(aqua.opacity(0.64+0.36*Double(pulse))),lineWidth:2+pulse)
        label(tr("Bugün","Today"),152,42,16,aqua)
        label(tr("5 bardak","5 glasses"),150,83,36,light,.semibold,maxWidth:151)
        for n in 0..<8 {rect(152+Double(n)*19,118,13,13,4,n<5 ? aqua:faint)}
    }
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
    private func earth() {
        let sky=ClockSun(fixture())
        func xy(_ lat:Double,_ lon:Double)->CGPoint {
            CGPoint(x:(lon+180)/360*294+13,y:(90-lat)/180*138+6)
        }
        var night=Path()
        night.move(to:.init(x:0,y:0))
        for i in 0...360 {
            let lon=Double(i)-180
            let angle=atan(-cos((lon-sky.longitude)*ClockSun.degree)/tan(sky.declination))
            night.addLine(to:xy(angle/ClockSun.degree,lon))
        }
        night.addLine(to:.init(x:320,y:0))
        night.closeSubpath()
        canvas.fill(night,with:.color(.rgb(0x111734)))
        var dark=Path(),day=Path()
        for (lat,lon) in Self.land {
            let point=xy(Double(lat),Double(lon))
            let b=CGRect(x:point.x-1.18,y:point.y-1.18,width:2.36,height:2.36)
            if sky.elevation(Double(lat),Double(lon))>0 {day.addEllipse(in:b)}
            else {dark.addEllipse(in:b)}
        }
        canvas.fill(dark,with:.color(.rgb(0x505e97)))
        canvas.fill(day,with:.color(aqua))
        let sun=xy(sky.declination/ClockSun.degree,sky.longitude)
        glow(sun.x,sun.y,22,gold.opacity(0.6))
        circle(sun.x,sun.y,6,ink);circle(sun.x,sun.y,4.8,gold)
        let place=xy(41.01,28.98)
        circle(place.x,place.y,7,ink)
        ring(place,5.6,0,360,1.5+pulse,light)
        circle(place.x,place.y,3.5,coral)
        accent(place,coral)
        label(tr("İstanbul","Istanbul"),23,138,17,light)
        label(format.time(fixture(),zone:TimeZone(identifier:"Europe/Istanbul") ?? .gmt),
              297,138,22,coral,.medium,.trailing)
    }
    private func moon() {
        let phase=CatalogMoonExample.phase
        let r=55.0
        glow(81,84,80,muted.opacity(0.24))
        var c=canvas
        c.translateBy(x:81,y:84)
        if phase>0.5 {c.scaleBy(x:-1,y:1)}
        c.fill(Path(ellipseIn:CGRect(x:-r,y:-r,width:2*r,height:2*r)),with:.color(.rgb(0x272e45)))
        var lit=Path()
        lit.addArc(center:.zero,radius:r,startAngle:.degrees(-90),endAngle:.degrees(90),clockwise:false)
        var terminator=Path()
        for n in 0...98 {
            let a=Double(n)*Double.pi/98
            let boundary=CGPoint(x:r*sin(a)*cos(phase*2*Double.pi),y:r*cos(a))
            lit.addLine(to:boundary)
            if pulse>0 {
                if n==0 {terminator.move(to:boundary)} else {terminator.addLine(to:boundary)}
            }
        }
        lit.closeSubpath()
        c.fill(lit,with:.linearGradient(Gradient(colors:[light,.rgb(0xd9d6bb)]),
                                         startPoint:.init(x:r,y:-r),endPoint:.init(x:0,y:r)))
        c.clip(to:lit)
        for i in 1...60 {
            let x=sin(Double(i*41))*r,y=cos(Double(i*7))*r
            let radius=Double(i%7+1)*1.6
            c.fill(Path(ellipseIn:CGRect(x:x-radius,y:y-radius,width:2*radius,height:2*radius)),with:.color(.gray.opacity(0.17)))
        }
        if pulse>0 {
            // Reuse the exact terminator, clipped to the illuminated side.
            let band=terminator.trimmedPath(from:0.035,to:0.965)
            let core=terminator.trimmedPath(from:0.08,to:0.92)
            let alpha=Double(min(1,pulse))
            let violet=Color.rgb(0x7663bf)
            c.stroke(band,with:.color(violet.opacity(0.13*alpha)),
                     style:.init(lineWidth:16,lineCap:.round,lineJoin:.round))
            c.stroke(core,with:.color(violet.opacity(0.27*alpha)),
                     style:.init(lineWidth:8,lineCap:.round,lineJoin:.round))
            c.stroke(core,with:.color(.white.opacity(0.96*alpha)),
                     style:.init(lineWidth:3.5,lineCap:.round,lineJoin:.round))
        }
        label(tr("Küçülen şişkin ay","Waning gibbous"),153,39,15,muted,.medium,maxWidth:149)
        label(format.percent(CatalogMoonExample.illuminated,digits:1),151,78,38,light,.medium,maxWidth:150)
        label(tr("İstanbul","Istanbul"),153,122,16,violet,.medium,maxWidth:144)
    }
    private func sun() {
        let instant=fixture(28,10,15)
        guard let interval=ClockSun(instant).interval(41.01,28.98) else{return}
        let zone=TimeZone(identifier:"Europe/Istanbul") ?? .gmt
        let shown=ClockSolarDisplay(interval)
        label(tr("İstanbul","Istanbul"),24,31,16,light)
        label(format.duration(minutes:shown.minutes),296,31,17,gold,.semibold,.trailing)
        func point(_ t:Double)->CGPoint {CGPoint(x:28+264*t,y:113-58*sin(t*Double.pi))}
        var horizon=Path()
        for n in 0...180 {
            let pt=point(Double(n)/180)
            if n==0 {horizon.move(to:pt)} else {horizon.addLine(to:pt)}
        }
        canvas.stroke(horizon,with:.linearGradient(Gradient(colors:[coral,gold,coral]),
                      startPoint:point(0),endPoint:point(1)),lineWidth:2)
        horizon.closeSubpath()
        canvas.fill(horizon,with:.linearGradient(Gradient(colors:[gold.opacity(0.33),.clear]),
                                                startPoint:point(0.5),endPoint:.init(x:160,y:113)))
        line(point(0),point(1),1.2,faint)
        let p=point(instant.timeIntervalSince(interval.start)/interval.duration)
        glow(p.x,p.y,33,gold.opacity(0.56+0.35*Double(pulse)))
        circle(p.x,p.y,9.2,gold)
        for i in [0.0,1] {
            let pt=point(i)
            circle(pt.x,pt.y,3.3,coral)
            let text=format.time(i==0 ? shown.start:shown.end,zone:zone)
            label(text,i==0 ? 24:296,136,17,light,.medium,i==0 ? .leading:.trailing)
        }
    }
    private func stars() {
        glow(36,117,172,.rgb(0x282866))
        glow(167,76,126,.rgb(0x333772))
        glow(273,21,158,.rgb(0x155571))
        for n in 0..<440 {
            let a=Double(n)
            let x=160+164*sin(0.37*a+0.33)
            let y=84+88*cos(0.154*a+1.8)
            let r=0.4+Double((n%17)%6)*0.135
            circle(x,y,r,(n%4==0 ? aqua:light).opacity(0.3+Double(n%5)*0.12))
        }
        for (i,a) in [(107.0,95.0),(233,50),(55,54),(271,122),(173,131)] {
            let size:Double=i==107 ? 9:4
            glow(i,a,2.75*size,aqua.opacity(0.44+(i==107 ? 0.48*Double(pulse):0)))
            line(.init(x:i-size,y:a),.init(x:i+size,y:a),0.8,light)
            line(.init(x:i,y:a-size),.init(x:i,y:a+size),0.8,light)
            circle(i,a,0.24*size,light)
        }
    }
    private func accent(_ point:CGPoint,_ color:Color) {
        guard pulse>0 else{return}
        glow(point.x,point.y,17,color.opacity(0.65*Double(pulse)))
    }
}
