import SwiftUI

extension View {
    func inkMenuIcon()->some View {
        self.overlay {
            Image(systemName:"ellipsis").font(.system(size:14,weight:.medium))
                .foregroundStyle(InkColor.white).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

struct InkPrompt:View {
    let title:String
    let detail:String
    let button:String?
    let action:(InkAction)->Void
    var body:some View {
        VStack(spacing:0) {
            Text(title).cardText(.title)
            Text(detail).cardText(.label).padding(.top,6)
            if let button {
                Button(button) {action(.configure)}.buttonStyle(PlateButton(main:true,height:36)).padding(.top,16)
            }
        }.frame(width:280)
    }
}

/// The book of a task. It straightens up when the task is done, and its ribbon goes through the pages with the session.
private struct InkBook:View {
    typealias C=InkColor
    let color:Color
    let done:Bool
    let progress:Double?
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        Canvas{ctx,_ in
            ctx.translateBy(x:22,y:18)
            let d=InkDrawing(ctx:ctx,time:0)
            d.fill(.init(x:-21,y:-12,width:43,height:28),3,.color(color.opacity(0.65)))
            d.fill(.init(x:-20,y:9,width:41,height:6),2,.color(C.hex(0xeee4d2)))
            for y in [10.5,12.5,14.0] {d.line(-18,y,19,y-0.4,C.hex(0xb6a995),0.6)}
            d.fill(.init(x:-22,y:-15,width:42,height:25),3,.linearGradient(Gradient(colors:[color.mix(with:.white,by:0.4),color]),startPoint:.init(x:-21,y:0),endPoint:.init(x:6,y:0)))
            d.line(-19,-13,-19,8,.white.opacity(0.55),0.8)
            let x=progress.map{-16+30*$0} ?? 12
            d.fill(.init(x:x,y:-3,width:4,height:21),0.6,.color(progress==nil ? C.black.opacity(0.58):C.mint))
        }.frame(width:46,height:38)
            .rotationEffect(.degrees(done ? 3:-6),anchor:UnitPoint(x:22.0/46,y:18.0/38))
            .animation(CardLook.travel(reduced:reduced),value:done).accessibilityHidden(true)
    }
}

struct InkTaskList:View {
    typealias C=InkColor
    let rows:[InkTask]
    let action:(InkAction)->Void
    private static let covers=[C.hex(0xc3b1ff),C.hex(0xffac70),C.hex(0xabcfd3)]
    @State private var over:String?
    /// How often the last open task was finished.
    @State private var cheers=0
    @State private var tones=[String:Int]()
    @Environment(\.campusRun) private var run
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var complete:Bool {!rows.isEmpty && rows.allSatisfy(\.done)}
    private var keys:[String] {rows.prefix(3).map(\.key)}

    /// A book keeps its cover when another task leaves. A new one takes the cover that is free.
    nonisolated static func tones(_ old:[String:Int],_ keys:[String])->[String:Int] {
        var kept=old.filter{keys.contains($0.key)}
        for (i,key) in keys.enumerated() where kept[key]==nil {
            let free=(0..<3).filter{!kept.values.contains($0)}
            kept[key]=free.contains(i) ? i:free.first ?? i%3
        }
        return kept
    }
    private func hop(_ i:Int,_ lift:CGFloat)->Animation? {
        let motion=CardLook.motion(.change,reduced:reduced)
        return lift<0 ? motion?.delay(CardLook.wave(i,of:3)):motion
    }

    var body:some View {
        VStack(spacing:0){
            if rows.isEmpty {
                InkPrompt(title:orbitText("Bugün ne yapalım?","What shall we do today?"),
                          detail:orbitText("Bir iş ekle veya serbest başla","Add a task or start a free focus session"),
                          button:orbitText("İş ekle","Add task"),action:action)
            }
            ForEach(Array(rows.prefix(3).enumerated()),id:\.element.key) {i,task in
                row(task,i).overlay(alignment:.top) {if i>0 {line}}.arrives(run,i,of:3)
                    .transition(.asymmetric(insertion:.offset(y:10).combined(with:.opacity),removal:.opacity))
            }
            if !rows.isEmpty,rows.count<3 {
                Button {action(.configure)} label:{
                    HStack(spacing:0) {
                        Image(systemName:"plus").font(.system(size:14,weight:.medium)).frame(width:44).padding(.trailing,12)
                        Text(orbitText("İş ekle","Add task")).cardText(.title,C.gray)
                        Spacer(minLength:0)
                    }.foregroundStyle(C.gray).frame(height:46).contentShape(Rectangle())
                }.buttonStyle(CardPress()).overlay(alignment:.top) {line}.arrives(run,rows.count,of:3)
            }
        }.frame(width:280).animation(CardLook.travel(reduced:reduced),value:keys)
            .onChange(of:keys,initial:true) {_,keys in tones=Self.tones(tones,keys)}
            .onChange(of:complete) {_,now in if now && !reduced {cheers+=1}}
    }
    /// Between two tasks, below their words.
    private var line:some View {
        Rectangle().fill(.white.opacity(0.08)).frame(height:1).padding(.leading,56)
    }
    private func row(_ task:InkTask,_ i:Int)->some View {
        let control=task.rowControl(at:i)
        let editOnly = !task.done && !task.canFocus
        return HStack(spacing:4){
            Button {action(control.action)} label:{
                HStack(spacing:10){
                    InkBook(color:Self.covers[tones[task.key] ?? i],done:task.done,progress:task.progress)
                        // After the last task of the day the books hop once, one after the other.
                        .phaseAnimator([CGFloat(0),-5,0],trigger:cheers) { book,lift in book.offset(x:1,y:lift) } animation: { hop(i,$0) }
                    VStack(alignment:.leading,spacing:2){
                        TaskTitle(text:task.title,done:task.done,lines:1)
                        Text(task.done ? orbitText("Tamamlandı","Completed"):task.course).cardText(.note)
                    }
                    Spacer(minLength:0)
                    mark(task,control.symbol)
                }.frame(height:46).contentShape(Rectangle())
            }
            .buttonStyle(CardPress()).help(task.title)
            .accessibilityLabel([task.title,task.course,control.title].filter{!$0.isEmpty}.joined(separator:", "),isEnabled:editOnly)
            .accessibilityHint(control.title,isEnabled:!editOnly)
            if task.hasResumePoint {StudyResumeMarker {action(.resumeTask(i))}}
            Menu {
                if task.canFocus {
                    Button(orbitText("Bu işle çalış","Focus on this")){action(.startTask(i,nil))}
                }
                if task.canResume {Button(StudyResumeEditor.title){action(.resumeTask(i))}}
                if task.available {Button(task.done ? orbitText("Geri al","Undo"):orbitText("Tamamla","Mark completed")){action(.mark(i))}}
                Button(orbitText("Düzenle","Edit")){action(.configure)}
            } label:{Color.clear.frame(width:26,height:38).contentShape(Rectangle())}
                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width:28,height:38).inkMenuIcon().widgetInput()
                .accessibilityLabel(task.title+orbitText(" seçenekleri"," options")).padding(.trailing,-7)
        }.frame(height:46).onHover {over = $0 ? task.key:over == task.key ? nil:over}
    }
    /// What a press on the row does. A finished task shows its check there, which draws itself.
    private func mark(_ task:InkTask,_ symbol:String)->some View {
        let hovered=over == task.key
        return ZStack {
            Circle().fill(.white.opacity(hovered ? 0.14:0.07)).opacity(task.done ? 0:1)
            Image(systemName:task.done ? "play.fill":symbol).font(.system(size:12,weight:.medium))
                .foregroundStyle(task.progress == nil ? C.white:C.mint).opacity(task.done ? 0:1)
            CheckMark().trim(from:0,to:task.done ? 1:0)
                .stroke(C.mint,style:.init(lineWidth:2,lineCap:.round,lineJoin:.round)).frame(width:11,height:9)
        }.frame(width:28,height:28)
            .animation(CardLook.motion(.arrive,reduced:reduced),value:task.done)
            .animation(CardLook.motion(.press,reduced:reduced),value:hovered)
    }
}

struct InkAssignmentView:View {
    @ObservedObject var tile:Tile
    let event:InkEvent
    let assignment:CampusEvent
    let next:()->Void
    var body:some View {
        VStack(alignment:.leading,spacing:5) {
            Button(action:next) {
                VStack(alignment:.leading,spacing:5) {
                    HStack {
                        Text(event.title).font(.system(size:19,weight:.semibold))
                        Spacer(minLength:4)
                        if event.count>1 {Text("\(event.page) / \(event.count) →").font(.caption)}
                    }
                    Text(event.stamp).font(.system(size:15,weight:.medium)).monospacedDigit()
                    if !event.detail.isEmpty {
                        Text(event.detail).font(.system(size:14,weight:.medium)).foregroundStyle(InkColor.orange)
                    }
                }.lineLimit(1).minimumScaleFactor(0.82).frame(maxWidth:.infinity,alignment:.leading)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).help(event.help).accessibilityValue(event.origin ?? "").accessibilityHint(event.navigationHint)
            Spacer(minLength:0)
            HStack {
                CampusTaskButton(tile:tile,event:assignment)
                Spacer(minLength:4)
                Button {tile.desktop?.show(tile)} label:{
                    Image(systemName:event.denied || event.partial ? "exclamationmark.triangle.fill":"ellipsis")
                        .frame(width:30,height:28).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(orbitText("Kaynağı kontrol et","Check the source"))
            }
            if event.partial || event.denied {
                Text(event.partial ? orbitText("Kısmi takvim","Partial calendar"):orbitText("Takvim erişimi yok","Calendar unavailable"))
                    .font(.caption).foregroundStyle(InkColor.orange)
            }
        }.padding(.horizontal,23).padding(.vertical,17).frame(width:320,height:168)
            .foregroundStyle(.white).background(InkColor.black).environment(\.colorScheme,.dark)
    }
}

struct InkEventView:View {
    typealias C=InkColor
    let event:InkEvent
    let action:(InkAction)->Void
    var body:some View {
        let gold=C.hex(0xffb861)
        ZStack {
            Button {action(.next)} label:{
                ZStack {
                    if let position=event.position {
                        Canvas { ctx,_ in
                            let d=InkDrawing(ctx:ctx,time:0)
                            func y(_ x:Double)->Double {70+43*pow((x-160)/136,2)}
                            let marker=24+272*position
                            for i in 0...4 {
                                var path=Path()
                                for x in stride(from:24.0,through:296,by:2) {
                                    let p=CGPoint(x:x,y:y(x)+Double(i)*4.2)
                                    if x==24 {path.move(to:p)} else {path.addLine(to:p)}
                                }
                                ctx.stroke(path,with:.color(gold.opacity(i==0 ? 0.66:0.2)),lineWidth:i==0 ? 2:1.4)
                            }
                            for i in 0...60 {
                                let x=24+Double(i)*272/60,h=i%5==0 ? 10.0:4
                                d.line(x,y(x)-3,x+(x-160)*h/220,y(x)-h-3,gold.opacity(x<=marker ? 1:0.35),i%5==0 ? 1.4:0.9)
                            }
                            d.dot(24,113,4,gold);d.dot(296,113,3,gold.opacity(0.5))
                            let point=CGPoint(x:marker,y:y(marker))
                            ctx.fill(Path(CGRect(x:0,y:0,width:320,height:138)),with:.radialGradient(Gradient(colors:[C.orange.opacity(0.68),.clear]),center:point,startRadius:1,endRadius:60))
                            d.line(marker,point.y,marker,124,gold.opacity(0.4),1)
                            d.dot(marker,point.y,16,gold.opacity(0.25))
                            d.fill(.init(x:marker-11,y:point.y-11,width:22,height:22),11,d.gradient(point.y-11,point.y+11,[C.hex(0xffedaa),C.orange]))
                        }
                    } else {
                        Label(orbitText("Tüm gün","All day"),systemImage:"calendar").font(.system(size:20)).foregroundStyle(gold)
                    }
                    VStack {
                        HStack {
                            Text(event.title).font(.system(size:21,weight:.semibold))
                            Spacer()
                            Text(event.stamp).font(.system(size:17,weight:.medium)).foregroundStyle(gold)
                        }
                        Spacer()
                        HStack {
                            Text(event.detail).foregroundStyle(gold)
                            Spacer()
                            if event.count>1 {Text("\(event.page) / \(event.count) →").foregroundStyle(C.gray)}
                            Spacer().frame(width:22)
                        }.font(.system(size:15,weight:.medium))
                    }.frame(width:278,height:130)
                }.lineLimit(1).minimumScaleFactor(0.66).contentShape(Rectangle())
            }.help(event.help).accessibilityValue(event.origin ?? "").accessibilityHint(event.navigationHint)
            Button {action(.configure)} label:{
                Image(systemName:event.denied || event.partial ? "exclamationmark.triangle.fill":"plus.circle")
                    .foregroundStyle(event.denied || event.partial ? gold:C.gray).frame(width:36,height:36).contentShape(Rectangle())
            }.accessibilityLabel(event.partial ? orbitText("Kısmi takvim","Partial calendar"):event.denied ? orbitText("Takvim erişimi yok","Calendar unavailable"):orbitText("Kayıt ekle","Add event")).position(x:294,y:139)
        }
    }
}

struct InkDayView:View {
    typealias C=InkColor
    let day:InkDay
    let action:(InkAction)->Void
    private func total(_ value:Double,_ size:CGFloat)->Text {
        let seconds=Int(value)
        let number=Font.system(size:size,weight:.semibold).monospacedDigit(),unit=Font.system(size:size*0.58,weight:.medium)
        if seconds<60 {return Text(StudyTime.subsecond(value) ? "<1":String(seconds)).font(number)+Text(orbitText(" sn"," sec")).font(unit)}
        var result=Text("")
        if seconds>=3600 {result=Text("\(seconds/3600)").font(number)+Text(orbitText(" sa "," h ")).font(unit)}
        return result+Text("\(seconds/60%60)").font(number)+Text(orbitText(" dk"," min")).font(unit)
    }
    var body:some View {
        Button {action(.configure)} label:{
            VStack(spacing:0) {
                HStack(alignment:.top){
                    VStack(alignment:.leading,spacing:1){
                        Text(orbitText("Net ders","Study time")).foregroundStyle(C.blue)
                        total(day.studySeconds,27)
                            .accessibilityLabel(StudyTime.spoken(day.studySeconds))
                    }
                    Spacer(minLength:4)
                    VStack(alignment:.trailing,spacing:3){
                        Text(orbitText("Tüm sayaçlar","All timers"))
                        total(day.counterSeconds,22)
                            .accessibilityLabel(StudyTime.spoken(day.counterSeconds))
                    }.foregroundStyle(C.hex(0xd2cddd))
                }.font(.system(size:14,weight:.medium)).lineLimit(1).minimumScaleFactor(0.62)
                Spacer()
                chart.overlay {
                    if day.spans.isEmpty {
                        Text(orbitText("Henüz çalışma yok","No study sessions yet")).foregroundStyle(C.gray).font(.system(size:14)).offset(y:-12)
                    }
                }
            }.frame(width:276,height:131).contentShape(Rectangle())
        }.accessibilityHint(orbitText("Günlük çalışma","Study history"))
    }
    private var chart:some View {
        let (start,end)=day.bounds,interval=end.timeIntervalSince(start)
        let zone=day.calendar.timeZone
        return VStack(spacing:7){
            Canvas {ctx,_ in
                let d=InkDrawing(ctx:ctx,time:0)
                func x(_ date:Date)->Double {276*date.timeIntervalSince(start)/interval}
                for i in 0...69 {d.dot(Double(i)*4,45,1,C.gray.opacity(0.33))}
                for (i,span) in day.spans.enumerated() {
                    let color=[C.blue,C.violet,C.mint][i%3]
                    let w=x(span.end)-x(span.start),h=min(43,12+span.seconds/60)
                    let box=CGRect(x:x(span.start),y:45-h,width:w,height:h)
                    d.fill(box,min(7,w/3),d.gradient(box.minY,45,[color,color.opacity(0.35)]))
                    for u in stride(from:box.minX+4,to:box.maxX-2,by:5) {d.line(u,box.minY+2,u,44,C.white.opacity(0.38),0.8)}
                }
                guard !day.spans.isEmpty else{return}
                let cursor=x(day.now)
                d.line(cursor,5,cursor,49,C.white.opacity(0.7),1)
                d.dot(cursor,5,3,C.white)
            }.frame(height:50)
            HStack {
                Text(CampusClock.format(start,"HH:mm",zone:zone));Spacer()
                Text(CampusClock.format(start+interval/2,"HH:mm",zone:zone));Spacer()
                Text(CampusClock.format(end,"HH:mm",zone:zone))
            }.foregroundStyle(C.gray).font(.system(size:12)).monospacedDigit()
        }
    }
}
