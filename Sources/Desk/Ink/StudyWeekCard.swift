import SwiftUI

/// Production and catalog use exactly the same composition. A preview owns
/// only fictional dates and local durations, with no Desktop or file handle.
struct StudyWeekCard:View {
    let now:Date
    let archive:FocusArchive
    let live:[StudySpan]
    let desk:Desktop?
    var palette:StudyPalette?=nil
    /// Somebody can see the card. Its first picture arrives in one gesture, which nobody should miss.
    var seen=true
    @State var chosen:String?
    /// Stays while the week brightens again, so no part changes its place in between.
    @State private var bright:String?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State var selection:Date?
    @State private var request:Request?
    /// What could not be saved: a reset, or taking one back.
    @State private var failed:Failure?
    @State var showsHours=false
    @State private var editsGoal=false
    /// The first picture has come. This never goes back, so an uncovered card does not arrive again.
    @State private var arrived=false
    /// Where the next page of the chart comes from.
    @State private var way=PageWay()
    @State private var overOptions=false
    /// The control under the keyboard, and whether a key brought it there.
    @FocusState private var focus:Spot?
    @State private var marked=false
    private let mint=InkColor.hex(CardLook.accent)
    private var calendar:Calendar {archive.calendar}
    private var current:Date {selection ?? calendar.startOfDay(for:now)}
    private var format:OrbitFormat {.current}
    private var still:Bool {reduced || desk==nil}
    private var settled:Bool {arrived || still}

    struct Failure {
        let request:Request
        let undo:Bool

        // History may have taken back this reset, exposing an older one on the same day.
        func retry(on day:Date,in archive:FocusArchive)->Self? {
            guard request.column.day==day,request.prior==archive.ledger?.cutoffs[day]?.last else{return nil}
            return self
        }
    }
    private var retry:Failure? {failed?.retry(on:current,in:archive)}

    /// The controls that can go away or come to rest, and the ring of the goal, which never does.
    enum Spot:Hashable {case today,link,back,forth,goal}
    struct Request:Identifiable {
        let id=UUID()
        let column:StudyColumn
        let prior:Date?

        @MainActor func apply(to desk:Desktop,undo:Bool)->Failure? {
            desk.changeStudyDay(column.day,undo:undo,expected:prior) ? nil:Failure(request:self,undo:undo)
        }
    }

    static var sample:Self {
        // Sunday, 27 December 2026. A full week lies behind the other examples.
        let now=Date(timeIntervalSince1970:1_798_381_800)
        var archive=FocusArchive(timeZone:"GMT")
        archive.goal=90
        let cal=archive.calendar
        let start=StudyPage.monday(now,in:cal)
        var ledger=StudyLedger(since:start)
        for (i,m) in [48,105,79,140,58,35,95].enumerated() {
            let day=cal.date(byAdding:.day,value:i,to:start)!
            // A morning and an afternoon session, and another counter after them.
            let morning=day+9*3600,noon=day+13*3600,first=Double(m*36),second=Double(m*24)
            for span in [StudySpan(start:morning,end:morning+first),StudySpan(start:noon,end:noon+second)] {
                let id=UUID()
                archive.sessions[id]=FocusEntry(id:id,widget:id,label:"",started:span.start,spans:[span],completed:true)
            }
            // Three days show how the topics of a day follow each other.
            let topics:[[String]]=[[],["CS 301","CS 310"],["CS 310",""],["CS 301","CS 310","CS 301"],[],["CS 310"],["CS 301","CS 310"]]
            for (n,entry) in archive.sessions.values.filter({cal.isDate($0.started,inSameDayAs:day)}).sorted(by:{$0.started<$1.started}).enumerated() {
                guard !topics[i].isEmpty else{continue}
                if n==0,topics[i].count==3 {
                    let span=entry.spans[0],middle=span.start+span.seconds*0.55
                    archive.sessions[entry.id]?.spans=[.init(start:span.start,end:middle),.init(start:middle,end:span.end)]
                    archive.sessions[entry.id]?.label=topics[i][1]
                    archive.sessions[entry.id]?.spanTopics=[0:topics[i][0]]
                } else {archive.sessions[entry.id]?.label=topics[i][min(n+max(0,topics[i].count-2),topics[i].count-1)]}
            }
            let end=noon+second
            ledger.other[day]=[StudySpan(start:end,end:end+Double([20,40,16,25,19,12,30][i]*60))]
        }
        archive.ledger=ledger
        return Self(now:now,archive:archive,live:[],desk:nil)
    }

    /// A month that both days share stands once, on its outer side: 21 – 27 Dec or Dec 21 – 27.
    static func span(_ first:Date,_ last:Date,format:OrbitFormat,calendar:Calendar)->String {
        func text(_ day:Date,_ template:String)->String {format.date(day,zone:calendar.timeZone,template:template)}
        let from=text(first,"d MMM"),to=text(last,"d MMM")
        guard calendar.isDate(first,equalTo:last,toGranularity:.month) else {return from+" – "+to}
        let day=text(first,"d")
        return from.hasPrefix(day) ? day+" – "+to:from+" – "+text(last,"d")
    }
    private func date(_ date:Date,_ template:String)->String {
        format.date(date,zone:calendar.timeZone,template:template)
    }

    private func select(_ day:Date?) {
        way.side=(day ?? calendar.startOfDay(for:now))<current ? -1:1
        request=nil
        failed=nil
        withTransaction(PagePassage.change(still:still,after:NSApp?.currentEvent?.type)) {selection=day}
    }
    private func show(hours:Bool) {
        guard hours != showsHours else{return}
        way.side=hours ? 1:-1
        withTransaction(PagePassage.change(still:still,after:NSApp?.currentEvent?.type)) {showsHours=hours}
    }
    private func move(_ count:Int) {
        guard let target=calendar.date(byAdding:.day,value:count,to:current) else{return}
        let week=StudyPage.monday(target,in:calendar)
        guard week<=StudyPage.monday(now,in:calendar) else{return}
        // The week of the first record is the last one on the way back.
        if week<StudyPage.monday(current,in:calendar),!StudyPage(current,at:now,archive:archive,live:live).earlier {return}
        select(target)
    }
    private func apply(_ request:Request,undo:Bool) {
        guard let desk,request.column.day==current else{return}
        failed=request.apply(to:desk,undo:undo)
    }

    var body:some View {
        let page=StudyPage(current,at:now,archive:archive,live:live)
        let column=page.days.first{$0.day==current} ?? page.days[0]
        let palette=palette ?? StudyPalette(archive)
        let labels=StudyShare.labels(column.pieces),shown=StudyShare.shown(chosen,in:labels)
        let item=Request(column:column,prior:archive.ledger?.cutoffs[column.day]?.last)
        let today=column.day==page.today,ends=ends(page),offer=offer(page,column)
        // From the day to its week to its topics. Each row answers one question. The letters and the shapes at the edge
        // stand 20 points from it on all four sides, so the lines of text begin a little earlier.
        VStack(alignment:.leading,spacing:0) {
            lead(page,column,item).frame(height:87,alignment:.top)
            controls(page).frame(height:28).padding(.top,10)
            chart(page,column,palette,shown).frame(width:StudyWeekChart.size.width,height:StudyWeekChart.size.height).padding(.top,2)
            // A day without topics leaves the place of their names empty.
            Group {
                if labels.isEmpty {Color.clear} else {
                    StudyLegend(shares:labels,palette:palette,
                                chosen:Binding(get:{chosen},set:{if let topic=$0 {bright=topic};chosen=$0}))
                }
            }.frame(height:24).padding(.top,1)
            HStack(spacing:0) {
                ZStack {
                    if note(page)==nil {week(page,shown,palette)} else if today {
                        Text(orbitText("Nova veya Ders Odak ile başla","Start with Nova or Study Focus")).cardText(.label)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
                options(column,item)
            }.frame(height:16)
        }.padding(.top,17).frame(width:StudyWeekChart.size.width).frame(width:WidgetSize.width,height:WidgetSize.square.height,alignment:.top)
            .background(InkColor.hex(CardLook.ground))
            .foregroundStyle(InkColor.hex(CardLook.text)).buttonStyle(CardPress()).lineLimit(1)
            .allowsHitTesting(desk != nil)
            .onChange(of:[item.column.day,item.prior]) {_,_ in failed=nil}
            .onChange(of:seen,initial:true) {_,seen in if seen {arrived=true}}
            .onKeyPress(.leftArrow) {move(-1);return .handled}
            .onKeyPress(.rightArrow) {move(1);return .handled}
            .onChange(of:[today,ends.earliest,ends.latest]) {_,now in
                focus=Self.spot(after:focus,today:now[0],earliest:now[1],latest:now[2])
            }
            .onChange(of:focus) {_,spot in marked=Self.marks(spot,already:marked,after:NSApp?.currentEvent?.type)}
            .keyboardPass($focus,when:offer) {$0 == .link ? offer==nil ? .goal:.link:nil}
            .alert(item:$request) { item in
                let value=item.column
                let day=date(value.day,"d MMMM y")
                let study=StudyTime.text(value.study)
                let all=value.total.map{StudyTime.text($0)} ?? orbitText("eksik geçmiş","incomplete history")
                let later=calendar.isDate(value.day,inSameDayAs:now) ? orbitText(" Onayladığın ana kadarki süre temizlenir, sonrası sayılmaya devam eder."," Time up to the moment you confirm is cleared. What follows still counts."):""
                return Alert(title:Text(orbitText(day+" sıfırlansın mı?","Reset "+day+"?")),
                             message:Text(orbitText("Net ders "+study+" · Tüm sayaçlar "+all+". Yalnızca karttaki toplamlar sıfırlanır. Oturumların geçmişte kalır.",
                                                    "Study "+study+" · All timers "+all+". Only the card totals reset. Your sessions stay in history.")+later),
                             primaryButton:.destructive(Text(orbitText("Günü sıfırla","Reset day"))){apply(item,undo:false)},
                             secondaryButton:.cancel(Text(orbitText("Vazgeç","Cancel"))))
            }
    }

    /// Both pages stand on the same ground. The plate of the switch and the page below it go the same way.
    private func chart(_ page:StudyPage,_ day:StudyColumn,_ palette:StudyPalette,_ topic:String?)->some View {
        ZStack {
            if showsHours {
                StudyHoursChart(hours:StudyPage.hours(of:day.day,at:now,archive:archive,live:live),
                                calendar:calendar,now:now,palette:palette,chosen:topic ?? bright,single:topic != nil,
                                cut:archive.ledger?.cutoffs[day.day]?.last,still:desk==nil)
                    .id(day.day).transition(PagePassage(way:way))
            } else {
                StudyWeekChart(page:page,selection:day.day,palette:palette,chosen:topic ?? bright,single:topic != nil,
                               note:note(page),settled:settled,still:desk==nil,way:way,select:{select($0)})
                    .transition(PagePassage(way:way))
            }
        }
    }
    private func lead(_ page:StudyPage,_ day:StudyColumn,_ item:Request)->some View {
        let progress=day.future ? nil:page.progress(day),today=day.day==page.today
        // Nobody knows the time of a day without a record. Zero would be a claim.
        let unknown=day.future || day.total==nil && day.study==0
        let name=(today ? orbitText("Bugün · ","Today · "):"")+date(day.day,"EEE d MMM")
        return HStack(alignment:.top,spacing:12) {
            VStack(alignment:.leading,spacing:0) {
                HStack(spacing:12) {
                    // The week below marks today and its date. Between the hours of a day nothing else says it.
                    Text(today && !showsHours ? orbitText("Bugün","Today"):name).cardText(.label).accessibilityLabel(name)
                    // It goes only after another control has the keyboard.
                    if !today || focus == .today {
                        Button {select(nil)} label:{Text(orbitText("Bugün","Today")).cardText(.label,mint).reach()}
                            .focused($focus,equals:.today).accessibilityLabel(orbitText("Bugüne dön","Back to today"))
                            .help(orbitText("Bugüne dön","Back to today")).transition(.opacity)
                    }
                }.frame(height:16)
                StudyFigure(seconds:unknown ? nil:day.study,settled:settled,still:still).frame(height:44).padding(.leading,-2).padding(.top,5)
                    .help(orbitText("Net ders süresi","Net study time"))
                    .accessibilityElement(children:.ignore)
                    .accessibilityLabel(orbitText("Net ders","Study time"))
                    .accessibilityValue(unknown ? orbitText("bilinmiyor","unknown"):StudyTime.spoken(day.study))
                detail(page,day,item,progress).cardText(.label,minimum:0.85).frame(height:16).padding(.top,6)
            }.frame(maxWidth:.infinity,alignment:.leading)
            Button {editsGoal=true} label:{
                StudyGoalRing(progress:progress,identity:"\(day.day.timeIntervalSince1970) \(page.goal ?? 0)",settled:settled,still:desk==nil)
                    .contentShape(Circle())
            }.focused($focus,equals:.goal).accessibilityLabel(orbitText("Günlük hedef","Daily goal"))
                .accessibilityValue(goalText(page,day,progress)).help(goalText(page,day,progress))
                .popover(isPresented:$editsGoal) {
                    StudyGoalEditor(current:page.goal,save:{desk?.changeStudyGoal($0) ?? false},close:{editsGoal=false})
                }.padding(.top,3)
        }
    }
    /// One line under the number: what matters most about this day, and what can be done about it.
    @ViewBuilder private func detail(_ page:StudyPage,_ day:StudyColumn,_ item:Request,_ progress:StudyGoalProgress?)->some View {
        if let retry {
            HStack(spacing:6) {
                Text(orbitText("Kaydedilemedi","Couldn’t save")).foregroundStyle(InkColor.hex(CardLook.caution))
                link(orbitText("Tekrar dene","Try again")) {if retry.undo {apply(retry.request,undo:true)} else {request=item}}
            }
        } else if day.future {
            Text(orbitText("Henüz başlamadı","Upcoming"))
        } else if day.reset {
            HStack(spacing:6) {
                Text(StudyWeekChart.resetNote(day,zone:calendar.timeZone)).monospacedDigit()
                link(orbitText("Geri al","Undo")) {apply(item,undo:true)}.disabled(!mayEdit).opacity(mayEdit ? 1:0.5)
            }
        } else if day.hasOthers,let total=day.total {
            HStack(spacing:6) {
                RoundedRectangle(cornerRadius:2.5).fill(StudyTopicInk.slate()).frame(width:9,height:9).accessibilityHidden(true)
                Text(orbitText("Tüm sayaçlarla \(StudyTime.text(total))","\(StudyTime.text(total)) with all timers")).monospacedDigit()
            }.help(orbitText("Gri bölüm Timer ve Pomodoro gibi diğer sayaçların eklediği süredir.","The grey part is time that other counters like Timer and Pomodoro add."))
        } else if day.total==nil {
            Text(day.study>0 ? orbitText("Diğer sayaçların geçmişi eksik","Other timers: incomplete history"):orbitText("Bu günden kayıt yok","No record of this day"))
        } else if let progress {
            Text(progress.reached ? orbitText("Günlük hedef tamam","Daily goal reached"):Self.missing(progress,over:day.day<page.today)).monospacedDigit()
        } else {
            link(orbitText("Günlük hedef koy","Set a daily goal")) {editsGoal=true}
        }
    }
    private func link(_ title:String,_ action:@escaping ()->Void)->some View {
        Button(action:action) {Text(title).foregroundStyle(mint).reach()}
            .focused($focus,equals:.link)
    }
    private enum Offer {case retry,undo,goal}
    /// The one thing that the line under the number offers, if it does.
    private func offer(_ page:StudyPage,_ day:StudyColumn)->Offer? {
        if retry != nil {return .retry}
        if day.future {return nil}
        if day.reset {return .undo}
        return day.hasOthers || day.total==nil || page.progress(day) != nil ? nil:.goal
    }
    /// The weeks where an arrow has no way to go.
    private func ends(_ page:StudyPage)->(earliest:Bool,latest:Bool) {
        (desk != nil && !page.earlier,page.days[0].day>=StudyPage.monday(now,in:calendar))
    }

    /// What the chart shows. Both belong to it, so both stand right above it.
    private func controls(_ page:StudyPage)->some View {
        let first=page.days[0].day,(earliest,latest)=ends(page)
        return HStack(spacing:0) {
            // The arrows keep their place while the dates change their width. One that comes to rest stays enabled
            // until the other has the keyboard, which a disabled control would drop.
            arrow(-7).disabled(earliest && focus != .back).opacity(earliest ? 0.3:1).padding(.leading,-8)
            arrow(7).disabled(latest && focus != .forth).opacity(latest ? 0.3:1)
            Text(Self.span(first,page.days[6].day,format:format,calendar:calendar)).cardText(.label,InkColor.hex(CardLook.text)).padding(.leading,6)
            Spacer(minLength:6)
            StudySwitch(hours:Binding(get:{showsHours},set:{show(hours:$0)}))
        }
    }
    /// Who has the keyboard when the way back to today goes or an arrow comes to rest: an arrow that leads somewhere.
    /// With a single week there is none, and the way back leaves it to the goal.
    static func spot(after focused:Spot?,today:Bool,earliest:Bool,latest:Bool)->Spot? {
        switch focused {
        case .today where today:earliest ? .goal:.back
        case .back where earliest && !latest:.forth
        case .forth where latest && !earliest:.back
        default:focused
        }
    }
    /// The mark goes along from one control to the other. The release of a key may be what moved it.
    static func marks(_ spot:Spot?,already:Bool,after event:NSEvent.EventType?)->Bool {
        spot != nil && (already || KeyboardMark.shows(true,after:event))
    }
    private func arrow(_ delta:Int)->some View {
        let spot:Spot=delta<0 ? .back:.forth
        return Button {move(delta)} label:{
            Image(systemName:delta<0 ? "chevron.left":"chevron.right")
                .font(.system(size:13,weight:.medium)).foregroundStyle(InkColor.hex(CardLook.quiet)).frame(width:24,height:28).contentShape(Rectangle())
        }.focused($focus,equals:spot).focusEffectDisabled()
            .accessibilityLabel(delta<0 ? orbitText("Önceki hafta","Previous week"):orbitText("Sonraki hafta","Next week"))
            .help(delta<0 ? orbitText("Önceki hafta","Previous week"):orbitText("Sonraki hafta","Next week"))
            .overlay {
                RoundedRectangle(cornerRadius:7,style:.continuous).strokeBorder(mint,lineWidth:2)
                    .opacity(marked && focus==spot ? 1:0).allowsHitTesting(false)
            }
    }
    /// An empty week says so once, in the place of its bars.
    private func note(_ page:StudyPage)->String? {
        guard !page.days.contains(where:{$0.nonempty || $0.study>0}) else {return nil}
        return archive.sessions.isEmpty ? orbitText("İlk oturumun burada görünecek","Your first session will show up here")
            : orbitText("Bu haftadan kayıt yok","Nothing recorded this week")
    }
    /// Nothing is left of a day that is over. What was missing stays missing.
    static func missing(_ progress:StudyGoalProgress,over:Bool)->String {
        let left=StudyTime.text(progress.left)
        return over ? orbitText("Hedeften \(left) eksik","\(left) short of your goal"):orbitText("Hedefe \(left) kaldı","\(left) to your goal")
    }
    private func goalText(_ page:StudyPage,_ day:StudyColumn,_ progress:StudyGoalProgress?)->String {
        guard let goal=page.goal else{return orbitText("Günlük hedef belirle","Set a daily goal")}
        let whole=format.duration(minutes:goal)
        guard let progress else{return orbitText("Günlük hedef ","Daily goal ")+whole}
        if progress.reached {return orbitText("Günlük hedef tamamlandı · ","Daily goal reached · ")+whole}
        return Self.missing(progress,over:day.day<page.today)+" · "+whole
    }
    /// The week in one sentence, its time apart because that is what the eye looks for. A past week is not this one.
    static func sentence(_ total:StudyWeekTotal,present:Bool,topic:Bool)->(time:String,rest:String) {
        let time=StudyTime.figures(total.study).map{$0.figure+" "+$0.unit}.joined(separator:" ")
        let span=topic ? "":present ? orbitText(" bu hafta"," this week"):orbitText(" toplam"," in total")
        guard let average=total.average,average>=60 else{return (time,span)}
        return (time,span+orbitText(" · günde \(StudyTime.text(average))"," · \(StudyTime.text(average)) a day"))
    }
    /// A chosen topic takes the place of the week, so its figures never pass for all of it.
    private func week(_ page:StudyPage,_ topic:String?,_ palette:StudyPalette)->some View {
        let total=page.week(of:topic)
        let name=page.days.flatMap(\.pieces).first{StudyTopic.id($0.topic)==topic}?.topic
        let best=total.best.map{orbitText("En verimli gün: ","Best day: ")+date($0.day,"EEE d MMM")+" · "+StudyTime.text(total.record)}
        let words=Self.sentence(total,present:page.days[0].day==StudyPage.monday(now,in:calendar),topic:topic != nil)
        return HStack(spacing:5) {
            if topic != nil {
                StudyDot(slot:palette[name],size:8)
                Snug(limit:96) {Text(verbatim:StudyTopic.title(name)).truncationMode(.tail)}
            }
            (Text(verbatim:words.time).foregroundStyle(InkColor.hex(CardLook.text))+Text(verbatim:words.rest)).layoutPriority(1)
        }.cardText(.label,minimum:0.85)
            .contentTransition(still ? .identity:.number)
            .animation(CardLook.motion(.change,reduced:still),value:topic)
            .help(best ?? "")
            .accessibilityElement(children:.combine).accessibilityHint(best ?? "")
    }

    private var mayEdit:Bool {desk.map{$0.writable && ($0.failure==nil || $0.saveIssue?.canRetry == true)} ?? true}
    /// The same menu in the same place on every day. A reset is rare and never stands next to what is used daily.
    private func options(_ day:StudyColumn,_ item:Request)->some View {
        Menu {
            Button(orbitText("Geçmişi aç","Open history"),systemImage:"clock.arrow.circlepath") {desk?.showFocusHistory(on:day.day)}.disabled(day.future)
            Button(archive.goal==nil ? orbitText("Günlük hedef koy…","Set a daily goal…"):orbitText("Günlük hedefi değiştir…","Change the daily goal…"),systemImage:"target") {editsGoal=true}
            if day.reset {Button(orbitText("Sıfırlamayı geri al","Undo reset"),systemImage:"arrow.uturn.backward") {apply(item,undo:true)}.disabled(!mayEdit)}
            Divider()
            Button(orbitText("Günü sıfırla…","Reset day…"),systemImage:"arrow.counterclockwise",role:.destructive) {request=item}
                .disabled(!day.nonempty || !mayEdit)
        } label:{
            Image(systemName:"ellipsis").font(.system(size:14,weight:.semibold)).foregroundStyle(InkColor.hex(overOptions ? CardLook.text:CardLook.quiet))
                .frame(width:32,height:24)
                .background(InkColor.hex(CardLook.raised).opacity(overOptions ? 1:0),in:RoundedRectangle(cornerRadius:8,style:.continuous))
                .contentShape(Rectangle())
        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            // The dots end at the edge of the text. The place around them goes beyond it.
            .padding(.horizontal,-8).padding(.vertical,-4)
            .onHover {overOptions=$0}.animation(CardLook.motion(.press,reduced:still),value:overOptions)
            .accessibilityLabel(orbitText("Gün seçenekleri","Day options")).help(orbitText("Gün seçenekleri","Day options"))
    }
}

/// The one large number of the card. Its units step back, so the figures read at a glance.
private struct StudyFigure:View {
    let seconds:Double?
    /// Until then every digit stands at zero. They roll to their places once.
    let settled:Bool
    let still:Bool
    var body:some View {
        let parts=seconds.map(StudyTime.figures) ?? [("–","")]
        HStack(alignment:.firstTextBaseline,spacing:3) {
            ForEach(parts.indices,id:\.self) { index in
                RollingDigits(text:settled ? parts[index].figure:String(parts[index].figure.map{$0.isNumber ? "0":$0}),height:44,still:still)
                    .cardText(.hero,InkColor.hex(seconds==nil ? CardLook.faint:CardLook.text),minimum:1)
                Text(verbatim:parts[index].unit).font(.system(size:17,weight:.medium)).foregroundStyle(InkColor.hex(CardLook.quiet)).padding(.trailing,6)
            }
        }.fixedSize()
    }
}

/// Week or hours. The plate slides to the chosen side.
private struct StudySwitch:View {
    @Binding var hours:Bool
    private let side:CGFloat=57
    var body:some View {
        HStack(spacing:0) {
            part(orbitText("Hafta","Week"),false)
            part(orbitText("Saatler","Hours"),true)
        }.background(alignment:.leading) {
            RoundedRectangle(cornerRadius:7,style:.continuous).fill(InkColor.hex(CardLook.active)).frame(width:side,height:24)
                .offset(x:hours ? side:0)
        }.padding(2).background(InkColor.hex(CardLook.raised),in:RoundedRectangle(cornerRadius:9,style:.continuous))
    }
    private func part(_ title:String,_ value:Bool)->some View {
        Button {hours=value} label:{
            Text(title).font(.system(size:12,weight:.medium)).foregroundStyle(InkColor.hex(hours==value ? CardLook.text:CardLook.quiet))
                .minimumScaleFactor(0.85).padding(.horizontal,3).frame(width:side,height:24).contentShape(Rectangle())
        }.accessibilityAddTraits(hours==value ? .isSelected:[])
    }
}

extension View {
    /// Makes a word as easy to hit as a button without moving what stands around it.
    fileprivate func reach()->some View {
        padding(.horizontal,6).padding(.vertical,5).contentShape(Rectangle()).padding(.horizontal,-6).padding(.vertical,-5)
    }
}
