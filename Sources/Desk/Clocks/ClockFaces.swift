import SwiftUI

extension ClockTile {
    private var seconds:Bool {int("seconds",1)==1}
    private var dial:Bool {int("dial",1)==1}
    private var forms:some View {
        button("slider.horizontal.3",orbitText("Saat biçimi","Clock style"),fill:.clear) {showOptions.toggle()}
        .popover(isPresented:$showOptions) {
            VStack(alignment:.leading,spacing:12) {
                Text(orbitText("Saat biçimi","Clock style")).font(.headline)
                Toggle(orbitText("12 saat","12-hour time"),isOn:option("12h",twelveHour ? 1:0))
                if tile.kind != .simpleClock {Toggle(orbitText("Saniye","Seconds"),isOn:option("seconds",1))}
                if tile.kind == .clock {Toggle(orbitText("Kadran","Dial"),isOn:option("dial",1))}
            }.toggleStyle(.switch).clockPanel(width:235)
        }
    }
    func option(_ key:String,_ fallback:Int)->Binding<Bool> {
        Binding(get:{int(key,fallback)==1},set:{tile.options[key]=$0 ? "1":"0"})
    }
    func analog(_ now:Date)->some View {
        let week=ClockISOWeek(now)
        return HStack(spacing:14) {
            if dial {
                PrecisionDial(now:now,seconds:seconds,moving:seconds && moving)
                    .frame(width:128,height:128).accessibilityHidden(true)
            }
            VStack(alignment:.leading,spacing:6) {
                HStack(spacing:2) {
                    Text(week.title).clockType(14,C.gold)
                        .help(week.detail).accessibilityLabel(week.detail)
                    Spacer(minLength:0)
                    forms
                }.frame(height:26)
                Text(time(now,seconds:seconds)).clockType(dial ? 38:58,C.white,.medium,minimum:0.49)
                    .frame(maxWidth:.infinity,alignment:.leading)
                Text(dateLabel(now)).clockType(14,C.gray,.medium)
                ClockRail(fraction:ClockMath.progress(.day,now),tint:C.gold,count:24)
                    .frame(height:8).padding(.top,4)
            }
        }
    }
    func simple(_ now:Date)->some View {
        let index=ClockTypeChoice.index(tile.options["design"])
        let designs:[Font.Design]=[.rounded,.serif,.monospaced,.default]
        let weight:[Font.Weight]=[.ultraLight,.light,.medium,.heavy]
        let title=orbitText("Yazı biçimini değiştir","Change typeface")
        return Button {
            tile.options["design"]=String((index+1)%16)
        } label:{
            Text(time(now)).font(.system(size:101,weight:weight[index/4],design:designs[index%4]))
                .tracking(-3).lineLimit(1).minimumScaleFactor(0.4).monospacedDigit()
                .contentTransition(moving ? .numericText():.identity)
                .animation(moving ? .easeOut(duration:0.18):nil,value:time(now))
                .frame(maxWidth:.infinity).frame(height:120).contentShape(Rectangle())
        }.help(title)
        .contextMenu {
            Button(orbitText("Varsayılana dön","Restore default")) {tile.options["design"]=nil}
        }
    }
    func flip(_ now:Date)->some View {
        let text=time(now,seconds:seconds).split(whereSeparator:\.isWhitespace)
        let numeric=text.first(where:{$0.contains(":")})
        let groups=numeric?.split(separator:":").map(String.init) ?? []
        let suffix=text.filter{$0 != numeric}.joined(separator:" ")
        return VStack(spacing:5) {
            HStack(spacing:7) {
                Text(dateLabel(now)).clockType(15,C.white,.medium)
                if !suffix.isEmpty {Text(suffix).clockType(14,C.ember)}
                Spacer(minLength:0)
                forms
            }.padding(.horizontal,5).frame(height:30)
            HStack(spacing:7) {
                ForEach(groups.indices,id:\.self) {i in
                    ClockFlap(number:groups[i],ink:i==2 ? Color.rgb(0xff8661):.white,compact:seconds,
                              reduceMotion:reduceMotion || !visible)
                }
            }.frame(height:ClockFlap.height)
        }
    }
    func words(_ now:Date)->some View {
        let english=OrbitLanguage.english
        let clock=WordReading(at:now,english:english)
        return VStack(spacing:8) {
            HStack {
                Text(time(now)).clockType(24,C.white,.medium)
                Spacer()
                Text(dateLabel(now)).clockType(14,C.gray,.medium)
            }.frame(height:32)
            Button {showOptions=true} label:{
                VStack(spacing:3) {
                ForEach(clock.rows.indices,id:\.self) {i in
                    HStack(spacing:11) {
                        ForEach(clock.rows[i],id:\.self) {word in
                            let active=clock.lit[i].contains(word)
                            Text(word).font(.system(size:16,weight:.bold,design:.monospaced))
                                .tracking(1.3).lineLimit(1).minimumScaleFactor(0.68)
                                .foregroundStyle(active ? (i<4 ? C.ice:C.white):C.white.opacity(0.24))
                                .animation(moving ? .easeInOut(duration:0.2):nil,value:active)
                        }
                    }.frame(maxWidth:.infinity).frame(height:20)
                }
                }.contentShape(Rectangle())
            }.accessibilityLabel(clock.phrase).accessibilityValue(time(now))
                .help(orbitText("Tam saati göster","Show exact time"))
                .popover(isPresented:$showOptions) {
                    Text(time(now)).clockType(38,C.white,.medium).clockPanel(width:240)
                }
            HStack(spacing:10) {
                ForEach(0..<4,id:\.self) {i in
                    Circle().fill(i<clock.remainder ? C.ice:C.track).frame(width:6,height:6)
                }
            }.frame(height:10).accessibilityHidden(true)
        }.padding(.horizontal,4)
    }
}

enum ClockTypeChoice {
    static func index(_ raw:String?)->Int {
        guard let raw else{return 0}
        guard let index=Int(raw),(0..<16).contains(index) else{return 11}
        return index
    }
}

struct WordReading {
    let rows:[[String]]
    let lit:[Set<String>]
    let remainder:Int
    var phrase:String {
        rows.indices.flatMap{index in rows[index].filter{lit[index].contains($0)}}.joined(separator:" ")
    }
    init(at date:Date,english:Bool,calendar:Calendar = .current) {
        let hour=calendar.component(.hour,from:date),minute=calendar.component(.minute,from:date)
        let step=minute/5
        remainder=minute%5
        if english {
            let hours=["TWELVE","ONE","TWO","THREE","FOUR","FIVE","SIX","SEVEN","EIGHT","NINE","TEN","ELEVEN"]
            rows=[["IT","IS","TWENTY"],["TEN","FIVE","HALF"],["QUARTER","MINUTES"],["PAST","TO"],
                  ["ONE","TWO","THREE"],["FOUR","FIVE","SIX"],["SEVEN","EIGHT"],["NINE","TEN"],["ELEVEN","TWELVE"],["O’CLOCK"]]
            let phrases=["","FIVE MINUTES PAST","TEN MINUTES PAST","QUARTER PAST","TWENTY MINUTES PAST",
                         "TWENTY FIVE MINUTES PAST","HALF PAST","TWENTY FIVE MINUTES TO","TWENTY MINUTES TO",
                         "QUARTER TO","TEN MINUTES TO","FIVE MINUTES TO"]
            let prefix=Set(("IT IS "+phrases[step]).split(separator:" ").map(String.init))
            let selected=hours[(hour+(step>6 ? 1:0))%12]
            lit=(0..<10).map{i in
                if i<4 {return prefix}
                if i==9 {return step==0 ? ["O’CLOCK"]:[]}
                return [selected]
            }
        } else {
            let hourNames=[
                ["ON İKİ","BİR","İKİ","ÜÇ","DÖRT","BEŞ","ALTI","YEDİ","SEKİZ","DOKUZ","ON","ON BİR"],
                ["ON İKİYİ","BİRİ","İKİYİ","ÜÇÜ","DÖRDÜ","BEŞİ","ALTIYI","YEDİYİ","SEKİZİ","DOKUZU","ONU","ON BİRİ"],
                ["ON İKİYE","BİRE","İKİYE","ÜÇE","DÖRDE","BEŞE","ALTIYA","YEDİYE","SEKİZE","DOKUZA","ONA","ON BİRE"]
            ]
            let hours=hourNames[(step==0 || step==6) ? 0:step<6 ? 1:2]
            let selected=hours[(hour+(step>6 ? 1:0))%12]
            rows=[["SAAT"],[hours[1],hours[2],hours[3]],[hours[4],hours[5],hours[6]],
                  [hours[7],hours[8]],[hours[9],hours[10]],[hours[11],hours[0]],
                  ["YİRMİ","ON","BEŞ"],["ÇEYREK","BUÇUK"],["GEÇİYOR"],["VAR"]]
            let spoken=["","BEŞ GEÇİYOR","ON GEÇİYOR","ÇEYREK GEÇİYOR","YİRMİ GEÇİYOR",
                        "YİRMİ BEŞ GEÇİYOR","BUÇUK","YİRMİ BEŞ VAR","YİRMİ VAR","ÇEYREK VAR","ON VAR","BEŞ VAR"]
            let minuteWords=Set(spoken[step].split(separator:" ").map(String.init))
            lit=(0..<10).map{i in
                if i==0 {return step==0 || step==6 ? ["SAAT"]:[]}
                return i<6 ? [selected]:minuteWords
            }
        }
    }
}

private struct PrecisionDial:View {
    typealias C=ClockInk
    let now:Date
    let seconds:Bool
    let moving:Bool
    var body:some View {
        ZStack {
            Canvas {ctx,size in
                let r=size.width/2
                ctx.translateBy(x:r,y:r)
                let disk=Path(ellipseIn:.init(x:-r,y:-r,width:2*r,height:2*r))
                ctx.fill(disk,with:.radialGradient(.init(colors:[C.black,C.plate]),center:.zero,startRadius:0,endRadius:r))
                for i in 0..<60 {
                    let major=i%5==0
                    var path=Path()
                    path.move(to:.init(x:0,y:major ? -r+13:-r+8))
                    path.addLine(to:.init(x:0,y:-r+4))
                    ctx.stroke(path,with:.color(major ? C.gold:C.gray.opacity(0.5)),
                               style:.init(lineWidth:major ? 2.6:1,lineCap:.round))
                    ctx.rotate(by:.degrees(6))
                }
            }
            TimelineView(.animation(minimumInterval:1/60,paused:!moving)) {frame in
                let instant=moving ? frame.date:now
                let parts=Calendar.current.dateComponents([.hour,.minute,.second,.nanosecond],from:instant)
                let second=Double(parts.second ?? 0)+(moving ? Double(parts.nanosecond ?? 0)*1e-9:0)
                let minute=Double(parts.minute ?? 0)+(seconds ? second/60:0)
                let hour=Double(parts.hour ?? 0)+minute/60
                ZStack {
                    arm(6,34,hour*30,C.white)
                    arm(3.5,47,minute*6,C.white)
                    if seconds {arm(1.4,54,second*6,C.ember)}
                    Circle().fill(C.ember).frame(width:10,height:10)
                    Circle().fill(C.black).frame(width:4,height:4)
                }
            }
        }
    }
    private func arm(_ width:CGFloat,_ length:CGFloat,_ angle:Double,_ color:Color)->some View {
        Capsule().fill(color).frame(width:width,height:length+8).offset(y:(8-length)/2).rotationEffect(.degrees(angle))
    }
}

private struct ClockFlap:View {
    static let height:CGFloat=94
    let number:String
    let ink:Color
    let compact:Bool
    let reduceMotion:Bool
    @State private var previous=""
    @State private var progress:Double=1
    private func face(_ text:String)->some View {
        ZStack {
            RoundedRectangle(cornerRadius:14,style:.continuous)
                .fill(.linearGradient(colors:[Color.rgb(0x34363e),Color.rgb(0x191a20)],startPoint:.top,endPoint:.bottom))
            Text(text).font(.system(size:compact ? 62:78,weight:.semibold))
                .tracking(-2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65).foregroundStyle(ink)
        }
    }
    private func half(_ text:String,top:Bool)->some View {
        face(text).mask {Rectangle().frame(height:Self.height/2).offset(y:(top ? -1:1)*Self.height/4)}
    }
    var body:some View {
        ZStack {
            if reduceMotion {face(number)}
            else {
                half(number,top:true)
                half(previous.isEmpty ? number:previous,top:false)
                half(previous.isEmpty ? number:previous,top:true)
                    .rotation3DEffect(.degrees(-90*progress),axis:(x:1,y:0,z:0))
                    .animation(.easeIn(duration:0.13),value:progress)
                half(number,top:false)
                    .rotation3DEffect(.degrees(90*(1-progress)),axis:(x:1,y:0,z:0))
                    .animation(.easeOut(duration:0.16).delay(0.13),value:progress)
            }
            Rectangle().fill(.black.opacity(0.86)).frame(height:1.5)
            HStack {
                ForEach(0..<2,id:\.self){i in
                    if i==1 {Spacer()}
                    Capsule().fill(Color.black).frame(width:5,height:11)
                        .overlay(Capsule().fill(Color.gray).frame(width:2,height:6))
                }
            }.padding(.horizontal,3)
        }.onChange(of:number) {old,_ in
            guard !reduceMotion else{return}
            let before=Int(old) ?? 0,after=Int(number) ?? 0
            let ordinary=after==before+1 || (after==0 && (before==23 || before==59)) || (before==12 && after==1)
            guard ordinary else {
                previous=number
                progress=1
                return
            }
            var reset=Transaction(animation:nil)
            reset.disablesAnimations=true
            withTransaction(reset){previous=old;progress=0}
            DispatchQueue.main.async {progress=1}
        }.accessibilityElement(children:.ignore).accessibilityLabel(number)
    }
}
