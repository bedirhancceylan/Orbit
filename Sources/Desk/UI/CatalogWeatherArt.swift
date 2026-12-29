import SwiftUI

/// All observations, radar shapes and street patterns here are synthetic.
/// Live and cached provider views keep their own attribution outside the catalog.
struct CatalogWeatherArt: View {
    let entry: CatalogEntry
    @Environment(\.catalogPulse) private var pulse
    private var accent:Double {Double(pulse)}
    private let sky=Color.rgb(0x83ccff), mint=Color.rgb(0x91f5d2)
    private let gold=Color.rgb(0xffc86a), iris=Color.rgb(0xb7a2ff)
    private let dim=Color.rgb(0xabb4c3)
    private var format:OrbitFormat { .current }

    var body: some View {
        Group {
            switch entry {
            case .panel(.weather): hourly
            case .tool(.weather): summary
            case .panel(.air): airQuality
            case .tool(.air): pollutants
            case .panel(.radar): panelRadar
            case .tool(.radar): historyRadar
            case .panel(.caffeine): caffeine
            case .tool(.toolbox): sleep
            case .tool(.pollen): pollen
            case .tool(.currencies): currency
            case .tool(.stocks): market(crypto:false)
            case .tool(.crypto): market(crypto:true)
            case .tool(.football): scores
            default: EmptyView()
            }
        }
        .frame(width:320,height:168)
        .font(.system(size:13,weight:.medium)).monospacedDigit()
        .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func clock(_ hour:Int,_ minute:Int=0) -> String {
        format.time(Date(timeIntervalSince1970:Double(hour*3600+minute*60)),zone:.gmt)
    }

    private func hourLabel(_ hour:Int) -> String {
        clock(hour).replacingOccurrences(of:":00",with:"")
            .replacingOccurrences(of:" AM",with:"A").replacingOccurrences(of:" PM",with:"P")
    }

    private func highlight(_ tint:Color) -> some View {
        RoundedRectangle(cornerRadius:8).fill(tint.opacity(0.04+0.14*accent))
            .overlay(RoundedRectangle(cornerRadius:8).stroke(tint.opacity(0.23+0.66*accent),lineWidth:1+0.5*pulse))
    }

    private func ringPoint(_ degrees:Double,radius:CGFloat) -> some View {
        ZStack {
            Circle().fill(mint.opacity(0.17+0.33*accent)).frame(width:16,height:16)
            Circle().fill(.white).frame(width:6,height:6)
                .overlay(Circle().stroke(mint,lineWidth:1+1.2*pulse))
        }
        .offset(x:radius*cos(degrees * .pi / 180),y:radius*sin(degrees * .pi / 180))
    }

    private func headline(_ text:String,_ size:CGFloat=34) -> some View {
        Text(text).font(.system(size:size,weight:.semibold,design:.rounded))
    }

    private var hourly:some View {
        VStack(alignment:.leading,spacing:11) {
            HStack {
                VStack(alignment:.leading,spacing:0) {
                    Text("İstanbul").font(.system(size:16,weight:.semibold)).foregroundStyle(sky)
                    HStack(alignment:.firstTextBaseline,spacing:6) {
                        headline("18°",45)
                        Text(orbitText("Yağmur","Rain")).font(.system(size:15,weight:.semibold)).foregroundStyle(dim)
                    }
                }
                Spacer()
                ZStack {
                    let fill=LinearGradient(colors:[.white,Color.rgb(0x8cbce6)],startPoint:.top,endPoint:.bottom)
                    Circle().fill(fill).frame(width:47,height:47).offset(y:-8)
                    Capsule().fill(fill).frame(width:81,height:36).offset(y:2)
                    HStack(spacing:10) {
                        ForEach(0..<5,id:\.self) {i in
                            Capsule().fill(i%2==0 ? sky:.blue).frame(width:3,height:i%2==0 ? 12:17).rotationEffect(.degrees(22))
                        }
                    }.offset(y:31)
                }.frame(width:106,height:64)
            }
            Rectangle().fill(sky.opacity(0.24)).frame(height:1)
            HStack {
                ForEach(0..<6,id:\.self) {i in
                    if i>0 {Spacer(minLength:3)}
                    VStack(spacing:4) {
                        Text(["18°","18°","19°","19°","20°","21°"][i]).font(.system(size:15,weight:.semibold))
                            .foregroundStyle(i==0 ? sky:.white)
                        Text(i==0 ? orbitText("Şimdi","Now"):hourLabel(10+i))
                            .font(.caption).foregroundStyle(dim)
                    }.background { if i==0 {highlight(sky).padding(-4)} }
                }
            }
        }.frame(width:276)
    }

    private var summary: some View {
        ZStack {
            Canvas { ctx, _ in
                let center=CGPoint(x:243,y:58)
                ctx.fill(Path(CGRect(x:180,y:0,width:134,height:122)),
                         with:.radialGradient(.init(colors:[gold.opacity(0.27),.clear]),center:center,startRadius:5,endRadius:61))
                for i in 0..<16 {
                    let angle=Double(i)*Double.pi/8
                    let dx=cos(angle),dy=sin(angle)
                    var ray=Path()
                    ray.move(to:.init(x:243+33*dx,y:58+33*dy))
                    ray.addLine(to:.init(x:243+38*dx,y:58+38*dy))
                    let selected=i == 12
                    ctx.stroke(ray,with:.color(gold.opacity(selected ? 0.68+0.32*accent : 0.62)),
                               style:.init(lineWidth:selected ? 2+2*pulse : 2,lineCap:.round))
                }
                let sun=Path(ellipseIn:.init(x:216,y:31,width:54,height:54))
                ctx.fill(sun,with:.linearGradient(.init(colors:[.rgb(0xfff7ae),.rgb(0xffa448)]),
                                                   startPoint:.init(x:243,y:31),endPoint:.init(x:243,y:85)))
                ctx.stroke(sun,with:.color(gold.opacity(0.55*accent)),lineWidth:1.8)
                let cloud=Color.rgb(0xffefc4)
                for (x,y,r) in [(209.0,72.0,12.0),(233,68,17),(251,74,13),(268,82,12)] {
                    var shape=Path()
                    shape.addArc(center:.init(x:x,y:y),radius:r,startAngle:.degrees(180),endAngle:.degrees(360),clockwise:false)
                    ctx.fill(shape,with:.color(cloud.opacity(0.72)))
                }
                for (i,w) in [86.0,65,49].enumerated() {
                    let line=CGRect(x:236-w/2,y:73+CGFloat(i)*5,width:w,height:2.2)
                    ctx.fill(Path(roundedRect:line,cornerRadius:1),with:.color(gold))
                }
            }
            Text("İzmir").font(.system(size:17,weight:.semibold)).foregroundStyle(gold)
                .frame(width:160,alignment:.leading).position(x:102,y:30)
            headline("23 °C",43).frame(width:168,alignment:.leading).position(x:104,y:71)
            Text("19° – 26°").font(.system(size:14,weight:.semibold)).position(x:243,y:106)
            Rectangle().fill(gold.opacity(0.22)).frame(width:276,height:1).position(x:160,y:120)
            HStack {
                Text(orbitText("Hissedilen 22°","Feels like 22°")).foregroundStyle(dim)
                Spacer()
                Text(format.percent(5)+orbitText(" yağış"," rain")).foregroundStyle(gold)
            }.font(.system(size:14,weight:.semibold)).frame(width:276).position(x:160,y:140)
        }
    }

    private var airQuality:some View {
        ZStack(alignment:.topLeading) {
            Canvas { context,_ in
                for j in 0..<15 {
                    var path=Path()
                    for i in 0..<18 {
                        let x=136+Double(i)*10
                        let rise=sin((Double(i)+Double(j)*0.18)*0.38)*13
                        let y=47+rise+sin(Double(i)*0.5+1.8)*6+Double(j)*2.1
                        if i==0 {path.move(to:CGPoint(x:x,y:y))}
                        else {path.addLine(to:CGPoint(x:x,y:y))}
                    }
                    let tint:Color = j<5 ? .rgb(0xc2efb1):j<10 ? mint:sky
                    context.stroke(path,with:.color(tint.opacity(0.17+sin(Double(j)*Double.pi/14)*0.66)),lineWidth:1.35)
                }
                for i in 0..<29 {
                    let x=151+abs(sin(Double(i)*3.41))*140
                    let y=23+sin(Double(i)*0.91)*16+Double(i%4)*14
                    context.fill(Path(ellipseIn:CGRect(x:x,y:y,width:2.4,height:2.4)),with:.color(mint.opacity(0.48)))
                }
                for (i,n) in [24,26,31,39,43,48,42,37,35,31,28,23,21,27,32,34].enumerated() {
                    let h=Double(n)*0.66
                    let rect=CGRect(x:22+Double(i)*17.35,y:125-h,width:11.3,height:h)
                    let color:Color = i==15 ? .white:n>40 ? gold:mint
                    context.fill(Path(roundedRect:rect,cornerRadius:3),with:.color(color.opacity(0.68+Double(i)*0.02)))
                    if i==15 {
                        let cursor=Path(roundedRect:rect.insetBy(dx:-2.5,dy:-2.5),cornerRadius:4)
                        context.stroke(cursor,with:.color(mint.opacity(0.31+0.69*accent)),lineWidth:1+pulse)
                    }
                }
            }
            HStack {
                Text("İstanbul").font(.system(size:16,weight:.semibold)).foregroundStyle(mint)
                Spacer()
                Text("PM₂.₅   10 µg/m³")
            }.frame(width:276).offset(x:22,y:17)
            HStack(alignment:.lastTextBaseline,spacing:5) {
                headline("34",53)
                VStack(alignment:.leading,spacing:1) {Text("EU").foregroundStyle(dim);Text("AQI")}
            }.offset(x:19,y:33)
            Text(clock(14)).font(.system(size:12,weight:.medium)).foregroundStyle(dim)
                .frame(width:276,alignment:.trailing).offset(x:22,y:135)
        }
    }

    private var pollutants:some View {
        VStack(spacing:10) {
            HStack(spacing:21) {
                ZStack {
                    GaugeRing(value:0.75,color:.white.opacity(0.13),width:6,track:.clear,start:135)
                    GaugeRing(value:0.75*0.34,color:mint,width:6,track:.clear,start:135)
                    ringPoint(135+270*0.34,radius:49)
                    VStack(spacing:0) {
                        headline("34",32)
                        Text(orbitText("Avrupa AQI","EU AQI")).font(.system(size:10)).foregroundStyle(dim)
                    }
                }.frame(width:104,height:104)
                VStack(spacing:7) {
                    ForEach(0..<4,id:\.self) {i in
                        HStack(spacing:4) {
                            Text(["PM₂.₅","PM₁₀","O₃","NO₂"][i]).foregroundStyle(dim)
                            Spacer()
                            Text(["10","16","71","14"][i]).fontWeight(.semibold)
                            Text("µg/m³").font(.system(size:10)).foregroundStyle(dim)
                        }
                    }
                }
            }
            Text(clock(10)).font(.system(size:12,weight:.medium)).foregroundStyle(dim)
                .frame(width:278,alignment:.trailing)
        }.frame(width:278)
    }

    private var radarMap:some View {
        Canvas { context,_ in
            var seed=407
            func random() -> Double {
                seed=seed*16807%2147483647
                return Double(seed-1)/2147483646
            }
            func dot(_ x:Double,_ y:Double,_ radius:Double,_ color:Color) {
                context.fill(Path(ellipseIn:CGRect(x:x-radius,y:y-radius,width:2*radius,height:2*radius)),with:.color(color))
            }
            dot(70,70,70,.rgb(0x213543))
            for _ in 0..<38 {dot(random()*140,random()*140,random()*18,.rgb(0x2d5251).opacity(0.55))}
            for i in 0..<31 {
                var path=Path()
                path.move(to:CGPoint(x:random()*145,y:0))
                path.addQuadCurve(to:CGPoint(x:random()*145,y:140),control:CGPoint(x:random()*150,y:random()*145))
                context.stroke(path,with:.color(dim.opacity(0.3)),lineWidth:i%4==0 ? 1.2:0.6)
            }
            var river=Path()
            river.move(to:.init(x:63,y:-4))
            river.addCurve(to:.init(x:75,y:62),control1:.init(x:74,y:23),control2:.init(x:40,y:46))
            river.addCurve(to:.init(x:74,y:156),control1:.init(x:106,y:90),control2:.init(x:46,y:119))
            context.stroke(river,with:.color(sky.opacity(0.55)),lineWidth:3)
            for i in 0..<5 {
                let r=Double(i)*16+7
                let rect=CGRect(x:70-r,y:70-r,width:2*r,height:2*r)
                context.stroke(Path(ellipseIn:rect),with:.color(dim.opacity(0.32)),lineWidth:1)
            }
            for (index,hex) in [0x2648c5,0x326af0,0x279bf1,0x2cd4ee,0x36debd,0x93f5a2,0xefe37d].enumerated() {
                let level=Double(index)
                for (x,y,r) in [(86-level,32+level*1.5,36-level*5),(39-level,98-level,24-level*3.5)] {
                    var front=Path()
                    for i in 0..<85 {
                        let a=Double(i)*2*Double.pi/85
                        let radius=(0.9+0.18*sin(6*a)+0.27*random())*r
                        let u=cos(a)*radius,v=sin(a)*radius*2
                        let point=CGPoint(x:x+u*0.79-v*0.61,y:y+u*0.61+v*0.79)
                        if i==0 {front.move(to:point)} else {front.addLine(to:point)}
                    }
                    front.closeSubpath()
                    context.fill(front,with:.color(.rgb(hex).opacity(0.8)))
                }
            }
            dot(70,70,10,.black.opacity(0.35))
            dot(70,70,7,.white)
            dot(70,70,4.6,.blue)
        }.frame(width:140,height:140).clipShape(Circle())
            .overlay(Circle().stroke(.white.opacity(0.22),lineWidth:1))
    }

    private var panelRadar:some View {
        HStack(spacing:9) {
            VStack(alignment:.leading,spacing:6) {
                Text("İstanbul").font(.system(size:17,weight:.semibold)).foregroundStyle(sky)
                headline(clock(14,20),format.twelveHour ? 27:39)
                HStack(spacing:10) {
                    ForEach(0..<7,id:\.self) {i in
                        Capsule().fill(i==6 ? mint:dim.opacity(0.46)).frame(width:6,height:10)
                            .overlay { if i==6 {Capsule().stroke(mint.opacity(0.32+0.68*accent),lineWidth:1+pulse).padding(-3)} }
                    }
                }
            }.frame(width:131,height:125,alignment:.leading)
            radarMap
        }
    }

    private var caffeine:some View {
        let end=clock(14,29)
        return HStack(spacing:18) {
            ZStack {
                GaugeRing(value:0.8,color:mint,width:3,track:.clear)
                ringPoint(-90+360*0.8,radius:59.5)
                if let image=MeterCoffee.cup {
                    Image(nsImage:image).resizable().scaledToFit().frame(width:106,height:106)
                }
            }.frame(width:122,height:122)
            VStack(alignment:.leading,spacing:7) {
                HStack(alignment:.firstTextBaseline,spacing:6) {
                    headline("24",47)
                    Text(orbitText("dk kaldı","min left")).font(.system(size:17,weight:.medium)).foregroundStyle(mint)
                }.frame(height:47)
                Text(orbitText(end+"’a kadar","Until "+end)).font(.system(size:15,weight:.medium))
                HStack(spacing:7) {
                    Image(systemName:"stop.fill").font(.system(size:10)).foregroundStyle(mint)
                    Text(orbitText("Durdur","Stop")).font(.system(size:14,weight:.medium))
                }.frame(maxWidth:.infinity).frame(height:35).background(Color.rgb(0x242c39),in:Capsule())
                    .padding(.top,5)
            }.frame(width:134,alignment:.leading)
        }
    }

    private var sleep:some View {
        HStack(spacing:14) {
            if let image=WorkAwake.screen {
                Image(nsImage:image).resizable().scaledToFit().frame(width:121,height:110)
            }
            VStack(alignment:.leading,spacing:11) {
                HStack(spacing:6) {
                    Image(systemName:"infinity").foregroundStyle(mint)
                        .background(highlight(mint).padding(-4))
                    Text(orbitText("Durdurana kadar","Until stopped"))
                }
                Label(orbitText("Ekran açık","Display on"),systemImage:"display").foregroundStyle(dim)
                HStack(spacing:7) {
                    Image(systemName:"stop.fill").font(.system(size:10)).foregroundStyle(mint)
                    Text(orbitText("Durdur","Stop"))
                }.frame(maxWidth:.infinity).frame(height:31).background(.white.opacity(0.11),in:Capsule())
            }
        }.frame(width:280)
    }


    private var historyRadar:some View {
        ZStack {
            Canvas { context,size in
                let area=CGRect(origin:.zero,size:size)
                context.fill(Path(area),with:.linearGradient(.init(colors:[.rgb(0x203748),.rgb(0x0b1926)]),
                                                            startPoint:.zero,endPoint:CGPoint(x:320,y:168)))
                var river=Path()
                river.move(to:.init(x:125,y:-8))
                river.addCurve(to:.init(x:239,y:175),control1:.init(x:93,y:86),control2:.init(x:264,y:54))
                context.stroke(river,with:.color(sky.opacity(0.4)),lineWidth:4)
                for i in 0..<9 {
                    let y=Double(i)*23-10
                    var road=Path()
                    road.move(to:.init(x:0,y:y))
                    road.addCurve(to:.init(x:330,y:168-y),control1:.init(x:120,y:y-44),control2:.init(x:160,y:146-y))
                    context.stroke(road,with:.color(.white.opacity(0.12)),lineWidth:i==4 ? 2.2:0.85)
                }
                for i in 0..<3 {
                    let r=CGFloat(22+25*i)
                    context.stroke(Path(ellipseIn:CGRect(x:160-r,y:76-r,width:2*r,height:2*r)),with:.color(.white.opacity(0.18)),lineWidth:0.8)
                }
                for i in 0..<39 {
                    for j in 0..<21 {
                        let x=Double(i)*8.5,y=Double(j)*8.5
                        let w=x+y*0.51+35
                        let rain=sin(w/42)+0.32*sin(y/15)+0.27*cos((x-y)/11)
                        if rain>0.26 {
                            let c=rain>1.16 ? gold:rain>0.85 ? mint:sky
                            context.fill(Path(ellipseIn:CGRect(x:x-7,y:y-7,width:15,height:15)),with:.color(c.opacity(0.34)))
                        }
                    }
                }
            }
            Circle().fill(sky).frame(width:13,height:13).overlay(Circle().stroke(.white,lineWidth:2)).offset(y:-8)
            LinearGradient(colors:[.black.opacity(0.52),.clear,.black.opacity(0.65)],startPoint:.top,endPoint:.bottom)
            VStack {
                HStack {
                    Label("München",systemImage:"location.fill")
                    Spacer()
                    Text(clock(9,40))
                }
                Spacer()
                HStack(spacing:8) {
                    ForEach(0..<10,id:\.self) {i in
                        let active=i==7
                        Capsule().fill(active ? sky:.white.opacity(0.36)).frame(width:active ? 20:7,height:7)
                            .overlay { if active {Capsule().stroke(sky.opacity(0.32+0.68*accent),lineWidth:1+pulse).padding(-3)} }
                    }
                    Spacer()
                    Text(clock(10)).font(.system(size:11))
                }
            }.padding(18)
        }.background(.black)
    }

    private var pollen: some View {
        VStack(spacing:10) {
            HStack {
                Image(systemName:"leaf.fill").foregroundStyle(mint)
                Text("Rettenberg").fontWeight(.semibold)
                Spacer()
                Text(orbitText("tane/m³","grains/m³")).foregroundStyle(dim)
            }
            Grid(horizontalSpacing:13,verticalSpacing:6) {
                GridRow {
                    Color.clear.frame(width:85,height:1)
                    ForEach(0..<3,id:\.self){i in
                        Text([orbitText("Sal","Tue"),orbitText("Çar","Wed"),orbitText("Per","Thu")][i])
                            .foregroundStyle(dim).font(.caption)
                    }
                }
                ForEach(0..<3,id:\.self) { row in
                    GridRow {
                        Text([orbitText("Huş","Birch"),orbitText("Çimen","Grass"),orbitText("Kızılağaç","Alder")][row])
                            .frame(width:85,alignment:.leading)
                            .background { if row==0 {highlight(mint).padding(-4)} }
                        ForEach(0..<3,id:\.self) {col in
                            let value=[38,34,22,6,4,8,0,0,0][row*3+col]
                            Text(String(value)).frame(width:50,height:23)
                                .background(mint.opacity(0.07+Double(value)/105),in:RoundedRectangle(cornerRadius:7))
                        }
                    }
                }
            }
        }.frame(width:278)
    }

    private var currency: some View {
        VStack(spacing:6) {
            HStack {Text("EUR").foregroundStyle(dim); Spacer();headline(format.number(2.5,digits:2),32)}
            HStack {Image(systemName:"arrow.up.arrow.down").foregroundStyle(mint);Rectangle().fill(.white.opacity(0.15)).frame(height:1)}
            HStack {Text("USD").foregroundStyle(dim); Spacer();headline(format.number(10,digits:2),32).foregroundStyle(mint)
                    .background(highlight(mint).padding(.horizontal,-6))}
            HStack {
                Text("1 EUR = 4 USD")
                Spacer()
                Text(orbitText("25 Ara","Dec 25"))
            }.foregroundStyle(dim).font(.caption)
        }.frame(width:272)
    }

    private func market(crypto:Bool) -> some View {
        let color=crypto ? gold:mint
        return VStack(spacing:7) {
            HStack(alignment:.firstTextBaseline) {
                VStack(alignment:.leading,spacing:2) {
                    Text(crypto ? "EX-USD":"EX · USD").foregroundStyle(dim)
                    headline(format.number(crypto ? 26.4:24.2,digits:2),29)
                }
                Spacer()
                Text("+"+format.percent(crypto ? 10:5.22,digits:2)).foregroundStyle(color)
                    .background(highlight(color).padding(-5))
            }
            Canvas {context,size in
                let values:[Double] = crypto ? [0.65,0.59,0.73,0.49,0.36,0.31,0.4,0.52,0.43,0.48,0.19,0.08] : [0.8,0.67,0.7,0.48,0.57,0.23,0.39,0.33,0.23,0.39,0.24,0.15]
                if !crypto {
                    var base=Path()
                    base.move(to:.init(x:0,y:42));base.addLine(to:.init(x:size.width,y:42))
                    context.stroke(base,with:.color(dim.opacity(0.62)),style:.init(lineWidth:1,dash:[4,4]))
                }
                var line=Path()
                for (i,v) in values.enumerated() {
                    let point=CGPoint(x:4+CGFloat(i)*(size.width-8)/CGFloat(values.count-1),y:v*size.height)
                    if i==0 || (!crypto && i==7) {line.move(to:point)} else {line.addLine(to:point)}
                    if i==values.count-1 || (crypto && i==0) {
                        context.fill(Path(ellipseIn:CGRect(x:point.x-3.5,y:point.y-3.5,width:7,height:7)),with:.color(color))
                    }
                }
                context.stroke(line,with:.color(color),style:.init(lineWidth:2.5,lineCap:.round,lineJoin:.round))
            }.frame(height:53)
            HStack {
                Text(crypto ? format.duration(minutes:1440):clock(10))
                Spacer()
                Text(clock(crypto ? 18:16))
            }.font(.caption).foregroundStyle(dim)
        }.frame(width:278)
    }

    private var scores:some View {
        VStack(spacing:13) {
            HStack {
                Image(systemName:"soccerball").foregroundStyle(mint)
                Text(orbitText("Bitti","Final")).foregroundStyle(dim)
                Spacer()
                Text(orbitText("25 Ara","Dec 25")).foregroundStyle(dim)
            }
            ForEach(0..<2,id:\.self) {i in
                HStack {
                    Circle().fill(i==0 ? sky:iris).frame(width:9,height:9)
                    Text(i==0 ? "Atlas":"Nova").frame(maxWidth:.infinity,alignment:.leading)
                    Text(i==0 ? "2 – 1":clock(19,30))
                        .font(.system(size:i==0 ? 22:15,weight:.semibold,design:.rounded))
                        .frame(width:87,height:36).background(.white.opacity(0.09),in:RoundedRectangle(cornerRadius:10))
                        .overlay { if i==0 {highlight(mint)} }
                    Text(i==0 ? "Bora":"Arda").frame(maxWidth:.infinity,alignment:.trailing)
                    Circle().fill(i==0 ? gold:mint).frame(width:9,height:9)
                }
            }
        }.frame(width:277)
    }
}

enum RainWindow {
    static func amount(_ mm:Double?) -> String {
        guard let mm else {return "–"}
        let value=SourceFormatting.number(mm,format:.current,digits:0...6)
        return value+" mm"
    }

    static func summary(hours:[String],amounts:[Double?]) -> String {
        guard !hours.isEmpty,amounts.count==hours.count else {return "–"}
        var unknown=false
        for (hour,value) in zip(hours,amounts) {
            guard let value else {unknown=true;continue}
            if value > 0 {
                let time=SourceFormatting.clock(hour)
                guard time != "–" else {return "–"}
                let label=unknown ? "" : orbitText("İlk yağış tahmini","First expected rain")+" · "
                return label+time+" · "+amount(value)
            }
        }
        return unknown ? "–" : orbitText("Bu aralıkta yağış görünmüyor","No rain forecast in this window")
    }

    static func tick(_ hour:String) -> String {
        let label=SourceFormatting.clock(hour,compact:true)
        return label.replacingOccurrences(of:" AM",with:"A").replacingOccurrences(of:" PM",with:"P")
    }
}

private enum SourceFormatting {
    static func clock(_ input:String, compact:Bool = false, format:OrbitFormat = .current) -> String {
        if input == "Now" { return format.english ? "Now":"Şimdi" }
        let parts = input.split(separator:":",omittingEmptySubsequences:false)
        guard (1...2).contains(parts.count),let hour=Int(parts[0]),(0...23).contains(hour),
              let minute = parts.count == 1 ? 0 : Int(parts[1]),(0...59).contains(minute) else { return "–" }
        let local = Date(timeIntervalSince1970:Double(hour*3600 + minute*60))
        let text = format.time(local,zone:.gmt)
        return compact && minute == 0 ? text.replacingOccurrences(of:":00",with:"") : text
    }

    static func number(_ value:Double, format:OrbitFormat, digits:ClosedRange<Int> = 0...2) -> String {
        value.formatted(.number.locale(format.numberLocale).grouping(.never).precision(.fractionLength(digits)))
    }
}
