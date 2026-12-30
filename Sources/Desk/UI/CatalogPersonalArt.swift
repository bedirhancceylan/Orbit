import SwiftUI

/// Pure, local artwork. The host provides the 320 × 168 clip, background and
/// one shared, bounded pulse. No timers, model writes, network or media access.
struct CatalogPersonalArt: View {
    let entry: CatalogEntry
    @Environment(\.catalogPulse) private var pulse

    @ViewBuilder var body: some View {
        switch entry {
        case .panel(.countdown): countdown
        case .panel(.clock): clock
        case .panel(.files): fileTray
        case .panel(.day): day
        case .panel(.currency): exchange
        case .panel(.audio): output
        case .panel(.stock): stock
        case .panel(.music): record
        case .panel(.desk): miniature(.desk)
        case .panel(.calendar): calendar
        case .panel(.clipboard): clipboard
        case .tool(.music): cassette
        case .tool(.hourglass): miniature(.glass)
        case .tool(.mac): miniature(.laptop)
        case .tool(.landscape): miniature(.cottage)
        case .tool(.concert): miniature(.stage)
        default: EmptyView()
        }
    }

    private var aqua:Color { .rgb(0x81f4d2) }
    private var mist:Color { .rgb(0xb7bfcd) }
    private var output:some View {
        let (name,transport,volume)=PersonalSamples.audio
        return VStack(alignment:.leading,spacing:11) {
            HStack(alignment:.firstTextBaseline,spacing:6) {
                Text(OrbitFormat.current.percent(Double(volume))).font(.system(size:30,weight:.bold,design:.rounded))
                    .foregroundStyle(aqua)
                Spacer()
                Text(name).font(.system(size:15,weight:.semibold))
            }
            Canvas { c,size in
                let count=25
                let filled=CGFloat(count)*CGFloat(volume)/100
                let step=size.width/CGFloat(count)
                for i in 0..<count {
                    let x=step*CGFloat(i)+1.5
                    let height=11+42*CGFloat(i)/24
                    let tone=Color(hue:0.52-0.116*Double(i)/24,saturation:0.64,brightness:0.97)
                    let mark=Path(roundedRect:CGRect(x:x,y:size.height-height,width:step-3,height:height),cornerRadius:3.8)
                    let fraction=filled-CGFloat(i)
                    if fraction>0 {
                        var bar=c
                        if fraction<1 {
                            bar.clip(to:Path(CGRect(x:x,y:0,width:(step-3)*fraction,height:size.height)))
                        }
                        bar.fill(mark,with:.linearGradient(Gradient(colors:[tone, tone.opacity(0.68)]),
                            startPoint:.init(x:x,y:size.height-height),endPoint:.init(x:x,y:size.height)))
                    } else { c.stroke(mark,with:.color(Color.rgb(0x48565b)),lineWidth:1.2) }
                    if fraction>0 && fraction<=1 {c.stroke(mark,with:.color(.white.opacity(0.78+Double(pulse)*0.22)),lineWidth:1+1.2*pulse)}
                }
            }.frame(height:56)
            HStack {
                Image(systemName:"speaker.fill")
                Spacer()
                Image(systemName:"speaker.wave.3.fill")
            }.overlay {Text(transport)}.font(.system(size:13,weight:.semibold)).foregroundStyle(mist)
        }.frame(width:276,height:138).frame(width:320,height:168)
    }

    private var record:some View {
        HStack(spacing:14) {
            Canvas { ctx,_ in
                ctx.translateBy(x:65,y:65)
                func disk(_ r: CGFloat)->Path {Path(ellipseIn:CGRect(x:-r,y:-r,width:r*2,height:r*2))}
                let highlights:[Color]=[.rgb(0x191b27),.rgb(0x66647e),.rgb(0x1b1b28),.rgb(0x0b0c11),.rgb(0x49495a),.rgb(0x191b27)]
                ctx.fill(disk(64),with:.conicGradient(.init(colors:highlights),center:.zero,angle:.degrees(-23)))
                for j in 0..<27 {
                    ctx.stroke(disk(24+CGFloat(j)*1.49),with:.color(.white.opacity(j%6==0 ? 0.22:0.1)),lineWidth:0.47)
                }
                ctx.fill(disk(23),with:.linearGradient(.init(colors:[.rgb(0xffd787),.rgb(0xff8466),.rgb(0xb05cff)]),
                    startPoint:CGPoint(x:-16,y:-14),endPoint:CGPoint(x:16,y:20)))
                for row in 0...3 {
                    let y=CGFloat(row)*3.4+4
                    ctx.fill(Path(roundedRect:.init(x:-13+CGFloat(row)*2,y:y,width:26-CGFloat(row)*4,height:1.5),cornerRadius:0.75),
                             with:.color(.white.opacity(0.82)))
                }
                ctx.fill(disk(4),with:.color(Color.rgb(0x101219)))
                ctx.stroke(disk(64),with:.color(.white.opacity(0.24)),lineWidth:1)
            }.frame(width:130,height:130).rotationEffect(.degrees(8*Double(pulse)))
            VStack(alignment:.leading,spacing:7) {
                Text("Sunlit").font(.system(size:26,weight:.bold))
                Text("Mira West").font(.system(size:16,weight:.medium)).foregroundStyle(mist)
                ZStack(alignment:.leading) {
                    Capsule().fill(.white.opacity(0.19)).frame(width:129,height:4)
                    Capsule().fill(Color.rgb(0xffaf91)).frame(width:47,height:4)
                    Circle().fill(Color.white).frame(width:8,height:8).offset(x:43)
                }.padding(.top,11)
                HStack { Text("1:16"); Spacer(); Text("3:29") }
                    .font(.system(size:11.5,weight:.medium)).monospacedDigit().foregroundStyle(mist)
            }.frame(width:129,alignment:.leading)
        }.frame(width:320,height:168)
    }
    private var cassette:some View {
        ZStack {
            Canvas { c,_ in
                let peach=Color.rgb(0xff887b)
                var tape=Path()
                tape.move(to:.init(x:29,y:63))
                tape.addLine(to:.init(x:19,y:121))
                tape.addQuadCurve(to:.init(x:26,y:130),control:.init(x:17,y:130))
                tape.addLine(to:.init(x:294,y:130))
                tape.addQuadCurve(to:.init(x:301,y:121),control:.init(x:303,y:130))
                tape.addLine(to:.init(x:291,y:63))
                c.stroke(tape,with:.linearGradient(.init(colors:[peach.opacity(0.5),peach,.rgb(0xff645c)]),startPoint:.init(x:15,y:60),endPoint:.init(x:304,y:60)),lineWidth:2.2)
                for i in 0...1 {
                    var g=c
                    g.translateBy(x:i==0 ? 59:261,y:63)
                    g.rotate(by:.degrees(Double(pulse)*12))
                    let red=Color.rgb(i==0 ? 0xcc5a60:0xff796b)
                    func circle(_ r:CGFloat)->Path{Path(ellipseIn:.init(x:-r,y:-r,width:2*r,height:2*r))}
                    g.fill(circle(33),with:.color(red.opacity(i==0 ? 0.45:0.96)))
                    for k in 0...6 { g.stroke(circle(CGFloat(19+k*2)),with:.color(.black.opacity(0.24)),lineWidth:0.8) }
                    g.fill(circle(16),with:.color(.rgb(0x130e12)))
                    for _ in 0..<8 {
                        g.fill(Path(roundedRect:.init(x:-1.2,y:-12,width:2.4,height:5),cornerRadius:1.2),with:.color(i==0 ? red:.white))
                        g.rotate(by:.degrees(45))
                    }
                }
                c.fill(Path(roundedRect:.init(x:135,y:126,width:19,height:8),cornerRadius:4),with:.color(.white))
            }
            VStack(spacing:4) {
                Text("Sunlit").font(.system(size:17,weight:.semibold)).foregroundStyle(Color.rgb(0xff948c))
                Text("1:16").font(.system(size:30,weight:.semibold,design:.rounded)).monospacedDigit()
                Text("Mira West").font(.system(size:13)).foregroundStyle(mist)
            }.offset(y:-14)
        }.frame(width:320,height:168)
    }
    private enum Model {case stage,glass,laptop,cottage,desk}
    private func miniature(_ variant:Model)->some View {
        ZStack {
            Canvas { c,_ in
                let drawing=OrbitSampleWorld(context:c)
                switch variant {
                case .stage:drawing.pair(pulse)
                case .glass:drawing.sand(pulse)
                case .desk,.laptop:drawing.desktop(desk:variant == .desk,pulse:pulse)
                case .cottage:drawing.hills(pulse)
                }
            }
            switch variant {
            case .stage:
                VStack(alignment:.leading,spacing:5) {
                    Text("Sunlit").font(.system(size:25,weight:.bold))
                    Text("Mira West").font(.system(size:15,weight:.medium)).foregroundStyle(mist)
                    HStack(spacing:17) {
                        Image(systemName:"backward.end.fill")
                        Image(systemName:"pause.fill").foregroundStyle(aqua)
                        Image(systemName:"forward.end.fill")
                    }.font(.system(size:17,weight:.semibold)).padding(.top,10)
                        .accessibilityHidden(true)
                }.frame(width:108,alignment:.leading).offset(x:95)
            case .glass:
                VStack(alignment:.leading,spacing:8) {
                    Text("14:36").font(.system(size:40,weight:.semibold,design:.rounded)).monospacedDigit()
                    Text(OrbitFormat.current.minutes(25)).font(.system(size:16,weight:.medium)).foregroundStyle(Color.rgb(0xffbd72))
                }.frame(width:136,alignment:.leading).offset(x:70)
            case .laptop:
                VStack(alignment:.leading,spacing:8) {
                    HStack(spacing:6) {
                        Text(OrbitFormat.current.percent(74)).font(.system(size:26,weight:.bold,design:.rounded))
                        Image(systemName:"bolt.fill").font(.system(size:15))
                    }.foregroundStyle(aqua)
                    HStack(spacing:3) {
                        ForEach(0..<8,id:\.self){i in
                            Capsule().fill(aqua.opacity(i<6 ? 1:0.18)).frame(width:7,height:22)
                        }
                    }
                }.offset(x:92)
            case .desk,.cottage:EmptyView()
            }
        }.frame(width:320,height:168)
    }
}

private struct OrbitSampleWorld {
    var context:GraphicsContext
    func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat,_ tint:Int) {
        context.fill(Path(roundedRect:.init(x:x,y:y,width:w,height:h),cornerRadius:r),with:.color(.rgb(tint)))
    }
    func oval(_ x:CGFloat,_ y:CGFloat,_ a:CGFloat,_ b:CGFloat,_ tint:Int) {
        context.fill(Path(ellipseIn:.init(x:x-a,y:y-b,width:2*a,height:2*b)),with:.color(.rgb(tint)))
    }
    func shape(_ points:[(CGFloat,CGFloat)],_ tint:Int){
        var path=Path()
        for (i,p) in points.enumerated() {
            if i==0 {path.move(to:.init(x:p.0,y:p.1))} else {path.addLine(to:.init(x:p.0,y:p.1))}
        }
        path.closeSubpath();context.fill(path,with:.color(.rgb(tint)))
    }
    func glow(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ tone:Int,_ level:Double) {
        let center=CGPoint(x:x,y:y)
        context.fill(Path(ellipseIn:.init(x:x-radius,y:y-radius,width:2*radius,height:2*radius)),
                     with:.radialGradient(.init(colors:[Color.rgb(tone).opacity(level),.clear]),center:center,startRadius:0,endRadius:radius))
    }
    func pair(_ pulse:CGFloat) {
        let colors=[0x54e6de,0xb597ff]
        for i in 0...1 {glow(65+CGFloat(i)*79,78,85,colors[i],0.27+Double(pulse)*0.28)}
        shape([(15,129),(31,118),(196,118),(181,139)],0x3b4163)
        shape([(15,129),(181,139),(181,144),(15,135)],0x1e2036)
        for i in 0..<2 {
            let x=CGFloat(i)*79+57,y=CGFloat(i)*4+76
            let tone=colors[i]
            shape([(x-29,y-45),(x-17,y-53),(x+42,y-53),(x+29,y-45)],i==0 ? 0x315d74:0x545494)
            shape([(x+28,y-45),(x+42,y-53),(x+42,y+42),(x+28,y+51)],i==0 ? 0x183647:0x323469)
            box(x-29,y-46,59,97,4,0x58607c)
            box(x-28,y-45,57,95,4,0x101325)
            for j in 0...1 {
                let yy=y+(j==0 ? -24:16),r:CGFloat=j==0 ? 12:25
                oval(x,yy,r,r,0x38485e);oval(x,yy,r-1,r-1,0x161b31)
                oval(x,yy,r-3,r-3,j==0 ? 0xffb77a:tone)
                oval(x,yy,r-4.4,r-4.4,0x0b0e1e)
                oval(x,yy,r*0.72,r*0.72,0x282e46)
                oval(x,yy,r*0.35,r*0.35,0x101123)
                glow(x-3,yy-4,r*0.5,0x949fc3,0.39)
            }
            for dx:CGFloat in [-24,24]{for dy:CGFloat in [-40,44]{oval(x+dx,y+dy,0.95,0.95,0x8b97b0)}}
        }
    }
    func sand(_ pulse:CGFloat) {
        glow(80,85,78,0xc7723c,0.19)
        oval(79,140,57,11,0x242a40);oval(79,137,56,9,0x424c63)
        for x:CGFloat in [39,116] {box(x,29,4,103,2,0x9a592e);box(x,29,1.5,103,0.7,0xffcd90)}
        shape([(45,32),(113,32),(83,81),(113,130),(45,130),(75,81)],0x2d4653)
        shape([(54,48),(104,48),(79,82)],0xffbd65)
        shape([(46,130),(112,130),(79,107)],0xffb55b)
        for i in 0..<7 {oval(79,84+CGFloat(i)*3.4,1.2,1.2,0xffd184)}
        for y:CGFloat in [28,132]{box(34,y-4,90,9,4,0xb16b42);oval(79,y-4,45,6,0xffb46b)}
        glow(79,82,14,0xffc067,0.48+Double(pulse)*0.34)
    }
    func desktop(desk:Bool,pulse:CGFloat) {
        var g=context
        g.translateBy(x:desk ? 58:4,y:0)
        let d=OrbitSampleWorld(context:g)
        d.glow(102,77,102,0x4b82ff,0.27)
        if desk {
            d.shape([(-40,92),(166,64),(250,119),(52,159)],0x704633)
            d.shape([(-40,87),(166,57),(250,113),(52,153)],0xd49a64)
            d.shape([(-40,87),(52,153),(52,159),(-40,94)],0xa4633f)
            d.shape([(-23,93),(23,86),(54,106),(9,115)],0xeddfbd)
            for j in 0...3 {let x=CGFloat(j)*5;d.shape([(-14+x,94+x*0.7),(13+x,90+x*0.7),(14+x,91+x*0.7),(-13+x,95+x*0.7)],0x987c65)}
        }
        let shift=3*pulse
        d.shape([(28+shift,25),(147+shift,14),(153,94),(36,108)],0xbdc8d8)
        d.shape([(30+shift,27),(145+shift,16),(151,92),(38,105)],0x18223b)
        d.shape([(34+shift,30),(142+shift,20),(147,87),(41,101)],0x5388d6)
        d.oval(116+shift*0.7,43,11,11,0xffdb8d)
        d.shape([(40,86),(67,63),(92,79),(113,59),(147,77),(147,88),(41,101)],0x514997)
        d.shape([(40,93),(69,80),(100,90),(130,69),(147,79),(147,88),(41,101)],0x302f63)
        d.shape([(36,108),(153,94),(199,131),(79,150)],0x7c8498)
        d.shape([(36,105),(153,90),(199,127),(79,146)],0xd2d7e4)
        for i in 0..<4 {for j in 0..<12 {
            let x=51+CGFloat(i)*6+CGFloat(j)*8.3,y=107+CGFloat(i)*5-CGFloat(j)*1.08
            d.shape([(x,y),(x+6.6,y-0.8),(x+10.3,y+2.8),(x+3.7,y+3.6)],0x21273d)
        }}
        d.shape([(104,130),(139,125),(150,134),(115,139)],0xa6adbf)
        if desk {
            d.oval(190,98,18,8,0x905839);d.oval(205,83,9,8,0xc6dce8);d.oval(205,83,5,4,0xd49a64)
            d.box(175,72,30,26,6,0xe6f0fa);d.oval(190,73,15,7,0xffffff);d.oval(190,73,12,5,0x854528)
            for i in 0...2 {
                let x=184+CGFloat(i)*6
                var thread=Path();thread.move(to:.init(x:x,y:62))
                thread.addCurve(to:.init(x:x+2+shift,y:43),control1:.init(x:x-6,y:54),control2:.init(x:x+6,y:52))
                g.stroke(thread,with:.color(.white.opacity(0.54+Double(pulse)*0.36)),lineWidth:1.5)
            }
        }
    }
    func hills(_ pulse:CGFloat) {
        let dx=2*pulse
        glow(210,42,80,0xffb284,0.26)
        oval(210,41,17,17,0xffd183)
        for i in 0..<23 {
            let x=CGFloat((i*79)%260+29),y=CGFloat((i*31)%63+10)
            oval(x,y,0.8,0.8,0x7d8fa0)
        }
        shape([(21,113),(77,43),(115,79),(175,36),(243,106)],0x1f3455)
        shape([(60,117),(134,56),(213,115),(256,72),(304,123)],0x284c60)
        oval(156,119,124,34,0x214a46);oval(156,112,124,32,0x30735d)
        oval(186,129,50,9,0x51b3cd)
        for i in 0...3 {box(165+CGFloat(i)*10,125+CGFloat(i%2)*5,15,1.3,0.65,0xacebe2)}
        box(114,76,76,36,2,0xf1c284);box(166,76,24,36,1,0xbb7747)
        box(175,48,8,21,1,0x674254)
        shape([(100,81),(139+dx,47),(176,81)],0xf57e57)
        shape([(139+dx,47),(169,47),(201,81),(174,81)],0x9d4342)
        box(124,90,13,22,1,0x734149);box(145,88,13,13,1,0xfff2ad)
        glow(152,94,20,0xffd36f,0.65)
        for (x,y) in [(71,112),(91,129),(217,112),(246,121)] {
            let a=CGFloat(x),b=CGFloat(y)
            box(a-2,b-14,4,17,1,0x7a4f3d)
            for j in 0...2 {let k=CGFloat(j)*9
                shape([(a-16+k/4,b-8-k),(a+dx,b-42-k),(a+16-k/4,b-8-k)], [0x12403a,0x1c6152,0x339471][j])
            }
        }
    }
}


extension CatalogPersonalArt {
    // Fixed UTC snapshot for all four examples. 28 Dec 2026, 09:20:47.
    private var cdDate: Date { Date(timeIntervalSince1970: 1_798_449_647) }
    private var cdMint: Color { Color.rgb(0x91f5d2) }
    private var cdBlue: Color { Color.rgb(0x83ebf8) }
    private var cdViolet: Color { Color.rgb(0xc0a8ff) }
    private var cdSub: Color { Color.rgb(0xbbc2cf) }

    var countdown: some View {
        let format = OrbitFormat.current
        let target = Date(timeIntervalSince1970: 1_798_761_600)
        let seconds = Int(target.timeIntervalSince(cdDate))
        let values = [(seconds / 3600) % 24, (seconds / 60) % 60, seconds % 60]
        let cdFraction = Double(seconds)/345600
        let cdAngle = 2 * Double.pi * cdFraction
        let labels = [orbitText("saat","hours"),orbitText("dakika","minutes"),orbitText("saniye","seconds")]
        let accents = [cdViolet,cdBlue,Color.rgb(0xffbc75)]
        return HStack(spacing: 17) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.11),lineWidth:5)
                Circle().trim(from:0,to:cdFraction)
                    .stroke(AngularGradient(colors:[cdBlue,cdViolet,cdMint],center:.center),
                            style:StrokeStyle(lineWidth:5,lineCap:.round))
                    .rotationEffect(.degrees(-90))
                Circle().stroke(cdMint.opacity(Double(pulse)*0.92),lineWidth:1.8)
                    .frame(width:14,height:14)
                    .offset(x:53*sin(cdAngle),y:-53*cos(cdAngle))
                VStack(spacing:-4) {
                    Text(format.number(Double(seconds/86400)))
                        .font(.system(size:56,weight:.bold,design:.rounded))
                    Text(orbitText("gün","days")).font(.system(size:15,weight:.semibold)).foregroundStyle(cdSub)
                }
            }.frame(width:106,height:106)
            VStack(alignment:.leading,spacing:5) {
                Text(orbitText("Yılbaşı","New Year")).font(.system(size:22,weight:.bold))
                Text(format.date(target,zone:.gmt,template:"d MMM y"))
                    .font(.system(size:14,weight:.medium)).foregroundStyle(cdSub)
                HStack(spacing:5) {
                    ForEach(0..<3,id:\.self) { index in
                        VStack(spacing:3) {
                            Text(String(format:"%02d",values[index]))
                                .font(.system(size:25,weight:.bold,design:.rounded)).foregroundStyle(accents[index])
                            Text(labels[index]).font(.system(size:12,weight:.medium)).foregroundStyle(cdSub)
                        }.frame(width:49)
                    }
                }.padding(.top,6)
            }.frame(width:158,alignment:.leading)
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.77)
    }

    var clock: some View {
        let format = OrbitFormat.current
        return HStack(spacing:14) {
            cdDial(parts:DateComponents(hour:9,minute:20,second:47),cdPulse:pulse)
                .frame(width:96,height:96).scaleEffect(1.34).frame(width:130,height:130)
            VStack(alignment:.leading,spacing:6) {
                Text(format.date(cdDate,zone:.gmt,template:"EEEE"))
                    .font(.system(size:17,weight:.semibold)).foregroundStyle(cdBlue)
                Text(format.time(cdDate,zone:.gmt)).font(.system(size:40,weight:.bold,design:.rounded))
                    .monospacedDigit().minimumScaleFactor(0.66)
                Text(format.date(cdDate,zone:.gmt,template:"d MMMM"))
                    .font(.system(size:16,weight:.medium)).foregroundStyle(cdSub)
            }.frame(width:140,alignment:.leading)
        }.lineLimit(1).minimumScaleFactor(0.78)
    }

    var day: some View {
        let format = OrbitFormat.current
        let p = Double(9*3600+20*60+47)/86400
        return ZStack {
            cdHorizon(position:p,cdPulse:pulse).frame(width:320,height:104)
                .mask(LinearGradient(stops:[.init(color:.clear,location:0),.init(color:.black,location:0.21),
                                            .init(color:.black,location:0.79),.init(color:.clear,location:1)],
                                     startPoint:.top,endPoint:.bottom))
                .offset(y:-6)
            VStack(spacing:0) {
                HStack {
                    Text(format.date(cdDate,zone:.gmt,template:"EEEE"))
                    Spacer()
                    Text(format.date(cdDate,zone:.gmt,template:"d MMMM")).foregroundStyle(cdSub)
                }.font(.system(size:15,weight:.semibold))
                Spacer()
                HStack(alignment:.firstTextBaseline,spacing:6) {
                    Text(format.percent(p*100)).font(.system(size:34,weight:.bold,design:.rounded))
                    Spacer(minLength:0)
                    Text(format.duration(minutes:880)+orbitText(" kaldı"," left"))
                        .font(.system(size:16,weight:.semibold))
                }.monospacedDigit()
            }.frame(width:274,height:139)
        }.frame(width:320,height:168).lineLimit(1).minimumScaleFactor(0.76)
    }

    var calendar: some View {
        let format = OrbitFormat.current
        let days = format.english ? ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"] : ["Paz","Pzt","Sal","Çar","Per","Cum","Cmt"]
        let first = format.firstWeekday - 1
        let offset = (2 - first + 7) % 7 // Tuesday, December 1.
        return HStack(spacing:9) {
            VStack(alignment:.leading,spacing:2) {
                Text(format.date(cdDate,zone:.gmt,template:"MMMM"))
                    .font(.system(size:16,weight:.bold)).foregroundStyle(cdMint)
                Text("2026").font(.system(size:14,weight:.semibold)).foregroundStyle(cdSub)
                Text("28").font(.system(size:45,weight:.bold,design:.rounded)).padding(.top,7)
                Text(format.date(cdDate,zone:.gmt,template:"EEEE"))
                    .font(.system(size:13,weight:.semibold)).foregroundStyle(cdBlue)
            }.frame(width:77,alignment:.leading)
            ZStack {
                ForEach(0..<7,id:\.self) { i in
                    let weekday = (i+first)%7
                    Text(days[weekday]).font(.system(size:11,weight:.semibold))
                        .foregroundStyle(weekday == 0 || weekday == 6 ? cdViolet:cdSub)
                        .position(x:14+CGFloat(i)*28,y:10)
                }
                ForEach(1..<32,id:\.self) { day in
                    let index = day-1+offset
                    Text(String(day)).font(.system(size:12.5,weight:day >= 28 && day <= 29 ? .bold:.medium))
                        .foregroundStyle(day == 29 ? Color.black:day == 28 ? cdBlue:.white)
                        .frame(width:19,height:19)
                        .background {
                            if day == 29 {
                                Circle().fill(cdMint)
                                Circle().strokeBorder(.white.opacity(Double(pulse)*0.94),lineWidth:1.9)
                            }
                            if day == 28 { Circle().stroke(cdBlue,lineWidth:1.2) }
                        }
                        .position(x:14+CGFloat(index%7)*28,y:34+CGFloat(index/7)*20)
                }
            }.frame(width:196,height:146)
        }.lineLimit(1).minimumScaleFactor(0.76).monospacedDigit()
    }
}

private struct cdDial: View {
    let parts: DateComponents
    let cdPulse: CGFloat

    var body: some View {
        Canvas { context, size in
            let c = size.width/2
            let center = CGPoint(x: c,y: c)
            let seconds = Double(parts.second ?? 0)
            let minutes = Double(parts.minute ?? 0) + seconds/60
            let hours = Double(parts.hour ?? 0)*5 + minutes/12
            let mint = Color.rgb(0x83ebf8)
            let amber = Color.rgb(0xffb768)
            let plate = Path(ellipseIn: CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1))
            let depth = Gradient(colors: [Color.rgb(0x2b3d5c), .rgb(0x141c34), .rgb(0x0e1120)])
            context.fill(plate, with: .radialGradient(depth, center: CGPoint(x: c-16, y: c-14),
                                                       startRadius: 1, endRadius: 68))
            context.stroke(plate, with: .color(.white.opacity(0.19)), lineWidth: 1.1)
            var orbit = Path()
            orbit.addArc(center: center, radius: c-1.5, startAngle: .degrees(-90),
                         endAngle: .degrees(seconds*6-90), clockwise: false)
            context.stroke(orbit, with: .linearGradient(Gradient(colors: [.rgb(0x9388fb),mint]),
                                                         startPoint: .zero, endPoint: CGPoint(x: c*2, y: c*2)),
                           style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            func end(_ mark: Double, _ radius: CGFloat) -> CGPoint {
                let angle = 2 * .pi * mark/60
                return CGPoint(x: c + sin(angle)*radius, y: c - cos(angle)*radius)
            }
            func line(_ a: CGPoint, _ b: CGPoint, _ color: Color, _ width: CGFloat) {
                var path = Path()
                path.move(to: a)
                path.addLine(to: b)
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            for i in 0..<60 {
                let major = i.isMultiple(of: 5)
                let tint: Color = i == 0 ? amber : major ? .white : .white.opacity(0.52)
                line(end(Double(i),major ? 35 : 39.5), end(Double(i),42), tint, major ? 2.3 : 0.85)
            }
            line(center, end(hours,23), .white, 4.25)
            line(center, end(minutes,34), mint, 2.8)
            line(end(seconds,-8), end(seconds,37), amber, 1.35)
            let cdTip = end(seconds,37)
            context.stroke(Path(ellipseIn:CGRect(x:cdTip.x-4.5,y:cdTip.y-4.5,width:9,height:9)),
                           with:.color(amber.opacity(Double(cdPulse)*0.96)),lineWidth:1.4)
            context.fill(Path(ellipseIn: CGRect(x: c-4,y: c-4,width: 8,height: 8)), with: .color(amber))
            context.fill(Path(ellipseIn: CGRect(x: c-1.8,y: c-1.8,width: 3.6,height: 3.6)), with: .color(.black))
        }
    }
}


private struct cdHorizon: View {
    let position: Double
    let cdPulse: CGFloat
    private let horizon: CGFloat = 89

    var body: some View {
        Canvas { graphics, size in
            graphics.scaleBy(x: size.width / 252, y: size.height / 130)
            let size = CGSize(width:252,height:130)
            let bounds = CGRect(origin: .zero, size: size)
            let night = position < 0.2 || position > 0.82
            let light = night ? Color.rgb(0xade1ff) : Color.rgb(0xffd487)
            let sky = night ? [0x141736,0x304181,0x546289] : [0x162348,0x715ea2,0xeb837f,0xffba78]
            let bottom = CGPoint(x: 0, y: horizon)
            graphics.fill(Path(bounds), with: .linearGradient(Gradient(colors: sky.map(Color.rgb)),
                                                               startPoint: .zero, endPoint: bottom))

            func point(_ fraction: Double) -> CGPoint {
                CGPoint(x: 18 + 216*fraction, y: 78 - 49*sin(.pi*fraction))
            }
            let center = point(position)
            let halo = Gradient(colors: [light.opacity(0.92),light.opacity(0.24),light.opacity(0)])
            graphics.fill(Path(bounds), with: .radialGradient(halo, center: center, startRadius: 1, endRadius: 67))
            for i in 0..<29 {
                let x = Double((i*83+17)%248), y = Double((i*37+9)%58)
                let r = i.isMultiple(of: 5) ? 1.65 : 0.85
                let star = Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r))
                graphics.fill(star, with: .color(.white.opacity(night ? 0.82 : 0.47)))
            }
            func trail(_ start: Double, _ end: Double) -> Path {
                var path = Path()
                path.move(to: point(start))
                for i in 1...72 { path.addLine(to: point(start + (end-start)*Double(i)/72)) }
                return path
            }
            graphics.stroke(trail(0,position), with: .color(light),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round))
            graphics.stroke(trail(position,1), with: .color(.white.opacity(0.77)),
                            style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [1.35,4.5]))
            let water = Path(CGRect(x: 0, y: horizon, width: size.width, height: size.height-horizon))
            let waterColors = Gradient(colors: [.rgb(0x7667b1),.rgb(0x253372),.rgb(0x11244b)])
            graphics.fill(water, with: .linearGradient(waterColors, startPoint: bottom,
                                                        endPoint: CGPoint(x: 0, y: size.height)))
            for i in 0..<14 {
                let index = Double(i)
                let dx = 4*sin(position * 12 + index*3.7) + 4*cos(index*4.7)
                let width = (31 - 1.35*index) * (0.75 + 0.22*cos(index*4.5 + position*9))
                let ripple = CGRect(x: center.x+dx-width/2, y: horizon+1+index*2.35, width: width, height: 1.15)
                graphics.fill(Path(roundedRect: ripple, cornerRadius: 0.57), with: .color(light.opacity(0.85-index*0.06)))
            }
            func ridge(_ points: [CGPoint], top: Int, base: Int) {
                var path = Path()
                path.addLines(points)
                path.closeSubpath()
                let gradient = Gradient(colors: [.rgb(top), .rgb(base)])
                graphics.fill(path, with: .linearGradient(gradient,
                    startPoint: CGPoint(x: 0,y: path.boundingRect.minY), endPoint: CGPoint(x: 0,y: path.boundingRect.maxY)))
            }
            ridge([.init(x:0,y:54),.init(x:18,y:61),.init(x:35,y:58),.init(x:65,y:71),.init(x:80,y:69),
                   .init(x:118,y:82),.init(x:130,y:80),.init(x:146,y:74),.init(x:163,y:76),.init(x:177,y:70),
                   .init(x:191,y:72),.init(x:226,y:56),.init(x:240,y:59),.init(x:252,y:51),
                   .init(x:252,y:89),.init(x:0,y:89)], top: 0x7e6bae, base: 0x534d91)
            ridge([.init(x:0,y:66),.init(x:25,y:71),.init(x:47,y:81),.init(x:66,y:80),.init(x:101,y:90),
                   .init(x:0,y:94)], top: 0x354e88, base: 0x1e3166)
            ridge([.init(x:252,y:60),.init(x:224,y:74),.init(x:197,y:74),.init(x:180,y:82),.init(x:156,y:85),
                   .init(x:141,y:90),.init(x:252,y:94)], top: 0x454184, base: 0x1b2b61)
            ridge([.init(x:0,y:79),.init(x:19,y:84),.init(x:45,y:94),.init(x:76,y:97),.init(x:39,y:103),
                   .init(x:0,y:119)], top: 0x1f2855, base: 0x0f193e)
            ridge([.init(x:252,y:81),.init(x:239,y:86),.init(x:222,y:93),.init(x:181,y:99),
                   .init(x:228,y:113),.init(x:252,y:118)], top: 0x14294a, base: 0x0d142c)
            for i in 0..<26 {
                let t = CGFloat(i % 13)
                let x = i < 13 ? t*4 : 252-t*4
                let h = 6 + (13-t)*0.75 + abs(7*sin(CGFloat(i)*3.86))
                let y = 81+t*1.24
                var pine = Path()
                for j in 0..<3 {
                    let spread = 1.7+CGFloat(j)
                    let tip = y-h+CGFloat(j)*h/4
                    pine.move(to: CGPoint(x:x,y:tip))
                    pine.addLine(to: CGPoint(x:x-spread,y:tip+h*0.62))
                    pine.addLine(to: CGPoint(x:x+spread,y:tip+h*0.62))
                    pine.closeSubpath()
                }
                graphics.fill(pine, with: .color(.rgb(0x182449)))
            }
            // Draw the marker last so it remains visible at the two ends of the arc.
            graphics.scaleBy(x:252.0/320,y:130.0/104)
            let disc = CGRect(x:center.x*320/252-9.5,y:center.y*104/130-9.5,width:19,height:19)
            graphics.fill(Path(ellipseIn: disc), with: .linearGradient(
                Gradient(colors: [.white,light]), startPoint: CGPoint(x:disc.midX,y:disc.minY),
                endPoint: CGPoint(x:disc.midX,y:disc.maxY)))
            graphics.stroke(Path(ellipseIn: disc.insetBy(dx: -3.5, dy: -3.5)),
                            with: .color(light.opacity(0.66 + Double(cdPulse)*0.34)), lineWidth: 0.8 + cdPulse*1.35)
        }
    }
}

extension CatalogPersonalArt {
    private var cpMint: Color { Color(red: 0.48, green: 0.95, blue: 0.77) }
    private var cpSub: Color { Color(red: 0.71, green: 0.75, blue: 0.82) }
    private var cpPulse: Double { min(1, max(0, Double(pulse))) }

    var fileTray: some View {
        HStack(spacing: 8) {
            cpFile("PDF", orbitText("Rapor.pdf","Report.pdf"), -5)
            cpFile("JPG", orbitText("Göl.jpg","Lake.jpg"), 4)
            cpFile("TXT", orbitText("Fikir.txt","Idea.txt"), 3)
        }
        .frame(width: 320, height: 168)
    }

    private func cpFile(_ type: String, _ name: String, _ angle: Double) -> some View {
        VStack(spacing: 15) {
            Canvas { context, _ in
                func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
                    Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
                }
                func polygon(_ points: [CGPoint]) -> Path {
                    var p = Path()
                    p.addLines(points)
                    p.closeSubpath()
                    return p
                }
                let paper = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [.white, Color(red: 0.77, green: 0.82, blue: 0.95)]),
                    startPoint: .zero, endPoint: CGPoint(x: 54, y: 74))
                if type == "JPG" {
                    context.fill(rect(2, 6, 76, 66, 5), with: paper)
                    context.clip(to: rect(6, 10, 68, 51, 2))
                    context.fill(rect(6, 10, 68, 51, 2), with: .linearGradient(
                        Gradient(colors: [.indigo, .pink, .orange]), startPoint: CGPoint(x: 38, y: 8),
                        endPoint: CGPoint(x: 38, y: 57)))
                    context.fill(Path(ellipseIn: CGRect(x: 43, y: 24, width: 22, height: 22)), with: .color(.yellow))
                    let ridges: [CGPoint] = [.init(x: 4,y: 42),.init(x: 22,y: 24),.init(x: 43,y: 40),
                        .init(x: 55,y: 33),.init(x: 75,y: 44),.init(x: 75,y: 65),.init(x: 4,y: 65)]
                    context.fill(polygon(ridges), with: .color(.indigo))
                    context.fill(rect(6, 48, 68, 16, 0), with: .linearGradient(
                        Gradient(colors: [.orange, .blue, .indigo]), startPoint: CGPoint(x: 38,y: 48),
                        endPoint: CGPoint(x: 38,y: 65)))
                    for i in 0..<6 {
                        context.fill(rect(42 + CGFloat(i%3)*3, 49 + CGFloat(i)*2, CGFloat(13-i), 1, 0.5),
                                     with: .color(.white.opacity(0.5)))
                    }
                } else {
                    context.fill(polygon([.init(x:10,y:2),.init(x:51,y:2),.init(x:70,y:21),
                                          .init(x:70,y:78),.init(x:10,y:78)]), with: paper)
                    context.fill(polygon([.init(x:51,y:2),.init(x:51,y:21),.init(x:70,y:21)]),
                                 with: .color(.blue.opacity(0.4)))
                    for i in 0..<5 {
                        context.fill(rect(18, 17+CGFloat(i)*6, CGFloat([25,22,39,28,36][i]), 2, 1),
                                     with: .color(.indigo.opacity(0.48)))
                    }
                    context.fill(rect(5, 47, 46, 21, 4), with: .color(type == "PDF" ? .pink : .blue))
                    context.draw(Text(verbatim: type).font(.system(size:12,weight:.bold)).foregroundColor(.white),
                                 at: CGPoint(x:28,y:57))
                }
            }.frame(width: 80, height: 80)
                // Apply lift and rotation together so the 2.5 pt movement stays subpixel.
                .transformEffect(CGAffineTransform(translationX: 40, y: 40 - (type == "PDF" ? 2.5 * CGFloat(cpPulse) : 0))
                    .rotated(by: CGFloat(angle) * .pi / 180).translatedBy(x: -40, y: -40))
                .accessibilityHidden(true)
            Text(verbatim: name).font(.system(size:14,weight:.medium)).lineLimit(1).minimumScaleFactor(0.8)
        }.frame(width: 90)
    }

    var exchange: some View {
        let format = OrbitFormat.current
        return HStack(spacing: 17) {
            VStack(spacing: 8) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [.orange, .yellow, .orange], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Circle().stroke(Color.brown, style: StrokeStyle(lineWidth: 3, dash: [1.3,2.4])).padding(4)
                    Circle().fill(LinearGradient(colors: [Color(red:0.84,green:0.53,blue:0.16),
                        Color(red:1,green:0.96,blue:0.7), .orange], startPoint: .topLeading, endPoint: .bottomTrailing)).padding(7)
                    Text("€").font(.system(size:45,weight:.semibold,design:.rounded)).foregroundStyle(Color(red:0.43,green:0.23,blue:0.06))
                }.frame(width: 84, height: 84)
                    .overlay {
                        Circle().inset(by: -2).stroke(Color.yellow.opacity(0.85 * cpPulse), lineWidth: 1.8)
                    }
                    .accessibilityHidden(true)
                Text("1 EUR").font(.system(size:18,weight:.semibold)).foregroundStyle(Color.yellow)
            }.frame(width: 92)
            VStack(spacing: 4) {
                cpRate("USD", format.number(FinanceExamples.usd, digits:4), .blue)
                Divider()
                cpRate("GBP", format.number(FinanceExamples.gbp, digits:4), .pink)
                Divider()
                cpRate("CHF", format.number(FinanceExamples.chf, digits:4), .red)
                Text(verbatim:format.date(FinanceExamples.midnight,zone:.gmt,template:"d MMM"))
                    .font(.system(size:12,weight:.medium)).foregroundStyle(cpSub)
                    .frame(maxWidth:.infinity,alignment:.trailing)
            }.frame(width:168)
        }.frame(width:320,height:168)
    }

    private func cpRate(_ code: String, _ value: String, _ tint: Color) -> some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 3).fill(tint).frame(width:20,height:14)
                Image(systemName: code == "CHF" ? "plus" : code == "GBP" ? "sterlingsign" : "dollarsign")
                    .font(.system(size:10,weight:.bold)).foregroundStyle(Color.white)
            }.accessibilityHidden(true)
            Text(verbatim: code).font(.system(size:13,weight:.semibold)).foregroundStyle(cpSub)
            Spacer(minLength: 0)
            Text(verbatim: value).font(.system(size:22,weight:.semibold,design:.rounded)).monospacedDigit()
        }.frame(height:29)
    }

    var stock: some View {
        let format = OrbitFormat.current
        let series=FinanceExamples.stock
        return VStack(spacing: 9) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(verbatim:series.code).font(.system(size:19,weight:.bold))
                    Text(verbatim:series.personalPrice(format))
                        .font(.system(size:27,weight:.bold,design:.rounded))
                        .lineLimit(1).minimumScaleFactor(0.80)
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.right")
                        Text(verbatim: "+" + format.percent(series.change,digits:2))
                    }.foregroundStyle(cpMint).font(.system(size:18,weight:.bold))
                }.frame(width:147,alignment:.leading)
                cpTrace.frame(width:124,height:90)
            }
            Text(verbatim:format.date(series.close,zone:.gmt,template:"d MMM")+" · "+format.time(series.close,zone:.gmt))
                .font(.system(size:12,weight:.medium)).foregroundStyle(cpSub)
                .frame(maxWidth:.infinity,alignment:.trailing)
        }.frame(width:277).frame(width:320,height:168)
    }

    private var cpTrace: some View {
        let stroke = cpMint
        let highlight = cpPulse
        return Canvas { context, size in
            let quote=PersonalSamples.rising
            let box=CGRect(x:2,y:0,width:size.width-10,height:size.height)
            let runs=FinanceTrace.runs(quote.samples,in:box,timeline:quote.timeline)
            guard let endpoint=runs.last?.last else {return}
            for run in runs {
                guard let first=run.first,let last=run.last else {continue}
                var line=Path()
                line.addLines(run)
                var area=line
                area.addLine(to:CGPoint(x:last.x,y:box.maxY))
                area.addLine(to:CGPoint(x:first.x,y:box.maxY))
                area.closeSubpath()
                context.fill(area, with:.linearGradient(Gradient(colors:[stroke.opacity(0.48), .clear]),
                    startPoint:.zero,endPoint:CGPoint(x:0,y:size.height)))
                context.stroke(line,with:.color(stroke),style:StrokeStyle(lineWidth:2.3,lineCap:.round,lineJoin:.round))
            }
            for radius in [CGFloat(7), CGFloat(4), CGFloat(1.8)] {
                let bounds = CGRect(x:endpoint.x-radius,y:endpoint.y-radius,width:radius*2,height:radius*2)
                let color:Color = radius > 5 ? stroke.opacity(0.18) : radius < 2 ? .white : stroke
                context.fill(Path(ellipseIn:bounds),with:.color(color))
            }
            let rim = CGRect(x: endpoint.x - 6.3, y: endpoint.y - 6.3, width: 12.6, height: 12.6)
            context.stroke(Path(ellipseIn: rim), with: .color(stroke.opacity(0.9 * highlight)), lineWidth: 1.4)
        }.accessibilityHidden(true)
    }

    var clipboard: some View {
        VStack(spacing: 9) {
            HStack {
                Text(orbitText("Son iki kopya","Last two copies")).foregroundStyle(cpSub)
                Spacer()
            }.font(.system(size:14,weight:.semibold))
            Divider()
            cpClipLine("textformat", orbitText("Bir sonraki deney…","The next experiment…"), cpMint)
            cpClipLine("link", "example.org/atlas…", Color(red:0.52,green:0.73,blue:1))
        }.frame(width:274).frame(width:320,height:168)
    }

    private func cpClipLine(_ symbol: String, _ value: String, _ tint: Color) -> some View {
        HStack(spacing:12) {
            Image(systemName:symbol).font(.system(size:15,weight:.semibold))
                .frame(width:32,height:31).background(tint.opacity(0.15),in:RoundedRectangle(cornerRadius:9))
                .overlay {
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(tint.opacity(symbol == "textformat" ? 0.95 * cpPulse : 0), lineWidth: 1.5)
                }
            Text(verbatim:value).font(.system(size:16,weight:.medium)).foregroundStyle(Color.white)
                .lineLimit(1).minimumScaleFactor(0.82)
            Spacer(minLength:0)
            Image(systemName:"doc.on.doc").font(.system(size:15,weight:.medium))
        }.foregroundStyle(tint).frame(height:35)
    }
}

/// Square detail artwork for sample tiles. No live player, sensor, weather
/// lookup or SceneKit view is mounted while comparing catalog entries.
// LegacyFace supplies the card's finish, independently of the system theme.
struct SceneTextColors {
    let scheme: ColorScheme

    var title: Color { scheme == .light ? .rgb(0x151920) : .white }
    var secondary: Color { scheme == .light ? .rgb(0x455267) : .rgb(0xbcc7d7) }
    var mint: Color { scheme == .light ? .rgb(0x066c58) : .rgb(0x81f4d2) }
    var amber: Color { scheme == .light ? .rgb(0x884300) : .rgb(0xffbb6e) }
}

struct StudioScenePoster: View {
    let kind: Kind
    let title: String
    @Environment(\.colorScheme) private var scheme
    private var colors: SceneTextColors { SceneTextColors(scheme:scheme) }
    private var mint: Color { colors.mint }

    var body: some View {
        let player=kind == .music || kind == .concert
        VStack(spacing:0) {
            if !player {
                HStack(alignment:.firstTextBaseline) {
                    Text(title).font(.system(size:18,weight:.semibold))
                    Spacer()
                }.frame(width:298,height:43)
            }
            Group {
                if kind == .music {
                    PlayerSleeve().frame(width:210,height:210)
                        .clipShape(RoundedRectangle(cornerRadius:23,style:.continuous))
                } else {
                    Canvas { ctx, size in
                        let zoom:CGFloat = kind == .landscape ? 1.065 : kind == .concert ? 1.46 : kind == .mac ? 1.43 : 1.36
                        let origin:CGFloat = kind == .landscape ? 160 : kind == .concert ? 105 : kind == .mac ? 96 : 79
                        ctx.translateBy(x:size.width/2-origin*zoom,y:size.height/2-84*zoom)
                        ctx.scaleBy(x:zoom,y:zoom)
                        let sample=OrbitSampleWorld(context:ctx)
                        switch kind {
                        case .landscape: sample.hills(0)
                        case .hourglass: sample.sand(0)
                        case .mac: sample.desktop(desk:false,pulse:0)
                        default: sample.pair(0)
                        }
                    }
                }
            }.frame(width:324,height:kind == .landscape || player ? 238 : 202)
            switch kind {
            case .hourglass:
                HStack(spacing:12) {
                    Text("14:36").font(.system(size:40,weight:.semibold,design:.rounded))
                    Text("/ "+OrbitFormat.current.minutes(25)).font(.system(size:20,weight:.medium))
                        .foregroundStyle(colors.amber)
                }.monospacedDigit().frame(height:68)
            case .mac:
                HStack(spacing:8) {
                    Image(systemName:"bolt.fill")
                    Text(OrbitFormat.current.percent(74)).font(.system(size:27,weight:.semibold,design:.rounded))
                    ZStack(alignment:.leading) {
                        Capsule().fill(mint.opacity(0.16)).frame(width:130)
                        Capsule().fill(mint).frame(width:130*0.74)
                    }.frame(height:11)
                }.foregroundStyle(mint).frame(height:68)
            case .concert,.music:
                HStack(spacing:18){
                    VStack(alignment:.leading,spacing:3) {
                        Text("Sunlit").font(.system(size:22,weight:.semibold))
                        Text("Mira West").font(.system(size:15,weight:.medium)).foregroundStyle(colors.secondary)
                    }
                    Spacer(minLength:6)
                    Image(systemName:"backward.end.fill")
                    Image(systemName:"pause.fill").foregroundStyle(mint)
                    Image(systemName:"forward.end.fill")
                }.font(.system(size:19,weight:.semibold)).frame(width:278,height:73)
            default: EmptyView()
            }
        }.foregroundStyle(colors.title).frame(width:324,height:324)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
