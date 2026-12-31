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
    init(tile:Tile) {
        self.tile = tile
        self.session = tile.campus
    }
    var body:some View {
        Group {
            if tile.isPreview {
                face(.preview,at:CampusClock.date(2026,12,28,9,20))
            } else {
                TimelineView(.everyMinute) { time in
                    face(tile.campusAgenda,at:time.date)
                }
                .task(id:live ? tile.campusAgenda.calendarID:nil) {
                    guard live,tile.campusAgenda.calendarID != nil else { return }
                    while !Task.isCancelled {
                        session.refresh(tile)
                        do { try await Task.sleep(for:.seconds(30)) } catch { return }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in if live {session.refresh(tile)} }
                .onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged)) { _ in if live {session.refresh(tile,force:true)} }
                .background(MeterVisibility(visible:$visible))
                .onDisappear {visible=false}
            }
        }.frame(width:252,height:252)
            .buttonStyle(.plain)
    }
    private func face(_ agenda:CampusAgenda,at now:Date) -> some View {
        // A hidden card can outlive an access grant. Guard the first frame before its refresh task runs.
        let granted = !tile.isPreview && agenda.calendarID != nil && CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event))
        let items = agenda.visibleEvents(at:now,live:granted ? session.live : [])
        let error = !tile.isPreview && (session.accessError != nil || session.badAgenda)
        return VStack(alignment:.leading,spacing:0) {
            HStack(spacing:7) {
                Button {
                    tile.options["orbitMode"] = nil
                } label: {
                    Image(systemName:"calendar")
                        .font(.system(size:14,weight:.medium)).frame(width:24,height:26)
                        .contentShape(Rectangle())
                }.help(orbitText("Ay görünümüne dön","Back to month")).accessibilityLabel(orbitText("Ay görünümü","Month view"))
                Text(orbitText("Sıradaki","Up next")).font(.system(size:15,weight:.semibold))
                Spacer()
                if error { Image(systemName:"exclamationmark.triangle.fill").foregroundStyle(Metrics.amber).help(session.accessError ?? "") }
                Button { tile.desktop?.show(tile) } label: {
                    Image(systemName:"plus").font(.system(size:13,weight:.semibold))
                        .frame(width:26,height:26).background(.white.opacity(0.12),in:Circle())
                }.accessibilityLabel(orbitText("Etkinlik ekle","Add event"))
            }.overlay(alignment:.bottomLeading) {
                // Between the title and the first event, where nothing has to move.
                if !tile.isPreview,!session.badAgenda,
                   let copy = agenda.doubtful(Array(items.prefix(4)),at:now,failed:session.failedCopy) {
                    CampusCopyButton(tile:tile,session:session,copy:copy,now:now,look:.line).offset(x:31,y:9)
                }
            }.padding(.bottom,9)
            if !tile.isPreview && session.partialCalendar {
                Text(orbitText("Kısmi takvim","Partial calendar")).font(.caption).foregroundStyle(Metrics.amber)
            }
            if let first = items.first {
                Button { tile.desktop?.show(tile) } label: {
                    VStack(alignment:.leading,spacing:3) {
                        HStack(alignment:.firstTextBaseline,spacing:5) {
                            Text(first.timeLeft(at:now))
                                .readingChange(first.timeLeft(at:now), numbers: true)
                                .font(.system(size:first.pastDue(at:now) ? 15:30,weight:.semibold,design:.rounded)).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.72)
                            Spacer(minLength:0)
                            Text(first.kind.label).font(.system(size:12,weight:.semibold)).lineLimit(1)
                                .foregroundStyle(first.kind.accent).layoutPriority(1)
                        }
                        Text(first.title).font(.system(size:14.5,weight:.semibold)).lineLimit(1)
                        Text(first.kind == .homework ? first.deadlineStamp(at:now):detail(first)).font(.system(size:11.5,weight:.medium)).monospacedDigit()
                            .lineLimit(1).opacity(0.74)
                        Spacer(minLength:5)
                        ForEach(Array(items.dropFirst().prefix(3))) { entry in
                            Rectangle().fill(.white.opacity(0.11)).frame(height:0.7)
                            HStack(spacing:6) {
                                Circle().fill(entry.kind.accent).frame(width:6,height:6)
                                Text(entry.title).font(.system(size:12.5,weight:.medium)).lineLimit(1)
                                Spacer(minLength:1)
                                Text(rowTime(entry,at:now)).font(.system(size:11.5,weight:.medium))
                                    .monospacedDigit().opacity(0.8).lineLimit(1).fixedSize()
                            }.frame(height:23)
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }.accessibilityElement(children:.combine)
            } else {
                Spacer()
                VStack(spacing:10) {
                    Image(systemName:error ? "calendar.badge.exclamationmark":"calendar.badge.plus")
                        .font(.system(size:26)).foregroundStyle(error ? Metrics.amber:Metrics.cyan)
                    Text(emptyMessage(agenda,error:error)).font(.callout).multilineTextAlignment(.center)
                    Button(orbitText("Etkinlik ekle","Add event")) { tile.desktop?.show(tile) }
                        .font(.system(size:13,weight:.medium)).padding(.horizontal,14).padding(.vertical,7)
                        .background(.white.opacity(0.12),in:Capsule())
                }.frame(maxWidth:.infinity)
                Spacer()
            }
        }.padding(16).frame(width:252,height:252)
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
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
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
