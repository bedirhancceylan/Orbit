import SwiftUI
import AppKit

extension ClockBreath.Rhythm {
    var label:String {
        switch self {
        case .box:return orbitText("Kutu nefesi","Box breathing")
        case .relaxing:return orbitText("4-7-8 nefesi","4-7-8 breathing")
        case .even:return orbitText("Dengeli nefes","Even breathing")
        }
    }
}

extension ClockBreath {
    /// Minutes are enough as soon as there is one.
    static func span(_ seconds:Int)->String {
        seconds<60 ? orbitText("\(seconds) sn","\(seconds) s"):OrbitFormat.current.duration(minutes:seconds/60)
    }
}

extension ClockTile {
    func breaks(_ now:Date)->some View {
        let elapsed=run.seconds(now)
        let eyes=min(120,max(1,int("eyes",20)))*60
        let stand=min(120,max(1,int("stand",50)))*60
        let snooze=ClockSnooze(tile.options),from=ClockBreakStart(tile.options)
        // One container for both, so the watch on the seconds goes on when a reminder comes.
        return Arriving(ready:true) {arrival in
            ZStack {
                if let reminder {
                    BreakPrompt(title:reminder.title,take:{
                        guard live else{return}
                        // Read the time again. The last drawn second can be old.
                        ClockBreakStart.take(reminder,at:run.seconds(.now),&tile.options)
                        self.reminder=nil
                    },postpone:{
                        guard live else{return}
                        ClockSnooze.postpone(reminder,at:run.seconds(.now),&tile.options)
                        self.reminder=nil
                    }) {breakControls}.transition(AnyTransition.offset(y:8).combined(with:.opacity))
                } else {
                    BreakFace(eye:ClockBreakWait(elapsed:elapsed,period:eyes,from:from.eye,back:snooze.eye),
                              stand:ClockBreakWait(elapsed:elapsed,period:stand,from:from.stand,back:snooze.stand),
                              every:(eyes/60,stand/60),elapsed:elapsed,running:run.running,run:arrival) {breakControls}.transition(.opacity)
                }
            }.animation(CardLook.motion(.arrive,reduced:!moving),value:reminder == nil)
        }
        .overlay(alignment:.topLeading) {BreakTaken(from:from,still:!moving)}
        .onChange(of:visible){_,_ in lastStep=nil}
        .onChange(of:run.running){_,_ in lastStep=nil}
        .onChange(of:elapsed,initial:true) {_,current in
            defer {lastStep=current}
            guard live,visible,run.running,!showOptions,
                  let desk=tile.desktop,!desk.isDesktopIdle,
                  let cue=ClockBreakCue(previous:lastStep,elapsed:current,eyes:eyes,stand:stand,
                       active:true,from:from,snooze:snooze,shown:reminder,soundEnabled:int("sound",1)==1,
                       studyBreak:desk.focus.hasRunningStudyBreak) else{return}
            reminder=cue.reminder
            if cue.sound {NSSound(named:"Tink")?.play()}
        }
    }

    /// Starting is the one thing done every day. Starting over and the intervals are rare.
    private var breakControls:some View {
        HStack(spacing:6) {
            startButton(C.mint)
            WorkMenu(orbitText("Seçenekler","Options"),[
                WorkCommand(orbitText("Mola aralıkları…","Break intervals…"),"slider.horizontal.3") {showOptions=true},
                WorkCommand(orbitText("Sıfırla","Reset"),"arrow.counterclockwise",enabled:run.running || run.offset>0,action:resetRun)
            ]).popover(isPresented:$showOptions) {
                VStack(alignment:.leading,spacing:13) {
                    Text(orbitText("Mola aralıkları","Break intervals")).font(.headline)
                    stepper("eyes",orbitText("Göz molası (dk)","Eye break (min)"),20,1...120)
                    stepper("stand",orbitText("Ayağa kalk (dk)","Stand up (min)"),50,1...120)
                    soundToggle
                }.clockPanel()
            }
        }
    }

    func breathe(_ now:Date)->some View {
        let running=breathStart != nil
        let passed=max(0,now.timeIntervalSince(breathStart ?? now))
        let rhythm=ClockBreath.Rhythm(rawValue:tile.options["rhythm"] ?? "") ?? .box
        let state=ClockBreath(elapsed:passed,rhythm:rhythm)
        let duration=min(15,max(1,int("minutes",2)))*60
        let completed=passed>=Double(duration)
        let phase=OrbitLanguage.english ? ["Inhale","Hold","Exhale","Rest"]:["Nefes al","Tut","Nefes ver","Bekle"]
        return Arriving(ready:true) {arrival in
            HStack(spacing:16) {
                breathRing(now,rhythm,running ? state.remaining:nil,length:duration).frame(width:108,height:108)
                VStack(alignment:.leading,spacing:0) {
                    HStack(spacing:8) {
                        Text(orbitText("Nefes","Breathing")).cardText(.label,C.gray)
                        Spacer(minLength:0)
                        breathButtons(rhythm,length:duration)
                    }.frame(height:32)
                    if running {
                        Text(phase[state.phase]).cardText(.figure,C.white).frame(height:36).padding(.top,4)
                        Spacer(minLength:0)
                        Text(ClockMath.mmss(Double(duration)-passed)).cardText(.label,C.gray)
                        WayBar(share:passed/Double(duration),run:1).fill(C.ice).background(C.track,in:Capsule()).frame(height:6)
                            .padding(.top,4).accessibilityHidden(true)
                    } else {
                        Text(rhythm.label).cardText(.title,C.white).padding(.top,4)
                        Text(orbitText("Son 7 gün · ","Last 7 days · ")+ClockBreath.span(ClockMath.week(now).reduce(0){$0+logged($1,now)})).cardText(.note,C.gray)
                        Spacer(minLength:0)
                        weekBars(now,minimum:60,run:arrival).padding(.bottom,-4)
                    }
                }.frame(height:128)
            }
        }.padding(CardLook.inset-WidgetSize.inset)
        .onChange(of:completed) {_,finished in
            guard finished,let breathStart else{return}
            recordBreathing(breathStart,seconds:duration)
            if visible && live && int("sound",1)==1 {NSSound(named:"Glass")?.play()}
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.willSleepNotification)) {_ in
            if let breathStart {
                recordBreathing(breathStart,seconds:min(duration,Int(Date.now.timeIntervalSince(breathStart))))
            }
        }
    }

    /// `count` is nil while nobody breathes with it.
    private func breathRing(_ now:Date,_ rhythm:ClockBreath.Rhythm,_ count:Int?,length:Int)->some View {
        let resting = !moving || count==nil
        return ZStack {
            TimelineView(.animation(minimumInterval:Cadence.interval(Cadence.scene),paused:resting)) { frame in
                let age=frame.date.timeIntervalSince(breathStart ?? frame.date)
                let volume=resting ? 0.8:ClockBreath(elapsed:age,rhythm:rhythm).volume
                BreathLines(volume:volume)
            }
            if let count {
                Text("\(count)").cardText(.figure,C.white)
            } else {
                Image(systemName:"wind").font(.system(size:24,weight:.medium)).foregroundStyle(C.gray)
            }
            BreathDone(seconds:logged(now,now),length:length,still:!moving)
        }
    }

    @ViewBuilder private func breathButtons(_ rhythm:ClockBreath.Rhythm,length:Int)->some View {
        let running=breathStart != nil
        button(running ? "stop.fill":"play.fill",running ? orbitText("Bitir","Stop"):orbitText("Başlat","Start"),color:C.black,fill:C.ice) {
            guard live else{return}
            if let breathStart {
                recordBreathing(breathStart,seconds:min(length,Int(Date.now.timeIntervalSince(breathStart))))
            } else {
                // The words change on whole seconds and the ring has to turn with them.
                self.breathStart=ClockMath.second(.now)
            }
        }
        if !running {
            button("slider.horizontal.3",orbitText("Ritim seç","Choose rhythm")) {showOptions.toggle()}
                .popover(isPresented:$showOptions) {breathSettings(rhythm)}
        }
    }

    private func breathSettings(_ rhythm:ClockBreath.Rhythm)->some View {
        VStack(alignment:.leading,spacing:12) {
            Picker(orbitText("Ritim","Rhythm"),selection:value("rhythm",rhythm.rawValue)) {
                ForEach(ClockBreath.Rhythm.allCases,id:\.rawValue) {type in
                    Text(type.label).tag(type.rawValue)
                }
            }
            stepper("minutes",orbitText("Süre (dk)","Duration (min)"),2,1...15)
            soundToggle
        }.clockPanel()
    }

    private func recordBreathing(_ start:Date,seconds:Int) {
        breathStart=nil
        guard seconds>0,live else{return}
        let key=ClockMath.dayKey(start)
        tile.options[key]=String(min(Int(Int32.max),int(key,0)+seconds))
    }

    /// What a key changes stands at once. Only a click lets the water and the columns travel.
    private var waterStill:Bool {!moving || NSApp?.currentEvent?.type == .keyDown}

    func water(_ now:Date)->some View {
        let key=ClockMath.dayKey(now)
        let state=ClockWater(count:logged(now,now),goal:tile.options["goal"])
        let add=orbitText("Bir bardak ekle","Add a glass")
        return Arriving(ready:true) {run in
            HStack(spacing:16) {
                Button {
                    guard live else{return}
                    ClockWater.change(&tile.options,key,by:1)
                } label:{
                    WaterGlass(state:state,still:waterStill,run:run).frame(width:84,height:128).contentShape(Rectangle())
                }.help(add).accessibilityLabel(add).accessibilityValue(state.label)
                VStack(alignment:.leading,spacing:0) {
                    HStack(alignment:.top,spacing:8) {
                        VStack(alignment:.leading,spacing:4) {
                            Text(orbitText("Bardak","Glasses")).cardText(.label,C.gray)
                            waterCount(state,run)
                        }.accessibilityElement(children:.ignore).accessibilityLabel(orbitText("Bardak ","Glasses ")+state.label)
                        Spacer(minLength:0)
                        waterButtons(state,key).padding(.top,3)
                    }
                    Spacer(minLength:0)
                    weekBars(now,minimum:state.goal ?? 1,run:run)
                }.padding(.top,-3).padding(.bottom,-4).frame(height:128)
            }
        }.padding(CardLook.inset-WidgetSize.inset)
    }

    /// Three figures leave no room for the large digits beside the buttons.
    private func waterCount(_ state:ClockWater,_ run:Double)->some View {
        CardNumber(run:run,value:Double(state.count),unit:state.goal.map{"/ \($0)"} ?? "",role:state.count>99 ? .figure:.hero,
                   color:C.white,quiet:C.gray) {OrbitFormat.current.number($0)}
    }

    private func waterButtons(_ state:ClockWater,_ key:String)->some View {
        HStack(spacing:8) {
            button("minus",orbitText("Bir bardak çıkar","Remove a glass")) {
                guard live else{return}
                ClockWater.change(&tile.options,key,by:-1)
            }.keyboardRest(state.count==0)
            button("slider.horizontal.3",orbitText("Hedef belirle","Set goal")) {showOptions.toggle()}
                .popover(isPresented:$showOptions) {
                    ClockWaterGoal(tile:tile,initial:state.goal ?? 8)
                }
        }
    }

    private func weekBars(_ now:Date,minimum:Int,run:Double)->some View {
        let days=ClockMath.week(now)
        let values=days.map{logged($0,now)}
        let columns=days.indices.map {index->WeekColumns.Day in
            let unit=tile.kind == .water ? orbitText(" bardak",values[index]==1 ? " glass":" glasses"):orbitText(" sn"," s")
            return .init(letter:days[index].formatted(.dateTime.weekday(.narrow).locale(locale)),
                         label:dateLabel(days[index])+" · \(values[index])"+unit,count:values[index])
        }
        return WeekColumns(days:columns,limit:max(minimum,values.max() ?? 0),still:waterStill,run:run)
    }
}

/// The last seven days. The columns grow from their feet, one after the other, and only today has the accent.
private struct WeekColumns:View,Animatable {
    struct Day {let letter:String,label:String,count:Int}
    let days:[Day]
    let limit:Int
    let still:Bool
    var run:Double
    var animatableData:Double {get{run} set{run=newValue}}
    var body:some View {
        HStack(alignment:.bottom,spacing:8) {
            ForEach(days.indices,id:\.self) {index in column(days[index],index)}
        }
    }
    private func column(_ day:Day,_ index:Int)->some View {
        let today=index==days.count-1,tall:CGFloat=32
        let share=Double(day.count)/Double(max(1,limit))*CardArrival.share(run,index,of:days.count)
        return VStack(spacing:4) {
            ZStack(alignment:.bottom) {
                RoundedRectangle(cornerRadius:4,style:.continuous).fill(ClockInk.plate)
                RoundedRectangle(cornerRadius:4,style:.continuous).fill(today ? ClockInk.ice:ClockInk.gray)
                    .frame(height:share>0 ? max(3,tall*CGFloat(share)):0)
                    .animation(CardLook.travel(reduced:still),value:[day.count,limit])
            }.frame(height:tall)
            Text(verbatim:day.letter).cardText(.note,today ? ClockInk.white:ClockInk.gray)
        }.accessibilityElement().accessibilityLabel(day.label).help(day.label)
    }
}

struct ClockWater {
    let count:Int
    let goal:Int?
    init(count:Int,goal:String?) {
        self.count=max(0,count)
        self.goal=goal.flatMap(Int.init).flatMap{(1...50).contains($0) ? $0:nil}
    }
    /// Counts from the stored number. A second quick press can come before the
    /// card was drawn again.
    static func change(_ options:inout [String:String],_ day:String,by step:Int) {
        let stored=options[day].flatMap(Int.init).flatMap{(0...Int(Int32.max)).contains($0) ? $0:nil} ?? 0
        options[day]=String(min(Int(Int32.max),max(0,stored+step)))
    }
    var completed:Bool {goal.map{count>=$0} ?? false}
    var level:Double {goal.map{min(1,Double(count)/Double($0))} ?? 0}
    var label:String {goal.map{"\(count) / \($0)"} ?? String(count)}
}

private struct ClockWaterGoal:View {
    @ObservedObject var tile:Tile
    @State private var draft:Int
    @Environment(\.dismiss) private var dismiss
    init(tile:Tile,initial:Int) {
        self.tile=tile
        _draft=State(initialValue:initial)
    }
    var body:some View {
        VStack(spacing:14) {
            Stepper(value:$draft,in:1...50) {
                Text(orbitText("Bardak hedefi","Daily glass goal")+"  \(draft)").monospacedDigit()
            }.controlSize(.large)
            HStack {
                Spacer()
                Button(orbitText("Vazgeç","Cancel")) {dismiss()}.keyboardShortcut(.cancelAction)
                Button(orbitText("Uygula","Apply")) {
                    if !tile.isPreview {tile.options["goal"]=String(draft)}
                    dismiss()
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }.clockPanel()
    }
}

/// A session that was breathed to its end closes a ring, once. One that was stopped only counts its time.
private struct BreathDone:View {
    let seconds:Int,length:Int
    let still:Bool
    @State private var count=0
    var body:some View {
        ClosingRing(count:count).padding(1)
            .onChange(of:seconds) {old,new in
                if !still,new-old>=length {count+=1}
            }
    }
}

/// Draws itself once for each new count, stays for a moment and leaves.
private struct ClosingRing:View {
    let count:Int
    var body:some View {
        PhaseAnimator([0,1,2],trigger:count) {phase in
            Circle().trim(from:0,to:phase==0 ? 0:1).stroke(ClockInk.mint,style:StrokeStyle(lineWidth:2,lineCap:.round))
                .rotationEffect(.degrees(-90)).opacity(phase==2 ? 0:1)
        } animation:{phase in
            switch phase {
            case 1:return Animation.timingCurve(0.77,0,0.175,1,duration:0.6)
            case 2:return CardLook.motion(.change,reduced:false)?.delay(0.5)
            default:return nil
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct BreathLines:View {
    let volume:Double
    var body:some View {
        Canvas {ctx,size in
            let lifted=(1-cos(volume*Double.pi))/2
            let center=CGPoint(x:size.width/2,y:size.height/2)
            let radius=(min(size.width,size.height)/2-6)*(0.58+0.42*lifted)
            let width=4+6*lifted
            let ring=Path(ellipseIn:CGRect(x:center.x-radius,y:center.y-radius,width:2*radius,height:2*radius))
            ctx.fill(ring,with:.color(ClockInk.ice.opacity(0.04+0.06*lifted)))
            ctx.stroke(ring,with:.color(ClockInk.ice.opacity(0.6+0.4*lifted)),lineWidth:width)
        }.accessibilityHidden(true)
    }
}

/// The glass of the day. A full one draws its check and closes the ring around it, once for each time the goal is reached.
private struct WaterGlass:View {
    let state:ClockWater
    let still:Bool
    let run:Double
    @State private var over=false
    var body:some View {
        let done:CGFloat=state.completed ? 1:0
        ZStack {
            WaterLevel(fraction:state.level,swing:Double(state.count),run:run)
                .animation(CardLook.travel(reduced:still),value:state.label)
            // The glass is the button, so its rim answers the pointer.
            RoundedRectangle(cornerRadius:16,style:.continuous).strokeBorder(ClockInk.gray,lineWidth:1.5).opacity(over ? 1:0)
                .animation(CardLook.motion(.press,reduced:still),value:over)
            ZStack {
                Image(systemName:"plus").font(.system(size:16,weight:.semibold)).foregroundStyle(ClockInk.white).opacity(state.completed ? 0:1)
                CheckMark().trim(from:0,to:done)
                    .stroke(ClockInk.mint,style:StrokeStyle(lineWidth:2.5,lineCap:.round,lineJoin:.round)).frame(width:14,height:11)
                Circle().trim(from:0,to:done).stroke(ClockInk.mint,style:StrokeStyle(lineWidth:2,lineCap:.round))
                    .rotationEffect(.degrees(-90)).padding(1)
            }.frame(width:36,height:36).background(ClockInk.black.opacity(0.86),in:Circle())
                .animation(CardLook.motion(.arrive,reduced:still)?.delay(0.16),value:state.completed)
        }.onHover {over=$0}
    }
}

/// Water with one quiet wave on it. Each glass that comes sends a larger one to the right, each that goes one to the left.
struct WaterLevel:View,Animatable {
    var fraction:Double
    /// How many glasses came so far. The water rests at every whole number.
    var swing=0.0
    /// Where the arrival of the card stands. The glass fills with the same single wave.
    var run=1.0
    var animatableData:AnimatablePair<AnimatablePair<Double,Double>,Double> {
        get {.init(.init(fraction,swing),run)}
        set {
            fraction=newValue.first.first
            swing=newValue.first.second
            run=newValue.second
        }
    }
    /// Points above the level at one place of the surface, from 0 at the left to 1 at the right. `room` is what the glass leaves.
    nonisolated static func lift(_ place:Double,swing:Double,room:Double)->Double {
        let push=sin(swing * .pi)
        return min(max(0,room),2.5+6.5*push*push)*sin(2 * .pi*(place-swing))
    }
    var body:some View {
        Canvas {ctx,size in
            let w=Double(size.width),h=Double(size.height)
            let share=CardArrival.share(run),level=min(1,max(0,fraction*share)),turn=swing+share
            let glass=Path(roundedRect:CGRect(origin:.zero,size:size).insetBy(dx:0.75,dy:0.75),cornerRadius:16,style:.continuous)
            ctx.fill(glass,with:.color(ClockInk.plate))
            if level>0 {
                var inside=ctx
                inside.clip(to:glass)
                let top=(1-level)*h,room=min(level,1-level)*h
                for back in [true,false] {
                    var water=Path()
                    water.move(to:CGPoint(x:0,y:h))
                    for step in 0...28 {
                        let place=Double(step)/28,lift=Self.lift(back ? 1-place:place,swing:turn,room:room)
                        water.addLine(to:CGPoint(x:place*w,y:top-lift))
                    }
                    water.addLine(to:CGPoint(x:w,y:h))
                    water.closeSubpath()
                    inside.fill(water,with:.color(ClockInk.ice.opacity(back ? 0.4:0.86)))
                }
            }
            ctx.stroke(glass,with:.color(ClockInk.track),lineWidth:1.5)
        }.accessibilityHidden(true)
    }
}

/// A break that was taken closes a ring around the sign of the next one, once. Starting over is no break.
private struct BreakTaken:View {
    let from:ClockBreakStart
    let still:Bool
    @State private var count=0
    var body:some View {
        ClosingRing(count:count).frame(width:28,height:28).offset(y:6)
        .onChange(of:from) {old,new in
            if !still,ClockBreakStart.taken(old,new) {count+=1}
        }
    }
}

/// How much of a way is behind.
private struct WayBar:Shape {
    var share:Double
    var run:Double
    var animatableData:AnimatablePair<Double,Double> {
        get {.init(share,run)}
        set {
            share=newValue.first
            run=newValue.second
        }
    }
    func path(in rect:CGRect)->Path {
        let width=rect.width*CGFloat(min(1,max(0,share*CardArrival.share(run))))
        guard width>0 else{return Path()}
        return Path(roundedRect:CGRect(x:rect.minX,y:rect.minY,width:max(rect.height,width),height:rect.height),cornerRadius:rect.height/2)
    }
}

/// The next break leads: what it is, when it comes and how much of the way is behind.
/// The other one has a line below. When they change places, only their words do.
struct BreakFace<Controls:View>:View {
    private typealias C=ClockInk
    let eye:ClockBreakWait
    let stand:ClockBreakWait
    /// Minutes between two eye breaks and between two calls to stand up.
    let every:(eye:Int,stand:Int)
    let elapsed:Int
    let running:Bool
    /// Where the arrival of the card stands.
    var run=1.0
    @ViewBuilder let controls:()->Controls
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var eyeFirst:Bool {ClockBreakWait.eyeLeads(eye,stand)}

    private func symbol(_ eye:Bool)->some View {
        Image(systemName:eye ? "eye":"figure.stand").font(.system(size:13,weight:.medium)).foregroundStyle(C.gray)
            .frame(width:20).accessibilityHidden(true)
    }
    private func snoozed(_ wait:ClockBreakWait)->some View {
        Text(wait.snoozed ? orbitText("Ertelendi","Snoozed"):"").cardText(.note,C.gray)
    }
    var body:some View {
        let next=eyeFirst ? eye:stand
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:8) {
                symbol(eyeFirst)
                Text(eyeFirst ? orbitText("Göz molasına","Eye break in"):orbitText("Ayağa kalkmaya","Stand up in")).cardText(.label,C.gray)
                snoozed(next)
                Spacer(minLength:0)
                controls()
            }.frame(height:32)
            CardNumber(run:run,value:Double(next.left),color:running ? C.white:C.gray) {ClockMath.mmss($0)}.padding(.top,4)
            Spacer(minLength:0)
            // A second moves the end of it by less than a point, so only another break lets it travel.
            WayBar(share:next.fraction,run:run).fill(C.ice).background(C.track,in:Capsule())
                .animation(CardLook.travel(reduced:reduced),value:[next.length,eyeFirst ? 1:0]).frame(height:6).accessibilityHidden(true)
            other(eyeFirst ? stand:eye).skyPart(run,1,of:2)
        }.padding(.bottom,-4).frame(maxHeight:.infinity,alignment:.top).padding(CardLook.inset-WidgetSize.inset)
            .help(ClockBreakWait.every(eyeFirst ? every.eye:every.stand))
    }
    /// Only the next break counts its seconds. For the other one and for the way so far minutes are enough.
    private func other(_ wait:ClockBreakWait)->some View {
        HStack(spacing:8) {
            symbol(!eyeFirst)
            Text(eyeFirst ? orbitText("Ayağa kalk","Stand up"):orbitText("Göz molası","Eye break")).cardText(.label,C.gray)
            Text(ClockBreakWait.minutes(wait.left)).cardText(.label,C.white)
            snoozed(wait)
            Spacer(minLength:0)
            if elapsed>=60 {Text(OrbitFormat.current.duration(minutes:elapsed/60)+orbitText(" geçti"," elapsed")).cardText(.note,C.gray)}
        }.frame(height:16).padding(.top,12).accessibilityElement(children:.combine)
            .help(ClockBreakWait.every(eyeFirst ? every.stand:every.eye))
    }
}

/// A break that is due takes the place of the times. One answer leads, the other waits beside it.
struct BreakPrompt<Controls:View>:View {
    private typealias C=ClockInk
    let title:String
    let take:()->Void
    let postpone:()->Void
    @ViewBuilder let controls:()->Controls
    private func answer(_ words:String,_ ink:Color,_ ground:Color)->some View {
        Text(words).cardText(.label,ink).frame(maxWidth:.infinity).frame(height:36)
            .background(ground,in:RoundedRectangle(cornerRadius:12,style:.continuous)).contentShape(Rectangle())
    }
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack {
                Spacer(minLength:0)
                controls()
            }.frame(height:32)
            Text(title).cardText(.figure,C.white).frame(height:36)
            Spacer(minLength:0)
            HStack(spacing:8) {
                Button(action:take) {answer(orbitText("Molayı aldım","Break taken"),C.black,C.mint)}
                    .help(orbitText("Sıradaki süre şimdi başlar","The next interval starts now"))
                Button(action:postpone) {answer(orbitText("5 dk sonra","In 5 min"),C.white,C.plate)}
                    .help(orbitText("Aynı uyarı beş dakika sonra yeniden gelir","The same reminder comes again in five minutes"))
            }
        }.padding(CardLook.inset-WidgetSize.inset)
    }
}
