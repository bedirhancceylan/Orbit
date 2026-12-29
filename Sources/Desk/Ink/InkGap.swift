import SwiftUI
import EventKit

/// Distances on the ribbon are elapsed seconds, including on days that
/// cross midnight or daylight-saving changes. No agenda titles are copied.
struct GapPlan: Equatable {
    static let horizon: TimeInterval = 2*3600
    static let lead: TimeInterval = 120
    static let shortest = 5
    static let longest = 90
    enum Source { case free, agenda, loading, unavailable }
    let now:Date
    let source:Source
    let busy:[DateInterval]
    let slot:DateInterval?

    init(at now:Date, events:[CampusEvent], source:Source = .agenda) {
        self.now = now
        self.source = source
        guard source == .agenda || source == .free else {
            busy=[]; slot=nil
            return
        }
        let until = now+Self.horizon
        // An event just beyond the right edge can still shorten the last
        // session. Zero-duration deadlines reserve their start minute.
        let rows = events.compactMap { event -> DateInterval? in
            let start = max(event.start,now)
            let end = min(until+Self.lead,max(event.end,event.start+60))
            return end > start ? DateInterval(start:start,end:end):nil
        }.sorted{$0.start<$1.start}
        var merged = [DateInterval]()
        for row in rows {
            if let last = merged.last, row.start <= last.end {
                merged[merged.count-1] = DateInterval(start:last.start,end:max(last.end,row.end))
            } else { merged.append(row) }
        }
        busy=merged
        var cursor=now, first:DateInterval?
        for range in merged {
            let limit = min(until,range.start-Self.lead)
            if limit.timeIntervalSince(cursor) >= Double(Self.shortest*60) {
                first=DateInterval(start:cursor,end:limit)
                break
            }
            cursor = range.end
        }
        if first == nil, until.timeIntervalSince(cursor) >= Double(Self.shortest*60) {
            first=DateInterval(start:cursor,end:until)
        }
        slot=first
    }
    var capacity:Int {min(Self.longest,Int((slot?.duration ?? 0)/60))}
    func minutes(_ preferred:Int)->Int { min(capacity,max(Self.shortest,preferred)) }
    func canStart(_ duration:Int)->Bool {
        slot?.start == now && (Self.shortest...Self.longest).contains(duration) && duration <= capacity
    }
    func fraction(_ date:Date)->Double {
        min(1,max(0,date.timeIntervalSince(now)/Self.horizon))
    }
}

extension Desktop {
    // Read only the active profile. The user may also keep this card separate.
    func gapSources(for card:Tile)->[Tile] {
        guard card.options["gapLocalOnly"] != "1" else{return [card]}
        return [card] + current.placements.compactMap { row in
            guard let source=item(row.id), source.panel == .calendar,
                  source.mode == "upcoming", !source.isPreview else { return nil }
            return source
        }
    }
    @MainActor func gapPlan(for card:Tile,at now:Date)->GapPlan {
        var events=[CampusEvent](), linked=false
        for tile in gapSources(for:card) {
            let agenda=tile.campusAgenda, session=tile.campus
            if session.badAgenda {return GapPlan(at:now,events:[],source:.unavailable)}
            if session.importBusy {return GapPlan(at:now,events:[],source:.loading)}
            var rows=agenda.saved
            if let key=agenda.calendarID {
                guard CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event)),session.accessError==nil else {
                    return GapPlan(at:now,events:[],source:.unavailable)
                }
                guard session.live.count<2000 else{return GapPlan(at:now,events:[],source:.unavailable)}
                guard session.hasGapReading(key,at:now) else{return GapPlan(at:now,events:[],source:.loading)}
                linked=true
                rows += session.live
            }
            events += rows.filter{agenda.enabled.contains($0.kind) && max($0.end,$0.start+60)>now}
        }
        return GapPlan(at:now,events:events,source:linked || !events.isEmpty ? .agenda:.free)
    }
    /// Always check again on click. A just-arrived meeting must never silently
    /// shorten a session the person already selected.
    @MainActor @discardableResult func startGap(_ tile:Tile,minutes:Int,at now:Date = .now)->Bool {
        guard writable,!quitting,!tile.isPreview,tile.inkDesign == .gap,
              item(tile.id) === tile, current.contains(tile.id), tile.timer.phase == .ready,inkFocus==nil,
              gapPlan(for:tile,at:now).canStart(minutes) else{return false}
        focus.start(tile:tile,label:tile.label.isEmpty ? InkDesign.gap.name:tile.label,minutes:minutes)
        guard tile.timer.running else{return false}
        tick()
        save()
        return true
    }
}

private struct GapSourceObserver:View {
    @ObservedObject var tile:Tile
    @ObservedObject var session:CampusSession
    let visible:Bool
    let changed:()->Void
    var body:some View {
        let key = visible ? tile.campusAgenda.calendarID:nil
        Color.clear.frame(width:0,height:0)
            .onReceive(tile.$options.map{$0["campusAgenda"]}.removeDuplicates().dropFirst()) {_ in if visible {changed()}}
            .onReceive(session.objectWillChange) {_ in if visible {changed()}}
            .task(id:key) {
                guard key != nil else{return}
                while !Task.isCancelled {
                    session.refresh(tile,force:true)
                    do {try await Task.sleep(for:.seconds(120))} catch{return}
                }
            }
            .onReceive(NotificationCenter.default.publisher(for:.EKEventStoreChanged)){_ in
                if key != nil {session.refresh(tile,force:true)}
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)){_ in
                if key != nil {session.refresh(tile,force:true)}
                if visible {changed()}
            }
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in
                if key != nil {session.refresh(tile)}
                if visible {changed()}
            }
    }
}

struct InkGap:View {
    @ObservedObject var tile:Tile
    @ObservedObject var desk:Desktop
    let visible:Bool
    @State private var editor = false
    @State private var now = Date.now
    @State private var warning = false
    var body:some View {
        let sources = desk.gapSources(for:tile)
        let plan = desk.gapPlan(for:tile,at:now)
        let minutes = plan.minutes(Int(tile.options["gapMinutes"] ?? "") ?? 25)
        InkGapFace(plan:plan,minutes:minutes,interactive:true,conflict:desk.inkFocus != nil,adjust:{ value in
            if value != minutes {tile.options["gapMinutes"] = String(value)}
        }, start:{
            if !desk.startGap(tile,minutes:minutes) {now = .now;warning=true}
        }, configure:{editor=true})
        .background {
            ForEach(sources) {source in
                GapSourceObserver(tile:source,session:source.campus,visible:visible) {now = .now}
            }
        }
        .onReceive(desk.focus.objectWillChange) {_ in if visible {now = .now}}
        .task(id:visible) {
            guard visible else{return}
            while !Task.isCancelled {
                now = .now
                do {try await Task.sleep(for:.seconds(15))} catch{return}
            }
        }
        .alert(orbitText("Odak başlatılamadı","Couldn’t start focus"),isPresented:$warning) {
            Button(orbitText("Tamam","OK"),role:.cancel){}
        } message:{
            Text(desk.inkFocus != nil ? orbitText("Bir odak zaten etkin.","A focus session is already active."):
                    orbitText("Ajanda değişti. Yeni aralığı kontrol et.","Your agenda changed. Check the new window."))
        }
        .popover(isPresented:$editor) {
            ScrollView {InkGapSettings(tile:tile).padding(18)}
                .frame(width:350,height:404).preferredColorScheme(.dark)
        }
    }
}

struct InkGapSettings:View {
    @ObservedObject var tile:Tile
    @ObservedObject var session:CampusSession
    @State private var begin = Date.now+1800
    @State private var length = 30
    init(tile:Tile) {self.tile=tile;self.session=tile.campus}
    var body:some View {
        let agenda=tile.campusAgenda
        VStack(alignment:.leading,spacing:13) {
            Text(orbitText("Odak aralığı","Focus window")).font(.title3.bold())
            Toggle(orbitText("Bu profildeki Sıradaki kartlarını kullan","Include Upcoming cards in this profile"),
                   isOn:Binding(get:{tile.options["gapLocalOnly"] != "1"},set:{tile.options["gapLocalOnly"] = $0 ? nil:"1"}))
            Text(orbitText("Orbit iki saat içinde en az 5 dakika boşluk arar. Etkinlikten önce 2 dakika bırakır.",
                           "Orbit finds a gap of at least 5 minutes within two hours and leaves 2 minutes before events."))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if session.badAgenda {
                Text(orbitText("Ajanda okunamadı. Kayıtlar korundu.","Can’t read this agenda. Records retained."))
            } else {
                Divider()
                DatePicker(orbitText("Meşgul","Busy from"),selection:$begin,displayedComponents:[.date,.hourAndMinute])
                HStack {
                    Stepper(orbitText("\(length) dk","\(length) min"),value:$length,in:5...180,step:5)
                    Spacer()
                    Button(orbitText("Aralık ekle","Block time")) {
                        let date=Calendar.current.dateInterval(of:.minute,for:begin)?.start ?? begin
                        tile.campusAgenda.saved.append(CampusEvent(title:orbitText("Meşgul","Busy"),kind:.meeting,
                            start:date,end:date+Double(length*60)))
                    }.buttonStyle(.borderedProminent).tint(.teal).disabled(agenda.saved.count>=CampusICS.maximum || begin+Double(length*60) <= Date.now)
                }
                ForEach(agenda.saved.filter{$0.source=="manual"}.sorted{$0.start<$1.start}) {event in
                    HStack {
                        Text(CampusClock.format(event.start,"d MMM · HH:mm",zone:.current)+" – "+CampusClock.format(event.end,"HH:mm",zone:.current))
                        Spacer()
                        Button(orbitText("Kaldır","Remove")) {tile.campusAgenda.saved.removeAll{$0.id==event.id}}
                            .buttonStyle(.link)
                    }.font(.callout)
                }
                if !tile.isPreview {
                    Divider()
                    HStack {
                        Button(orbitText("Takvimleri göster","Show calendars")) {session.refresh(tile,prompt:true,force:true)}
                            .disabled(session.reading)
                        Button(orbitText("ICS ekle","Add ICS")) {session.importFile(tile)}.disabled(session.importBusy)
                    }
                    if !session.calendars.isEmpty && CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event)) {
                        Picker(orbitText("Takvim","Calendar"),selection:Binding(get:{agenda.calendarID ?? ""},set:{key in
                            if key.isEmpty {session.disconnect(tile)}
                            else {tile.campusAgenda.calendarID=key; session.refresh(tile,force:true)}
                        })) {
                            Text(orbitText("Yok","None")).tag("")
                            ForEach(session.calendars.keys.sorted(),id:\.self){key in
                                Text(session.calendars[key] ?? "").tag(key)
                            }
                        }
                    } else if agenda.calendarID != nil {
                        Button(orbitText("Bağlantıyı kes","Disconnect")) {session.disconnect(tile)}
                    }
                    if let message=session.accessError ?? session.note { Text(message).font(.caption) }
                    ForEach(agenda.imported.keys.sorted(),id:\.self) {key in
                        HStack {
                            Text("ICS · "+(agenda.imported[key]?.formatted(date:.abbreviated,time:.shortened) ?? ""))
                            Spacer()
                            Button(orbitText("Kaldır","Remove")) {
                                var updated=tile.campusAgenda
                                updated.imported[key]=nil
                                updated.saved.removeAll{$0.source==key}
                                tile.campusAgenda=updated
                            }.buttonStyle(.link)
                        }.font(.callout)
                    }
                    Text(orbitText("Takvim erişimi isteğe bağlı. Yalnızca seçilen takvim okunur. ICS dosyaları içe aktarıldığı haliyle kalır.",
                                   "Calendar access is optional. Only the chosen calendar is read. ICS files remain snapshots."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
            .environment(\.locale,Locale(identifier:orbitText("tr_TR","en_GB")))
    }
}
