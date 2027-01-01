import SwiftUI
import EventKit

extension CampusCategory {
    var accent:Color {
        switch self {
        case .lesson: return Metrics.cyan
        case .exam: return Color(red:1,green:0.53,blue:0.57)
        case .homework: return Metrics.amber
        case .meeting: return Metrics.lilac
        }
    }
}

struct UpcomingFace: View {
    @ObservedObject var tile:Tile
    @State private var visible=false
    private var live:Bool {
        CampusSession.canRefresh(preview:tile.isPreview,visible:visible,idle:tile.desktop?.isDesktopIdle == true)
    }
    @ObservedObject private var session:CampusSession
    @Environment(\.accessibilityReduceMotion) private var reduced
    init(tile:Tile) {
        self.tile = tile
        self.session = tile.campus
    }
    var body:some View {
        Group {
            if tile.isPreview {
                face(.preview,at:CampusClock.date(2026,12,28,9,20),1)
            } else {
                TimelineView(.everyMinute) { time in
                    Arriving(ready:visible) { run in
                        face(tile.campusAgenda,at:time.date,run).environment(\.campusRun,run)
                    }
                }
                .task(id:live ? tile.campusAgenda.calendarID:nil) {
                    guard live,tile.campusAgenda.calendarID != nil else { return }
                    while !Task.isCancelled {
                        session.refresh(tile)
                        do { try await Task.sleep(for:.seconds(30)) } catch { return }
                    }
                }
                .onReceive(NotificationCenter.default.orbitVisits) { _ in if live {session.refresh(tile)} }
                .onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged)) { _ in if live {session.refresh(tile,force:true)} }
                .background(MeterVisibility(visible:$visible))
                .onDisappear {visible=false}
            }
        }
        // In the points of the card. The sheet of this panel is smaller and grows with the card.
        .frame(width:WidgetSize.width,height:WidgetSize.square.height)
        .scaleEffect(1/WidgetSize.sheetZoom).frame(width:WidgetSize.sheetWidth,height:WidgetSize.sheetWidth)
        .buttonStyle(CardPress())
    }
    private func face(_ agenda:CampusAgenda,at now:Date,_ run:Double) -> some View {
        // A hidden card can outlive an access grant. Guard the first frame before its refresh task runs.
        let granted = !tile.isPreview && agenda.calendarID != nil && CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event))
        let live = granted ? session.live : []
        let items = agenda.visibleEvents(at:now,live:live)
        let line = CampusDayLine(agenda.events(live:live).filter { agenda.enabled.contains($0.kind) },at:now)
        return VStack(alignment:.leading,spacing:0) {
            head(agenda,items,at:now)
            if let first = items.first {
                Button { tile.desktop?.show(tile) } label: {
                    VStack(alignment:.leading,spacing:0) {
                        lead(first,at:now).id(first.id).transition(arrival).padding(.top,6)
                        Spacer(minLength:0)
                        if let line {
                            CampusDayBand(line:line,now:line.place(now),run:run)
                                .animation(CardLook.travel(reduced:reduced),value:line.place(now))
                            Spacer(minLength:0)
                        }
                        rows(items,at:now,run)
                    }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).contentShape(Rectangle())
                        // When the first entry is over, the next one takes its place and the others close the gap.
                        .animation(CardLook.travel(reduced:reduced),value:items.prefix(4).map(\.id))
                }.accessibilityElement(children:.combine)
            } else { empty(agenda) }
        }.padding(.horizontal,CardLook.inset).padding(.top,12).padding(.bottom,13)
    }
    private var arrival:AnyTransition {
        .asymmetric(insertion:.offset(y:12).combined(with:.opacity),removal:.opacity)
    }
    /// What is wrong with the calendar, which the card says beside its name.
    private var problem:String? {
        if tile.isPreview {return nil}
        if let error = session.accessError {return error}
        if session.badAgenda {return orbitText("Kaynağı kontrol et","Check the source")}
        return session.partialCalendar ? orbitText("Kısmi takvim","Partial calendar"):nil
    }
    private func head(_ agenda:CampusAgenda,_ items:[CampusEvent],at now:Date) -> some View {
        let copy = tile.isPreview || session.badAgenda ? nil:agenda.doubtful(Array(items.prefix(4)),at:now,failed:session.failedCopy)
        return HStack(spacing:4) {
            Button {
                tile.options["orbitMode"] = nil
            } label: {
                Image(systemName:"calendar").font(.system(size:14,weight:.medium)).foregroundStyle(InkColor.hex(CardLook.quiet))
                    .frame(width:24,height:28).contentShape(Rectangle())
            }.help(orbitText("Ay görünümüne dön","Back to month")).accessibilityLabel(orbitText("Ay görünümü","Month view")).padding(.leading,-4)
            Text(orbitText("Sıradaki","Up next")).cardText(.label)
            if let problem {
                Image(systemName:"exclamationmark.triangle.fill").font(.system(size:12)).foregroundStyle(InkColor.hex(CardLook.caution))
                    .padding(.leading,4).help(problem).accessibilityLabel(problem)
                if copy == nil,session.partialCalendar,session.accessError == nil { Text(problem).cardText(.note,InkColor.hex(CardLook.caution)) }
            }
            Spacer(minLength:0)
            if let copy { CampusCopyButton(tile:tile,session:session,copy:copy,now:now,look:.line) }
            Button { tile.desktop?.show(tile) } label: {
                Image(systemName:"plus").font(.system(size:14,weight:.medium)).frame(width:28,height:28).contentShape(Rectangle())
            }.help(orbitText("Etkinlik ekle","Add event")).accessibilityLabel(orbitText("Etkinlik ekle","Add event")).padding(.trailing,-7)
        }.frame(height:28)
    }
    private func lead(_ first:CampusEvent,at now:Date) -> some View {
        let late = first.pastDue(at:now)
        return VStack(alignment:.leading,spacing:0) {
            HStack(alignment:.firstTextBaseline,spacing:12) {
                if late {
                    Text(first.timeLeft(at:now)).cardText(.figure,InkColor.hex(CardLook.critical),minimum:0.7).frame(height:44)
                } else {
                    InkEventLead(minutes:first.minutesLeft(at:now),words:first.timeLeft(at:now),
                                 color:first.start <= now && !first.allDay ? InkColor.hex(CardLook.accent):nil)
                }
                Spacer(minLength:0)
                Text(first.kind.label).cardText(.label,first.kind.accent).layoutPriority(1)
            }.frame(height:44)
            Text(first.title).cardText(.title).padding(.top,6)
            Text(first.kind == .homework ? first.deadlineStamp(at:now):detail(first)).cardText(.note,InkColor.hex(CardLook.quiet)).padding(.top,3)
        }
    }
    private func rows(_ items:[CampusEvent],at now:Date,_ run:Double) -> some View {
        let rest = Array(items.dropFirst().prefix(3).enumerated())
        return VStack(spacing:0) {
            ForEach(rest,id:\.element.id) { index,entry in
                HStack(spacing:8) {
                    Circle().fill(entry.kind.accent).frame(width:6,height:6)
                    Text(entry.title).cardText(.label,InkColor.hex(CardLook.text))
                    Spacer(minLength:4)
                    Text(rowTime(entry,at:now)).cardText(.note,InkColor.hex(CardLook.quiet)).fixedSize()
                }.frame(height:28)
                    .overlay(alignment:.top) { if index > 0 { Rectangle().fill(.white.opacity(0.08)).frame(height:1).padding(.leading,14) } }
                    .arrives(run,index+1,of:4).transition(arrival)
            }
        }
    }
    private func empty(_ agenda:CampusAgenda) -> some View {
        VStack(spacing:16) {
            Text(emptyMessage(agenda,error:problem != nil)).font(CardLook.Role.title.font).foregroundStyle(InkColor.hex(CardLook.text))
                .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            Button(orbitText("Etkinlik ekle","Add event")) { tile.desktop?.show(tile) }.buttonStyle(PlateButton(main:true,height:36))
        }.frame(maxWidth:.infinity,maxHeight:.infinity).padding(.bottom,18)
    }
    private func detail(_ item:CampusEvent) -> String {
        let day = CampusClock.format(item.start,"d MMM",zone:item.zone)
        return [day,item.timeLabel,item.room].filter { !$0.isEmpty }.joined(separator:" · ")
    }
    private func rowTime(_ item:CampusEvent,at now:Date) -> String {
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = item.zone
        if calendar.isDate(item.start,inSameDayAs:now) { return item.timeLabel }
        return CampusClock.format(item.start,item.allDay ? "d MMM":"d MMM HH:mm",zone:item.zone)
    }
    private func emptyMessage(_ model:CampusAgenda,error:Bool) -> String {
        if error || session.partialCalendar { return orbitText("Kaynağı kontrol et","Check the source") }
        if model.calendarID != nil && session.reading { return orbitText("Takvim okunuyor…","Reading calendar…") }
        if model.calendarID != nil || !model.saved.isEmpty || !model.imported.isEmpty {
            return orbitText("Yaklaşan etkinlik yok","No upcoming events")
        }
        return orbitText("Ders, sınav veya teslim ekle","Add a class, exam or deadline")
    }
}

struct UpcomingSettings:View {
    @ObservedObject var tile:Tile
    @ObservedObject private var session:CampusSession
    @State private var title = ""
    @State private var room = ""
    @State private var kind = CampusCategory.lesson
    @State private var starts = Date().addingTimeInterval(3600)
    @State private var allDay = false
    @State private var zone = TimeZone.current.identifier
    @State private var editing:String?
    @State private var count = 8
    @State private var deleting:String?
    init(tile:Tile) {
        self.tile = tile
        self.session = tile.campus
    }
    var body:some View {
        let agenda = tile.campusAgenda
        return VStack(alignment:.leading,spacing:12) {
            if session.badAgenda {
                Text(orbitText("Etkinlikler okunamadı. Mevcut kayıt korundu.","Events could not be read. Original record retained.")).foregroundStyle(.orange)
            } else {
                HStack {
                    ForEach(CampusCategory.allCases,id:\.self) { category in
                        Toggle(category.label,isOn:Binding(get:{ agenda.enabled.contains(category) },set:{ show in
                            var updated = tile.campusAgenda
                            if show { updated.enabled.insert(category) } else { updated.enabled.remove(category) }
                            tile.campusAgenda = updated
                        })).toggleStyle(.button).controlSize(.small)
                    }
                }
                editor
                Divider()
                if tile.isPreview {
                    Text(orbitText("Takvim bağlantısı ve .ics içe aktarma için önce kartı ekle.","Add this widget before connecting Calendar or importing .ics."))
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    sources(agenda)
                }
                if session.partialCalendar {
                    Text(orbitText("Kısmi takvim","Partial calendar")).font(.callout).foregroundStyle(.orange)
                }
                list(agenda)
            }
        }
        .task(id:agenda.calendarID) { if !tile.isPreview { session.refresh(tile) } }
        .onReceive(NotificationCenter.default.orbitVisits) { _ in
            if !tile.isPreview { session.refresh(tile) }
        }
        .confirmationDialog(orbitText("Yerel kaydı sil?","Remove local entry?"),isPresented:Binding(get:{deleting != nil},set:{if !$0 {deleting = nil}})) {
            Button(orbitText("Kaldır","Remove"),role:.destructive) {
                guard let key = deleting else { return }
                var updated = tile.campusAgenda
                if updated.imported[key] != nil {
                    updated.removeImport(key)
                } else { updated.saved.removeAll(where:{$0.id == key}) }
                tile.campusAgenda = updated
            }
        } message:{ Text(orbitText("Yalnızca Orbit içindeki kayıt kaldırılır.","Only the local copy in Orbit will be removed.")) }
    }
    private var editor:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                TextField(orbitText("Etkinlik","Event"),text:$title)
                Picker("",selection:$kind) {
                    ForEach(CampusCategory.allCases,id:\.self) { c in Text(c.label).tag(c) }
                }.labelsHidden().frame(width:115)
            }
            HStack {
                TextField(orbitText("Salon · isteğe bağlı","Room · optional"),text:$room)
                Toggle(orbitText("Saat yok","All day"),isOn:$allDay)
            }
            DatePicker(orbitText("Başlangıç","Starts"),selection:$starts,
                       displayedComponents: allDay ? [.date] : [.date,.hourAndMinute])
                .environment(\.locale,CampusClock.locale)
                .environment(\.timeZone,TimeZone(identifier:zone) ?? .current)
            Picker(orbitText("Saat dilimi","Time zone"),selection:$zone) {
                ForEach(TimeZone.knownTimeZoneIdentifiers,id:\.self) { item in Text(item).tag(item) }
            }
            HStack {
                Button(editing == nil ? orbitText("Etkinlik ekle","Add event"):orbitText("Güncelle","Update")) {
                    var cal = Calendar(identifier:.gregorian)
                    cal.timeZone = TimeZone(identifier:zone) ?? .current
                    let begin = allDay ? cal.startOfDay(for:starts) : cal.dateInterval(of:.minute,for:starts)?.start ?? starts
                    let finish = allDay ? cal.date(byAdding:.day,value:1,to:begin) ?? begin : begin
                    let record = CampusEvent(id:editing ?? UUID().uuidString,title:CampusEvent.safeText(title),
                        room:CampusEvent.safeText(room,limit:96),kind:kind,start:begin,end:finish,allDay:allDay,timeZone:zone)
                    var model = tile.campusAgenda
                    model.saved.removeAll(where:{$0.id == editing})
                    model.saved.append(record)
                    tile.campusAgenda = model
                    title = ""; room = ""; editing = nil
                }.disabled(CampusEvent.safeText(title).isEmpty || (tile.campusAgenda.saved.count >= CampusICS.maximum && editing == nil))
                if editing != nil {
                    Button(orbitText("Vazgeç","Cancel")) { title = ""; room = ""; editing = nil }
                }
            }
        }
    }
    @ViewBuilder private func sources(_ model:CampusAgenda) -> some View {
        VStack(alignment:.leading,spacing:7) {
            Text(orbitText("macOS takvim okumak için tam erişim ister. Orbit yalnızca seçilen takvimin önümüzdeki 120 gününü okur, hiçbir etkinliği değiştirmez.",
                           "macOS requires full access to read calendars. Orbit reads the next 120 days of the selected calendar without changing it."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                Button(orbitText("Takvimleri göster","Show calendars")) { session.refresh(tile,prompt:true,force:true) }
                    .disabled(session.reading)
                if model.calendarID != nil || !session.calendars.isEmpty {
                    Button(orbitText("Bağlantıyı kes","Disconnect")) { session.disconnect(tile) }
                }
            }
            if !session.calendars.isEmpty && CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event)) {
                Picker(orbitText("Kaynak","Source"),selection:Binding(get:{ model.calendarID ?? "" },set:{ new in
                    tile.campusAgenda.calendarID = new.isEmpty ? nil : new
                    session.refresh(tile,force:true)
                })) {
                    Text(orbitText("Seç…","Choose…")).tag("")
                    ForEach(session.calendars.keys.sorted(),id:\.self) { key in
                        Text(session.calendars[key] ?? "—").tag(key)
                    }
                }
            }
            if let error = session.accessError { Text(error).font(.caption).foregroundStyle(.orange) }
            Divider()
            Button(orbitText("Takvim dosyası seç (.ics)","Select calendar file (.ics)")) { session.importFile(tile) }
                .disabled(session.importBusy)
            Text(orbitText("Anlık yerel kopya. Tekrarlar başlangıçtan itibaren iki yıl açılır. Güncellemek için aynı dosyayı seç veya kopyayı yenile.",
                           "Local snapshot. Recurrences expand for two years from their start. Choose the same file or refresh the snapshot to update."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            ForEach(Array(model.imported.keys.sorted().enumerated()),id:\.element) { index,key in
                HStack {
                    Text("ICS \(index+1) · "+orbitText("Son okuma ","Last read ")+(model.imported[key].map{CampusClock.format($0,"d MMM HH:mm",zone:.current)} ?? "—")).font(.caption)
                    Spacer()
                    Button(orbitText("Yenile","Refresh")) { session.importFile(tile,replacing:key) }
                    Button(orbitText("Kaldır","Remove")) { deleting = key }
                }.disabled(session.importBusy)
            }
            if let note = session.note { Text(note).font(.caption) }
        }
    }
    private func correct(_ row:CampusEvent,to category:CampusCategory?) {
        var model=tile.campusAgenda
        guard !session.badAgenda,!tile.isPreview,tile.desktop?.writable != false else {return}
        let liveAllowed=model.calendarID != nil && session.accessError==nil &&
            CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event))
        guard model.correct(row,to:category,live:liveAllowed ? session.live:[]) else {return}
        tile.campusAgenda=model
    }
    @ViewBuilder private func list(_ model:CampusAgenda) -> some View {
        let granted = !tile.isPreview && model.calendarID != nil && CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event))
        let rows = model.events(live:granted ? session.live : []).sorted { $0.start < $1.start }
        if !rows.isEmpty {
            Divider()
            Text(orbitText("Kayıtlar","Entries")).font(.headline)
            ForEach(Array(rows.prefix(count))) { row in
                HStack {
                    VStack(alignment:.leading) {
                        Text(row.title).lineLimit(2)
                        Text([CampusClock.format(row.start,"d MMM yyyy",zone:row.zone),row.timeLabel,
                              row.zone.identifier,row.room].filter{!$0.isEmpty}.joined(separator:" · "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        if row.shownAsFree {
                            Text(orbitText("Takvimde serbest","Shown as free")).font(.caption).foregroundStyle(.secondary)
                        }
                        if row.pastDue(at:.now) {
                            Text(orbitText("Teslim zamanı geçti","Past due")).font(.caption)
                        }
                        if row.source != "manual" {
                            Menu(orbitText("Tür","Type")+" · "+row.kind.label) {
                                ForEach(CampusCategory.allCases,id:\.self) {category in
                                    Button(category.label) {correct(row,to:category)}
                                }
                                if model.categoryOverrides?[row.id] != nil {
                                    Button(orbitText("Varsayılan","Default")) {correct(row,to:nil)}
                                }
                            }.fixedSize().disabled(tile.isPreview)
                        }
                        CampusTaskButton(tile:tile,event:row)
                    }
                    Spacer()
                    if row.source == "manual" {
                        Button(orbitText("Düzenle","Edit")) {
                            title = row.title; room = row.room; starts = row.start; allDay = row.allDay
                            kind = row.kind; editing = row.id; zone = row.zone.identifier
                        }
                        Button(orbitText("Sil","Remove")) { deleting = row.id }
                    } else {
                        Text(row.source == "ek" ? orbitText("Takvim","Calendar"):"ICS").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if rows.count > count { Button(orbitText("Daha fazla","More")) { count += 25 } }
        }
    }
}
