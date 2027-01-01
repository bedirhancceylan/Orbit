import SwiftUI
import AppKit
import Engine
import UniformTypeIdentifiers

// Read the next step from the same second-precision durations as the clock.
// Only the last focus of the configured plan leads to a long break.
struct ClockPhaseHint {
    let name:String
    let seconds:Int
    let round:Int

    init(_ phase:ClockCycle,focus:Int,rest:Int,long:Int) {
        round=phase.round+1
        if !phase.focus {
            name=orbitText("Odak","Focus")
            seconds=focus
        } else if phase.round+1==phase.rounds {
            name=orbitText("Uzun mola","Long break")
            seconds=long
        } else {
            name=orbitText("Mola","Break")
            seconds=rest
        }
    }

    var duration:String {
        seconds%60==0 ? OrbitFormat.current.minutes(seconds/60):ClockMath.mmss(Double(seconds))
    }
}

struct ClockLaps {
    let totals:[TimeInterval]
    let splits:[TimeInterval]
    /// Nobody runs a lap in less. It is the second click of a double click.
    static let shortest:TimeInterval=0.3
    init(_ raw:String) {
        var clean=[TimeInterval](),intervals=[TimeInterval](),last=0.0,mark=0
        for part in raw.split(separator:",") {
            guard let value=Double(part),value.isFinite,(last...1e12).contains(value) else{continue}
            // The card shows whole hundredths. The splits lie between the shown
            // totals, so the rows add up and the export says the same.
            let next=ClockMath.hundredths(value)
            clean.append(Double(next)/100)
            intervals.append(Double(next-mark)/100)
            last=value
            mark=next
        }
        totals=clean
        splits=intervals
    }
    /// The list with one more lap, or nil if the button was only bounced.
    static func adding(_ total:TimeInterval,to raw:String)->String? {
        let last=raw.split(separator:",").compactMap{Double($0)}.last ?? 0
        guard total.isFinite,total-last>=shortest else{return nil}
        return raw+(raw.isEmpty ? "":",")+String(total)
    }
    var csv:String {
        var result=orbitText("Tur,Süre (sn),Toplam (sn)","Lap,Split (s),Total (s)")+"\n"
        for i in totals.indices {
            result += String(format:"%d,%.2f,%.2f\n",i+1,splits[i],totals[i])
        }
        return result
    }
}

extension ClockTile {
    var run:ClockRun {ClockRun(tile.options)}

    func toggleRun() {
        guard live else{return}
        if tile.toggleClockRun() {notice=nil}
    }

    func resetRun() {
        guard live else{return}
        lastStep=nil
        reminder=nil
        guard let past=tile.resetClockRun(),tile.kind == .stopwatch else{return}
        notice = .undo(orbitText("Kronometre sıfırlandı","Stopwatch reset")) {tile.restoreClockRun(past)}
    }

    func controls(_ accent:Color=C.mint,size:CGFloat=36)->some View {
        HStack(spacing:9) {
            startButton(accent,size:size)
            button("arrow.counterclockwise",orbitText("Sıfırla","Reset"),size:size,resetRun)
        }
    }
    func startButton(_ accent:Color,size:CGFloat=WidgetSize.buttonHeight)->some View {
        button(run.running ? "pause.fill":"play.fill",
               run.running ? orbitText("Duraklat","Pause"):run.offset>0 ? orbitText("Sürdür","Resume"):orbitText("Başlat","Start"),
               color:C.black,fill:accent,size:size,toggleRun).focused($spot,equals:.start)
    }

    private func exportLaps(_ laps:ClockLaps) {
        guard live,!laps.totals.isEmpty else{return}
        let panel=NSSavePanel()
        panel.nameFieldStringValue=orbitText("Turlar.csv","Laps.csv")
        panel.allowedContentTypes=[.commaSeparatedText]
        guard panel.runInFront() == .OK,let url=panel.url else{return}
        do {try laps.csv.write(to:url,atomically:true,encoding:.utf8)}
        catch {exportError=orbitText("Turlar kaydedilemedi. Başka bir klasör seç.","Couldn’t save laps. Choose another folder.")}
    }

    private func durationText(_ elapsed:TimeInterval)->String {
        let text=ClockMath.stopwatch(elapsed)
        return text.replacingOccurrences(of:".",with:OrbitFormat.current.numberLocale.decimalSeparator ?? ".")
    }

    /// Nothing to take back means no button for it.
    static func canReset(_ run:ClockRun,_ laps:ClockLaps)->Bool {run.running || run.offset>0 || !laps.totals.isEmpty}
    /// What a key did is there at once. Only a click lets things travel.
    private var glide:Animation? {
        let event=NSApp?.currentEvent?.type
        return moving && event != .keyDown && event != .keyUp ? CardLook.travel(reduced:false):nil
    }
    private func addLap() {
        guard live,run.running else{return}
        guard let next=ClockLaps.adding(run.elapsed(.now),to:tile.options["laps"] ?? "") else{return}
        tile.options["laps"]=next
    }

    /// The time and the buttons keep their places. The first lap only takes the place of the ruler at the bottom.
    func stopwatch()->some View {
        let laps=ClockLaps(tile.options["laps"] ?? ""),empty=laps.totals.isEmpty,resets=Self.canReset(run,laps)
        return Arriving(ready:true) {arrival in
            VStack(alignment:.leading,spacing:0) {
                stopwatchHeader(laps)
                running {elapsed in
                    StopwatchFigure(run:arrival,elapsed:elapsed,still:!moving) {durationText($0)}
                }.padding(.top,-4)
                StopwatchControls(run:run,resets:resets,spot:$spot,glide:glide,toggle:toggleRun,lap:addLap,reset:resetRun).padding(.top,16)
                ZStack(alignment:.bottom) {
                    if empty {
                        stopwatchRuler(arrival).transition(.opacity)
                    } else {
                        lapHistory(laps,arrival).transition(.opacity)
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottom)
                    .animation(CardLook.motion(.change,reduced:!moving),value:empty)
            }
        }
        // The content room already keeps 16 points, and a line of text begins three points below its box.
        .padding(.horizontal,4).padding(.top,1)
        .keyboardPass($spot,when:[resets,notice==nil]) {$0.stopwatch(canReset:resets,notice)}
        .alert(orbitText("CSV kaydedilemedi","Couldn’t save CSV"),
               isPresented:Binding(get:{exportError != nil},set:{if !$0 {exportError=nil}})) {
            Button(orbitText("Tamam","OK")) {exportError=nil}
        } message:{Text(exportError ?? "")}
    }

    private func stopwatchHeader(_ laps:ClockLaps)->some View {
        ZStack(alignment:.top) {
            if let notice {
                WorkNoticeLine(notice:notice) {self.notice=nil}.id(notice.id).focused($spot,equals:.undo)
                    .frame(height:32).padding(.top,3).transition(.opacity)
            } else {
                HStack(alignment:.top,spacing:8) {
                    Text(orbitText("Kronometre","Stopwatch")).cardText(.label,C.gray)
                    Spacer(minLength:0)
                    if !laps.totals.isEmpty {
                        CounterButton(icon:"square.and.arrow.up",hint:orbitText("Turları CSV olarak kaydet","Save laps as CSV"),height:28) {exportLaps(laps)}
                            .padding(.top,3).transition(.opacity)
                    }
                }.transition(.opacity)
            }
        }.frame(height:35,alignment:.top)
            .animation(CardLook.motion(.change,reduced:!moving),value:notice?.id)
            .animation(CardLook.motion(.change,reduced:!moving),value:laps.totals.isEmpty)
    }

    /// Redrawn for the hundredths only while it runs and can be seen.
    private func running<Face:View>(@ViewBuilder _ face:@escaping (TimeInterval)->Face)->some View {
        TimelineView(.animation(minimumInterval:reduceMotion ? 1:Cadence.interval(Cadence.drift),paused:!visible || !run.running || tile.isPreview)) {frame in
            face(run.elapsed(instant ?? frame.date))
        }
    }

    /// One minute with the mark of now on it.
    private func stopwatchRuler(_ arrival:Double)->some View {
        VStack(spacing:8) {
            running {elapsed in
                let seconds=elapsed.truncatingRemainder(dividingBy:60)
                StopwatchTicks(run:arrival,reached:elapsed>0 ? Int(seconds):-1).equatable().overlay {stopwatchHand(seconds)}
            }.frame(height:64)
            ZStack {
                ForEach([0,15,30,45,60],id:\.self) {mark in
                    Text(String(mark)).cardText(.note,C.gray).position(x:Self.place(mark),y:7.5)
                }
            }.frame(width:280,height:15).accessibilityHidden(true)
        }
    }
    /// The middle of a number under its mark. The last one ends with the ruler.
    private static func place(_ mark:Int)->CGFloat {
        mark==60 ? 272.5:4+272*CGFloat(mark)/60
    }
    /// A thin line with a dot says now, like in every chart. The marks leave room for half a dot at both ends.
    private func stopwatchHand(_ seconds:Double)->some View {
        Canvas {ctx,size in
            let x=4+(size.width-8)*seconds/60
            ctx.fill(Path(CGRect(x:x-0.5,y:4,width:1,height:size.height-4)),with:.color(C.white.opacity(0.6)))
            ctx.fill(Path(ellipseIn:CGRect(x:x-4,y:0,width:8,height:8)),with:.color(C.mint))
        }.accessibilityHidden(true)
    }

    private func lapHistory(_ laps:ClockLaps,_ arrival:Double)->some View {
        let best=laps.splits.min(),worst=laps.splits.max(),count=laps.totals.count
        return VStack(spacing:8) {
            HStack(spacing:0) {
                Text(orbitText("Tur","Lap"))
                Spacer(minLength:8)
                Text(orbitText("Süre","Split"))
                Text(orbitText("Toplam","Total")).frame(width:98,alignment:.trailing)
            }.cardText(.note,C.gray)
            ScrollView {
                LazyVStack(spacing:8) {
                    ForEach(laps.totals.indices.reversed(),id:\.self) {i in
                        let fastest=best != worst && laps.splits[i]==best
                        let slowest=best != worst && laps.splits[i]==worst
                        LapRow(number:i+1,split:durationText(laps.splits[i]),total:durationText(laps.totals[i]),fastest:fastest,slowest:slowest)
                            .modifier(WaveIn(run:arrival,index:count-1-i,count:min(count,4)))
                            // A new lap comes from above and pushes the others down.
                            .transition(.asymmetric(insertion:.offset(y:-20).combined(with:.opacity),removal:.opacity))
                    }
                }.scrollTargetLayout().animation(glide,value:count)
            }.scrollIndicators(.never).frame(height:104).scrollTargetBehavior(.viewAligned)
        }
    }

    private func cycle(_ date:Date)->ClockCycle {
        tile.pomodoroCycle(elapsed:run.elapsed(date))
    }
    private func nextPhase() {
        guard live else{return}
        if tile.advancePomodoro() {lastStep=nil}
    }

    func pomodoro(_ now:Date)->some View {
        let current=cycle(now)
        let hint=ClockPhaseHint(current,focus:tile.phaseSeconds("focus",25),
                                rest:tile.phaseSeconds("rest",5),long:tile.phaseSeconds("long",15))
        return Arriving(ready:true) {arrival in
            HStack(spacing:16) {
                PhaseDial(run:arrival,cycle:current,round:hint.round,running:run.running,moving:moving).frame(width:128,height:128)
                VStack(alignment:.leading,spacing:0) {
                    phaseTitle(current)
                    PhaseRounds(cycle:current,moving:moving).padding(.top,12)
                    nextLine(hint).padding(.top,10)
                    Spacer(minLength:0)
                    phaseButtons()
                }
            }
        }.padding(4)
    }
    /// What goes on now, and the way to its durations.
    private func phaseTitle(_ current:ClockCycle)->some View {
        let label=current.focus ? orbitText("Odak","Focus")
            :current.round+1<current.rounds ? orbitText("Mola","Break"):orbitText("Uzun mola","Long break")
        return HStack(spacing:4) {
            Text(label).cardText(.title,C.white).contentTransition(.opacity)
                .animation(CardLook.motion(.change,reduced:!moving),value:current.step)
            Spacer(minLength:0)
            CounterButton(icon:"slider.horizontal.3",hint:orbitText("Süreler","Durations"),height:28) {showOptions.toggle()}
                .popover(isPresented:$showOptions) {
                    TimeSettingsPanel {PhaseEditor(tile:tile)}
                }
        }
    }
    private func nextLine(_ hint:ClockPhaseHint)->some View {
        HStack(spacing:4) {
            Image(systemName:"arrow.right").font(.system(size:11,weight:.medium)).foregroundStyle(C.gray).accessibilityHidden(true)
            Text(hint.name).cardText(.label,C.gray)
            Spacer(minLength:4)
            Text(hint.duration).cardText(.label,C.white)
        }.frame(height:16).accessibilityElement(children:.combine)
            .accessibilityLabel(orbitText("Sonraki aşama","Next phase")+" · "+hint.name+" · "+hint.duration)
    }
    private func phaseButtons()->some View {
        let title=run.running ? orbitText("Duraklat","Pause"):run.offset>0 ? orbitText("Sürdür","Resume"):orbitText("Başlat","Start")
        return HStack(spacing:8) {
            CounterButton(icon:"play.fill",title:"",hint:title,main:true,playing:run.running,action:toggleRun)
                .focused($spot,equals:.start)
            CounterButton(icon:"arrow.counterclockwise",hint:orbitText("Sıfırla","Reset"),action:resetRun)
            CounterButton(icon:"forward.end.fill",hint:orbitText("Sonraki aşama","Next phase"),action:nextPhase)
        }.animation(glide,value:run.running)
    }

    var soundToggle:some View {
        Toggle(orbitText("Geçiş sesi","Transition sound"),isOn:Binding(get:{int("sound",1)==1},
               set:{tile.options["sound"]=$0 ? "1":"0"}))
    }

    @ViewBuilder func countdown(_ now:Date)->some View {
        if let target=ClockDeadline.target(tile.options,now:now,preview:tile.isPreview) {
            let state=ClockDeadline(now:now,target:target)
            Arriving(ready:true) {arrival in
                VStack(alignment:.leading,spacing:0) {
                    countdownHeader(target)
                    ZStack(alignment:.leading) {
                        if state.finished {
                            CountdownEnd(still:!moving).transition(.opacity)
                        } else {
                            CountdownParts(run:arrival,state:state,still:!moving).transition(.opacity)
                        }
                    }.frame(height:64,alignment:.topLeading).animation(CardLook.motion(.change,reduced:!moving),value:state.finished)
                    Spacer(minLength:0)
                    countdownFooter(target,now:now,finished:state.finished)
                }
            }
            // The content room already keeps 16 points, and lines of text stand away from their boxes.
            .padding(.horizontal,4).padding(.top,4)
        } else {
            VStack(alignment:.leading,spacing:0) {
                Text(orbitText("Tarihe geri sayım","Event countdown")).cardText(.label,C.gray)
                Spacer(minLength:0)
                CounterButton(icon:"calendar",title:orbitText("Tarih seç","Choose date"),hint:orbitText("Tarih seç","Choose date"),main:true) {showOptions.toggle()}
                    .popover(isPresented:$showOptions) {ClockDateEditor(tile:tile,date:now)}
            }.padding(.horizontal,4).padding(.top,1).padding(.bottom,4)
        }
    }
    /// What is counted down to, and the way to another date.
    private func countdownHeader(_ target:Date)->some View {
        let title=(tile.options["title"] ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
        let fallback=tile.isPreview ? orbitText("Yeni yıl","New Year"):orbitText("Geri sayım","Countdown")
        return HStack(alignment:.top,spacing:8) {
            Text(title.isEmpty ? fallback:title).cardText(.title,C.white).help(title).padding(.top,-3)
            Spacer(minLength:0)
            CounterButton(icon:"pencil",hint:orbitText("Tarihi düzenle","Edit date"),height:28) {showOptions.toggle()}
                .popover(isPresented:$showOptions) {ClockDateEditor(tile:tile,date:target)}
        }.frame(height:28)
    }
    /// The date, and how much of the wait is over.
    private func countdownFooter(_ target:Date,now:Date,finished:Bool)->some View {
        HStack(spacing:16) {
            Text(OrbitFormat.current.date(target,template:"d MMMM y")+" · "+time(target)).cardText(.note,C.gray)
            Spacer(minLength:0)
            if !finished,let stamp=ClockMath.timestamp(tile.options["since"]),target.timeIntervalSince1970>stamp {
                let progress=(now.timeIntervalSince1970-stamp)/(target.timeIntervalSince1970-stamp)
                ZStack {
                    Rectangle().fill(C.track)
                    Rectangle().fill(C.mint).scaleEffect(x:CGFloat(min(1,max(0,progress))),anchor:.leading)
                }.frame(width:80,height:4).clipShape(RoundedRectangle(cornerRadius:2,style:.continuous)).accessibilityHidden(true)
            }
        }.frame(height:15)
    }

    func progress(_ now:Date)->some View {
        let units:[Calendar.Component]=[.year,.month,.weekOfYear,.day]
        let labels=OrbitLanguage.english ? ["Year","Month","Week","Day"]:["Yıl","Ay","Hafta","Gün"]
        let colors=[C.violet,C.ice,C.mint,C.gold]
        return VStack(spacing:3) {
            ForEach(units.indices,id:\.self) {i in
                ClockPeriodRow(label:labels[i],color:colors[i],now:now,
                               interval:civilCalendar.dateInterval(of:units[i],for:now),twelveHour:twelveHour)
            }
        }.padding(.horizontal,2)
    }

    func day(_ now:Date)->some View {
        ClockDayFace(tile:tile,reading:ClockDayReading(date:now,zone:ClockTowns.day(tile.options),twelveHour:tile.options["12h"]))
    }
}

/// Days, hours, minutes and seconds on one line. The largest part that is left leads, its neighbours are quiet.
private struct CountdownParts:View,Animatable {
    /// Where the arrival of the card stands. The parts come one after the other and count up.
    var run:Double
    let state:ClockDeadline
    let still:Bool
    var animatableData:Double {get{run} set{run=newValue}}
    var body:some View {
        let count=4-state.leading,last=state.leading==3 ? SecondBeat.count(Double(state.values[3])):0
        // A wait of years has more digits. All parts still stand on one line.
        HStack(alignment:.top,spacing:state.values[0]>999 ? 10:16) {
            ForEach(state.leading..<4,id:\.self) {i in
                let main=i==state.leading,share=CardArrival.share(run,i-state.leading,of:count)
                VStack(alignment:.leading,spacing:4) {
                    number(Int((Double(state.values[i])*share).rounded()),main,large:main && state.values[i]<=9999)
                        .modifier(SecondBeat(count:last)).animation(last>0 ? CardLook.motion(.arrive,reduced:still):nil,value:last)
                    Text(state.name(i)).cardText(.note,ClockInk.gray)
                }.opacity(share)
            }
        }
    }
    /// All numbers stand on the same line, whatever their size is.
    private func number(_ value:Int,_ main:Bool,large:Bool)->some View {
        let text=main ? String(value):String(format:"%02d",value),role=large ? CardLook.Role.hero:CardLook.Role.figure
        return RollingDigits(text:text,height:large ? 44:28,still:still || run<1)
            .font(role.font).tracking(role.tracking).monospacedDigit().lineLimit(1).fixedSize()
            .foregroundStyle(main ? ClockInk.white:ClockInk.gray).frame(height:44,alignment:.bottom).offset(y:large ? 0:-3)
    }
}

/// The moment that was counted down to. The check draws itself once.
private struct CountdownEnd:View {
    let still:Bool
    @State private var check=0.0
    var body:some View {
        HStack(spacing:12) {
            CheckMark().trim(from:0,to:still ? 1:check).stroke(ClockInk.mint,style:.init(lineWidth:3,lineCap:.round,lineJoin:.round))
                .frame(width:22,height:17).accessibilityHidden(true)
            Text(orbitText("Süre doldu","Time’s up")).font(CardLook.Role.figure.font).tracking(CardLook.Role.figure.tracking)
                .lineLimit(1).foregroundStyle(ClockInk.white)
        }.frame(height:44).onAppear {withAnimation(CardLook.motion(.arrive,reduced:false)?.delay(0.1)) {check=1}}
    }
}

struct ClockDeadline {
    let values:[Int]
    let leading:Int
    var finished:Bool {values.allSatisfy{$0==0}}
    static func target(_ options:[String:String],now:Date,preview:Bool)->Date? {
        if let stamp=ClockMath.timestamp(options["target"]) {return Date(timeIntervalSince1970:stamp)}
        return preview ? Calendar(identifier:.gregorian).dateInterval(of:.year,for:now)?.end:nil
    }
    init(now:Date,target:Date) {
        let diff=max(0,Int(ceil(target.timeIntervalSince(now))))
        values=[diff/86400,(diff/3600)%24,(diff/60)%60,diff%60]
        leading=values.firstIndex(where:{$0>0}) ?? 3
    }
    func name(_ index:Int)->String {
        let en=values[index]==1 ? ["Day","Hour","Minute","Second"]:["Days","Hours","Minutes","Seconds"]
        return orbitText(["Gün","Saat","Dakika","Saniye"][index],en[index])
    }
}

private struct ClockDateEditor:View {
    @ObservedObject var tile:Tile
    @State private var target:Date
    @State private var title:String
    @Environment(\.dismiss) private var dismiss
    init(tile:Tile,date:Date) {
        self.tile=tile
        _target=State(initialValue:date)
        _title=State(initialValue:tile.options["title"] ?? "")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            Text(orbitText("Tarih seç","Choose date")).font(.headline)
            TextField(orbitText("Başlık","Title"),text:$title).textFieldStyle(.roundedBorder)
            DatePicker(orbitText("Hedef","Deadline"),selection:$target,displayedComponents:[.date,.hourAndMinute])
            HStack {
                Spacer()
                Button(orbitText("Vazgeç","Cancel")) {dismiss()}.keyboardShortcut(.cancelAction)
                Button(orbitText("Tamam","Done")) {
                    guard !tile.isPreview else{return}
                    var options=tile.options
                    options["title"]=title.isEmpty ? nil:title
                    if ClockMath.timestamp(options["target"]) != target.timeIntervalSince1970 {
                        let wholeMinute=floor(target.timeIntervalSince1970/60)*60
                        options["target"]=String(wholeMinute)
                        options["since"]=String(Date.now.timeIntervalSince1970)
                    }
                    tile.options=options
                    dismiss()
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }.clockPanel(width:324)
    }
}

private struct ClockPeriodRow:View {
    let label:String
    let color:Color
    let now:Date
    let interval:DateInterval?
    let twelveHour:Bool
    @State private var open=false
    private var usable:DateInterval? {
        guard let interval,interval.duration>0 else{return nil}
        return interval
    }
    var body:some View {
        Button {open=true} label:{
            HStack(spacing:9) {
                Text(label).clockType(15,ClockInk.gray,.medium).frame(width:51,alignment:.leading)
                if let span=usable {
                    let progress=now.timeIntervalSince(span.start)/span.duration
                    ClockRail(fraction:progress,tint:color,count:36).frame(height:14)
                    Text(ClockInk.percent(progress)).clockType(17,color).frame(width:63,alignment:.trailing)
                } else {
                    Spacer()
                    Text("—").clockType(17,ClockInk.gray)
                }
            }.frame(height:30).contentShape(Rectangle())
        }.disabled(usable==nil)
        .popover(isPresented:$open) {
            if let span=usable {
                let minutes=max(0,Int(ceil(span.end.timeIntervalSince(now)/60)))
                VStack(alignment:.leading,spacing:12) {
                    Text(label).font(.headline)
                    LabeledContent(orbitText("Başlangıç","Start"),value:date(span.start))
                    LabeledContent(orbitText("Bitiş","End"),value:date(span.end))
                    Divider()
                    LabeledContent(orbitText("Kalan","Remaining"),value:ClockInk.duration(minutes))
                }.monospacedDigit().clockPanel(width:310)
            }
        }
    }
    private func date(_ instant:Date)->String {
        OrbitFormat.current.date(instant,template:"d MMM y")+" · "+OrbitFormat.current.time(instant,twelveHour:twelveHour)
    }
}

/// The rounds of a plan. The current one has the lighter ground, and only its passed focus time fills it.
private struct PhaseRounds:View {
    let cycle:ClockCycle
    let moving:Bool
    var body:some View {
        HStack(spacing:4) {
            ForEach(0..<cycle.rounds,id:\.self) {i in
                ZStack {
                    Rectangle().fill(i==cycle.round ? ClockInk.gray.opacity(0.45):ClockInk.track)
                    Rectangle().fill(ClockInk.mint).scaleEffect(x:CGFloat(cycle.done(i)),anchor:.leading)
                }.clipShape(RoundedRectangle(cornerRadius:3,style:.continuous)).frame(height:6)
            }
        }
        // It travels when a phase ends or is skipped. In between the end of the bar moves less than a point in a second.
        .animation(CardLook.travel(reduced:!moving),value:cycle.step).accessibilityHidden(true)
    }
}

/// The ring of a phase with its time. The last ten seconds beat once each. A focus that came to its end closes the ring
/// once and draws a check, before the break begins to run down.
struct PhaseDial:View {
    /// Where the arrival of the card stands.
    let run:Double
    let cycle:ClockCycle
    let round:Int
    let running:Bool
    let moving:Bool
    @State private var done=false

    struct Moment:Equatable {
        let step:Int
        let left:Double
        /// The next phase was not skipped to: nothing was left of this one. Focus phases have the even numbers.
        nonisolated static func completed(_ old:Moment,_ new:Moment)->Bool {
            old.step.isMultiple(of:2) && new.step==old.step+1 && old.left<=1.5
        }
    }

    var body:some View {
        let left=ceil(cycle.remaining),text=ClockMath.mmss(left),beat=running ? SecondBeat.count(left):0
        ZStack {
            PhaseRing(fraction:cycle.remaining/cycle.length,run:run,accent:cycle.focus ? ClockInk.mint:ClockInk.gray)
                .animation(CardLook.travel(reduced:!moving),value:cycle.step)
            VStack(spacing:4) {
                CardNumber(run:run,value:left,role:.figure,color:ClockInk.white,quiet:ClockInk.gray) {ClockMath.mmss($0)}
                    // A phase of a hundred minutes or more has more digits than the ring has room.
                    .scaleEffect(text.count>5 ? 0.82:1)
                    .modifier(SecondBeat(count:beat)).animation(beat>0 ? CardLook.motion(.arrive,reduced:!moving):nil,value:beat)
                Text(orbitText("Tur","Round")+" \(round) / \(cycle.rounds)").cardText(.note,ClockInk.gray)
            }.opacity(done ? 0:1)
            if done {RoundDone().transition(.opacity)}
        }
        .onChange(of:Moment(step:cycle.step,left:cycle.remaining)) {old,new in
            guard moving,running,Moment.completed(old,new) else{return}
            withAnimation(CardLook.motion(.press,reduced:false)) {done=true}
        }
        .task(id:done) {
            guard done else{return}
            try? await Task.sleep(for:.seconds(1.6))
            withAnimation(CardLook.motion(.change,reduced:false)) {done=false}
        }
    }
}

/// A ring that closes and a check that draws itself, once for something that is finished.
struct RoundDone:View {
    @State private var ring=0.0
    @State private var check=0.0
    var body:some View {
        ZStack {
            Circle().trim(from:0,to:ring).stroke(ClockInk.mint,style:.init(lineWidth:3,lineCap:.round))
                .rotationEffect(.degrees(-90)).padding(20)
            CheckMark().trim(from:0,to:check).stroke(ClockInk.mint,style:.init(lineWidth:4,lineCap:.round,lineJoin:.round))
                .frame(width:32,height:25)
        }
        .onAppear {
            withAnimation(.timingCurve(0.77,0,0.175,1,duration:0.45)) {ring=1}
            withAnimation(CardLook.motion(.arrive,reduced:false)?.delay(0.3)) {check=1}
        }.accessibilityHidden(true)
    }
}

/// One small beat for a new second. After a pause, or when the card can be seen again, `count` comes from zero or jumps
/// over several seconds. Only its last step is a beat then, so the digits never tremble.
struct SecondBeat:ViewModifier,Animatable {
    var count:Double
    /// Where `count` is on its way to.
    let goal:Double
    init(count:Double) {
        self.count=count
        goal=count
    }
    var animatableData:Double {get{count} set{count=newValue}}
    /// The last ten seconds count one each, all others nothing.
    nonisolated static func count(_ left:Double)->Double {(1...10).contains(left) ? 11-left:0}
    nonisolated static func size(_ count:Double,to goal:Double)->Double {
        let step=min(1,max(0,count-goal+1))
        return 1+0.06*sin(.pi*step)
    }
    func body(content:Content)->some View {content.scaleEffect(Self.size(count,to:goal))}
}

private struct PhaseRing:View,Animatable {
    var fraction:Double
    /// Where the arrival of the card stands. The marks grow one after the other.
    var run:Double
    let accent:Color
    var animatableData:AnimatablePair<Double,Double> {
        get{.init(fraction,run)}
        set{(fraction,run)=(newValue.first,newValue.second)}
    }
    var body:some View {
        Canvas {ctx,size in
            let center=CGPoint(x:size.width/2,y:size.height/2)
            let radius=min(size.width,size.height)/2-1.25
            for i in 0..<60 {
                let share=CardArrival.share(run,i,of:60)
                guard share>0 else{continue}
                let angle=Double(i)*Double.pi/30,length:CGFloat=(i%5==0 ? 11:7)*share
                func point(_ r:CGFloat)->CGPoint {
                    CGPoint(x:center.x+r*sin(angle),y:center.y-r*cos(angle))
                }
                var path=Path()
                path.move(to:point(radius-length))
                path.addLine(to:point(radius))
                let style=StrokeStyle(lineWidth:2.5,lineCap:.round),coverage=min(1,max(0,fraction*60-Double(i)))
                ctx.stroke(path,with:.color(ClockInk.track),style:style)
                if coverage>0 {ctx.stroke(path,with:.color(accent.opacity(coverage)),style:style)}
            }
        }.accessibilityHidden(true)
    }
}

struct ClockArc:View {
    let fraction:Double
    let solar:Bool
    /// The Sun stands on the arc only while it is up.
    var marked=true
    var body:some View {
        Canvas {ctx,size in
            let amount=min(1,max(0,fraction))
            let inset:CGFloat=solar ? 15:8
            let w=max(0,size.width-inset*2),h=max(0,size.height-inset*2)
            let base=size.height-inset
            func point(_ p:Double)->CGPoint {
                CGPoint(x:inset+w*p,y:base-h*sin(p*Double.pi))
            }
            func path(_ progress:Double)->Path {
                var p=Path()
                p.move(to:point(0))
                for n in 1...180 {p.addLine(to:point(Double(n)/180*progress))}
                return p
            }
            let colors=solar ? [ClockInk.gold,ClockInk.ember]:[ClockInk.ice,ClockInk.violet]
            let gradient=Gradient(colors:colors)
            if solar {
                var shade=path(1)
                shade.closeSubpath()
                let light=Gradient(colors:[ClockInk.gold.opacity(0.17),ClockInk.gold.opacity(0)])
                ctx.fill(shade,with:.linearGradient(light,startPoint:point(0.5),endPoint:CGPoint(x:size.width/2,y:base)))
            }
            let stroke=StrokeStyle(lineWidth:solar ? 3.5:4.5,lineCap:.round)
            ctx.stroke(path(1),with:.color(ClockInk.track),style:stroke)
            if amount>0 {
                ctx.stroke(path(amount),with:.linearGradient(gradient,startPoint:point(0),endPoint:point(1)),style:stroke)
            }
            guard marked else {return}
            let cursor=point(amount)
            let r:CGFloat=solar ? 7.5:5.5
            let disc=Path(ellipseIn:CGRect(x:cursor.x-r,y:cursor.y-r,width:r*2,height:r*2))
            if solar {
                let halo=Path(ellipseIn:CGRect(x:cursor.x-15,y:cursor.y-15,width:30,height:30))
                let glow=Gradient(colors:[ClockInk.gold.opacity(0.54),.clear])
                ctx.fill(halo,with:.radialGradient(glow,center:cursor,startRadius:2,endRadius:15))
            }
            ctx.stroke(disc,with:.color(ClockInk.black),lineWidth:3)
            ctx.fill(disc,with:.color(solar ? ClockInk.gold:ClockInk.white))
        }.accessibilityHidden(true)
    }
}

/// The marks of a minute. Another one lights up with every second, so it is painted once in
/// a second. Only the hand over it moves in between.
private struct StopwatchTicks:View,Equatable {
    /// Where the arrival of the card stands. The marks grow one after the other.
    let run:Double
    let reached:Int
    var body:some View {StopwatchMarks(run:run,reached:reached)}
}
private struct StopwatchMarks:View,Animatable {
    var run:Double
    let reached:Int
    var animatableData:Double {get{run} set{run=newValue}}
    var body:some View {
        Canvas {ctx,size in
            for i in 0...60 {
                let share=CardArrival.share(run,i,of:61)
                guard share>0 else{continue}
                let x=4+Double(i)*(size.width-8)/60,main=i%5==0
                let height:CGFloat=(main ? 40:20)*share
                var tick=Path()
                tick.move(to:CGPoint(x:x,y:size.height-height))
                tick.addLine(to:CGPoint(x:x,y:size.height-1))
                ctx.stroke(tick,with:.color(i<=reached ? ClockInk.white:main ? ClockInk.gray:ClockInk.track),style:StrokeStyle(lineWidth:1.5,lineCap:.round))
            }
        }.accessibilityHidden(true)
    }
}

/// Minutes and seconds lead. The hundredths run beside them, smaller and quiet.
private struct StopwatchFigure:View,Animatable {
    /// Where the arrival of the card stands.
    var run:Double
    let elapsed:TimeInterval
    let still:Bool
    let text:(TimeInterval)->String
    var animatableData:Double {get{run} set{run=newValue}}

    var body:some View {
        let shown=text(elapsed*CardArrival.share(run)),whole=String(shown.dropLast(3)),rest=String(shown.suffix(3))
        HStack(alignment:.firstTextBaseline,spacing:0) {
            if run<1 {
                Text(whole).transition(.identity)
            } else {
                // After a reset the digits fall back.
                StopwatchSeconds(text:whole,down:elapsed==0,still:still).equatable().transition(.identity)
            }
            Text(rest).font(CardLook.Role.figure.font).tracking(0).foregroundStyle(ClockInk.gray)
        }
        .font(CardLook.Role.hero.font).tracking(CardLook.Role.hero.tracking).monospacedDigit().lineLimit(1).fixedSize()
        .foregroundStyle(ClockInk.white).frame(height:44)
        .accessibilityElement(children:.ignore).accessibilityLabel(text(elapsed))
    }
}
/// Compared before it is drawn, because the hundredths beside it change thirty times as often.
private struct StopwatchSeconds:View,Equatable {
    let text:String
    let down:Bool
    let still:Bool
    var body:some View {RollingDigits(text:text,height:44,down:down,still:still)}
}

/// Start keeps its place under the pointer, whatever it says. The accent goes along to what comes next: to the lap
/// while the time runs, back to the start while it rests.
private struct StopwatchControls:View {
    let run:ClockRun
    let resets:Bool
    let spot:FocusState<ClockSpot?>.Binding
    let glide:Animation?
    let toggle:()->Void
    let lap:()->Void
    let reset:()->Void
    @Namespace private var plates
    private var title:String {
        run.running ? orbitText("Duraklat","Pause"):run.offset>0 ? orbitText("Sürdür","Resume"):orbitText("Başlat","Start")
    }
    var body:some View {
        HStack(spacing:8) {
            CounterButton(icon:run.running ? "pause.fill":"play.fill",title:title,hint:title,main:!run.running,plates:plates,playing:run.running,action:toggle)
                .frame(width:136).focused(spot,equals:.start)
            if run.running {
                CounterButton(icon:"flag.fill",title:orbitText("Tur","Lap"),hint:orbitText("Tur","Lap"),main:true,plates:plates,action:lap)
                    // The plate comes out from under the button that it leaves.
                    .transition(.opacity).zIndex(-1)
            } else {
                Spacer(minLength:0)
            }
            if resets {
                CounterButton(icon:"arrow.counterclockwise",hint:orbitText("Sıfırla","Reset"),action:reset).focused(spot,equals:.reset)
                    .transition(.scale(scale:0.96).combined(with:.opacity))
            }
        }.frame(height:36).animation(glide,value:[run.running,resets])
    }
}

private struct LapRow:View {
    let number:Int
    let split:String
    let total:String
    let fastest:Bool
    let slowest:Bool
    var body:some View {
        HStack(spacing:0) {
            Text(String(number)).cardText(.label,ClockInk.gray)
            if fastest || slowest {
                Image(systemName:fastest ? "arrow.down":"arrow.up").font(.system(size:11,weight:.medium))
                    .foregroundStyle(fastest ? ClockInk.mint:ClockInk.gray).padding(.leading,8)
                    .accessibilityLabel(fastest ? orbitText("En kısa","Fastest"):orbitText("En uzun","Slowest"))
            }
            Spacer(minLength:8)
            Text(split).cardText(.title,fastest ? ClockInk.mint:ClockInk.white)
            Text(total).cardText(.label,ClockInk.gray).frame(width:98,alignment:.trailing)
        }.frame(height:20)
    }
}

/// One part of a group that arrives as a wave.
private struct WaveIn:ViewModifier,Animatable {
    var run:Double
    let index:Int
    let count:Int
    var animatableData:Double {get{run} set{run=newValue}}
    func body(content:Content)->some View {
        let share=CardArrival.share(run,index,of:count)
        content.opacity(share).offset(y:8*(1-share))
    }
}

/// A button of a counter. The main action stands on the accent, the others on a raised plate. Its word, its colour and
/// its plate change on the way, so one action becomes the next one.
struct CounterButton:View {
    let icon:String
    /// A button without a word is a square, one with an empty word only fills its room. What it does is in the hint.
    var title:String?
    let hint:String
    var main=false
    var height:CGFloat=36
    /// Buttons of one place share one accent plate, which slides from one to the other.
    var plates:Namespace.ID?
    /// Play and pause are one shape that opens and closes. Nothing for every other symbol.
    var playing:Bool?
    let action:()->Void
    @State private var over=false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var shape:RoundedRectangle {RoundedRectangle(cornerRadius:height>30 ? 12:9,style:.continuous)}
    @ViewBuilder private var plate:some View {
        if !main {
            shape.fill(over && enabled ? ClockInk.track:ClockInk.plate)
        } else if let plates {
            shape.fill(ClockInk.mint).matchedGeometryEffect(id:"main",in:plates)
        } else {
            shape.fill(ClockInk.mint)
        }
    }
    var body:some View {
        Button(action:action) {
            HStack(spacing:6) {
                if let playing {PlayMark(bars:playing ? 1:0).frame(width:11,height:12)} else {Image(systemName:icon)}
                if let title,!title.isEmpty {Text(title).lineLimit(1).minimumScaleFactor(0.8)}
            }
            .font(.system(size:13,weight:.semibold)).contentTransition(.opacity)
            .foregroundStyle(main ? ClockInk.black:ClockInk.white)
            .frame(width:title==nil ? height:nil,height:height).frame(maxWidth:title==nil ? nil:.infinity)
            .background {plate}.contentShape(Rectangle())
        }
        .buttonStyle(CardPress()).opacity(enabled ? 1:0.42)
        .onHover {over=$0}.animation(CardLook.motion(.press,reduced:reduced),value:over)
        .accessibilityLabel(hint).help(hint)
    }
}
