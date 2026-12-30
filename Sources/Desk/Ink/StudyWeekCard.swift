import SwiftUI

/// Production and catalog use exactly the same composition. A preview owns
/// only fictional dates and local durations, with no Desktop or file handle.
struct StudyWeekCard:View {
    let now:Date
    let archive:FocusArchive
    let live:[StudySpan]
    let desk:Desktop?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var selection:Date?
    @State private var request:Request?
    @State private var saveFailed=false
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
        let now=Date(timeIntervalSince1970:1_798_986_600)
        var archive=FocusArchive(timeZone:"GMT")
        let cal=archive.calendar
        let start=StudyPage.monday(now,in:cal)
        var ledger=StudyLedger(since:start)
        for (i,m) in [48,105,79,140,58,35,95].enumerated() {
            let day=cal.date(byAdding:.day,value:i,to:start)!
            let a=day+8*3600
            let id=UUID()
            let span=StudySpan(start:a,end:a+Double(m*60))
            archive.sessions[id]=FocusEntry(id:id,widget:id,label:"",started:a,spans:[span],completed:true)
            ledger.other[day]=[StudySpan(start:span.end,end:span.end+Double([20,40,16,25,19,12,30][i]*60))]
        }
        archive.ledger=ledger
        return Self(now:now,archive:archive,live:[],desk:nil)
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
        VStack(spacing:0) {
            header(page).frame(height:30)
            StudyWeekChart(page:page,selection:column.day,select:{select($0)})
                .frame(width:284,height:140)
            summary(column).frame(height:80)
            actions(column).frame(height:34)
        }.frame(width:320,height:320).background(Color.rgb(0x090a0d))
            .foregroundStyle(.white).buttonStyle(.plain).lineLimit(1)
            .allowsHitTesting(desk != nil)
            .onKeyPress(.leftArrow) {move(-1);return .handled}
            .onKeyPress(.rightArrow) {move(1);return .handled}
            .alert(item:$request) { item in
                let value=item.column
                let day=date(value.day,"d MMMM y")
                let study=StudyTime.text(value.study)
                let all=value.total.map{StudyTime.text($0)} ?? orbitText("eksik geçmiş","incomplete history")
                return Alert(title:Text(orbitText(day+" sıfırlansın mı?","Reset "+day+"?")),
                             message:Text(orbitText("Net ders "+study+" · Tüm sayaçlar "+all+". Yalnızca karttaki toplamlar sıfırlanır. Oturumların geçmişte kalır.",
                                                    "Study "+study+" · All timers "+all+". Only the card totals reset. Your sessions stay in history.")),
                             primaryButton:.destructive(Text(orbitText("Günü sıfırla","Reset day"))){apply(item,undo:false)},
                             secondaryButton:.cancel(Text(orbitText("Vazgeç","Cancel"))))
            }
    }

    private func header(_ page:StudyPage)->some View {
        let first=page.days[0].day,last=page.days[6].day
        let same=calendar.isDate(first,equalTo:last,toGranularity:.month)
        let title=date(first,same ? "d":"d MMM")+" – "+date(last,"d MMM")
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
    private func summary(_ day:StudyColumn)->some View {
        VStack(spacing:5) {
            HStack {
                Text(date(day.day,"EEE d MMM y")).fontWeight(.medium)
                Spacer(minLength:3)
                if saveFailed {Text(orbitText("Kaydedilemedi","Couldn’t save")).foregroundStyle(.orange)}
                else if day.future {Text(orbitText("Henüz başlamadı","Upcoming"))}
                else if day.reset {Text(orbitText("Kartta sıfırlandı","Card reset")).foregroundStyle(mint)}
                else if day.total==nil {Text(orbitText("Eksik geçmiş","Incomplete history"))}
            }.font(.system(size:12)).minimumScaleFactor(0.72).foregroundStyle(.white.opacity(0.72))
            HStack(spacing:8) {
                metric(orbitText("Net ders","Study time"),day.future ? nil:day.study,blue)
                Spacer(minLength:1)
                metric(orbitText("Tüm sayaçlar","All timers"),day.total,lavender)
            }
        }.frame(width:270)
    }
    private func metric(_ title:String,_ value:Double?,_ color:Color)->some View {
        VStack(alignment:.leading,spacing:2) {
            Text(title).font(.system(size:12,weight:.semibold)).foregroundStyle(color)
            Text(value.map{StudyTime.text($0)} ?? "—")
                .font(.system(size:21,weight:.semibold,design:.rounded)).monospacedDigit()
                .minimumScaleFactor(0.64).contentTransition(reduced ? .identity:.numericText())
                .animation(reduced ? nil:.easeOut(duration:0.18),value:value.map{Int($0)})
        }.frame(width:125,alignment:.leading).accessibilityElement(children:.combine)
    }

    private func actions(_ day:StudyColumn)->some View {
        let mayEdit=desk.map{$0.writable && ($0.failure==nil || $0.saveIssue?.canRetry == true)} ?? true
        let item=Request(column:day,prior:archive.ledger?.cutoffs[day.day]?.last)
        return HStack(spacing:6) {
            Button {desk?.showFocusHistory(on:day.day)} label:{
                Label(orbitText("Geçmiş","History"),systemImage:"clock.arrow.circlepath")
                    .frame(maxWidth:.infinity).frame(height:32).background(.white.opacity(0.09),in:Capsule())
            }.disabled(day.future)
            if day.reset {
                Button {apply(item,undo:true)} label:{
                    Label(orbitText("Geri al","Undo"),systemImage:"arrow.uturn.backward")
                        .frame(maxWidth:.infinity).frame(height:32).background(mint.opacity(0.12),in:Capsule())
                }.foregroundStyle(mint).disabled(!mayEdit)
            }
            Button {request=item} label:{
                Text(saveFailed ? orbitText("Tekrar dene","Retry"):orbitText("Günü sıfırla","Reset day"))
                    .frame(maxWidth:.infinity).frame(height:32).background(.white.opacity(0.09),in:Capsule())
            }.foregroundStyle(Color.rgb(0xffb3a7)).disabled(!day.nonempty || !mayEdit)
        }.frame(width:274).font(.system(size:12,weight:.semibold)).minimumScaleFactor(0.72)
    }
}
