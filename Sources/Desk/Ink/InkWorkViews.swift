import SwiftUI

extension View {
    func inkMenuIcon()->some View {
        self.overlay {
            Image(systemName:"ellipsis").font(.system(size:15,weight:.bold))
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
        VStack(spacing:9) {
            Text(title).font(.system(size:21,weight:.semibold))
            Text(detail).font(.system(size:14)).foregroundStyle(InkColor.gray)
            if let button {
                Button {action(.configure)} label:{
                    Text("+ "+button).font(.system(size:15,weight:.medium))
                        .padding(.horizontal,14).frame(height:34)
                        .background(InkColor.hex(0x28292e),in:Capsule())
                }
            }
        }.frame(width:278).lineLimit(1).minimumScaleFactor(0.72)
    }
}

struct InkTaskList:View {
    typealias C=InkColor
    let rows:[InkTask]
    let action:(InkAction)->Void
    private func book(_ color:Color,_ done:Bool,_ progress:Double?)->some View {
        Canvas{ctx,_ in
            ctx.translateBy(x:22,y:18)
            ctx.rotate(by:.degrees(done ? 3:-6))
            let d=InkDrawing(ctx:ctx,time:0)
            d.fill(.init(x:-21,y:-12,width:43,height:28),3,.color(color.opacity(0.65)))
            d.fill(.init(x:-20,y:9,width:41,height:6),2,.color(C.hex(0xeee4d2)))
            for y in [10.5,12.5,14.0] {d.line(-18,y,19,y-0.4,C.hex(0xb6a995),0.6)}
            d.fill(.init(x:-22,y:-15,width:42,height:25),3,.linearGradient(Gradient(colors:[color.mix(with:.white,by:0.4),color]),startPoint:.init(x:-21,y:0),endPoint:.init(x:6,y:0)))
            d.line(-19,-13,-19,8,.white.opacity(0.55),0.8)
            let x=progress.map{-16+30*$0} ?? 12
            d.fill(.init(x:x,y:-3,width:4,height:21),0.6,.color(progress==nil ? C.black.opacity(0.58):C.lime))
        }.frame(width:46,height:38).accessibilityHidden(true)
    }
    var body:some View {
        VStack(spacing:0){
            if rows.isEmpty {
                InkPrompt(title:orbitText("Bugün ne yapalım?","What shall we do today?"),
                          detail:orbitText("Bir iş ekle veya serbest başla.","Add a task or start a free focus session."),
                          button:orbitText("İş ekle","Add task"),action:action)
            }
            ForEach(0..<(rows.isEmpty ? 0:min(3,rows.count+1)),id:\.self){i in
                if i>0 {Rectangle().fill(.white.opacity(0.12)).frame(height:1)}
                if rows.indices.contains(i) {row(rows[i],i)}
                else {
                    Button {action(.configure)} label:{
                        Label(orbitText("İş ekle","Add task"),systemImage:"plus.circle")
                            .font(.system(size:15,weight:.medium)).foregroundStyle(i==0 ? C.white:C.gray)
                            .frame(maxWidth:.infinity,minHeight:45,alignment:.leading).contentShape(Rectangle())
                    }
                }
            }
        }.frame(width:284)
    }
    private func row(_ task:InkTask,_ i:Int)->some View {
        let color=[C.hex(0xc3b1ff),C.hex(0xffac70),C.hex(0xabcfd3)][i]
        let control=task.rowControl(at:i)
        let editOnly = !task.done && !task.canFocus
        return HStack(spacing:3){
            Button {action(control.action)} label:{
                HStack(spacing:9){
                    book(color,task.done,task.progress)
                    VStack(alignment:.leading,spacing:1){
                        Text(task.title).font(.system(size:16,weight:.medium)).strikethrough(task.done).foregroundStyle(task.done ? C.gray:C.white)
                        Text(task.done ? orbitText("Tamamlandı","Completed"):task.course).font(.system(size:12)).foregroundStyle(C.gray)
                    }.lineLimit(1).minimumScaleFactor(0.78)
                    Spacer(minLength:0)
                    Image(systemName:control.symbol)
                        .font(.system(size:12,weight:.semibold)).foregroundStyle(color)
                        .frame(width:27,height:27).background(color.opacity(task.done ? 0:0.17),in:Circle())
                }.frame(height:44).contentShape(Rectangle())
            }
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
                .accessibilityLabel(task.title+orbitText(" seçenekleri"," options"))
        }.frame(height:45)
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
