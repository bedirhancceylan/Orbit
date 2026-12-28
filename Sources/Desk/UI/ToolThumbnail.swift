import SwiftUI

/// The gallery is inert. Only the inspector or an installed widget needs
/// an actual service, view model, drag destination, camera or active timeline.
struct ToolThumbnail:View {
    let kind:Kind
    let style:Finish
    var body:some View {
        WidgetSurface(size:kind.toolSize,style:style) {
            content
                .frame(width:324,height:kind.tall ? 324:148)
                .font(.system(size:20,weight:.medium,design:.rounded))
                .foregroundStyle(.white).tint(.cyan).lineLimit(1).minimumScaleFactor(0.75)
        }
    }
    @ViewBuilder private var content:some View {
        switch kind {
        case .clock,.simpleClock,.calendar,.flip,.word,.world,.stopwatch,.pomodoro,.countdown,
             .year,.day,.breaks,.breathe,.water,.map,.moon,.sun,.stars,.hourglass:
            ClockThumbnail(kind:kind)
        case .system,.activity,.battery,.energy,.temperature,.devices,.cameraMic,.network,.disks,.ports,
             .timeMachine,.appTime,.speedTest,.audio,.servers,.github,.git,.pulls,.uptime,.terminal,.compare:
            SystemThumbnail(kind:kind)
        case .weather,.air,.radar,.pollen,.landscape,.mac,.concert,.mirror,.photos,.music:
            VisualThumbnail(kind:kind)
        case .currencies,.stocks,.crypto,.revenue:
            FinanceThumbnail(kind:kind)
        case .timer,.aiLimits:EmptyView()
        default:WorkspaceThumbnail(kind:kind)
        }
    }
}

private struct WorkspaceThumbnail:View {
    let kind:Kind
    private var aqua:Color {Color.rgb(0x75f0d6)}
    private var rows:[String] {
        switch kind {
        case .note:return [orbitText("Proje fikirleri","Project ideas"),"1. "+orbitText("Haftayı planla","Plan the week"),"2. "+orbitText("Notları düzenle","Organize notes")]
        case .reminders:return [orbitText("Okuma ödevi","Reading assignment"),orbitText("Tasarım sunumu","Design review"),orbitText("Kitabı iade et","Return the book")]
        case .news:return [orbitText("Bilim ve teknoloji","Science and technology"),orbitText("Kültür ve sanat","Arts and culture"),orbitText("Spor gündemi","Sports")]
        case .reading:return ["SwiftUI","Human Interface Guidelines","Swift Charts"]
        case .clipboard:return ["⌘C     Orbit","https://example.com","let count = 42"]
        case .dropZone,.folder,.dropTools:return ["Notes.pdf","Plan.md","Sky.jpg"]
        case .shortcut:return [orbitText("Odaklan","Focus"),orbitText("Toplantı","Meeting"),orbitText("Gün sonu","End of day")]
        case .home:return [orbitText("Masa lambası","Desk light"),orbitText("Salon","Living room"),orbitText("İyi geceler","Good night")]
        default:return []
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            Label(kind.localizedToolName,systemImage:kind.icon).font(.system(size:23,weight:.bold,design:.rounded))
            Spacer(minLength:0)
            main
            Spacer(minLength:0)
        }.padding(8).frame(maxWidth:.infinity,alignment:.leading)
    }
    @ViewBuilder private var main:some View {
        switch kind {
        case .calculator:
            Text("126").font(.system(size:46,weight:.semibold)).frame(maxWidth:.infinity,alignment:.trailing)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:7) {
                ForEach(["7","8","9","÷","4","5","6","×","1","2","3","−","0",",","=","+"],id:\.self) {v in
                    Text(v).frame(maxWidth:.infinity).frame(height:34)
                        .background("÷×−+=".contains(v) ? Color.orange:.white.opacity(0.14),in:Capsule())
                }
            }
        case .convert:
            value("1","km")
            Image(systemName:"arrow.up.arrow.down").foregroundStyle(aqua).frame(maxWidth:.infinity)
            value("1.000","m")
        case .web:
            VStack(alignment:.leading,spacing:15) {
                Label("example.com",systemImage:"lock.fill").opacity(0.85)
                RoundedRectangle(cornerRadius:10).fill(LinearGradient(colors:[.blue,.indigo,.purple],startPoint:.topLeading,endPoint:.bottomTrailing))
                    .frame(height:98).overlay(Image(systemName:"globe").font(.system(size:52)))
                ForEach([264,210,116],id:\.self){w in Capsule().fill(.white.opacity(0.36)).frame(width:CGFloat(w),height:8)}
            }.padding(14).background(.white.opacity(0.12),in:RoundedRectangle(cornerRadius:18))
        case .trash:
            HStack(spacing:18){
                Image(systemName:"trash.fill").font(.system(size:42)).foregroundStyle(.white.opacity(0.85))
                Text("3").font(.system(size:48,weight:.bold,design:.rounded))
                Text(orbitText("öğe","items")).opacity(0.8)
            }
        case .apps,.toolbox,.dropZone,.folder,.dropTools:
            let symbols = kind == .apps ? ["safari.fill","calendar","music.note","envelope.fill","map.fill","camera.fill"] :
                kind == .toolbox ? ["ruler","number","wrench.and.screwdriver","key.fill"]:["doc.text.fill","folder.fill","photo.fill"]
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:kind == .toolbox ? 4:3),spacing:22) {
                ForEach(symbols.indices,id:\.self){i in
                    VStack(spacing:9) {
                        Image(systemName:symbols[i]).font(.system(size:31)).frame(width:60,height:60)
                            .background([Color.blue,.orange,.indigo,.teal][i%4].gradient,in:RoundedRectangle(cornerRadius:15))
                        if rows.indices.contains(i) {Text(rows[i]).font(.system(size:15))}
                    }
                }
            }
            if kind == .dropTools || kind == .dropZone {
                Label(orbitText("Buraya bırak","Drop here"),systemImage:"arrow.down.to.line")
                    .frame(maxWidth:.infinity).frame(height:70).overlay(RoundedRectangle(cornerRadius:18).strokeBorder(.white.opacity(0.6),style:StrokeStyle(lineWidth:2,dash:[8])))
            }
        case .password:
            HStack {Text("•••• •••• ••••").font(.system(size:26,design:.monospaced));Spacer();Image(systemName:"doc.on.doc")}
            Capsule().fill(aqua).frame(height:7)
        case .quote:
            Text(orbitText("Her gün bir sayfa.","One page a day.")).font(.system(size:26,weight:.medium,design:.serif))
        case .football:
            HStack {team("A",.blue);Spacer();Text("2 – 1").font(.system(size:50,weight:.bold,design:.rounded));Spacer();team("B",.orange)}
            Text(orbitText("Maç sonu","Full time")).frame(maxWidth:.infinity).opacity(0.8)
        case .note:
            ForEach(rows.indices,id:\.self){i in
                Text(rows[i]).font(.system(size:i == 0 ? 30:22,weight:i == 0 ? .bold:.medium)).padding(.vertical,5)
                Divider().overlay(.white.opacity(0.35))
            }
        default:
            ForEach(rows.indices,id:\.self){i in
                HStack(spacing:12) {
                    Image(systemName:kind == .reminders ? (i==0 ? "checkmark.circle.fill":"circle"):kind.icon)
                        .foregroundStyle([aqua,Color.orange,Color.cyan][i])
                    Text(rows[i])
                    Spacer(minLength:0)
                    if kind == .home || kind == .shortcut {Image(systemName:"play.fill").font(.caption)}
                }.padding(13).background(.white.opacity(0.10),in:RoundedRectangle(cornerRadius:15))
            }
        }
    }
    private func team(_ title:String,_ color:Color)->some View {
        Image(systemName:"shield.fill").font(.system(size:54)).foregroundStyle(color.gradient).overlay(Text(title).bold())
    }
    private func value(_ number:String,_ unit:String)->some View {
        HStack{Text(number).font(.system(size:32,weight:.bold));Spacer();Text(unit).foregroundStyle(aqua)}
            .padding(18).background(.white.opacity(0.1),in:RoundedRectangle(cornerRadius:16))
    }
}

private struct FinanceThumbnail:View {
    let kind:Kind
    var figures:(String,String,String) {
        switch kind {
        case .stocks:return ("AAPL","194,50 $","+1,42 %")
        case .currencies:return ("EUR / USD","1,0825","+0,32 %")
        case .crypto:return ("BTC / USD","68.520 $","+2,24 %")
        default:return (orbitText("Bu ay","This month"),"12.400 ₺","+8,50 %")
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Label(kind.localizedToolName,systemImage:kind.icon).bold()
            Text(figures.0).opacity(0.78).padding(.top,10)
            Text(figures.1).font(.system(size:42,weight:.bold,design:.rounded))
            Label(figures.2,systemImage:"arrow.up.right").foregroundStyle(.mint)
            Spacer()
            GeometryReader {g in
                let points:[CGFloat]=[0.78,0.54,0.65,0.64,0.28,0.37,0.75,0.53,0.31,0.4,0.12,0.2,0.09]
                if kind == .revenue {
                    HStack(alignment:.bottom,spacing:8) {
                        ForEach(points.indices,id:\.self){i in
                            RoundedRectangle(cornerRadius:5).fill(.mint.gradient).frame(height:(1-points[i])*g.size.height)
                        }
                    }.frame(maxHeight:.infinity,alignment:.bottom)
                } else {
                    Path { p in
                        for (i,v) in points.enumerated(){
                            let point=CGPoint(x:CGFloat(i)*g.size.width/12,y:v*g.size.height)
                            if i==0 {p.move(to:point)} else {p.addLine(to:point)}
                        }
                    }.stroke(.mint,style:StrokeStyle(lineWidth:5,lineCap:.round,lineJoin:.round))
                }
            }.frame(height:104)
        }.padding(12)
    }
}

private struct VisualThumbnail:View {
    let kind:Kind
    var body:some View {
        VStack(spacing:16) {
            Label(kind.localizedToolName,systemImage:kind.icon).font(.system(size:23,weight:.bold,design:.rounded))
                .frame(maxWidth:.infinity,alignment:.leading)
            Spacer(minLength:0)
            switch kind {
            case .weather:
                HStack {
                    Text("24°").font(.system(size:78,weight:.bold,design:.rounded))
                    Spacer()
                    Image(systemName:"cloud.sun.fill").symbolRenderingMode(.multicolor).font(.system(size:79))
                }
                HStack {ForEach([10,11,12,13],id:\.self){n in
                    VStack(spacing:14){Text("\(n):00");Image(systemName:n < 12 ? "cloud.sun.fill":"sun.max.fill").symbolRenderingMode(.multicolor);Text("\(n+13)°").bold()}
                        .frame(maxWidth:.infinity).padding(.vertical,14).background(.white.opacity(0.10),in:RoundedRectangle(cornerRadius:14))
                }}
            case .air,.pollen:
                ZStack {
                    Circle().stroke(.white.opacity(0.16),lineWidth:14)
                    Circle().trim(from:0,to:kind == .air ? 0.38:0.6).stroke(kind == .air ? Color.mint:Color.yellow,style:StrokeStyle(lineWidth:14,lineCap:.round)).rotationEffect(.degrees(-90))
                    VStack {Text(kind == .air ? "38":"60").font(.system(size:58,weight:.bold));Text(kind == .air ? "AQI":orbitText("Çim","Grass"))}
                }.frame(width:170,height:170)
                Text(kind == .air ? "PM2.5   9     ·     PM10   16":"µg/m³").opacity(0.85)
            case .radar:
                ZStack{
                    Image(systemName:"map.fill").symbolRenderingMode(.hierarchical).font(.system(size:160)).opacity(0.42)
                    ForEach(1...3,id:\.self){n in Circle().stroke(.mint.opacity(0.72),lineWidth:2).frame(width:CGFloat(n*65),height:CGFloat(n*65))}
                    Circle().fill(.blue).frame(width:20,height:20).overlay(Circle().stroke(.white,lineWidth:3))
                }
                ProgressView(value:0.7).tint(.mint)
            case .music,.concert:
                HStack(spacing:7) {
                    ForEach(0..<23,id:\.self){i in Capsule().fill(LinearGradient(colors:[.mint,.cyan,.indigo],startPoint:.top,endPoint:.bottom)).frame(height:CGFloat(22+(i*37)%105))}
                }.padding(.horizontal,8)
                if kind == .music {ProgressView(value:0.32).tint(.white)}
                HStack(spacing:46){
                    Image(systemName:"backward.fill")
                    Image(systemName:kind == .music ? "play.fill":"hifispeaker.2.fill").font(.system(size:42))
                    Image(systemName:"forward.fill")
                }.font(.system(size:28))
            case .photos,.landscape:
                ZStack {
                    LinearGradient(colors:[.rgb(0x4862c6),.rgb(0xf8a295)],startPoint:.top,endPoint:.bottom)
                    Circle().fill(.yellow.opacity(0.88)).frame(width:60).offset(x:76,y:-38)
                    Image(systemName:"mountain.2.fill").font(.system(size:178)).foregroundStyle(.indigo.gradient).offset(y:49)
                    if kind == .landscape {Image(systemName:"house.fill").font(.system(size:66)).offset(x:-30,y:53)}
                }.frame(height:212).clipShape(RoundedRectangle(cornerRadius:21))
            case .mirror:
                Image(systemName:"person.crop.circle").font(.system(size:154,weight:.thin))
                Image(systemName:"camera.fill").frame(width:52,height:52).background(.white.opacity(0.14),in:Circle())
            default:
                Image(systemName:"laptopcomputer").font(.system(size:140)).overlay(Image(systemName:"battery.75percent").font(.system(size:46)).foregroundStyle(.mint))
                Text("MacBook").font(.title.bold())
            }
            Spacer(minLength:0)
        }.padding(10)
    }
}
