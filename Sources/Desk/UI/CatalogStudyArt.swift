import SwiftUI
import Engine

/// Synthetic P05, P25–28. No desktop, timer, account or schedule is constructed.
struct CatalogStudyArt:View {
    let entry:CatalogEntry
    @Environment(\.catalogPulse) private var pulse
    private let mint=Color.rgb(0x76efcf),sky=Color.rgb(0x87dafa),gold=Color.rgb(0xffcb79)
    private let dim=Color.rgb(0xb3beca),lilac=Color.rgb(0xc6b0ff)
    private var format:OrbitFormat {.current}
    private func stamp(_ h:Int,_ m:Int)->String {
        format.time(Date(timeIntervalSince1970:Double(h*3600+m*60)),zone:TimeZone(secondsFromGMT:0)!)
    }
    private func line(_ text:String,_ size:CGFloat,_ color:Color = .white,_ weight:Font.Weight = .semibold)->some View {
        Text(text).font(.system(size:size,weight:weight)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.75).foregroundStyle(color)
    }
    @ViewBuilder var body:some View {
        switch entry {
        case .panel(.timer):timer
        case .panel(.three):tasks
        case .panel(.shuttle):shuttle
        case .panel(.friends):friends
        case .panel(.limits):limits
        default:EmptyView()
        }
    }
    private var timer:some View {
        VStack(spacing:9) {
            HStack(spacing:14) {
                ZStack {
                    Circle().stroke(sky.opacity(0.19),lineWidth:6)
                    Circle().trim(from:0,to:0.63).stroke(mint,style:StrokeStyle(lineWidth:6,lineCap:.round))
                        .rotationEffect(.degrees(-90))
                    Circle().stroke(sky.opacity(0.35+0.65*Double(pulse)),lineWidth:1.6)
                        .frame(width:10+4*pulse,height:10+4*pulse).offset(y:-32).rotationEffect(.degrees(226.8))
                    Image(systemName:"pause.fill").font(.system(size:20,weight:.bold)).foregroundStyle(mint)
                }.frame(width:64,height:64)
                VStack(alignment:.leading,spacing:0) {
                    line(orbitText("Kalan süre","Time left"),14,dim,.medium)
                    line("15:45",44).tracking(-1)
                }.frame(width:159,alignment:.leading)
            }.frame(height:81)
            HStack(spacing:6) {
                ForEach(Countdown.presets,id:\.self) { value in
                    let selected=value==25
                    Text(format.minutes(value)).font(.system(size:12,weight:.semibold))
                        .lineLimit(1).minimumScaleFactor(0.82)
                        .foregroundStyle(selected ? mint:dim)
                        .frame(width:50,height:29)
                        .background((selected ? mint:dim).opacity(selected ? 0.16:0.08),in:Capsule())
                }
            }
        }
    }
    private var tasks:some View {
        let rows=[orbitText("Fizik raporu","Physics report"),orbitText("Problem seti","Problem set"),orbitText("Ders notları","Lecture notes")]
        return VStack(spacing:8) {
            ForEach(0..<3,id:\.self) { i in
                HStack(spacing:13) {
                    ZStack {
                        Circle().stroke(i==1 ? dim:mint,lineWidth:i==0 ? 2+1.4*pulse:1.6)
                        if i==0 {Circle().fill(mint).padding(6)}
                        if i==2 {Image(systemName:"checkmark").font(.system(size:13,weight:.bold)).foregroundStyle(mint)}
                    }.frame(width:23,height:23)
                    line(rows[i],17,i==2 ? dim:.white,i==0 ? .semibold:.medium).strikethrough(i==2)
                    Spacer(minLength:2)
                    if i != 2 {Image(systemName:"timer").font(.system(size:20)).foregroundStyle(i==0 ? sky:dim)}
                }.padding(.horizontal,12).frame(height:39)
                    .background(i==0 ? mint.opacity(0.11):.clear,in:RoundedRectangle(cornerRadius:13))
            }
        }.padding(.horizontal,16)
    }
    private var friends:some View {
        let names=[orbitText("Arkadaş 1","Friend 1"),orbitText("Arkadaş 2","Friend 2")]
        return HStack(spacing:8) {
            VStack(alignment:.leading,spacing:9) {
                line(orbitText("Bugün","Today"),16,dim)
                line(format.duration(minutes:95),27,mint)
                Label(orbitText("Paylaşım kapalı","Sharing off"),systemImage:"lock.fill")
                    .font(.system(size:13,weight:.medium)).foregroundStyle(dim).lineLimit(2)
                    .padding(.vertical,7).padding(.horizontal,9)
                    .background(dim.opacity(0.09),in:RoundedRectangle(cornerRadius:10))
                    .overlay(RoundedRectangle(cornerRadius:10).stroke(dim.opacity(Double(pulse)),lineWidth:1.5))
            }.frame(maxWidth:.infinity,alignment:.leading)
            VStack(alignment:.leading,spacing:16) {
                ForEach(0..<2,id:\.self) { i in
                    HStack(spacing:7) {
                        let color=i==0 ? lilac:gold
                        Image(systemName:"person.fill").font(.system(size:15,weight:.medium)).foregroundStyle(color)
                            .frame(width:31,height:31).background(color.opacity(0.16),in:Circle())
                        VStack(alignment:.leading,spacing:3) {
                            line(names[i],14)
                            line(orbitText("Bilinmiyor","Unknown"),12,dim,.regular)
                        }
                    }
                }
            }.frame(width:117,alignment:.leading)
        }.padding(.horizontal,21)
    }
    private var limits:some View {
        VStack(spacing:18) {
            ForEach(0..<2,id:\.self) {i in
                let amount=i==0 ? 68.0:42.0
                let color=i==0 ? mint:sky
                VStack(alignment:.leading,spacing:9) {
                    HStack(alignment:.lastTextBaseline,spacing:6) {
                        line(i==0 ? orbitText("5 saat","5 hours"):orbitText("7 gün","7 days"),17)
                        Spacer(minLength:3)
                        line(i==0 ? stamp(16,40):orbitText("Cuma","Friday"),14,dim,.medium)
                        line(format.percent(amount),22,color).frame(minWidth:66,alignment:.trailing)
                    }
                    Capsule().fill(color.opacity(0.13)).frame(height:10)
                        .overlay(alignment:.leading) {
                            Capsule().fill(LinearGradient(colors:[color.opacity(0.62),color],startPoint:.leading,endPoint:.trailing))
                                .frame(width:270*amount/100)
                                .overlay(alignment:.trailing) {
                                    Circle().stroke(color.opacity(Double(pulse)),lineWidth:1.5)
                                        .frame(width:14,height:14).offset(x:2)
                                }
                        }
                }
            }
        }.frame(width:270)
    }
    private var shuttle:some View {
        ZStack(alignment:.topLeading) {
            RadialGradient(colors:[Color.rgb(0x1480ac).opacity(0.17),.clear],center:.init(x:0.79,y:0.46),startRadius:0,endRadius:79)
            CampusCoach().frame(width:139,height:108).offset(x:161,y:20)
            line(orbitText("Kampüs → Kadıköy","Campus → Kadıköy"),16,sky).offset(x:22,y:20)
            line(stamp(14,15),format.twelveHour ? 31:43).frame(width:148,height:49,alignment:.leading).offset(x:20,y:42)
            line(orbitText("15 dk sonra çık","Leave in 15 min"),16,mint).offset(x:22,y:91)
            HStack {
                line(orbitText("Kalkış","Departure"),13,dim,.medium)
                Spacer()
                line(stamp(14,30),15)
            }.frame(width:276).offset(x:22,y:134)
            Canvas { context,_ in
                var path=Path()
                path.move(to:.init(x:4,y:6));path.addLine(to:.init(x:276,y:6))
                context.stroke(path,with:.color(Color.rgb(0x31535d)),lineWidth:1.8)
                context.stroke(path.trimmedPath(from:0,to:pulse),with:.color(mint.opacity(0.68)),lineWidth:2)
                for i in 0...15 {
                    let x=4+CGFloat(i)*272/15
                    let r:CGFloat=i==0 || i==15 ? 3.4:1.2
                    context.fill(Path(ellipseIn:CGRect(x:x-r,y:6-r,width:r*2,height:r*2)),
                                 with:.color(i==0 ? sky:i==15 ? mint:dim.opacity(0.65)))
                }
            }.frame(width:280,height:12).offset(x:20,y:120)
        }.frame(width:320,height:168)
    }
}

/// Local vector geometry from Design Studio's M025 handoff. The coach is
/// stationary. Only the route between the departure and exit marks is lit.
private struct CampusCoach:View {
    var body:some View {
        Canvas { c,_ in
            func polygon(_ points:[CGPoint],_ colors:[Int]) {
                var p=Path()
                p.addLines(points);p.closeSubpath()
                let r=p.boundingRect
                let stops=colors.map {Color.rgb($0)}
                c.fill(p,with:.linearGradient(Gradient(colors:stops),startPoint:r.origin,endPoint:.init(x:r.midX,y:r.maxY)))
            }
            func oval(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:Int) {
                c.fill(Path(ellipseIn:.init(x:x-w,y:y-h,width:2*w,height:2*h)),with:.color(Color.rgb(color)))
            }
            func stroke(_ x:CGFloat,_ y:CGFloat,_ a:CGFloat,_ b:CGFloat,_ color:Int,_ weight:CGFloat=1.5) {
                var p=Path();p.move(to:.init(x:x,y:y));p.addLine(to:.init(x:a,y:b))
                c.stroke(p,with:.color(Color.rgb(color)),style:StrokeStyle(lineWidth:weight,lineCap:.round))
            }
            oval(68,95,68,12,0x03060c)
            polygon([.init(x:16,y:21),.init(x:99,y:6),.init(x:137,y:20),.init(x:136,y:76),.init(x:59,y:101),.init(x:17,y:91)],[0x74d8e2,0x266486,0x184968])
            polygon([.init(x:13,y:24),.init(x:25,y:14),.init(x:102,y:4),.init(x:136,y:19),.init(x:59,y:35)],[0xdbf2ff,0x72b8db])
            stroke(30,23,104,12,0xdafaff,3)
            polygon([.init(x:66,y:34),.init(x:135,y:21),.init(x:134,y:54),.init(x:67,y:70)],[0x5183a1,0x213b59,0x102941])
            for i in 0..<6 {
                let x=68+CGFloat(i)*11.1,y=34-CGFloat(i)*2.1
                stroke(x,y,x-0.8,y+36-CGFloat(i)*0.65,0x75b7cf)
            }
            stroke(68,73,135,57,0xc8f4ef,3)
            stroke(69,79,135,62,0x76efcf)
            var face=Path()
            face.move(to:.init(x:10,y:31));face.addQuadCurve(to:.init(x:23,y:21),control:.init(x:10,y:19))
            face.addLine(to:.init(x:52,y:26));face.addQuadCurve(to:.init(x:64,y:40),control:.init(x:65,y:29))
            face.addLine(to:.init(x:63,y:94));face.addQuadCurve(to:.init(x:53,y:101),control:.init(x:63,y:103))
            face.addLine(to:.init(x:17,y:95));face.addQuadCurve(to:.init(x:8,y:83),control:.init(x:8,y:93));face.closeSubpath()
            c.fill(face,with:.linearGradient(Gradient(colors:[Color.rgb(0xecfaff),Color.rgb(0x60b2d2)]),startPoint:.init(x:15,y:23),endPoint:.init(x:38,y:101)))
            polygon([.init(x:14,y:29),.init(x:60,y:35),.init(x:59,y:74),.init(x:12,y:67)],[0x5183a1,0x213b59,0x102941])
            polygon([.init(x:15,y:32),.init(x:46,y:36),.init(x:14,y:51)],[0x7196ae,0x3b5d78])
            stroke(13,86,57,93,0x256282,4)
            stroke(15,74,24,75,0xfff9c9,4);stroke(46,79,55,80,0xfff9c9,4)
            stroke(30,91,42,92,0xf8e287,3)
            for (x,y,s):(CGFloat,CGFloat,CGFloat) in [(76,92,1),(122,77,0.83)] {
                oval(x,y,9*s,11.4*s,0x03060c);oval(x,y,6.6*s,9*s,0x293748)
                oval(x,y,4.6*s,6*s,0x859bad);oval(x,y,2.3*s,3.6*s,0x233446)
            }
            stroke(65,46,73,44,0xb9deec,2);stroke(73,44,74,53,0xb9deec,2);oval(74,54,3.2,5,0x123047)
            stroke(11,37,4,36,0xd1ecf6,2);stroke(4,36,4,44,0xd1ecf6,2);oval(4,45,3,5,0x214769)
            stroke(24,66,35,58,0x152638);stroke(38,68,51,61,0x152638)
        }.scaleEffect(0.985,anchor:.topLeading)
    }
}
