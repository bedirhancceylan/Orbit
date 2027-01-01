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
                },focus:$spot) {breakControls}
            } else {
                BreakFace(eye:ClockBreakWait(elapsed:elapsed,period:eyes,from:from.eye,back:snooze.eye),
                          stand:ClockBreakWait(elapsed:elapsed,period:stand,from:from.stand,back:snooze.stand),
                          every:(eyes/60,stand/60),elapsed:elapsed,running:run.running) {breakControls}
            }
        }
        // Both answers close the reminder. The start button stands on either face.
        .keyboardPass($spot,when:reminder) {$0 == .answer && reminder==nil ? .start:nil}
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
                    weekBars(now,minimum:60)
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

    func water(_ now:Date)->some View {
        let key=ClockMath.dayKey(now)
        let state=ClockWater(count:logged(now,now),goal:tile.options["goal"])
        let count=state.count,fraction=state.level
        let add=orbitText("Bir bardak ekle","Add a glass")
        return HStack(spacing:16) {
            Button {
                guard live else{return}
                ClockWater.change(&tile.options,key,by:1)
            } label:{
                ZStack {
                    WaterLevel(fraction:fraction)
                        .animation(moving ? .easeInOut(duration:0.2):nil,value:fraction)
                    Image(systemName:state.completed ? "checkmark":"plus")
                        .font(.system(size:19,weight:.semibold)).foregroundStyle(C.white)
                        .frame(width:35,height:35).background(C.black.opacity(0.86),in:Circle())
                }.frame(width:88,height:119).contentShape(Rectangle())
            }.help(add).accessibilityLabel(add).accessibilityValue(state.label)
            VStack(alignment:.leading,spacing:8) {
                HStack(spacing:7) {
                    Text(state.label).clockType(29,C.white,.semibold,minimum:0.44)
                    Spacer(minLength:2)
                    button("minus",orbitText("Bir bardak çıkar","Remove a glass")) {
                        guard live else{return}
                        ClockWater.change(&tile.options,key,by:-1)
                    }.keyboardRest(count==0)
                    button("slider.horizontal.3",orbitText("Hedef belirle","Set goal")) {showOptions.toggle()}
                        .popover(isPresented:$showOptions) {
                            ClockWaterGoal(tile:tile,initial:state.goal ?? 8)
                        }
                }
                Text(orbitText("Bardak · Son 7 gün","Glasses · Last 7 days")).clockType(13,C.gray,.medium)
                weekBars(now,minimum:state.goal ?? 1)
            }
        }.padding(.horizontal,2)
    }

    private func weekBars(_ now:Date,minimum:Int)->some View {
        let days=ClockMath.week(now)
        let values=days.map{logged($0,now)}
        let limit=max(minimum,values.max() ?? 0)
        return HStack(alignment:.bottom,spacing:6) {
            ForEach(days.indices,id:\.self) {index in
                let date=days[index]
                let unit=tile.kind == .water ? orbitText(" bardak",values[index]==1 ? " glass":" glasses"):orbitText(" sn"," s")
                let label=dateLabel(date)+" · \(values[index])"+unit
                VStack(spacing:5) {
                    ZStack(alignment:.bottom) {
                        RoundedRectangle(cornerRadius:4).fill(C.plate)
                        if values[index]==0 {
                            RoundedRectangle(cornerRadius:4).strokeBorder(C.gray.opacity(0.82),lineWidth:1)
                        } else {
                            RoundedRectangle(cornerRadius:4).fill(index==6 ? C.ice:C.ice.opacity(0.65))
                                .frame(height:31*CGFloat(values[index])/CGFloat(limit))
                        }
                    }.frame(height:31)
                    Text(date.formatted(.dateTime.weekday(.narrow).locale(locale))).clockType(12,index==6 ? C.ice:C.gray)
                }.accessibilityElement().accessibilityLabel(label).help(label)
            }
        }.frame(height:50,alignment:.bottom)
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

private struct WaterLevel:View,Animatable {
    var fraction:Double
    var animatableData:Double {get{fraction} set{fraction=newValue}}
    var body:some View {
        Canvas {ctx,size in
            let w=size.width,h=size.height
            let bounds=CGRect(origin:.zero,size:size).insetBy(dx:1,dy:1)
            let glass=Path(roundedRect:bounds,cornerRadius:20,style:.continuous)
            ctx.fill(glass,with:.color(ClockInk.plate))
            ctx.clip(to:glass)
            if fraction>0 {
                let height=(1-fraction)*h
                let amplitude=min(9,min(fraction,1-fraction)*h)
                let start=CGPoint(x:0,y:height)
                for i in 0...1 {
                    var wave=Path()
                    wave.move(to:start)
                    let delta=i==0 ? -amplitude:amplitude
                    wave.addCurve(to:CGPoint(x:w,y:height),
                                  control1:CGPoint(x:w/3,y:height+delta),
                                  control2:CGPoint(x:w*2/3,y:height-delta))
                    wave.addLine(to:CGPoint(x:w,y:h))
                    wave.addLine(to:CGPoint(x:0,y:h))
                    wave.closeSubpath()
                    let gradient=Gradient(colors:[ClockInk.ice.opacity(i==0 ? 0.5:1),ClockInk.violet])
                    ctx.fill(wave,with:.linearGradient(gradient,startPoint:start,endPoint:CGPoint(x:0,y:h)))
                }
            }
            ctx.stroke(glass,with:.color(ClockInk.gray.opacity(0.48)),lineWidth:2.5)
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
    /// Missing in a picture of the card.
    var focus:FocusState<ClockSpot?>.Binding?
    @ViewBuilder let controls:()->Controls
    @ViewBuilder private func answer(_ button:some View)->some View {
        if let focus {button.focused(focus,equals:.answer)} else {button}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack {
                Spacer(minLength:0)
                controls()
            }.frame(height:32)
            Text(title).clockType(24,C.mint,.bold,minimum:0.8).frame(height:34)
            Spacer(minLength:0)
            HStack(spacing:8) {
                answer(Button(action:take) {
                    Label(orbitText("Molayı aldım","Break taken"),systemImage:"checkmark").clockType(14,C.black)
                        .frame(maxWidth:.infinity).frame(height:34).background(C.mint,in:Capsule()).contentShape(Capsule())
                }).help(orbitText("Sıradaki süre şimdi başlar","The next interval starts now"))
                answer(Button(action:postpone) {
                    Text(orbitText("5 dk sonra","In 5 min")).clockType(14)
                        .frame(maxWidth:.infinity).frame(height:34).background(C.plate,in:Capsule()).contentShape(Capsule())
                }).help(orbitText("Aynı uyarı beş dakika sonra yeniden gelir","The same reminder comes again in five minutes"))
            }.padding(.bottom,10)
        }
    }
}
