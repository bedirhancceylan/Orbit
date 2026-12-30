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

private enum StudyTime {
    static func text(_ seconds:Double,exact:Bool=false) -> String {
        let s=max(0,Int(seconds.rounded(.down))), m=s/60%60, h=s/3600
        if exact {return String(format:"%d:%02d:%02d",h,m,s%60)}
        if h>0 {return OrbitFormat.current.duration(minutes:s/60)}
        if m>0 {return "\(m) "+orbitText("dk","min")+(s%60>0 ? " \(s%60) "+orbitText("sn","sec"):"")}
        return "\(s) "+orbitText("sn","sec")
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
                        .accessibilityValue(StudyTime.text(value,exact:true))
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
                if !rows.isEmpty {
                    Text(orbitText("Düzenleme, gece yarısını geçenler dahil turun tamamını değiştirir.",
                                   "Edits apply to the full session, including time across midnight."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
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
    @State private var editing=false
    @State private var topic=""
    @State private var duration=""
    @State private var initialTime=""
    @FocusState private var typing:Bool

    private var active:Bool {store.active(row.id)}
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
        validTime && !StudyTopic.clean(topic).isEmpty && (duration != initialTime || topic != row.label)
    }
    var body:some View {
        VStack(spacing:11) {
            HStack(spacing:10) {
                Image(systemName:active ? "timer":row.completed ? "checkmark":"pause.fill")
                    .font(.system(size:12,weight:.bold))
                    .frame(width:30,height:30).foregroundStyle(row.completed ? Color.teal:accent)
                    .background((row.completed ? Color.teal:accent).opacity(0.13),in:Circle())
                VStack(alignment:.leading,spacing:3) {
                    Text(StudyTopic.name(row.label)).font(.system(size:14,weight:.semibold)).lineLimit(1).help(row.label)
                    HStack(spacing:5) {
                        Text(OrbitFormat.current.date(row.started,zone:store.archive.calendar.timeZone,template:"d MMM")
                             + " " + OrbitFormat.current.time(row.started,zone:store.archive.calendar.timeZone))
                        Text("·")
                        Text(status)
                    }.font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength:2)
                Text(StudyTime.text(row.seconds,exact:true)).monospacedDigit().font(.system(size:14,weight:.semibold,design:.rounded))
                if canEdit && !active {
                    Button {
                        if editing {editing=false}
                        else {
                            topic=row.label
                            initialTime=StudyTime.text(row.seconds,exact:true)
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
            if editing && canEdit && !active {
                Divider()
                HStack(spacing:10) {
                    VStack(alignment:.leading,spacing:4) {
                        Text(orbitText("Konu","Topic")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        TextField(orbitText("Çalışma konusu","Study topic"),text:$topic)
                            .focused($typing).onChange(of:topic){_,new in if new.count>72 {topic=String(new.prefix(72))}}
                    }
                    VStack(alignment:.leading,spacing:4) {
                        Text(orbitText("Tur süresi","Duration")).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        TextField("0:25:00",text:$duration).monospacedDigit()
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
