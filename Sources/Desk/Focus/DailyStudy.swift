import SwiftUI
import Engine
import AppKit

private final class StudyHistoryPanel:NSPanel {
    override func cancelOperation(_ sender:Any?) {performClose(nil)}
}

extension Desktop {
    func showFocusHistory() {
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
            let host=NSHostingView(rootView:FocusHistory(store:focus,canEdit:writable,languageChanged:{ [weak panel] in
                panel?.title=orbitText("Orbit · Çalışma geçmişi","Orbit · Study history")
            }))
            host.sizingOptions=[]
            panel.contentView=host
            panel.center()
            historyWindow=panel
        }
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
    // A positive fraction is a display hint. Leaving the field untouched
    // commits a name-only change without serializing the rounded duration.
    static func input(_ seconds:Double)->String {
        subsecond(seconds) ? "":text(seconds,exact:true)
    }
}

struct FocusHistory:View {
    static let size=CGSize(width:510,height:550)
    @ObservedObject var store:FocusStore
    var canEdit=true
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
            let date=min(today,selection ?? today)
            let page=store.week(containing:date)
            let totals=store.day(date)
            let rows=store.entries(on:date)
            VStack(spacing:16) {
                navigation(date,today)
                overview(page,date,totals,rows.count)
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
        return VStack(spacing:12) {
            HStack(alignment:.center) {
                VStack(alignment:.leading,spacing:2) {
                    Text(orbitText("Net çalışma","Net study time")).font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    Text(StudyTime.text(total)).font(.system(size:30,weight:.bold,design:.rounded)).monospacedDigit()
                        .help(StudyTime.text(total,exact:true))
                        .accessibilityLabel(StudyTime.spoken(total))
                }
                Spacer()
                Text(orbitText("\(totals.count) konu  ·  \(count) tur","\(totals.count) topics  ·  \(count) sessions"))
                    .font(.callout.weight(.medium)).foregroundStyle(.secondary)
            }
            HStack(alignment:.bottom,spacing:6) {
                ForEach(Array(page.dates.enumerated()),id:\.element) {i,day in
                    let selected=day==date
                    let value=values[i]
                    Button {choose(day,page.today)} label:{
                        VStack(spacing:6) {
                            ZStack(alignment:.bottom) {
                                Capsule().fill(.primary.opacity(0.06)).frame(height:50)
                                Capsule().fill(LinearGradient(colors:[accent,Color.rgb(dark ? 0x529bf9:0x637fff)],
                                        startPoint:.top,endPoint:.bottom))
                                    .opacity(selected ? 1:0.58)
                                    .frame(height:value>0 ? max(4,50*value/maximum):0)
                            }.frame(width:13)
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
        let colors:[Color]=[accent,dark ? .teal:Color.rgb(0x007464),dark ? .orange:Color.rgb(0xb96707),.pink,.cyan]
        return ScrollView {
            LazyVStack(spacing:15) {
                ForEach(Array(order.enumerated()),id:\.element) {i,title in
                    let seconds=totals[title] ?? 0
                    VStack(spacing:7) {
                        HStack(spacing:8) {
                            Text(title).font(.system(size:14,weight:.semibold)).lineLimit(1).help(title)
                            Spacer()
                            Text(StudyTime.text(seconds,exact:true)).monospacedDigit().foregroundStyle(.secondary)
                                .accessibilityLabel(StudyTime.spoken(seconds,exact:true))
                        }
                        GeometryReader {proxy in
                            Capsule().fill(.primary.opacity(0.07))
                            Capsule().fill(colors[i%colors.count]).frame(width:max(2,proxy.size.width*seconds/max(0.001,total)))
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
            Text(orbitText("Ders Odak’ta konu yazıp sayacı başlat.","Enter a topic and start Study Focus."))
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
    private var canSave:Bool {
        !pending && validTime && !StudyTopic.clean(topic).isEmpty && (duration != initialTime || topic != row.recordedTopic)
    }
    var body:some View {
        VStack(spacing:11) {
            HStack(spacing:10) {
                Image(systemName:active ? "timer":row.completed ? "checkmark":"pause.fill")
                    .font(.system(size:12,weight:.bold))
                    .frame(width:30,height:30).foregroundStyle(row.completed ? Color.teal:accent)
                    .background((row.completed ? Color.teal:accent).opacity(0.13),in:Circle())
                VStack(alignment:.leading,spacing:3) {
                    Text(row.historyTitle).font(.system(size:14,weight:.semibold)).lineLimit(1).help(row.historyTitle)
                        .accessibilityLabel(row.historyLabel(spoken:true))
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
                            topic=row.recordedTopic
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
                        TextField(orbitText("Çalışma konusu","Study topic"),text:$topic)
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
                        Text(orbitText("Geçerli bir süre gir.","Enter a valid duration.")).foregroundStyle(.orange).font(.caption)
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
        if duration==initialTime {success=store.rename(row.id,to:topic)}
        else if let n=DurationText.parse(duration) {success=store.correct(row.id,label:topic,seconds:n)}
        else {success=false}
        if success {editing=false}
    }
}

private extension FocusEntry {
    var historyTitle:String {historyLabel(spoken:false)}
    func historyLabel(spoken:Bool)->String {
        let count=historyTopicCount
        guard count>1 else{return recordedTopic}
        return orbitText("\(count) konu","\(count) topics")+" · "+(spoken ? StudyTime.spoken(seconds):StudyTime.text(seconds))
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
    private func loss(_ change:FocusEntry.Trim.Loss)->String {
        let name=StudyTopic.name(row.topic(at:change.id)),amount=length(change.amount)
        return change.removed
            ? orbitText("\(name) \(amount) silinecek.","\(name)’s \(amount) will be removed.")
            : orbitText("\(name) \(amount) kısalacak.","\(name) will lose \(amount).")
    }

    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                VStack(alignment:.leading,spacing:4) {
                    Text(row.historyTitle).font(.system(size:20,weight:.semibold,design:.rounded)).lineLimit(1).help(row.historyTitle)
                        .accessibilityLabel(row.historyLabel(spoken:true))
                    Text(row.dayRange(zone:zone)).foregroundStyle(.secondary)
                }
                Spacer()
                Button {dismiss()} label:{Image(systemName:"xmark").frame(width:26,height:26)}
                    .buttonStyle(.plain).accessibilityLabel(orbitText("Kapat","Close"))
            }
            if let change=review {confirmation(change)}
            else {
                intervals
                Divider()
                if failed {
                    Text(orbitText("Değişiklik kaydedilemedi.","Couldn’t save changes.")).foregroundStyle(.orange)
                } else if editable {
                    if shortening {durationEditor}
                    else if let i=selected {topicEditor(i)}
                    else {
                        HStack {
                            Text(orbitText("Yalnız seçtiğin bölümün konusu değişir.","Only the selected interval’s topic will change."))
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                            Spacer()
                            Button(orbitText("Süreyi değiştir","Change duration")) {
                                duration=StudyTime.input(row.seconds)
                                shortening=true;typing=true
                            }.disabled(row.seconds<=1)
                        }
                    }
                } else if row.hasQueuedTopic {
                    let saved=row.recordedTopic,next=StudyTopic.name(row.label)
                    Text(store.active(row.id) ? saved+" → "+next :
                        orbitText("Kayıtlı süre \(saved) konusuna ait. Devam ettiğinde \(next) başlayacak.",
                                  "The recorded time belongs to \(saved). \(next) will start when you resume."))
                        .fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
                } else {
                    Text(orbitText("Bu turda birden fazla konu var.","This session has multiple topics.")).foregroundStyle(.secondary)
                }
            }
        }
        .padding(20).frame(width:446,height:row.hasQueuedTopic ? 240:454)
        .onChange(of:store.archive.sessions[row.id]) {_,updated in
            if row.hasQueuedTopic && updated != row {dismiss()}
        }
        .animation(reduce ? nil:.easeInOut(duration:0.16),value:selected)
        .onExitCommand {if selected != nil || shortening {cancel()} else {dismiss()}}
    }

    private var intervals:some View {
        ScrollView {
            LazyVStack(spacing:6) {
                ForEach(row.spans.indices,id:\.self) {i in
                    let name=StudyTopic.name(row.topic(at:i))
                    let content=HStack(spacing:10) {
                        RoundedRectangle(cornerRadius:2).fill(accent.opacity(selected==i ? 1:0.28)).frame(width:4,height:32)
                        VStack(alignment:.leading,spacing:3) {
                            Text(name).fontWeight(.semibold).lineLimit(1).help(name)
                            Text(stamp(i)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(length(row.spans[i].seconds)).monospacedDigit()
                            .accessibilityLabel(StudyTime.spoken(row.spans[i].seconds,exact:true))
                        if editable && !shortening {
                            Image(systemName:selected==i ? "pencil.circle.fill":"pencil").foregroundStyle(accent)
                        }
                    }
                    .padding(10).background(selected==i ? accent.opacity(0.12):Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:11))
                    .contentShape(Rectangle())
                    if editable && !shortening && !failed {
                        Button {topic=name;selected=i;typing=true} label:{content}
                            .buttonStyle(.plain)
                    } else {
                        content.accessibilityElement(children:.combine)
                    }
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
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                TextField(orbitText("Çalışma konusu","Study topic"),text:$topic).focused($typing)
                    .onChange(of:topic){_,value in if value.count>72 {topic=String(value.prefix(72))}}
                cancelButton
                Button(orbitText("Kaydet","Save")) {
                    if store.renameInterval(row,index:i,to:topic) {dismiss()} else {failed=true}
                }.buttonStyle(.borderedProminent).tint(accent).keyboardShortcut(.defaultAction)
                    .disabled(StudyTopic.clean(topic).isEmpty || StudyTopic.clean(topic)==row.topic(at:i))
            }
        }
    }
    private var durationEditor:some View {
        VStack(alignment:.leading,spacing:8) {
            Text(orbitText("Tur süresi","Duration")).font(.callout.weight(.medium))
            HStack {
                TextField("0:25:00",text:$duration).monospacedDigit().focused($typing).frame(width:110)
                Spacer()
                cancelButton
                Button(orbitText("Devam","Continue")) {review=trim}
                    .buttonStyle(.borderedProminent).tint(accent).keyboardShortcut(.defaultAction).disabled(trim==nil)
            }
        }
    }
    @ViewBuilder private func confirmation(_ plan:FocusEntry.Trim)->some View {
        Text(StudyTime.text(row.seconds,exact:true)+" → "+StudyTime.text(plan.result.seconds,exact:true))
            .font(.title3.weight(.medium)).monospacedDigit()
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                ForEach(plan.losses) {change in
                    VStack(alignment:.leading,spacing:4) {
                        Text(stamp(change.id)).font(.caption).foregroundStyle(.secondary)
                        Text(loss(change)).fixedSize(horizontal:false,vertical:true)
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
        HStack {
            Spacer()
            cancelButton
            Button(orbitText("Süreyi değiştir","Change duration"),role:.destructive) {
                if store.applyTrim(plan) {dismiss()} else {review=nil;failed=true}
            }.disabled(!editable)
        }
    }
}
