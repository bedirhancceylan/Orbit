import SwiftUI

/// Production and catalog use exactly the same composition. A preview owns
/// only fictional dates and local durations, with no Desktop or file handle.
struct StudyWeekCard:View {
    let now:Date
    let archive:FocusArchive
    let live:[StudySpan]
    let desk:Desktop?
    var palette:StudyPalette?=nil
    @State var chosen:String?
    /// Stays while the week brightens again, so no part changes its place in between.
    @State private var bright:String?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var selection:Date?
    @State private var request:Request?
    @State private var saveFailed=false
    @State var showsHours=false
    @State private var editsGoal=false
    private let blue=Color.rgb(0x79cdff)
    private let mint=Color.rgb(0x77ead2)
    private let lavender=Color.rgb(0xd2c5ff)
    private var calendar:Calendar {archive.calendar}
    private var current:Date {selection ?? calendar.startOfDay(for:now)}
    private var format:OrbitFormat {.current}

    struct Request:Identifiable {
        let id=UUID()
        let column:StudyColumn
        let prior:Date?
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
        request=nil
        saveFailed=false
        selection=day
    }
    private func move(_ count:Int) {
        if let target=calendar.date(byAdding:.day,value:count,to:current),
           StudyPage.monday(target,in:calendar)<=StudyPage.monday(now,in:calendar) {
            select(target)
        }
    }
    private func apply(_ request:Request,undo:Bool) {
        guard let desk,request.column.day==current else{return}
        saveFailed = !desk.changeStudyDay(current,undo:undo,expected:request.prior)
    }

    var body:some View {
        let page=StudyPage(current,at:now,archive:archive,live:live)
        let column=page.days.first{$0.day==current} ?? page.days[0]
        let palette=palette ?? StudyPalette(archive)
        let labels=StudyShare.labels(column.pieces),shown=StudyShare.shown(chosen,in:labels)
        VStack(spacing:0) {
            header(page).frame(height:28)
            ZStack {
                if showsHours {
                    StudyHoursChart(hours:StudyPage.hours(of:column.day,at:now,archive:archive,live:live),
                                    calendar:calendar,now:now,palette:palette,chosen:shown ?? bright,single:shown != nil,still:desk==nil).id(column.day)
                        .transition(.opacity)
                } else {
                    StudyWeekChart(page:page,selection:column.day,palette:palette,chosen:shown ?? bright,single:shown != nil,select:{select($0)}).transition(.opacity)
                }
            }.frame(width:StudyWeekChart.size.width,height:StudyWeekChart.size.height).padding(.top,2)
            caption(page,column).frame(height:26).padding(.top,2)
            summary(page,column).frame(height:42).padding(.top,3)
            week(page,shown,palette).frame(height:31).padding(.top,4)
            Group {
                if labels.isEmpty {actions(column)} else {legend(column,labels,palette)}
            }.frame(height:28).padding(.top,6)
        }.frame(width:WidgetSize.width,height:WidgetSize.square.height).background(Color.rgb(0x090a0d))
            .foregroundStyle(.white).buttonStyle(.plain).lineLimit(1)
            .allowsHitTesting(desk != nil)
            .onKeyPress(.leftArrow) {move(-1);return .handled}
            .onKeyPress(.rightArrow) {move(1);return .handled}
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

    private func header(_ page:StudyPage)->some View {
        let first=page.days[0].day,last=page.days[6].day
        let title=Self.span(first,last,format:format,calendar:calendar)
        return HStack(spacing:3) {
            arrow(-7)
            Text(title).font(.system(size:15,weight:.bold)).minimumScaleFactor(0.72).monospacedDigit()
                .frame(maxWidth:.infinity)
            arrow(7).disabled(first>=StudyPage.monday(now,in:calendar))
                .opacity(first>=StudyPage.monday(now,in:calendar) ? 0.35:1)
            Spacer(minLength:6)
            Button {select(nil)} label:{
                Text(orbitText("Bugün","Today")).font(.system(size:12,weight:.semibold))
                    .frame(width:63,height:26).foregroundStyle(mint).background(mint.opacity(0.12),in:Capsule())
            }
        }.frame(width:276)
    }
    private func arrow(_ delta:Int)->some View {
        Button {move(delta)} label:{
            Image(systemName:delta<0 ? "chevron.left":"chevron.right")
                .font(.system(size:13,weight:.semibold)).frame(width:30,height:30).contentShape(Rectangle())
        }.accessibilityLabel(delta<0 ? orbitText("Önceki hafta","Previous week"):orbitText("Sonraki hafta","Next week"))
    }
    /// The key under the chart. The day says something more important in the same place.
    private func caption(_ page:StudyPage,_ day:StudyColumn)->some View {
        HStack(spacing:6) {
            VStack(alignment:.leading,spacing:0) {
                Text(date(day.day,"EEE d MMM")).font(.system(size:13,weight:.semibold))
                Group {
                    if saveFailed {Text(orbitText("Kaydedilemedi","Couldn’t save")).foregroundStyle(.orange)}
                    else if day.future {Text(orbitText("Henüz başlamadı","Upcoming"))}
                    else if day.reset {Text(StudyWeekChart.resetNote(day,zone:calendar.timeZone)).monospacedDigit().foregroundStyle(mint)}
                    else if day.total==nil {Text(orbitText("Eksik geçmiş","Incomplete history"))}
                    else if showsHours ? day.hasOthers:page.days.contains(where:\.hasOthers) {
                        HStack(spacing:5) {
                            Canvas {context,size in
                                context.clip(to:Path(roundedRect:CGRect(origin:.zero,size:size),cornerRadius:2.5))
                                StudyTopicInk.others(in:CGRect(origin:.zero,size:size),with:context)
                            }.frame(width:9,height:9).accessibilityHidden(true)
                            Text(orbitText("Diğer sayaçlar","Other timers"))
                        }
                    }
                }.font(.system(size:11,weight:.medium)).foregroundStyle(.white.opacity(0.72))
            }.minimumScaleFactor(0.8)
            Spacer(minLength:4)
            SystemSegments(left:orbitText("Hafta","Week"),right:orbitText("Saatler","Hours"),second:$showsHours)
                .frame(width:138)
        }.frame(width:272)
    }
    private func summary(_ page:StudyPage,_ day:StudyColumn)->some View {
        let progress=day.future ? nil:page.progress(day)
        return HStack(spacing:8) {
            metric(orbitText("Net ders","Study time"),day.future ? nil:day.study,blue)
            metric(orbitText("Tüm sayaçlar","All timers"),day.total,lavender)
            Button {editsGoal=true} label:{
                StudyGoalRing(progress:progress,identity:"\(day.day.timeIntervalSince1970) \(page.goal ?? 0)",still:desk==nil)
                    .contentShape(Circle())
            }.accessibilityLabel(orbitText("Günlük hedef","Daily goal"))
                .accessibilityValue(goalText(page,progress)).help(goalText(page,progress))
                .popover(isPresented:$editsGoal) {
                    StudyGoalEditor(current:page.goal,save:{desk?.changeStudyGoal($0) ?? false},close:{editsGoal=false})
                }
        }.frame(width:272)
    }
    private func goalText(_ page:StudyPage,_ progress:StudyGoalProgress?)->String {
        guard let goal=page.goal else{return orbitText("Günlük hedef belirle","Set a daily goal")}
        let whole=format.duration(minutes:goal)
        guard let progress else{return orbitText("Günlük hedef ","Daily goal ")+whole}
        if progress.reached {return orbitText("Günlük hedef tamamlandı · ","Daily goal reached · ")+whole}
        return orbitText("Hedefe \(StudyTime.text(progress.left)) kaldı · \(whole)","\(StudyTime.text(progress.left)) to your goal · \(whole)")
    }
    private func week(_ page:StudyPage,_ topic:String?,_ palette:StudyPalette)->some View {
        let total=page.week(of:topic)
        let name=page.days.flatMap(\.pieces).first{StudyTopic.id($0.topic)==topic}?.topic
        return HStack(spacing:0) {
            // One topic gives the strip its name. Its figures never pass for the whole week.
            fact(topic==nil ? orbitText("Hafta","Week"):StudyTopic.title(name),StudyTime.text(total.study),mark:topic==nil ? nil:StudyDot(slot:palette[name],size:7))
            Rectangle().fill(.white.opacity(0.14)).frame(width:1,height:20)
            fact(orbitText("Günlük ortalama","Daily average"),total.average.map{StudyTime.text($0)} ?? "—")
            Rectangle().fill(.white.opacity(0.14)).frame(width:1,height:20)
            fact(orbitText("En verimli gün","Best day"),total.best.map{date($0.day,"EEE")+" · "+StudyTime.text(total.record)} ?? "—")
        }.frame(width:284).background(.white.opacity(0.055),in:RoundedRectangle(cornerRadius:12,style:.continuous))
    }
    private func fact(_ title:String,_ value:String,mark:StudyDot?=nil)->some View {
        VStack(spacing:1) {
            HStack(spacing:4) {
                mark
                Text(title).font(.system(size:10.5,weight:.medium)).foregroundStyle(.white.opacity(0.7))
            }
            Text(value).font(.system(size:12.5,weight:.semibold,design:.rounded)).monospacedDigit()
                .contentTransition(reduced ? .identity:.numericText())
                .animation(reduced ? nil:.easeOut(duration:0.18),value:value)
        }.minimumScaleFactor(0.68).padding(.horizontal,5).frame(maxWidth:.infinity).frame(height:31)
            .accessibilityElement(children:.combine)
    }
    private func metric(_ title:String,_ value:Double?,_ color:Color)->some View {
        VStack(alignment:.leading,spacing:2) {
            Text(title).font(.system(size:12,weight:.semibold)).foregroundStyle(color)
            Text(value.map{StudyTime.text($0)} ?? "—")
                .font(.system(size:20,weight:.semibold,design:.rounded)).monospacedDigit()
                .minimumScaleFactor(0.6).contentTransition(reduced ? .identity:.numericText())
                .animation(reduced ? nil:.easeOut(duration:0.18),value:value.map{Int($0)})
        }.frame(maxWidth:.infinity,alignment:.leading).accessibilityElement(children:.combine)
    }

    private func legend(_ day:StudyColumn,_ labels:[StudyShare],_ palette:StudyPalette)->some View {
        let mayEdit=desk.map{$0.writable && ($0.failure==nil || $0.saveIssue?.canRetry == true)} ?? true
        let item=Request(column:day,prior:archive.ledger?.cutoffs[day.day]?.last)
        return HStack(spacing:4) {
            StudyLegend(shares:labels,palette:palette,
                        chosen:Binding(get:{chosen},set:{if let topic=$0 {bright=topic};chosen=$0}))
            Menu {
                Button(orbitText("Geçmişi aç","Open history"),systemImage:"clock.arrow.circlepath") {desk?.showFocusHistory(on:day.day)}
                if day.reset {Button(orbitText("Sıfırlamayı geri al","Undo reset"),systemImage:"arrow.uturn.backward") {apply(item,undo:true)}.disabled(!mayEdit)}
                Divider()
                Button(orbitText("Günü sıfırla…","Reset day…"),systemImage:"arrow.counterclockwise",role:.destructive) {request=item}
                    .disabled(!day.nonempty || !mayEdit)
            } label:{
                Image(systemName:"ellipsis").font(.system(size:14,weight:.bold)).frame(width:32,height:28)
                    .background(.white.opacity(0.09),in:Capsule()).contentShape(Capsule())
            }.menuStyle(.button).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel(orbitText("Gün seçenekleri","Day options")).help(orbitText("Gün seçenekleri","Day options"))
        }.frame(width:276)
    }

    private func actions(_ day:StudyColumn)->some View {
        let mayEdit=desk.map{$0.writable && ($0.failure==nil || $0.saveIssue?.canRetry == true)} ?? true
        let item=Request(column:day,prior:archive.ledger?.cutoffs[day.day]?.last)
        return HStack(spacing:6) {
            Button {desk?.showFocusHistory(on:day.day)} label:{
                Label(orbitText("Geçmiş","History"),systemImage:"clock.arrow.circlepath")
                    .frame(maxWidth:.infinity).frame(height:28).background(.white.opacity(0.09),in:Capsule())
            }.disabled(day.future)
            if day.reset {
                Button {apply(item,undo:true)} label:{
                    Label(orbitText("Geri al","Undo"),systemImage:"arrow.uturn.backward")
                        .frame(maxWidth:.infinity).frame(height:28).background(mint.opacity(0.12),in:Capsule())
                }.foregroundStyle(mint).disabled(!mayEdit)
            }
            Button {request=item} label:{
                Text(saveFailed ? orbitText("Tekrar dene","Retry"):orbitText("Günü sıfırla","Reset day"))
                    .frame(maxWidth:.infinity).frame(height:28).background(.white.opacity(0.09),in:Capsule())
            }.foregroundStyle(Color.rgb(0xffb3a7)).disabled(!day.nonempty || !mayEdit)
        }.frame(width:274).font(.system(size:12,weight:.semibold)).minimumScaleFactor(0.72)
    }
}
