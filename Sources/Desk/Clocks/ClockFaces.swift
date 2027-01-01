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
                Toggle(orbitText("Saniye","Seconds"),isOn:option("seconds",1))
                if tile.kind == .clock {Toggle(orbitText("Kadran","Dial"),isOn:option("dial",1))}
            }.toggleStyle(.switch).clockPanel(width:235)
        }
    }
    func option(_ key:String,_ fallback:Int)->Binding<Bool> {
        Binding(get:{int(key,fallback)==1},set:{tile.options[key]=$0 ? "1":"0"})
    }
    func analog(_ now:Date)->some View {
        let week=ClockISOWeek(now),size=ClockFigure.size(dial:dial,seconds:seconds,twelveHour:twelveHour)
        // Whole minutes, so a second paints nothing of the line.
        let passed=(ClockMath.progress(.day,now)*1440).rounded(.down)/1440
        return Arriving(ready:visible) {run in
            HStack(spacing:12) {
                if dial {
                    PrecisionDial(now:now,seconds:seconds,moving:seconds && moving,run:run)
                        .frame(width:128,height:128).accessibilityHidden(true)
                }
                VStack(alignment:.leading,spacing:0) {
                    HStack(spacing:2) {
                        Text(week.title).cardText(.label,C.gray)
                            .help(week.detail).accessibilityLabel(week.detail)
                        Spacer(minLength:0)
                        // The symbol ends where the line below ends, not its larger press area.
                        forms.padding(.trailing,-8)
                    }.frame(height:16)
                    Spacer(minLength:0)
                    ClockFigure(text:time(now,seconds:seconds),size:size,moving:moving)
                    Text(dateLabel(now)).cardText(.label,C.gray).padding(.top,8)
                    Spacer(minLength:0)
                    ClockDayLine(fraction:passed,run:run).animation(CardLook.travel(reduced:!moving),value:passed)
                }.padding(.top,-3)
            }.frame(height:128).padding(.horizontal,4)
        }
    }
    func flip(_ now:Date)->some View {
        let reading=ClockDigits(time(now,seconds:seconds)),groups=reading.digits.split(separator:":").map(String.init)
        return Arriving(ready:visible) {run in
            VStack(spacing:12) {
                HStack(spacing:8) {
                    Text(dateLabel(now)).cardText(.label,C.gray)
                    if let period=reading.before ?? reading.after {Text(period).cardText(.label,C.white)}
                    Spacer(minLength:0)
                    forms.padding(.trailing,-8)
                }.frame(height:16)
                HStack(spacing:8) {
                    ForEach(groups.indices,id:\.self) {i in
                        ClockFlap(number:groups[i],quiet:i==2,compact:groups.count>2,run:run,index:i,count:groups.count,moving:moving)
                    }
                }.frame(height:ClockFlap.height)
            }.padding(.horizontal,4).padding(.top,-3)
        }
    }
    func words(_ now:Date)->some View {
        let clock=WordReading(at:now,english:OrbitLanguage.english),order=clock.order
        return Arriving(ready:visible) {run in
            VStack(spacing:0) {
                HStack {
                    Text(time(now)).cardText(.title,C.white)
                    Spacer()
                    Text(dateLabel(now)).cardText(.label,C.gray)
                }.frame(height:16)
                Spacer(minLength:0)
                Button {showOptions=true} label:{
                    VStack(spacing:3) {
                        ForEach(clock.rows.indices,id:\.self) {i in
                            HStack(spacing:12) {
                                ForEach(clock.rows[i],id:\.self) {word in
                                    ClockWord(word:word,place:order.firstIndex(of:WordReading.name(word,i)),count:order.count,
                                              hour:clock.hourRows.contains(i),shown:run>0,moving:moving)
                                }
                            }.frame(maxWidth:.infinity).frame(height:20)
                        }
                    }.contentShape(Rectangle())
                }.buttonStyle(CardPress()).accessibilityLabel(clock.phrase).accessibilityValue(time(now))
                    .help(orbitText("Tam saati göster","Show exact time"))
                    .popover(isPresented:$showOptions) {
                        Text(time(now)).cardText(.hero).clockPanel(width:240)
                    }
                Spacer(minLength:0)
                // The minutes after the last word.
                HStack(spacing:8) {
                    ForEach(0..<4,id:\.self) {i in
                        let on=i<clock.remainder && run>0
                        Circle().fill(on ? C.white:C.track).frame(width:6,height:6)
                            .animation(CardLook.motion(.change,reduced:!moving),value:on)
                    }
                }.frame(height:6).accessibilityHidden(true)
            }.padding(.top,-3).frame(height:280).padding(.horizontal,4)
        }
    }
}

/// One word of the word clock. It goes dark at once. The new words light up in the order in which they are said,
/// and a word that stays lit does not move.
private struct ClockWord:View {
    let word:String
    /// Its place in the sentence, or nothing while it is dark.
    let place:Int?
    let count:Int
    let hour:Bool
    let shown:Bool
    let moving:Bool
    var body:some View {
        let on=place != nil && shown,lit=hour ? ClockInk.mint:ClockInk.white
        Text(word).font(.system(size:16,weight:.medium)).tracking(1.5).lineLimit(1).minimumScaleFactor(0.68)
            .foregroundStyle(on ? lit:ClockInk.white.opacity(0.24))
            .animation(CardLook.motion(.change,reduced:!moving)?.delay(CardLook.wave(place ?? 0,of:count)),value:on)
    }
}

struct WordReading {
    let rows:[[String]]
    let lit:[Set<String>]
    /// The rows that name the hour. Only their word is coloured, at every time.
    let hourRows:Range<Int>
    let remainder:Int
    var phrase:String {
        rows.indices.flatMap{index in rows[index].filter{lit[index].contains($0)}}.joined(separator:" ")
    }
    /// Every lit word in the order in which it is said. A word can stand in two rows, so its row belongs to its name.
    var order:[String] {
        rows.indices.flatMap{index in rows[index].filter{lit[index].contains($0)}.map{Self.name($0,index)}}
    }
    static func name(_ word:String,_ row:Int)->String {"\(row) \(word)"}
    init(at date:Date,english:Bool,calendar:Calendar = .current) {
        let hour=calendar.component(.hour,from:date),minute=calendar.component(.minute,from:date)
        let step=minute/5
        remainder=minute%5
        hourRows=english ? 4..<9:1..<6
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
            // Half past twelve has a word of its own and needs no BUÇUK.
            let noon=step==6 && hour%12==0
            let selected=noon ? "YARIM":hours[(hour+(step>6 ? 1:0))%12]
            rows=[["SAAT"],[hours[1],hours[2],hours[3]],[hours[4],hours[5],hours[6]],
                  [hours[7],hours[8]],[hours[9],hours[10]],[hours[11],hours[0],"YARIM"],
                  ["YİRMİ","ON","BEŞ"],["ÇEYREK","BUÇUK"],["GEÇİYOR"],["VAR"]]
            let spoken=["","BEŞ GEÇİYOR","ON GEÇİYOR","ÇEYREK GEÇİYOR","YİRMİ GEÇİYOR",
                        "YİRMİ BEŞ GEÇİYOR","BUÇUK","YİRMİ BEŞ VAR","YİRMİ VAR","ÇEYREK VAR","ON VAR","BEŞ VAR"]
            let minuteWords=noon ? []:Set(spoken[step].split(separator:" ").map(String.init))
            lit=(0..<10).map{i in
                if i==0 {return step==0 || step==6 ? ["SAAT"]:[]}
                return i<6 ? [selected]:minuteWords
            }
        }
    }
}

/// The time as the largest thing on a card. Seconds and the day period are small and quiet on the same line.
/// A digit of the hour or the minute rolls on. A second changes in its place, because the hand beside it moves.
struct ClockFigure:View {
    let text:String
    let size:CGFloat
    let moving:Bool
    /// Chosen by the format and not by the digits, so 9:59 and 10:00 look alike.
    nonisolated static func size(dial:Bool,seconds:Bool,twelveHour:Bool)->CGFloat {
        guard dial else {return 64}
        return seconds && twelveHour ? 30:seconds || twelveHour ? 38:44
    }
    var body:some View {
        let reading=ClockDigits(text),groups=reading.digits.split(separator:":").map(String.init)
        HStack(alignment:.firstTextBaseline,spacing:4) {
            if let before=reading.before {small(before)}
            HStack(alignment:.firstTextBaseline,spacing:0) {
                digits(groups.first ?? text)
                if groups.count>1 {
                    // A font lifts the colon to the middle of the digits only inside one text.
                    Text(verbatim:":").offset(y:-size*0.09)
                    digits(groups[1])
                }
            }.font(.system(size:size,weight:.medium)).tracking(-size*0.02)
            if groups.count>2 {small(groups[2])}
            if let after=reading.after {small(after)}
        }.monospacedDigit().lineLimit(1).fixedSize().foregroundStyle(ClockInk.white).frame(height:size)
            .accessibilityElement(children:.ignore).accessibilityLabel(text)
    }
    private func digits(_ text:String)->some View {
        RollingDigits(text:text,height:size,down:false,still:!moving)
    }
    private func small(_ text:String)->some View {
        Text(text).font(.system(size:size>60 ? 24:size>30 ? 17:15,weight:.medium)).foregroundStyle(ClockInk.gray)
    }
}

/// One day from midnight to midnight. What has passed is filled and the mark stands at now.
struct ClockDayLine:View,Animatable {
    var fraction:Double
    var run=1.0
    /// Over a picture both parts are white.
    var ground=ClockInk.track
    var passed=ClockInk.gray
    var animatableData:AnimatablePair<Double,Double> {
        get {.init(fraction,run)}
        set {(fraction,run)=(newValue.first,newValue.second)}
    }
    /// Where the mark stands. It comes from midnight while the card arrives and never leaves the line.
    nonisolated static func place(_ fraction:Double,run:Double,in width:CGFloat)->CGFloat {
        let share=min(1,max(0,fraction))*CardArrival.share(run)
        return 4+max(0,width-8)*CGFloat(share)
    }
    var body:some View {
        GeometryReader {room in
            let x=Self.place(fraction,run:run,in:room.size.width),middle=room.size.height/2
            Capsule().fill(ground).frame(height:4).position(x:room.size.width/2,y:middle)
            Capsule().fill(passed).frame(width:x,height:4).position(x:x/2,y:middle)
            NowMark(value:middle,color:ClockInk.mint).position(x:x,y:middle)
        }.frame(height:12).accessibilityHidden(true)
    }
}

struct PrecisionDial:View {
    typealias C=ClockInk
    let now:Date
    let seconds:Bool
    let moving:Bool
    /// Where the arrival of the card stands.
    var run=1.0
    var body:some View {
        ZStack {
            DialPlate()
            DialArms(run:run,now:now,seconds:seconds,moving:moving)
            Circle().fill(C.mint).frame(width:8,height:8)
            Circle().fill(C.black).frame(width:3,height:3)
        }
    }
}

/// Everything of the dial that never moves. Without anything that changes it is painted once and not with every second.
private struct DialPlate:View {
    typealias C=ClockInk
    var body:some View {
        Canvas {ctx,size in
            let r=size.width/2
            ctx.translateBy(x:r,y:r)
            ctx.fill(Path(ellipseIn:.init(x:-r,y:-r,width:2*r,height:2*r)),with:.color(C.plate))
            for i in 0..<60 {
                let major=i%5==0
                var path=Path()
                path.move(to:.init(x:0,y:major ? -r+13:-r+8))
                path.addLine(to:.init(x:0,y:-r+4))
                ctx.stroke(path,with:.color(major ? C.white:C.gray.opacity(0.45)),
                           style:.init(lineWidth:major ? 2:1,lineCap:.round))
                ctx.rotate(by:.degrees(6))
            }
        }
    }
}

/// The hands. While the card arrives they travel from twelve to the time, the hour first.
struct DialArms:View,Animatable {
    typealias C=ClockInk
    var run:Double
    let now:Date
    let seconds:Bool
    let moving:Bool
    var animatableData:Double {
        get {run}
        set {run=newValue}
    }
    /// The share of a turn from twelve at which a hand stands.
    nonisolated static func turn(_ hand:ClockHand,_ time:Double,run:Double,_ index:Int)->Double {
        (time/hand.period).truncatingRemainder(dividingBy:1)*CardArrival.share(run,index,of:3)
    }
    var body:some View {
        if moving && run>=1 {
            ClockHands(now:now).transition(.identity)
        } else {
            // On their way they aim at this very moment, so the layers that follow go on from the same place.
            // Without the seconds the minute hand waits for the next minute.
            let time=ClockHand.time(moving ? Date.now:now,fraction:moving),shown=seconds ? time:floor(time/60)*60
            ZStack {
                arm(.hour,shown,C.white,0)
                arm(.minute,shown,C.white,1)
                if seconds {arm(.second,shown,C.mint,2)}
            }.transition(.identity)
        }
    }
    private func arm(_ hand:ClockHand,_ time:Double,_ color:Color,_ index:Int)->some View {
        Capsule().fill(color).frame(width:hand.width,height:hand.length+ClockHand.tail).offset(y:(ClockHand.tail-hand.length)/2)
            .rotationEffect(.degrees(Self.turn(hand,time,run:run,index)*360))
    }
}

/// A number on two halves. When it changes, the upper half falls and darkens what lies below it.
struct ClockFlap:View {
    static let height:CGFloat=103
    let number:String
    /// The seconds stand back behind the hour and the minute.
    let quiet:Bool
    let compact:Bool
    /// Where the arrival of the card stands. Every flap falls once then, one after the other.
    let run:Double
    let index:Int
    let count:Int
    let moving:Bool
    @State private var previous=""
    /// One more with every fall. A change in the middle of one goes on from there.
    @State private var turns=0.0
    /// The next number of an hour, a minute or a second. A clock that was set or moved shows its time at once.
    nonisolated static func follows(_ old:String,_ new:String)->Bool {
        guard let before=Int(old),let after=Int(new) else{return false}
        return after==before+1 || after==0 && (before==23 || before==59) || before==12 && after==1
    }
    var body:some View {
        FlapTurn(turns:turns,run:run,goal:turns,old:previous,new:number,ink:Color.rgb(quiet ? CardLook.quiet:CardLook.text),
                 compact:compact,index:index,count:count)
            .onChange(of:number) {old,new in
                guard moving,Self.follows(old,new) else{return}
                previous=old
                // The seconds fall all the time, so they take the frames of a scene.
                let pace=quiet ? Animation.brief(CardLook.Pace.arrive.rawValue):CardLook.motion(.arrive,reduced:false)
                withAnimation(pace) {turns+=1}
            }.accessibilityElement(children:.ignore).accessibilityLabel(number)
    }
}

/// One moment of a fall. Nought is the old number, one the new.
struct FlapTurn:View,Animatable {
    var turns:Double
    var run:Double
    let goal:Double
    let old:String
    let new:String
    let ink:Color
    let compact:Bool
    let index:Int
    let count:Int
    var animatableData:AnimatablePair<Double,Double> {
        get {.init(turns,run)}
        set {(turns,run)=(newValue.first,newValue.second)}
    }
    /// How dark the two halves that stand still are. The new number comes out of the shadow of the flap,
    /// and the old one goes under it.
    nonisolated static func shade(_ fall:Double)->(upper:Double,lower:Double) {
        guard fall<1 else {return (0,0)}
        return (0.45*max(0,1-2*fall),0.5*min(1,max(0,2*fall-0.5)))
    }
    var body:some View {
        let fall=run<1 ? CardArrival.share(run,index,of:count):min(1,max(0,1-(goal-turns)))
        let before=run<1 ? "":old,shade=Self.shade(fall)
        ZStack {
            half(new,top:true,shade.upper)
            half(fall<1 ? before:new,top:false,shade.lower)
            // The flap is there from its first moment to its last. It never fades.
            if fall<0.5 {
                half(before,top:true,0.3*fall).rotation3DEffect(.degrees(-180*fall),axis:(x:1,y:0,z:0),perspective:0.5).transition(.identity)
            } else if fall<1 {
                half(new,top:false,0.3*(1-fall)).rotation3DEffect(.degrees(180*(1-fall)),axis:(x:1,y:0,z:0),perspective:0.5).transition(.identity)
            }
            Rectangle().fill(.black.opacity(0.86)).frame(height:1.5)
        }
    }
    /// Two plain tones, because the lower half looks away from the light.
    private func half(_ text:String,top:Bool,_ shade:Double)->some View {
        let plate=RoundedRectangle(cornerRadius:14,style:.continuous)
        return ZStack {
            plate.fill(Color.rgb(top ? 0x26282c:CardLook.track))
            Text(text).font(.system(size:compact ? 62:84,weight:.medium))
                .tracking(-2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65).foregroundStyle(ink).contentTransition(.identity)
            plate.fill(.black.opacity(shade))
        }.mask {Rectangle().frame(height:ClockFlap.height/2).offset(y:(top ? -1:1)*ClockFlap.height/4)}
    }
}
