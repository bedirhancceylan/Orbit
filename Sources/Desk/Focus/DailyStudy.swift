import SwiftUI
import Engine
import AppKit

private final class StudyHistoryPanel:NSPanel {
    override func cancelOperation(_ sender:Any?) {performClose(nil)}
}

extension Desktop {
    @MainActor func showFocusHistory() {showFocusHistory(on:nil)}
    @MainActor func showFocusHistory(on day:Date?) {
        guard !quitting else{return}
        if placement != nil {interruptPlacement()}
        closeHub()
        if historyWindow==nil {
            let panel=StudyHistoryPanel(contentRect:CGRect(origin:.zero,size:FocusHistory.size),
                styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
            panel.title=orbitText("Orbit · Çalışma geçmişi","Orbit · Study history")
            panel.isReleasedWhenClosed=false
            panel.hidesOnDeactivate=false
            panel.delegate=self
            let host=NSHostingView(rootView:FocusHistory(store:focus,canEdit:writable,undoDay:{[weak self] date in
                guard let self else{return}
                self.changeStudyDay(date,undo:true,expected:self.focus.archive.ledger?.cutoffs[date]?.last)
            },languageChanged:{ [weak panel] in
                panel?.title=orbitText("Orbit · Çalışma geçmişi","Orbit · Study history")
            }))
            host.sizingOptions=[]
            panel.contentView=host
            panel.center()
            historyWindow=panel
        }
        if let day {focus.historyDate=day}
        NSApp.activate(ignoringOtherApps:true)
        if historyWindow?.isMiniaturized==true {historyWindow?.deminiaturize(nil)}
        historyWindow?.makeKeyAndOrderFront(nil)
    }
}

enum StudyTime {
    static func subsecond(_ seconds:Double)->Bool {seconds>0 && seconds<1}
    static func text(_ seconds:Double,exact:Bool=false) -> String {
        if subsecond(seconds) {return orbitText("<1 sn","<1 sec")}
        let s=max(0,Int(seconds.rounded(.down)))
        if exact {return String(format:"%d:%02d:%02d",s/3600,s/60%60,s%60)}
        if s>=60 {return OrbitFormat.current.duration(minutes:s/60)}
        return "\(s) "+orbitText("sn","sec")
    }
    static func spoken(_ seconds:Double,exact:Bool=false)->String {
        subsecond(seconds) ? orbitText("Bir saniyeden az","Less than one second"):text(seconds,exact:exact)
    }
    /// For small labels. Turkish units are short already.
    static func short(_ seconds:Double)->String {
        let minutes=Int(max(0,seconds))/60
        guard OrbitFormat.current.english,minutes>0 else{return text(seconds)}
        return [minutes/60>0 ? "\(minutes/60)h":nil,minutes%60>0 ? "\(minutes%60)m":nil].compactMap{$0}.joined(separator:" ")
    }
    /// The figures and their units apart, for one large number.
    static func figures(_ seconds:Double)->[(figure:String,unit:String)] {
        if subsecond(seconds) {return [("<1",orbitText("sn","sec"))]}
        let s=max(0,Int(seconds.rounded(.down)))
        if s>0,s<60 {return [(String(s),orbitText("sn","sec"))]}
        let hours=s/3600,minutes=s/60%60
        return (hours>0 ? [(String(hours),orbitText("sa","h"))]:[])+(minutes>0 || hours==0 ? [(String(minutes),orbitText("dk","min"))]:[])
    }
    // A positive fraction is a display hint. Leaving the field untouched
    // commits a name-only change without serializing the rounded duration.
    static func input(_ seconds:Double)->String {
        subsecond(seconds) ? "":text(seconds,exact:true)
    }
}

struct FocusHistory:View {
    static let size=CGSize(width:510,height:550)
    nonisolated static func tally(topics:Int,sessions:Int)->String {
        let left=topics==1 ? "1 topic":"\(topics) topics"
        let right=sessions==1 ? "1 session":"\(sessions) sessions"
        return topics==0 ? right:left+"  ·  "+right
    }
    @ObservedObject var store:FocusStore
    var canEdit=true
    var undoDay:((Date)->Void)?=nil
    var languageChanged:(()->Void)?
    @State private var selection:Date?
    @State private var showingCalendar=false
    @State private var sessions=false
    @Environment(\.colorScheme) private var scheme
    private var dark:Bool {scheme == .dark}
    private var accent:Color {Color.rgb(dark ? 0x9b9aff:0x514adc)}
    private var calendar:Calendar {
        var calendar=store.archive.calendar
        calendar.firstWeekday=OrbitFormat.current.firstWeekday
        return calendar
    }

    var body:some View {
        TimelineView(.periodic(from:.now,by:store.light == .work ? 1:60)) { _ in
            let today=calendar.startOfDay(for:store.now())
            let date=min(today,selection ?? store.historyDate ?? today)
            let page=store.week(containing:date)
            let totals=store.day(date)
            let rows=store.entries(on:date)
            VStack(spacing:16) {
                navigation(date,today)
                overview(page,date,totals,rows.count)
                if store.archive.ledger?.cutoffs[date]?.last != nil {
                    HStack {
                        Text(orbitText("Bu gün kartta sıfırlandı","Reset on this card"))
                        Spacer()
                        if let undoDay {Button(orbitText("Geri al","Undo")){undoDay(date)}.disabled(!canEdit)}
                    }.font(.caption)
                }
                HStack {
                    Picker("",selection:$sessions) {
                        Text(orbitText("Konular","Topics")).tag(false)
                        Text(orbitText("Oturumlar","Sessions")).tag(true)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:201)
                    Spacer()
                    if date==today && store.light == .work {
                        Label(orbitText("Çalışılıyor","Studying"),systemImage:"circle.fill")
                            .font(.caption.weight(.medium)).foregroundStyle(dark ? .mint:.teal)
                    }
                }
                if sessions {
                    sessionList(rows).id(date)
                } else {
                    topicList(totals).id(date)
                }
                HStack(spacing:5) {
                    Image(systemName:"lock.fill")
                    Text(orbitText("Konular yalnızca bu Mac’te","Topics stay on this Mac"))
                    Spacer()
                    Text(store.archive.timeZone)
                }.lineLimit(1).font(.caption).foregroundStyle(.secondary)
            }.padding(20)
        }
        .environment(\.timeZone,calendar.timeZone)
        .environment(\.calendar,calendar)
        .environment(\.locale,OrbitFormat.current.locale)
        .onReceive(store.$historyDate) {day in if let day {selection=day}}
        .onDisappear {store.historyDate=nil}
        .onChange(of:OrbitFormat.current) {_,_ in languageChanged?()}
        .frame(width:Self.size.width,height:Self.size.height)
        .background(Color.rgb(dark ? 0x161722 : 0xf6f7fc))
    }

    private func choose(_ date:Date,_ today:Date) {
        let day=calendar.startOfDay(for:date)
        selection=day>=today ? nil:day
    }
    private func navigation(_ date:Date,_ today:Date) -> some View {
        HStack(spacing:10) {
            Button {showingCalendar.toggle()} label:{
                HStack(spacing:8){
                    Image(systemName:"calendar").foregroundStyle(accent)
                    Text(OrbitFormat.current.date(date,zone:calendar.timeZone,template:"EEEE d MMMM yyyy"))
                        .lineLimit(1).minimumScaleFactor(0.78)
                    Image(systemName:"chevron.down").font(.caption).foregroundStyle(.secondary)
                }.font(.system(size:17,weight:.semibold,design:.rounded))
            }.buttonStyle(.plain)
                .help(orbitText("Tarih seç","Choose date"))
                .popover(isPresented:$showingCalendar) {
                    DatePicker("",selection:Binding(get:{date},set:{choose($0,today);showingCalendar=false}),
                               in:...store.now(),displayedComponents:.date)
                        .labelsHidden().datePickerStyle(.graphical).padding()
                }
            Spacer(minLength:0)
            Button(orbitText("Bugün","Today")) {selection=nil}.disabled(date==today)
            ForEach([-1,1],id:\.self) {delta in
                Button {
                    if let day=calendar.date(byAdding:.day,value:delta,to:date) {choose(day,today)}
                } label:{
                    Image(systemName:delta<0 ? "chevron.left":"chevron.right")
                }.disabled(delta>0 && date>=today)
                    .accessibilityLabel(delta<0 ? orbitText("Önceki gün","Previous day"):orbitText("Sonraki gün","Next day"))
            }
        }.frame(height:26)
    }

    private func overview(_ page:FocusWeek,_ date:Date,_ totals:[String:Double],_ count:Int)->some View {
        let values=page.dates.map { day in
            (day==page.today ? store.day(day):page.totals[day] ?? [:]).values.reduce(0,+)
        }
        let maximum=max(1,values.max() ?? 0)
        let total=totals.values.reduce(0,+)
        let now=store.now(),palette=store.palette()
        let first=page.dates.first ?? date
        let spans=StudyPage.topics(store.report(),from:first,to:min(now,calendar.date(byAdding:.day,value:7,to:first) ?? now))
        let topics=totals.keys.filter{StudyTopic.named($0) != nil}.count
        return VStack(spacing:12) {
            HStack(alignment:.center) {
                VStack(alignment:.leading,spacing:2) {
                    Text(orbitText("Net çalışma","Net study time")).font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    Text(StudyTime.text(total)).font(.system(size:30,weight:.bold,design:.rounded)).monospacedDigit()
                        .help(StudyTime.text(total,exact:true))
                        .accessibilityLabel(StudyTime.spoken(total))
                }
                Spacer()
                Text(orbitText((topics>0 ? "\(topics) konu  ·  ":"")+"\(count) tur",Self.tally(topics:topics,sessions:count)))
                    .font(.callout.weight(.medium)).foregroundStyle(.secondary)
            }
            HStack(alignment:.bottom,spacing:6) {
                ForEach(Array(page.dates.enumerated()),id:\.element) {i,day in
                    let selected=day==date
                    let value=values[i]
                    let end=min(now,calendar.date(byAdding:.day,value:1,to:day) ?? now)
                    let parts=StudyPart.of(StudyPiece.pieces(spans,from:day,to:end),palette:palette)
                    Button {choose(day,page.today)} label:{
                        VStack(spacing:6) {
                            ZStack(alignment:.bottom) {
                                RoundedRectangle(cornerRadius:5,style:.continuous).fill(.primary.opacity(0.06)).frame(height:50)
                                // The same parts and colours as on the study card.
                                StudyStack(parts:parts).frame(height:value>0 ? max(4,50*value/maximum):0)
                                    .clipShape(RoundedRectangle(cornerRadius:5,style:.continuous)).opacity(selected ? 1:0.62)
                            }.frame(width:14)
                            Text(OrbitFormat.current.date(day,zone:calendar.timeZone,template:"EEE d"))
                                .font(.system(size:11,weight:selected ? .bold:.medium))
                                .foregroundStyle(selected ? accent:Color.secondary)
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }.padding(.vertical,7).frame(maxWidth:.infinity)
                            .background(accent.opacity(selected ? 0.16:0),in:RoundedRectangle(cornerRadius:10))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).help(StudyTime.text(value,exact:true))
                        .accessibilityValue(StudyTime.spoken(value,exact:true))
                        .accessibilityAddTraits(selected ? .isSelected:[])
                }
            }
        }.padding(.horizontal,16).padding(.vertical,14)
            .background(LinearGradient(colors:[accent.opacity(dark ? 0.16:0.10),Color.blue.opacity(0.045)],
                                       startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:17))
            .overlay(RoundedRectangle(cornerRadius:17).strokeBorder(accent.opacity(0.16)))
    }

    private func topicList(_ totals:[String:Double])->some View {
        let order=totals.keys.sorted {
            let a=totals[$0] ?? 0,b=totals[$1] ?? 0
            return a==b ? $0<$1:a>b
        }
        let total=totals.values.reduce(0,+)
        let palette=store.palette()
        return ScrollView {
            LazyVStack(spacing:15) {
                ForEach(order,id:\.self) {title in
                    let seconds=totals[title] ?? 0,topic=StudyTopic.named(title),title=StudyTopic.title(topic)
                    VStack(spacing:7) {
                        HStack(spacing:8) {
                            StudyDot(slot:palette[topic],size:9)
                            Text(title).font(.system(size:14,weight:.semibold)).lineLimit(1).help(title)
                            Spacer()
                            Text(StudyTime.text(seconds,exact:true)).monospacedDigit().foregroundStyle(.secondary)
                                .accessibilityLabel(StudyTime.spoken(seconds,exact:true))
                        }
                        GeometryReader {proxy in
                            Capsule().fill(.primary.opacity(0.07))
                            Capsule().fill(StudyTopicInk.color(palette[topic])).frame(width:max(2,proxy.size.width*seconds/max(0.001,total)))
                        }.frame(height:5)
                    }.accessibilityElement(children:.combine)
                }
            }.padding(.horizontal,3).padding(.vertical,2)
        }.overlay {if order.isEmpty {empty}}
    }

    private func sessionList(_ rows:[FocusEntry])->some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:10) {
                ForEach(rows) { row in
                    FocusSessionRow(row:row,store:store,canEdit:canEdit,accent:accent)
                }
            }.padding(.horizontal,3)
        }.overlay {if rows.isEmpty {empty}}
    }

    private var empty:some View {
        VStack(spacing:7) {
            Image(systemName:"book.closed").font(.title2).foregroundStyle(accent)
            Text(orbitText("Bu gün için çalışma kaydı yok.","No study time on this day.")).font(.headline)
            Text(orbitText("Nova’da veya Ders Odak’ta sayacı başlat.","Start a session in Nova or Study Focus."))
                .font(.callout).foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}


private struct FocusSessionRow:View {
    let row:FocusEntry
    let store:FocusStore
    let canEdit:Bool
    let accent:Color
    @State private var detail:FocusEntry?
    @State private var editing=false
    @State private var topic=""
    @State private var duration=""
    @State private var initialTime=""
    @FocusState private var typing:Bool

    private var active:Bool {store.active(row.id)}
    private var pending:Bool {store.hasPendingTopic(row)}
    private var status:String {
        if active {return orbitText("Devam ediyor","In progress")}
        if row.completed {return orbitText("Tamamlandı","Completed")}
        return orbitText("Kısmi tur","Partial session")
    }
    private var validTime:Bool {
        if duration==initialTime {return true}
        guard let value=DurationText.parse(duration) else{return false}
        return value<=store.allowedSeconds(row.id)
    }
    /// An empty field takes the topic away. A session without one keeps its label.
    private var newName:String {
        if let name=StudyTopic.named(topic) {return name}
        return StudyTopic.named(row.recordedTopic)==nil ? row.recordedTopic:StudyTopic.name("")
    }
    private var canSave:Bool {
        !pending && validTime && (duration != initialTime || newName != row.recordedTopic)
    }
    var body:some View {
        VStack(spacing:11) {
            HStack(spacing:10) {
                Image(systemName:active ? "timer":row.completed ? "checkmark":"pause.fill")
                    .font(.system(size:12,weight:.bold))
                    .frame(width:30,height:30).foregroundStyle(row.completed ? Color.teal:accent)
                    .background((row.completed ? Color.teal:accent).opacity(0.13),in:Circle())
                VStack(alignment:.leading,spacing:3) {
                    HStack(spacing:6) {
                        if row.hasTopicHistory {
                            // Several topics keep the order in which they were studied.
                            StudyStack(parts:StudyPart.of(row.pieces,palette:store.palette()),across:true,gap:1)
                                .frame(width:44,height:8).clipShape(Capsule()).accessibilityHidden(true)
                        } else {StudyDot(slot:store.palette()[StudyTopic.named(row.recordedTopic)])}
                        Text(row.historyTitle).font(.system(size:14,weight:.semibold)).lineLimit(1).help(row.historyTitle)
                            .accessibilityLabel(row.historyLabel(spoken:true))
                    }
                    HStack(spacing:5) {
                        Text(OrbitFormat.current.date(row.started,zone:store.archive.calendar.timeZone,template:"d MMM")
                             + " " + OrbitFormat.current.time(row.started,zone:store.archive.calendar.timeZone))
                        Text("·")
                        Text(status)
                    }.font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength:2)
                if !row.hasTopicHistory {
                    Text(StudyTime.text(row.seconds,exact:true)).monospacedDigit().font(.system(size:14,weight:.semibold,design:.rounded))
                        .accessibilityLabel(StudyTime.spoken(row.seconds,exact:true))
                }
                if row.hasTopicHistory || pending {
                    Button {detail=row} label:{
                        Image(systemName:"chevron.right").frame(width:26,height:26)
                            .background(accent.opacity(0.1),in:Circle()).foregroundStyle(accent)
                    }.buttonStyle(.plain)
                        .accessibilityLabel(orbitText("Oturum ayrıntıları","Session details")+", "+row.historyLabel(spoken:true))
                } else if canEdit && !active {
                    Button {
                        if editing {editing=false}
                        else {
                            topic=StudyTopic.named(row.recordedTopic) ?? ""
                            initialTime=StudyTime.input(row.seconds)
                            duration=initialTime
                            editing=true
                            typing=true
                        }
                    } label:{
                        Image(systemName:editing ? "xmark":"pencil")
                            .frame(width:26,height:26).contentShape(Circle())
                            .background(.primary.opacity(0.06),in:Circle())
                    }.buttonStyle(.plain)
                        .help(editing ? orbitText("İptal","Cancel"):orbitText("Oturumu düzenle","Edit session"))
                        .accessibilityLabel(editing ? orbitText("İptal","Cancel"):orbitText("Oturumu düzenle","Edit session"))
                }
            }
            if editing && canEdit && !active && !pending && !row.hasTopicHistory {
                Divider()
                Text(row.dayRange(zone:store.archive.calendar.timeZone)+" · "+orbitText("Turun tamamı","Full session"))
                    .font(.caption).foregroundStyle(.secondary)
                HStack(spacing:10) {
                    VStack(alignment:.leading,spacing:4) {
                        Text(orbitText("Konu","Topic")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        TextField(orbitText("Çalışma konusu","Study topic"),text:$topic,prompt:Text(StudyTopic.unclassified))
                            .focused($typing).onChange(of:topic){_,new in if new.count>72 {topic=String(new.prefix(72))}}
                    }
                    VStack(alignment:.leading,spacing:4) {
                        Text(orbitText("Tur süresi","Duration")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        TextField(StudyTime.subsecond(row.seconds) ? StudyTime.text(row.seconds):"0:25:00",text:$duration)
                            .monospacedDigit().accessibilityLabel(orbitText("Tur süresi","Duration"))
                    }.frame(width:105)
                }.textFieldStyle(.roundedBorder).onSubmit {save()}
                HStack {
                    if !validTime {
                        Text(orbitText("Geçerli bir süre gir.","Enter a valid duration.")).foregroundStyle(WorkInk.gold).font(.caption)
                    }
                    Spacer()
                    Button(orbitText("Vazgeç","Cancel")) {editing=false}
                    Button(orbitText("Kaydet","Save")) {save()}.buttonStyle(.borderedProminent).tint(.indigo).disabled(!canSave)
                }
            }
        }.padding(.horizontal,11).padding(.vertical,10)
            .background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:12))
            .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(editing ? accent.opacity(0.5):Color.primary.opacity(0.06)).allowsHitTesting(false))
            .onChange(of:active) {_,running in if running {editing=false}}
            .onChange(of:pending) {_,waiting in if waiting {editing=false}}
            .sheet(item:$detail) {snapshot in
                FocusIntervalEditor(row:snapshot,store:store,canEdit:canEdit,accent:accent)
            }
    }
    private func save() {
        guard canSave else{return}
        let success:Bool
        if duration==initialTime {success=store.rename(row.id,to:newName)}
        else if let n=DurationText.parse(duration) {success=store.correct(row.id,label:newName,seconds:n)}
        else {success=false}
        if success {editing=false}
    }
}

private extension FocusEntry {
    var historyTitle:String {historyLabel(spoken:false)}
    func historyLabel(spoken:Bool)->String {
        guard historyTopicCount>1 else{return StudyTopic.shown(recordedTopic)}
        // Time without a topic is a part of the session, but not another topic.
        let count=Set(spans.indices.compactMap{StudyTopic.named(topic(at:$0)).map(StudyTopic.key)}).count
        return orbitText("\(count) konu",count==1 ? "1 topic":"\(count) topics")+" · "+(spoken ? StudyTime.spoken(seconds):StudyTime.text(seconds))
    }
    func dayRange(zone:TimeZone)->String {
        let first=spans.first?.start ?? started,last=spans.last?.end ?? started
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=zone
        let format=OrbitFormat.current
        let initial=format.date(first,zone:zone,template:"d MMM yyyy")
        guard !calendar.isDate(first,inSameDayAs:last) else{return initial}
        return initial+" – "+format.date(last,zone:zone,template:"d MMM yyyy")
    }
}

private struct FocusIntervalEditor:View {
    let row:FocusEntry
    @ObservedObject var store:FocusStore
    let canEdit:Bool
    let accent:Color
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var selected:Int?
    @State private var topic=""
    @State private var duration=""
    @State private var shortening=false
    @State private var review:FocusEntry.Trim?
    @State private var failed=false
    @FocusState private var typing:Bool

    private var zone:TimeZone {store.archive.calendar.timeZone}
    private var editable:Bool {canEdit && store.historyEditable(row)}
    private var trim:FocusEntry.Trim? {
        guard let seconds=DurationText.parse(duration) else{return nil}
        return FocusEntry.Trim(row,to:seconds)
    }
    private func stamp(_ i:Int)->String {
        let span=row.spans[i],format=OrbitFormat.current
        let showDay = !store.archive.calendar.isDate(row.started,inSameDayAs:row.spans.last?.end ?? row.started)
        func mark(_ date:Date)->String {
            let day=showDay ? format.date(date,zone:zone,template:"d MMM")+" ":""
            return day+format.time(date,zone:zone,seconds:span.seconds<60)
        }
        return mark(span.start)+" – "+mark(span.end)
    }
    private func length(_ seconds:Double)->String {
        return StudyTime.text(seconds,exact:seconds>=60 && Int(seconds)%60 != 0)
    }
    private func loss(_ change:FocusEntry.Trim.Loss,spoken:Bool=false)->String {
        let name=StudyTopic.shown(row.topic(at:change.id))
        let amount=spoken && StudyTime.subsecond(change.amount) ? StudyTime.spoken(change.amount):length(change.amount)
        return change.removed
            ? orbitText("\(name) \(amount) silinecek.","\(name)’s \(amount) will be removed.")
            : orbitText("\(name) \(amount) kısalacak.","\(name) will lose \(amount).")
    }

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                VStack(alignment:.leading,spacing:4) {
                    Text(row.historyTitle).font(.system(size:20,weight:.semibold,design:.rounded)).fixedSize(horizontal:false,vertical:true).help(row.historyTitle)
                        .accessibilityLabel(row.historyLabel(spoken:true))
                    Text(row.dayRange(zone:zone)).foregroundStyle(detailInk)
                }
                Spacer()
                Button {dismiss()} label:{Image(systemName:"xmark").frame(width:28,height:28)}
                    .buttonStyle(.plain).accessibilityLabel(orbitText("Kapat","Close"))
            }
            if let change=review {confirmation(change)}
            else {
                intervals
                Divider()
                if failed {
                    Label(orbitText("Değişiklik kaydedilemedi.","Couldn’t save changes."),systemImage:"exclamationmark.triangle.fill").symbolRenderingMode(.multicolor).fixedSize(horizontal:false,vertical:true)
                } else if editable {
                    if shortening {durationEditor}
                    else if let i=selected {topicEditor(i)}
                    else {
                        HStack {
                            Text(orbitText("Yalnız seçtiğin bölümün konusu değişir.","Only the selected interval’s topic will change."))
                                .font(.callout).foregroundStyle(detailInk).fixedSize(horizontal:false,vertical:true)
                            Spacer()
                            Button(orbitText("Süreyi değiştir","Change duration")) {
                                duration=StudyTime.input(row.seconds)
                                shortening=true;typing=true
                            }.disabled(row.seconds<=1)
                        }
                    }
                } else if row.hasQueuedTopic {
                    let saved=StudyTopic.shown(row.recordedTopic),next=StudyTopic.shown(row.label)
                    Text(store.active(row.id) ? saved+" → "+next :
                        orbitText("Kayıtlı süre \(saved) konusuna ait. Devam ettiğinde \(next) başlayacak.",
                                  "The recorded time belongs to \(saved). \(next) will start when you resume."))
                        .fixedSize(horizontal:false,vertical:true).foregroundStyle(detailInk)
                } else {
                    Text(orbitText("Bu turda birden fazla konu var.","This session has multiple topics.")).foregroundStyle(detailInk)
                }
            }
        }
        .padding(20).frame(minWidth:320,idealWidth:446,maxWidth:446)
        .fixedSize(horizontal:false,vertical:true)
        .onChange(of:store.archive.sessions[row.id]) {_,updated in
            if row.hasQueuedTopic && updated != row {dismiss()}
        }
        .animation(reduce ? nil:.easeInOut(duration:0.16),value:selected)
        .onExitCommand {if selected != nil || shortening {cancel()} else {dismiss()}}
    }

    @Environment(\.colorSchemeContrast) private var contrast
    private var detailInk:Color { .primary.opacity(contrast == .increased ? 1:0.78) }

    // Keep the short path bounded. A long history must never measure every row first.
    @ViewBuilder private func bounded<Content:View>(_ count:Int,@ViewBuilder content:()->Content)->some View {
        if count>4 {
            ScrollView {LazyVStack(spacing:6) {content()}}.frame(height:276)
        } else {
            ViewThatFits(in:.vertical) {
                VStack(spacing:6) {content()}.fixedSize(horizontal:false,vertical:true)
                ScrollView {VStack(spacing:6) {content()}}.frame(height:276)
            }.frame(maxHeight:276).fixedSize(horizontal:false,vertical:true)
        }
    }

    private var intervals:some View {
        let selectable=editable && !shortening && !failed
        return bounded(row.spans.count) {
            ForEach(row.spans.indices,id:\.self) {i in
                let own=StudyTopic.named(row.topic(at:i)),name=StudyTopic.title(own)
                let time=stamp(i),amount=length(row.spans[i].seconds)
                let active=selectable && selected==i
                let spoken=StudyTime.spoken(row.spans[i].seconds,exact:true)
                let summary=Text(verbatim:[name,time,spoken].joined(separator:", "))
                let line=HStack(spacing:10) {
                    RoundedRectangle(cornerRadius:2).fill(StudyTopicInk.color(store.palette()[own])).frame(width:4,height:32)
                    VStack(alignment:.leading,spacing:3) {
                        Text(verbatim:name).fontWeight(.semibold).fixedSize(horizontal:false,vertical:true)
                        Text(time).font(.system(size:12)).monospacedDigit().foregroundStyle(detailInk)
                            .fixedSize(horizontal:false,vertical:true)
                    }
                    Spacer(minLength:0)
                    Text(amount).fontWeight(.medium).monospacedDigit().fixedSize()
                    if selectable {
                        Image(systemName:active ? "pencil.circle.fill":"pencil")
                            .foregroundStyle(active ? accent:detailInk).frame(width:16)
                    }
                }
                .padding(10).frame(maxWidth:.infinity,alignment:.leading)
                .background(active ? accent.opacity(0.13):Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:11))
                .overlay {
                    RoundedRectangle(cornerRadius:11)
                        .strokeBorder(active ? accent:Color.primary.opacity(contrast == .increased ? 0.55:0.08),lineWidth:active ? 1.5:1)
                        .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                if selectable {
                    Button {
                        topic=own ?? "";selected=i;typing=true
                    } label:{line}
                    .buttonStyle(.plain)
                    .accessibilityLabel(summary)
                    .accessibilityAddTraits(active ? .isSelected:[])
                } else {
                    line.accessibilityElement(children:.ignore).accessibilityLabel(summary)
                        .accessibilityAddTraits(.isStaticText)
                }
            }
        }
    }
    private func cancel() {
        selected=nil;shortening=false;review=nil;typing=false
    }
    private var cancelButton:some View {
        Button(orbitText("Vazgeç","Cancel")){cancel()}.keyboardShortcut(.cancelAction)
    }
    private func topicEditor(_ i:Int)->some View {
        VStack(alignment:.leading,spacing:8) {
            Text(orbitText("Yalnız seçtiğin bölümün konusu değişir.","Only the selected interval’s topic will change."))
                .font(.callout).foregroundStyle(detailInk)
            HStack {
                let title=orbitText("Çalışma konusu","Study topic")
                TextField(title,text:$topic,prompt:Text(StudyTopic.unclassified)).focused($typing)
                    .background(IntervalFieldName(name:title,prompt:StudyTopic.unclassified).allowsHitTesting(false))
                    .onChange(of:topic){_,value in if value.count>72 {topic=String(value.prefix(72))}}
                cancelButton
                let next=StudyTopic.named(topic),old=row.topic(at:i)
                Button(orbitText("Kaydet","Save")) {
                    if store.renameInterval(row,index:i,to:StudyTopic.name(next ?? "")) {dismiss()} else {failed=true}
                }.buttonStyle(.borderedProminent).tint(accent).keyboardShortcut(.defaultAction)
                    .disabled(next==nil ? StudyTopic.named(old)==nil:next==old)
            }
        }
    }
    private var durationEditor:some View {
        VStack(alignment:.leading,spacing:8) {
            Text(orbitText("Tur süresi","Duration")).font(.callout.weight(.medium))
            HStack {
                TextField("0:25:00",text:$duration).accessibilityLabel(orbitText("Tur süresi","Duration"))
                    .monospacedDigit().focused($typing)
                    .background(IntervalFieldName(name:orbitText("Tur süresi","Duration"),prompt:"0:25:00").allowsHitTesting(false))
                    .frame(minWidth:72,idealWidth:110,maxWidth:110)
                Spacer()
                cancelButton
                Button(orbitText("Devam","Continue")) {review=trim}
                    .buttonStyle(.borderedProminent).tint(accent).keyboardShortcut(.defaultAction).disabled(trim==nil)
            }
        }
    }
    @ViewBuilder private func confirmation(_ plan:FocusEntry.Trim)->some View {
        HStack(spacing:12) {
            Text(StudyTime.text(row.seconds,exact:true)).foregroundStyle(detailInk)
            Image(systemName:"arrow.right").font(.body).accessibilityHidden(true)
            Text(StudyTime.text(plan.result.seconds,exact:true))
        }
        .font(.system(size:20,weight:.semibold,design:.rounded)).monospacedDigit()
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(StudyTime.spoken(row.seconds,exact:true)+" → "+StudyTime.spoken(plan.result.seconds,exact:true))
        .accessibilityAddTraits(.isStaticText)
        bounded(plan.losses.count) {
            ForEach(plan.losses) {change in
                HStack(spacing:10) {
                    Image(systemName:change.removed ? "trash":"scissors")
                        .font(.system(size:14,weight:.semibold)).frame(width:28,height:28)
                        .background((change.removed ? Color.red:Color.orange).opacity(0.18),in:Circle())
                        .accessibilityHidden(true)
                    VStack(alignment:.leading,spacing:4) {
                        Text(loss(change)).fontWeight(.medium).fixedSize(horizontal:false,vertical:true)
                            .accessibilityLabel(loss(change,spoken:true))
                        Text(stamp(change.id)).font(.system(size:12)).monospacedDigit()
                            .foregroundStyle(detailInk).fixedSize(horizontal:false,vertical:true)
                    }
                }
                .padding(10).frame(maxWidth:.infinity,alignment:.leading)
                .background(Color.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:11))
                .accessibilityElement(children:.combine)
            }
        }
        Divider()
        HStack {
            Spacer()
            cancelButton
            Button(orbitText("Süreyi değiştir","Change duration"),role:.destructive) {
                if store.applyTrim(plan) {dismiss()} else {review=nil;failed=true}
            }.disabled(!editable)
        }
    }
}

// The macOS accessibility element for TextField is the cell. Give only
// the editable cell at this field's own bounds its localized name.
private struct IntervalFieldName:NSViewRepresentable {
    let name:String
    let prompt:String

    final class Marker:NSView {
        var name="",prompt=""
        override func hitTest(_ point:NSPoint)->NSView? {nil}
        override func layout() {
            super.layout()
            guard !name.isEmpty,!bounds.isEmpty else{return}
            DispatchQueue.main.async { [weak self] in self?.applyName() }
        }
        private func applyName() {
            guard !name.isEmpty,!bounds.isEmpty,let window,let root=window.contentView else{return}
            let box=convert(bounds,to:nil)
            let center=window.convertPoint(toScreen:NSPoint(x:box.midX,y:box.midY))
            guard let cell=root.accessibilityHitTest(center) as? NSTextFieldCell,
                  let field=cell.controlView as? NSTextField,field.window===window,field.cell===cell,
                  field.isEditable,!(field is NSSecureTextField),cell.accessibilityPlaceholderValue()==prompt else{return}
            let actual=field.convert(field.bounds,to:nil)
            guard box.insetBy(dx:-2,dy:-2).contains(actual),actual.insetBy(dx:-2,dy:-2).contains(box) else{return}
            if cell.accessibilityLabel() != name {cell.setAccessibilityLabel(name)}
        }
    }
    func makeNSView(context:Context)->Marker {
        let view=Marker(frame:.zero)
        view.setAccessibilityElement(false)
        return view
    }
    func updateNSView(_ view:Marker,context:Context) {
        let label=context.environment.accessibilityEnabled ? name:""
        guard view.name != label || view.prompt != prompt else{return}
        view.name=label
        view.prompt=prompt
        view.needsLayout=true
    }
}
