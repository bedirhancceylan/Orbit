import SwiftUI
import EventKit

struct InkTask {
    var title:String
    var course:String
    var done=false
    var available=true
    var progress:Double?
    var canResume=false
    var hasResumePoint=false
    var local=true
    /// Tells the rows apart, so one that leaves does not become its neighbour.
    var id=""
    var key:String {id.isEmpty ? title:id}

    var canFocus:Bool {!done && available && local}
    func rowControl(at index:Int)->(action:InkAction,symbol:String,title:String) {
        guard canFocus else {
            return (.configure,done ? "checkmark":"pencil",orbitText("Düzenle","Edit"))
        }
        return progress != nil
            ? (.startTask(index,nil),"arrow.up.right",orbitText("Tura dön","Return to session"))
            : (.startTask(index,nil),"play.fill",orbitText("Bu işle çalış","Focus on this"))
    }
}

struct InkEvent {
    let title:String
    let stamp:String
    let detail:String
    let position:Double?
    let page:Int
    let count:Int
    var denied=false
    var partial=false
    var assignment:CampusEvent?
    var copy:CampusCopy?
    /// Where the entry comes from. An example has no such place.
    var origin:String?
    /// Minutes until it begins, within one day.
    var left:Int?
    var id=""

    /// The time that the card counts down. An example knows only its place in the last hour.
    var minutes:Int? {
        if let left {return left}
        guard let position,position>0,position<1 else {return nil}
        return Int((60*(1-position)).rounded(.up))
    }
    /// The same entry keeps its words while time passes. Another one takes their place.
    var key:String {id.isEmpty ? title+"|"+stamp:id}
    /// The whole title, which the face may cut, and the origin.
    var help:String {[title,origin].compactMap(\.self).joined(separator:"\n")}
    var nextIndex:Int? {count>1 ? page%count:nil}
    var navigationHint:String {
        nextIndex == nil ? orbitText("Ayrıntıları aç","Open details"):orbitText("Sonraki kayıt","Next event")
    }
}

extension CampusAgenda {
    func ink(at now:Date,live:[CampusEvent],permitted:Bool,index:Int,bad:Bool=false,partial:Bool=false,failed:String?=nil,calendar:String?=nil)->InkState {
        let denied=calendarID != nil && !permitted
        let items=visibleEvents(at:now,live:permitted && calendarID != nil ? live:[])
        // The second line says what it means. Without one the card asks for an event.
        if bad {return .empty(.upcoming,orbitText("Kayıt okunamadı\nMevcut kayıt korundu","Unable to read events\nThe record itself is kept"),action:orbitText("Ayarlar","Settings"))}
        let i=min(max(0,index),max(0,items.count-1))
        guard items.indices.contains(i) else {
            if partial && permitted {
                return .empty(.upcoming,orbitText("Kısmi takvim\nBazı etkinlikler okunamadı","Partial calendar\nSome events could not be read"),action:orbitText("Kaynağı kontrol et","Check the source"))
            }
            let expired=saved.contains{enabled.contains($0.kind) && !$0.active(at:now)}
            let message=denied ? orbitText("Takvim erişimi yok","Calendar unavailable"):
                expired ? orbitText("Kayıtların süresi geçti","Past events only"):orbitText("Takvim boş","Calendar empty")
            return .empty(.upcoming,message,action:orbitText("Kayıt ekle","Add event"))
        }
        let item=items[i],delta=item.start.timeIntervalSince(now)
        let time=item.timeLeft(at:now)
        let copy=doubtful([item],at:now,failed:failed),origin=origin(of:item,calendar:calendar)
        let text=item.allDay || delta<=0 || delta>86400 ? time:orbitText("\(time) kaldı","\(time) left")
        let left=item.minutesLeft(at:now)
        if item.kind == .homework {
            let remaining=item.pastDue(at:now) ? time:(!item.allDay && delta>0 && delta<86400 ? text:"")
            return .upcoming(.init(title:item.title,stamp:item.deadlineStamp(at:now),detail:remaining,
                position:nil,page:i+1,count:items.count,denied:denied,partial:permitted && partial,assignment:item,copy:copy,origin:origin,left:left,id:item.id))
        }
        let stamp=item.allDay ? CampusClock.format(item.start,"d MMM",zone:item.zone):item.timeLabel
        return .upcoming(.init(title:item.title,stamp:stamp,detail:text,
            position:item.allDay ? nil:min(1,max(0,1-delta/3600)),page:i+1,count:items.count,denied:denied,partial:permitted && partial,copy:copy,origin:origin,left:left,id:item.id))
    }
}

struct InkDay {
    let spans:[StudySpan]
    let now:Date
    let calendar:Calendar
    let counterSeconds:Double
    var studySeconds:Double {spans.reduce(0){$0+$1.seconds}}
    var counters:Int {Int(counterSeconds)}
    var seconds:Int {Int(studySeconds)}
    init(at now:Date,calendar:Calendar,study:[StudySpan],all:[StudySpan]) {
        self.calendar=calendar
        self.now=now
        let start=calendar.startOfDay(for:now)
        // Merge only intersecting intervals. Breaks remain visible, including
        // when several timers cross midnight in the archive time zone.
        func union(_ input:[StudySpan])->[StudySpan] {
            var result=[StudySpan]()
            for span in input.sorted(by:{$0.start<$1.start}) {
                let lo=max(start,span.start),hi=min(now,span.end)
                guard hi>lo else{continue}
                if let last=result.last,lo<=last.end {
                    result[result.count-1].end=max(last.end,hi)
                } else {result.append(.init(start:lo,end:hi))}
            }
            return result
        }
        spans=union(study)
        counterSeconds=union(spans+all).reduce(0){$0+$1.seconds}
    }
    var bounds:(Date,Date) {
        let day=calendar.dateInterval(of:.day,for:now)!
        let start=spans.first?.start ?? now
        let lo=floor(start.timeIntervalSince(day.start)/3600)
        let hi=ceil(now.timeIntervalSince(day.start)/3600)+1
        let length=min(day.duration,max(6,hi-lo)*3600)
        let lower=min(day.end-length,day.start+lo*3600)
        return (lower,lower+length)
    }
    static var sample:InkDay {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone = .gmt
        let day=Date(timeIntervalSince1970:9*3600)
        return InkDay(at:day+18000,calendar:calendar,
            study:[.init(start:day,end:day+2100),.init(start:day+4500,end:day+6000),
                   .init(start:day+8400,end:day+10500)],all:[.init(start:day+12000,end:day+13800)])
    }
}

extension Desktop {
    var inkFocus:Tile? {runningCounter().flatMap{item($0.card)}}
    var studyCard:Tile? {
        let available=visibleItems.filter {$0.isStudyMode && $0.inkDesign != .gap && !$0.timer.running && !$0.timer.paused && !$0.timer.ringing}
        return available.first {$0.inkDesign == .study} ?? available.first
    }
    @discardableResult func startInkTask(_ row:StudyAction,minutes:Int?,source:Tile?=nil)->Bool {
        guard let plan=TaskStudyPlan.resolve(minutes,saved:studyCard?.savedTaskPlan ?? .standard) else{return false}
        return startInkTask(row,plan:plan,source:source)
    }
    @discardableResult func startInkTask(_ row:StudyAction,plan:TaskStudyPlan,source:Tile?=nil)->Bool {
        guard writable,!isDesktopIdle,!quitting,saveIssue==nil,row.finished==nil,inkFocus==nil,plan.valid else{return false}
        if let source {
            guard row.remoteID==nil,validTask(row,on:source) else{return false}
        }
        let timer:Tile
        if let existing=studyCard {timer=existing}
        else {
            timer=Tile(InkDesign.study.draft(self).record)
            guard let spot=freeSpot(timer) else{noRoom();return false}
            timer.origin=spot
            install(timer)
        }
        focus.startTask(tile:timer,label:row.focusLabel,plan:plan)
        guard timer.timer.running,timer.timer.runID != nil else{return false}
        timer.options["inkTaskID"]=row.id.uuidString
        timer.options["inkTaskCardID"]=source?.id.uuidString
        tick()
        save()
        return true
    }
    func revealInkFocus(_ tile:Tile) {
        guard let panel=panels[tile.id],!preferences.hidden,tile.inkDesign == .study || tile.inkDesign == .gap else {show(tile);return}
        NSApp.activate(ignoringOtherApps:true)
        panel.makeKeyAndOrderFront(nil)
        NotificationCenter.default.post(name:.inkFocusControl,object:tile)
    }
}
extension Notification.Name {
    static let inkFocusControl=Notification.Name("Orbit.Ink.FocusControl")
}

struct InkTasks:View {
    @ObservedObject var tile:Tile
    @ObservedObject var session:StudySession
    @ObservedObject var desk:Desktop
    @ObservedObject var store:FocusStore
    let visible:Bool
    @State private var confirm:StudyAction?
    @State private var conflict=false
    private func ready(_ row:StudyAction)->Bool {
        row.remoteID == nil || (StudySession.permission(EKEventStore.authorizationStatus(for:.reminder)) == nil &&
                                  session.remote.contains{$0.id==row.remoteID})
    }
    @State private var draft:StudyAction?
    @State private var draftMinutes:Int?
    @State private var resumeID:UUID?
    private func select(_ row:StudyAction,minutes:Int?) {
        guard visible,session.focusCandidate(row.id)==row else{return}
        guard desk.inkFocus==nil else{conflict=true;return}
        draftMinutes=minutes
        draft=row
    }
    var body:some View {
        // It stands around everything that a locked screen takes away, so the tasks arrive once.
        Arriving(ready:visible) {run in
            Group {
                // Tasks leave a locked screen, and a session rests behind other windows.
                // The card itself stays, or the desktop would come back with a hole in it.
                if desk.isDesktopIdle || !visible && desk.linkedStudyTimer(for:tile) != nil {
                    InkColor.black.frame(width:320,height:168).accessibilityHidden(true)
                } else if let timer=desk.linkedStudyTimer(for:tile),let row=session.linkedTask(for:timer) {
                    StudyTaskActive(tile:tile,timer:timer,row:row)
                        .frame(width:320,height:168).foregroundStyle(.white)
                        .background(InkColor.black).environment(\.colorScheme,.dark)
                } else {list}
            }.environment(\.campusRun,run)
        }
        .popover(item:$draft){row in StudyTaskSession(tile:tile,row:row,minutes:draftMinutes)}
        .popover(isPresented:Binding(get:{resumeID != nil},set:{if !$0 {resumeID=nil}})) {
            if let id=resumeID {
                StudyResumeEditor(tile:tile,id:id) {row in
                    resumeID=nil
                    select(row,minutes:nil)
                }.id(id)
            }
        }
        .onChange(of:session.resumeGeneration) {_,_ in resumeID=nil;draft=nil;confirm=nil}
        .onChange(of:visible) {_,on in if !on {resumeID=nil;draft=nil;confirm=nil}}
    }
    private var list:some View {
        let active=desk.inkFocus
        return InkReadings(minimumInterval:active?.timer.running == true ? 1:60,paused:!visible){tick in
            let rows=tile.studyBoard.today(tick)
            let data=rows.map{row in
                let linked=active?.options["inkTaskCardID"]==tile.id.uuidString && active?.options["inkTaskID"]==row.id.uuidString
                let allowed=ready(row)
                return InkTask(title:allowed ? session.name(row):orbitText("Anımsatıcıyı bağla","Reconnect reminder"),
                    course:row.course,done:row.finished != nil,available:allowed,
                    progress:linked ? active.map{1-$0.timer.fraction(at:tick)}:nil,
                    canResume:session.resumeRow(row.id) != nil,hasResumePoint:session.hasResumePoint(for:row),
                    local:row.remoteID==nil,id:row.id.uuidString)
            }
            InkSurface(state:.tasks(data)){event in
                switch event {
                case .startTask(let i,let minutes):
                    guard rows.indices.contains(i),ready(rows[i]) else{return}
                    select(rows[i],minutes:minutes)
                case .resumeTask(let i):
                    guard rows.indices.contains(i),session.resumeRow(rows[i].id)==rows[i] else{return}
                    resumeID=rows[i].id
                case .mark(let i):
                    guard rows.indices.contains(i),ready(rows[i]) else{return}
                    let row=rows[i]
                    if row.remoteID != nil {confirm=row}
                    else {session.mark(row,done:row.finished==nil)}
                default:desk.show(tile)
                }
            }
        }.confirmationDialog(orbitText("Anımsatıcılar da güncellensin mi?","Update Reminders too?"),
            isPresented:Binding(get:{confirm != nil},set:{if !$0 {confirm=nil}}),presenting:confirm){row in
                Button(orbitText("Güncelle","Update")) {session.mark(row,done:row.finished==nil)}
                Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
            }
            .alert(desk.runningCounter()?.status ?? orbitText("Sayaç değişti.","Timer changed."),isPresented:$conflict) {
                Button(desk.runningCounter()?.action ?? orbitText("Sayaca git","View timer")){if let t=desk.inkFocus {desk.revealInkFocus(t)}}
                Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
            }
    }
}

struct InkUpcoming:View {
    @ObservedObject var tile:Tile
    @ObservedObject var session:CampusSession
    let visible:Bool
    /// Nothing until somebody turns the page. Then the card shows what comes first.
    @State private var page:CampusPage?
    @Environment(\.accessibilityReduceMotion) private var reduced
    private func turn(_ event:InkEvent,_ items:[CampusEvent]) {
        if let next=event.nextIndex {
            withTransaction(PagePassage.change(still:reduced,after:NSApp?.currentEvent?.type)) {
                page=next>0 && items.indices.contains(next) ? CampusPage(items[next],at:.now):nil
            }
        } else {tile.desktop?.show(tile)}
    }
    private func doubt(_ state:InkState,agenda:CampusAgenda,at now:Date)->CampusCopy? {
        if case .upcoming(let data)=state {return data.copy}
        return session.badAgenda ? nil:agenda.doubtful([],at:now,failed:session.failedCopy)
    }
    var body:some View {
        Arriving(ready:visible) {run in face.environment(\.campusRun,run)}
        .task(id:visible ? tile.campusAgenda.calendarID:nil) {
            guard visible,tile.campusAgenda.calendarID != nil else{return}
            while !Task.isCancelled {
                session.refresh(tile)
                do {try await Task.sleep(for:.seconds(30))} catch {return}
            }
        }.onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged)){_ in
            if visible {session.refresh(tile,force:true)}
        }.onReceive(NotificationCenter.default.orbitVisits){_ in
            if visible {session.refresh(tile)}
        }
    }
    private var face:some View {
        InkReadings(minimumInterval:15,paused:!visible){tick in
            let agenda=tile.campusAgenda
            let granted=visible && agenda.calendarID != nil && session.accessError==nil &&
                CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event))
            let items=agenda.visibleEvents(at:tick,live:granted ? session.live:[])
            let state=agenda.ink(at:tick,live:session.live,permitted:granted,index:page?.index(in:items,at:tick) ?? 0,bad:session.badAgenda,
                                 partial:session.partialCalendar,failed:session.failedCopy,calendar:agenda.calendarID.flatMap{session.calendars[$0]})
            Group {
                if visible,case .upcoming(let data)=state,let assignment=data.assignment {
                    InkAssignmentView(tile:tile,event:data,assignment:assignment) {turn(data,items)}
                } else {
                    InkSurface(state:state){event in
                        if case .next=event,case .upcoming(let data)=state {turn(data,items)}
                        else {tile.desktop?.show(tile)}
                    }
                }
            }.overlay {
                if let copy=doubt(state,agenda:agenda,at:tick) {
                    let place=CampusCopyButton.place(state,assignment:visible)
                    CampusCopyButton(tile:tile,session:session,copy:copy,now:tick)
                        .padding(.horizontal,23).padding(.bottom,place.bottom)
                        .frame(width:320,height:168,alignment:place.alignment)
                }
            }
        }
    }
}

struct InkToday:View {
    @ObservedObject var desk:Desktop
    @ObservedObject var store:FocusStore
    @ObservedObject var social:Community
    let visible:Bool
    var body:some View {
        let moving=store.light == .work || social.currentCounter?.state == .study
        // The card says minutes, and every look at it goes through the whole history.
        InkReadings(minimumInterval:moving ? 5:60,paused:!visible){_ in
            let now=store.now()
            if desk.failure != nil && desk.saveIssue?.canRetry != true {
                Text(orbitText("Kayıt okunamadı","History unavailable"))
                    .cardText(.label).frame(width:320,height:320).background(InkColor.hex(CardLook.ground))
            } else {
                StudyWeekCard(now:now,archive:store.report(),live:social.counterDay ?? [],desk:desk,palette:store.palette(),seen:visible)
            }
        }
    }
}
