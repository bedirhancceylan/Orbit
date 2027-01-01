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

extension ClockTile {
    func breaks(_ now:Date)->some View {
        let elapsed=run.seconds(now)
        let eyes=min(120,max(1,int("eyes",20)))*60
        let stand=min(120,max(1,int("stand",50)))*60
        let snooze=ClockSnooze(tile.options),from=ClockBreakStart(tile.options)
        // One container for both, so the watch on the seconds goes on when a reminder comes.
        return VStack(spacing:0) {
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
                }) {breakControls}
            } else {
                BreakFace(eye:ClockBreakWait(elapsed:elapsed,period:eyes,from:from.eye,back:snooze.eye),
                          stand:ClockBreakWait(elapsed:elapsed,period:stand,from:from.stand,back:snooze.stand),
                          every:(eyes/60,stand/60),elapsed:elapsed,running:run.running) {breakControls}
            }
        }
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
        return HStack(spacing:12) {
            ZStack {
                TimelineView(.animation(minimumInterval:Cadence.interval(Cadence.scene),paused:!moving || !running)) { frame in
                    let age=frame.date.timeIntervalSince(breathStart ?? frame.date)
                    let volume=moving && running ? ClockBreath(elapsed:age,rhythm:rhythm).volume:0.8
                    BreathLines(volume:volume)
                }
                if running {
                    Text("\(state.remaining)").clockType(30)
                } else {
                    Image(systemName:"wind").font(.system(size:25,weight:.medium)).foregroundStyle(C.ice)
                }
            }.frame(width:104,height:104)
            VStack(alignment:.leading,spacing:8) {
                HStack(spacing:6) {
                    if running {
                        Text(phase[state.phase]).clockType(20)
                    } else {
                        ViewThatFits(in:.horizontal) {
                            Text(rhythm.label).clockType(17).fixedSize()
                            Text(orbitText("Nefes","Breathing")).clockType(19)
                        }.accessibilityLabel(rhythm.label)
                    }
                    Spacer(minLength:1)
                    button(running ? "stop.fill":"play.fill",running ? orbitText("Bitir","Stop"):orbitText("Başlat","Start"),
                           color:C.black,fill:C.ice) {
                        guard live else{return}
                        if let breathStart {
                            recordBreathing(breathStart,seconds:min(duration,Int(Date.now.timeIntervalSince(breathStart))))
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
                if running {
                    Text(ClockMath.mmss(Double(duration)-passed)).clockType(30,C.ice,.medium)
                    ClockRail(fraction:min(1,passed/Double(duration)),tint:C.ice,count:26).frame(height:12)
                } else {
                    let total=ClockMath.week(now).reduce(0){$0+logged($1,now)}
                    Text(orbitText("Son 7 gün · \(total/60) dk \(total%60) sn","Last 7 days · \(total/60) min \(total%60) s"))
                        .clockType(13,C.gray,.medium)
                    weekBars(now,minimum:60,run:1)
                }
            }
        }.padding(.horizontal,2)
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

private struct BreathLines:View {
    let volume:Double
    var body:some View {
        Canvas {ctx,size in
            let lifted=(1-cos(volume*Double.pi))/2
            let center=CGPoint(x:size.width/2,y:size.height/2)
            let radius=(min(size.width,size.height)/2-6)*(0.58+0.42*lifted)
            let width=4+6*lifted
            let ring=Path(ellipseIn:CGRect(x:center.x-radius,y:center.y-radius,width:2*radius,height:2*radius))
            let band=Gradient(colors:[ClockInk.ice,ClockInk.mint,ClockInk.violet,ClockInk.ice])
            let ink=GraphicsContext.Shading.conicGradient(band,center:center,angle:.degrees(120*lifted))
            ctx.stroke(ring,with:ink,lineWidth:width)
            let glow=Gradient(colors:[.clear,ClockInk.ice.opacity(0.17)])
            ctx.fill(ring,with:.radialGradient(glow,center:center,startRadius:0,endRadius:radius))
        }.accessibilityHidden(true)
    }
}

/// The glass of the day. A full one draws its check and closes the ring around it, once for each time the goal is reached.
private struct WaterGlass:View {
    let state:ClockWater
    let still:Bool
    let run:Double
    var body:some View {
        let done:CGFloat=state.completed ? 1:0
        ZStack {
            WaterLevel(fraction:state.level,swing:Double(state.count),run:run)
                .animation(CardLook.travel(reduced:still),value:state.label)
            ZStack {
                Image(systemName:"plus").font(.system(size:16,weight:.semibold)).foregroundStyle(ClockInk.white).opacity(state.completed ? 0:1)
                CheckMark().trim(from:0,to:done)
                    .stroke(ClockInk.mint,style:StrokeStyle(lineWidth:2.5,lineCap:.round,lineJoin:.round)).frame(width:14,height:11)
                Circle().trim(from:0,to:done).stroke(ClockInk.mint,style:StrokeStyle(lineWidth:2,lineCap:.round))
                    .rotationEffect(.degrees(-90)).padding(1)
            }.frame(width:36,height:36).background(ClockInk.black.opacity(0.86),in:Circle())
                .animation(CardLook.motion(.arrive,reduced:still)?.delay(0.16),value:state.completed)
        }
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
    @ViewBuilder let controls:()->Controls
    private var eyeFirst:Bool {ClockBreakWait.eyeLeads(eye,stand)}

    private func symbol(_ eye:Bool,_ size:CGFloat,_ color:Color)->some View {
        Image(systemName:eye ? "eye":"figure.stand").font(.system(size:size,weight:.medium)).foregroundStyle(color)
            .frame(width:20).accessibilityHidden(true)
    }
    var body:some View {
        let next=eyeFirst ? eye:stand,later=eyeFirst ? stand:eye,tint=eyeFirst ? C.ice:C.violet
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:7) {
                symbol(eyeFirst,15,tint)
                Text(eyeFirst ? orbitText("Göz molasına","Eye break in"):orbitText("Ayağa kalkmaya","Stand up in")).clockType(15,C.white)
                if next.snoozed {Text(orbitText("Ertelendi","Snoozed")).clockType(12,C.gray,.medium)}
                Spacer(minLength:4)
                controls()
            }.frame(height:32)
            Text(ClockMath.mmss(Double(next.left))).clockType(44,running ? C.white:C.gray,.bold,minimum:0.6).frame(height:50)
            GeometryReader {room in
                Capsule().fill(C.track).overlay(alignment:.leading) {Capsule().fill(tint).frame(width:room.size.width*next.fraction)}.clipShape(Capsule())
            }.frame(height:6).padding(.top,2).accessibilityHidden(true)
            HStack(spacing:7) {
                symbol(!eyeFirst,13,C.gray)
                Text(eyeFirst ? orbitText("Ayağa kalk","Stand up"):orbitText("Göz molası","Eye break")).clockType(13,C.gray,.medium)
                Text(ClockMath.mmss(Double(later.left))).clockType(13,C.white)
                if later.snoozed {Text(orbitText("Ertelendi","Snoozed")).clockType(12,C.gray,.medium)}
                Spacer(minLength:4)
                if elapsed>0 {Text(ClockMath.mmss(Double(elapsed))+orbitText(" geçti"," elapsed")).clockType(13,C.gray,.medium)}
            }.frame(height:20).padding(.top,14).accessibilityElement(children:.combine)
                .help(ClockBreakWait.every(eyeFirst ? every.stand:every.eye))
        }.frame(maxHeight:.infinity,alignment:.top)
            .help(ClockBreakWait.every(eyeFirst ? every.eye:every.stand))
    }
}

/// A break that is due takes the place of the times. One answer leads, the other waits beside it.
struct BreakPrompt<Controls:View>:View {
    private typealias C=ClockInk
    let title:String
    let take:()->Void
    let postpone:()->Void
    @ViewBuilder let controls:()->Controls
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack {
                Spacer(minLength:0)
                controls()
            }.frame(height:32)
            Text(title).clockType(24,C.mint,.bold,minimum:0.8).frame(height:34)
            Spacer(minLength:0)
            HStack(spacing:8) {
                Button(action:take) {
                    Label(orbitText("Molayı aldım","Break taken"),systemImage:"checkmark").clockType(14,C.black)
                        .frame(maxWidth:.infinity).frame(height:34).background(C.mint,in:Capsule()).contentShape(Capsule())
                }.help(orbitText("Sıradaki süre şimdi başlar","The next interval starts now"))
                Button(action:postpone) {
                    Text(orbitText("5 dk sonra","In 5 min")).clockType(14)
                        .frame(maxWidth:.infinity).frame(height:34).background(C.plate,in:Capsule()).contentShape(Capsule())
                }.help(orbitText("Aynı uyarı beş dakika sonra yeniden gelir","The same reminder comes again in five minutes"))
            }.padding(.bottom,10)
        }
    }
}
