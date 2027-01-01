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
        DeskPanel.askForKeys()
        guard panel.runModal() == .OK,let url=panel.url else{return}
        do {try laps.csv.write(to:url,atomically:true,encoding:.utf8)}
        catch {exportError=orbitText("Turlar kaydedilemedi. Başka bir klasör seç.","Couldn’t save laps. Choose another folder.")}
    }

    private func durationText(_ elapsed:TimeInterval)->String {
        let text=ClockMath.stopwatch(elapsed)
        return text.replacingOccurrences(of:".",with:OrbitFormat.current.numberLocale.decimalSeparator ?? ".")
    }

    /// Nothing to take back means no button for it.
    static func canReset(_ run:ClockRun,_ laps:ClockLaps)->Bool {run.running || run.offset>0 || !laps.totals.isEmpty}
    /// The time and the buttons keep their places. The first lap only takes the place of the ruler at the bottom.
    func stopwatch()->some View {
        let laps=ClockLaps(tile.options["laps"] ?? ""),empty=laps.totals.isEmpty,resets=Self.canReset(run,laps)
        return VStack(alignment:.leading,spacing:0) {
            ZStack {
                if let notice {
                    WorkNoticeLine(notice:notice) {self.notice=nil}.id(notice.id).focused($spot,equals:.undo)
                } else {
                    HStack {
                        Text(orbitText("Kronometre","Stopwatch")).clockType(16,C.gray,.medium)
                        Spacer()
                        if !empty {
                            button("square.and.arrow.up",orbitText("Turları CSV olarak kaydet","Save laps as CSV")) {exportLaps(laps)}
                        }
                    }
                }
            }.frame(height:32)
            running {elapsed in
                Text(durationText(elapsed)).clockType(58,C.white,.medium,minimum:0.4).frame(maxWidth:.infinity,alignment:.leading)
            }.frame(height:64).padding(.top,4)
            HStack(spacing:9) {
                startButton(C.ice,size:40)
                if resets {button("arrow.counterclockwise",orbitText("Sıfırla","Reset"),size:40,resetRun).focused($spot,equals:.reset)}
                Spacer()
                if run.running {
                    Button {
                        guard live,run.running else{return}
                        guard let next=ClockLaps.adding(run.elapsed(.now),to:tile.options["laps"] ?? "") else{return}
                        tile.options["laps"]=next
                    } label:{
                        Label(orbitText("Tur","Lap"),systemImage:"flag.fill")
                            .clockType(15).frame(width:92,height:40).background(C.plate,in:Capsule())
                    }
                }
            }.frame(height:40).padding(.top,12)
            ZStack(alignment:.bottom) {
                if empty {
                    running {elapsed in
                        let seconds=elapsed.truncatingRemainder(dividingBy:60)
                        StopwatchTicks(reached:Int(seconds)).equatable().overlay {stopwatchHand(seconds)}
                    }
                        .frame(height:60).padding(.bottom,10).transition(.opacity)
                } else {
                    lapHistory(laps).transition(.opacity)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottom).workChange(empty)
        }
        .keyboardPass($spot,when:[resets,notice==nil]) {$0.stopwatch(canReset:resets,notice)}
        .alert(orbitText("CSV kaydedilemedi","Couldn’t save CSV"),
               isPresented:Binding(get:{exportError != nil},set:{if !$0 {exportError=nil}})) {
            Button(orbitText("Tamam","OK")) {exportError=nil}
        } message:{Text(exportError ?? "")}
    }

    /// Redrawn for the hundredths only while it runs and can be seen.
    private func running<Face:View>(@ViewBuilder _ face:@escaping (TimeInterval)->Face)->some View {
        TimelineView(.animation(minimumInterval:reduceMotion ? 1:Cadence.interval(Cadence.drift),paused:!visible || !run.running || tile.isPreview)) {frame in
            face(run.elapsed(instant ?? frame.date))
        }
    }

    private func stopwatchHand(_ seconds:Double)->some View {
        Canvas {ctx,size in
            let x=1+(size.width-2)*seconds/60
            var hand=Path()
            hand.move(to:CGPoint(x:x,y:1))
            hand.addLine(to:CGPoint(x:x,y:size.height-1))
            ctx.stroke(hand,with:.color(C.ice),style:.init(lineWidth:2,lineCap:.round))
        }.accessibilityHidden(true)
    }

    private func lapHistory(_ laps:ClockLaps)->some View {
        let best=laps.splits.min(),worst=laps.splits.max()
        return VStack(spacing:6) {
            HStack {
                Text(orbitText("Tur","Lap"))
                Spacer()
                Text(orbitText("Süre","Split"))
                Text(orbitText("Toplam","Total")).frame(width:98,alignment:.trailing)
            }.clockType(13,C.gray,.medium)
            ScrollView {
                LazyVStack(spacing:5) {
                    ForEach(laps.totals.indices.reversed(),id:\.self) {i in
                        let fastest=best != worst && laps.splits[i]==best
                        let slowest=best != worst && laps.splits[i]==worst
                        HStack {
                            Text(String(format:"%02d",i+1)).clockType(14,C.gray,.medium)
                            if fastest || slowest {
                                Image(systemName:fastest ? "arrow.down":"arrow.up")
                                    .clockType(11,fastest ? C.mint:C.ember)
                                    .accessibilityLabel(fastest ? orbitText("En kısa","Fastest"):orbitText("En uzun","Slowest"))
                            }
                            Spacer()
                            Text(durationText(laps.splits[i]))
                                .clockType(16,fastest ? C.mint:slowest ? C.ember:C.white)
                            Text(durationText(laps.totals[i])).clockType(16,C.gray,.regular)
                                .frame(width:98,alignment:.trailing)
                        }.frame(height:20)
                    }
                }.scrollTargetLayout()
            }.scrollIndicators(.never).frame(height:95).scrollTargetBehavior(.viewAligned)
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
        let accent=current.focus ? C.ember:C.mint
        let label=current.focus ? orbitText("Odak","Focus")
            :current.round+1<current.rounds ? orbitText("Mola","Break"):orbitText("Uzun mola","Long break")
        return HStack(spacing:15) {
            ZStack {
                PhaseRing(fraction:current.remaining/current.length,accent:accent)
                    .animation(moving ? .easeOut(duration:0.18):nil,value:current.focus)
                VStack(spacing:2) {
                    Text(ClockMath.mmss(current.remaining))
                        .clockType(33,C.white,.semibold,minimum:0.55).frame(width:102)
                    Text(orbitText("Tur","Round")+" \(hint.round) / \(current.rounds)")
                        .clockType(13,C.gray,.medium)
                }
            }.frame(width:128,height:128)
            VStack(alignment:.leading,spacing:9) {
                HStack(spacing:4) {
                    Text(label).clockType(21,accent)
                    Spacer(minLength:0)
                    button("slider.horizontal.3",orbitText("Süreler","Durations")) {showOptions.toggle()}
                        .popover(isPresented:$showOptions) {
                            TimeSettingsPanel {PhaseEditor(tile:tile)}
                        }
                }
                HStack(spacing:5) {
                    ForEach(0..<current.rounds,id:\.self) {i in
                        PhaseRound(done:current.done(i),current:i==current.round,accent:accent).frame(height:6)
                    }
                }.accessibilityHidden(true)
                HStack(spacing:5) {
                    Image(systemName:"arrow.right").font(.system(size:12,weight:.bold))
                        .foregroundStyle(accent).accessibilityHidden(true)
                    Text(hint.name).clockType(14,C.gray,.medium)
                    Spacer(minLength:0)
                    Text(hint.duration).clockType(14,C.white)
                }.accessibilityElement(children:.combine)
                    .accessibilityLabel(orbitText("Sonraki aşama","Next phase")+" · "+hint.name+" · "+hint.duration)
                HStack {
                    controls(accent,size:39)
                    Spacer()
                    button("forward.end.fill",orbitText("Sonraki aşama","Next phase"),size:39,nextPhase)
                }
            }
        }.padding(.horizontal,2)
    }

    var soundToggle:some View {
        Toggle(orbitText("Geçiş sesi","Transition sound"),isOn:Binding(get:{int("sound",1)==1},
               set:{tile.options["sound"]=$0 ? "1":"0"}))
    }

    @ViewBuilder func countdown(_ now:Date)->some View {
        let target=ClockDeadline.target(tile.options,now:now,preview:tile.isPreview)
        if let target {
            let state=ClockDeadline(now:now,target:target)
            let title=(tile.options["title"] ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
            let fallback=tile.isPreview ? orbitText("Yeni yıl","New Year"):orbitText("Geri sayım","Countdown")
            VStack(spacing:4) {
                HStack {
                    Text(title.isEmpty ? fallback:title).clockType(17,C.gold).help(title)
                    Spacer(minLength:0)
                    button("pencil",orbitText("Tarihi düzenle","Edit date")) {showOptions.toggle()}
                        .popover(isPresented:$showOptions) {ClockDateEditor(tile:tile,date:target)}
                }
                if state.finished {
                    Text(orbitText("Süre doldu","Time’s up")).clockType(34,C.white,.medium)
                        .frame(maxWidth:.infinity,minHeight:64,alignment:.leading)
                } else {
                    HStack(alignment:.lastTextBaseline,spacing:8) {
                        ForEach(state.leading..<4,id:\.self) {i in
                            let main=i==state.leading
                            VStack(spacing:0) {
                                Text(main ? String(state.values[i]):String(format:"%02d",state.values[i]))
                                    .clockType(main ? 43:25,main ? C.white:C.gray,.semibold,minimum:0.42)
                                    .contentTransition(moving ? .number:.identity)
                                    .animation(moving ? .easeOut(duration:0.18):nil,value:state.values[i])
                                    .frame(height:main ? 50:36)
                                Text(state.name(i)).clockType(13,main ? C.gold:C.gray,.medium)
                            }.frame(maxWidth:.infinity)
                        }
                    }.frame(height:65)
                }
                HStack {
                    Text(OrbitFormat.current.date(target,template:"d MMMM y")+" · "+time(target))
                        .clockType(13,C.gray,.medium)
                    Spacer(minLength:5)
                    if !state.finished,let stamp=ClockMath.timestamp(tile.options["since"]),target.timeIntervalSince1970>stamp {
                        let progress=(now.timeIntervalSince1970-stamp)/(target.timeIntervalSince1970-stamp)
                        ClockRail(fraction:min(1,max(0,progress)),tint:C.gold,count:23)
                            .frame(width:86,height:8)
                    }
                }.frame(height:22)
            }.padding(.horizontal,4)
        } else {
            VStack(spacing:14) {
                Text(orbitText("Tarihe geri sayım","Event countdown")).clockType(20)
                Button {showOptions.toggle()} label:{
                    Label(orbitText("Tarih seç","Choose date"),systemImage:"calendar")
                        .clockType(15,C.black).padding(.horizontal,19)
                        .frame(height:38).background(C.gold,in:Capsule())
                }.popover(isPresented:$showOptions){ClockDateEditor(tile:tile,date:now)}
            }
        }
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

/// The outline names the current round, only its passed focus time fills it.
private struct PhaseRound:View {
    let done:Double
    let current:Bool
    let accent:Color
    var body:some View {
        GeometryReader {room in
            ZStack(alignment:.leading) {
                Rectangle().fill(ClockInk.track)
                Rectangle().fill(accent).frame(width:room.size.width*CGFloat(done))
            }
        }
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(current ? accent:Color.clear,lineWidth:1))
    }
}

private struct PhaseRing:View {
    let fraction:Double
    let accent:Color
    var body:some View {
        Canvas {ctx,size in
            let center=CGPoint(x:size.width/2,y:size.height/2)
            let radius=min(size.width,size.height)/2-2
            for i in 0..<60 where i%15 != 14 {
                let angle=Double(i)*Double.pi/30
                func point(_ r:CGFloat)->CGPoint {
                    CGPoint(x:center.x+r*sin(angle),y:center.y-r*cos(angle))
                }
                var path=Path()
                path.move(to:point(radius-(i%5==0 ? 11:7)))
                path.addLine(to:point(radius))
                let coverage=min(1,max(0,fraction*60-Double(i)))
                let color=coverage>0 ? accent.opacity(0.36+coverage*0.64):ClockInk.track
                ctx.stroke(path,with:.color(color),style:StrokeStyle(lineWidth:i%5==0 ? 3.5:2.1,lineCap:.round))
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
    let reached:Int
    var body:some View {
        Canvas {ctx,size in
            for i in 0...60 {
                let x=1+Double(i)*(size.width-2)/60
                let h:CGFloat=i%5==0 ? 37:20
                var tick=Path()
                tick.move(to:CGPoint(x:x,y:size.height-h))
                tick.addLine(to:CGPoint(x:x,y:size.height-1))
                ctx.stroke(tick,with:.color(i<=reached ? ClockInk.ice:i%5==0 ? ClockInk.gray:ClockInk.track),style:StrokeStyle(lineWidth:1.5,lineCap:.round))
            }
        }.accessibilityHidden(true)
    }
}
