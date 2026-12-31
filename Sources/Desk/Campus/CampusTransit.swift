import SwiftUI

extension CampusPlan.Window {
    var headline:String {
        switch state {
        case .choose: return orbitText("Güzergâh seç","Select a route")
        case .invalid: return orbitText("Tarife gerekli","Schedule needed")
        case .expired: return orbitText("Tarife bitti","Schedule expired")
        case .later: return orbitText("Dönem başlamadı","Not in effect")
        case .noService,.holiday: return orbitText("Bugün sefer yok","No service today")
        case .lastPassed: return orbitText("Son sefer geçti","Last shuttle left")
        case .missed: return Self.noMoreToday
        case .reduced: return orbitText("Payın azaldı","Leave soon")
        case .go: return orbitText("Şimdi çık","Leave now")
        case .waiting,.tomorrow,.otherDay:
            guard let minutes,let leave else { return "—" }
            if minutes < 60 { return orbitText("\(minutes) dk sonra çık","Leave in \(minutes) min") }
            if state == .tomorrow { return orbitText("Yarın ","Tomorrow ")+CampusClock.format(leave,"HH:mm") }
            if state == .otherDay { return CampusClock.format(leave,"d MMM HH:mm") }
            return orbitText("Çıkış ","Leave ")+CampusClock.format(leave,"HH:mm")
        }
    }
}

extension CampusPlan.Window {
    static var noMoreToday:String { orbitText("Bugün başka sefer yok","No more shuttles today") }
    static func tooLate(_ time:String) -> String {
        orbitText("\(time) servisine artık yetişemezsin","You can’t make the \(time) shuttle anymore")
    }
    var missedText:String? { missed.map { Self.tooLate(CampusClock.format($0,"HH:mm")) } }
    private var nextIsLater:Bool { state == .tomorrow || state == .otherDay }

    /// Lines under the headline, for a card with room for whole sentences.
    func notes(_ route:CampusRoute?) -> [String] {
        if state == .expired,let route { return [Self.lastDay(route)] }
        return [missedText,nextIsLater ? Self.noMoreToday:nil].compactMap { $0 }
    }
    /// The departure of the timetable. The time beside the route is the time to leave.
    static func departs(_ time:Date) -> String { orbitText("Sefer ","Departs ")+CampusClock.format(time,"HH:mm") }
    /// The one short remark that fits beside the countdown.
    var remark:String? {
        if nextIsLater { return orbitText("Bugün başka sefer yok","No more today") }
        return missed.map { time in
            let stamp = CampusClock.format(time,"HH:mm")
            return orbitText("\(stamp) için geç","Too late for \(stamp)")
        }
    }
    static func lastDay(_ route:CampusRoute) -> String {
        orbitText("Son geçerli gün: ","Last valid day: ")+CampusClock.format(route.last,"d MMMM yyyy")
    }
    /// The button of a card without a departure. It opens the timetable, where
    /// the official page comes first once the term is over.
    var remedy:String {
        switch state {
        case .choose: return orbitText("Hat seç","Choose route")
        case .expired: return orbitText("Güncel saatleri bul","Find current times")
        default: return orbitText("Tarifeyi aç","View schedule")
        }
    }
    var alertText:String? {
        departures.first.map { time in
            let stamp = CampusClock.format(time,"HH:mm")
            return orbitText("\(stamp) servisi için çıkış zamanı. Resmî tarifeyi kontrol et.",
                             "Time to leave for the \(stamp) shuttle. Check the official timetable.")
        }
    }
}

extension CampusPlan.Window {
    /// This is time to leave in the next hour, never a bus position.
    func departureProgress(at now: Date) -> Double? {
        guard let leave, [.waiting, .tomorrow, .go, .reduced].contains(state) else { return nil }
        let remaining = leave.timeIntervalSince(now)
        guard remaining.isFinite, remaining < 3600 else { return nil }
        return 1 - max(0, remaining) / 3600
    }
}

struct ShuttleFace:View {
    @ObservedObject var tile:Tile
    var body:some View {
        Group {
            if tile.isPreview { face(.example,at:CampusPlan.exampleMoment) }
            else { TimelineView(.everyMinute) { tick in face(tile.campusPlan,at:tick.date) } }
        }
        .frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
        .task { if !tile.isPreview { tile.campus.validateAlert(tile) } }
    }
    private func departureMarker(_ progress: Double, urgent: Bool) -> some View {
        let color = urgent ? Metrics.amber : Metrics.cyan
        return GeometryReader { proxy in
            let width = max(0, proxy.size.width - 8)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.24)).frame(height: 2)
                Capsule().fill(color).frame(width: width * progress + 4, height: 2)
                Circle().fill(color).frame(width: 8, height: 8).offset(x: width * progress)
            }.readingChange(progress)
        }.frame(height: 8).padding(.top, 3).accessibilityHidden(true)
    }

    func face(_ model:CampusPlan,at now:Date) -> some View {
        let trip = model.window(at:now)
        let route = model.current
        let urgent = trip.state == .reduced
        let calendar = CampusClock.istanbul
        let available = trip.leave != nil
        let notes = trip.notes(route)
        return Button { tile.desktop?.show(tile) } label: {
            VStack(alignment:.leading,spacing:0) {
                HStack(spacing:6) {
                    Image(systemName:"bus.fill").font(.system(size:13,weight:.semibold))
                        .foregroundStyle(Metrics.cyan)
                    if let route {
                        ViewThatFits(in:.horizontal) {
                            Text(route.direction).font(.system(size:13,weight:.semibold)).fixedSize()
                            Text(route.direction).font(.system(size:11.5,weight:.semibold)).fixedSize()
                            Text((route.outbound ? "→ " : "← ")+route.name)
                                .font(.system(size:11.5,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.9)
                        }.accessibilityLabel(route.direction)
                    } else {
                        Text(orbitText("Kampüsten Çıkış","Campus Shuttle"))
                            .font(.system(size:13,weight:.semibold)).lineLimit(1)
                    }
                    Spacer(minLength:2)
                    if let leave=trip.leave {
                        Text(CampusClock.format(leave,"HH:mm")).font(.system(size:11.5,weight:.semibold))
                            .monospacedDigit().opacity(0.8).fixedSize()
                            .accessibilityLabel(orbitText("Çıkış ","Leave ")+CampusClock.format(leave,"HH:mm"))
                    }
                }
                Spacer()
                Text(trip.headline)
                    .font(.system(size:trip.headline.count>16 ? 23.5:27,weight:.semibold,design:.rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.78)
                    .foregroundStyle(urgent ? Metrics.amber:Color.white)
                if let progress = trip.departureProgress(at: now) {
                    departureMarker(progress, urgent: urgent)
                        .id(trip.leave)
                }
                ForEach(notes,id:\.self) { note in
                    Text(note).font(.system(size:12,weight:.medium)).monospacedDigit().opacity(0.8)
                        .lineLimit(1).minimumScaleFactor(0.78).padding(.top,3)
                }
                Spacer()
                if available {
                    HStack(spacing:10) {
                        Image(systemName:"clock").font(.system(size:11)).opacity(0.73)
                        ForEach(Array(trip.departures.enumerated()),id:\.element) { i,time in
                            let today = calendar.isDate(time,inSameDayAs:now)
                            Text(CampusClock.format(time,today ? "HH:mm":"EEE HH:mm"))
                                .monospacedDigit().font(.system(size:12.5,weight:i==0 ? .semibold:.medium))
                                .opacity(i==0 ? 0.94:0.68).lineLimit(1).minimumScaleFactor(0.78)
                        }
                        Spacer(minLength:0)
                        if let alarm = model.alarm,alarm > now {
                            Image(systemName:"bell.fill").font(.system(size:11)).foregroundStyle(Metrics.cyan)
                        }
                    }
                } else {
                    Label(trip.remedy,systemImage:"arrow.up.right")
                        .font(.system(size:12,weight:.medium)).opacity(0.75).lineLimit(1)
                }
            }.padding(.horizontal,14).padding(.vertical,14).frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityElement(children:.combine)
        .accessibilityHint(orbitText("Tarifeyi ve çıkış ayarlarını aç","Open timetable and departure settings"))
    }
}

struct ShuttleSettings:View {
    @ObservedObject var tile:Tile
    @ObservedObject private var session:CampusSession
    @State private var holiday = Date()
    @State private var special = ""
    @State private var adding = false
    @State private var editing: CampusRoute?
    @State private var deleting = false
    init(tile:Tile) {
        self.tile = tile
        self.session = tile.campus
    }
    private func update(_ transform:(inout CampusPlan)->Void) {
        var plan = tile.campusPlan
        session.cancelAlert(tile)
        transform(&plan)
        plan.alarm = nil
        tile.campusPlan = plan
    }
    var body:some View {
        let plan = tile.campusPlan
        return VStack(alignment:.leading,spacing:10) {
            if session.badPlan {
                Text(orbitText("Tarife okunamadı. Önceki kayıt korunuyor.","Cannot read the timetable. Earlier record retained.")).foregroundStyle(.orange)
            } else {
                Picker(orbitText("Favori","Favorite"),selection:Binding(get:{plan.favorite ?? ""},set:{ id in
                    update { $0.favorite = id.isEmpty ? nil:id }
                })) {
                    Text(orbitText("Güzergâh seç","Select a route")).tag("")
                    ForEach(plan.routes) { route in
                        Text(route.direction+" · "+(route.official ? "SU":route.station)).tag(route.id)
                    }
                }
                let ended = plan.current?.official == true && plan.window(at:Date()).state == .expired
                if let route = plan.current {
                    details(route,plan:plan)
                    Divider()
                    exception(route)
                }
                if !ended { source }
                Text(orbitText("Saatler İstanbul saatidir. Yalnız kalkış noktaları kullanılır. Rezervasyon ve güncel değişiklikleri resmî sayfadan doğrula.",
                               "Times are in Istanbul. Only origin departures are used. Check reservations and service changes on the official page."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Button(orbitText("Elle tarife ekle…","Add a manual timetable…")) { editing = nil; adding = true }
            }
        }
        .sheet(isPresented:$adding) {
            CampusRouteEditor(route:editing) { route in
                update { old in
                    old.custom.removeAll(where:{$0.id == route.id})
                    old.custom.append(route)
                    old.favorite = route.id
                }
                adding = false
            }
        }
        .confirmationDialog(orbitText("Bu yerel tarifeyi kaldır?","Remove this local timetable?"),isPresented:$deleting) {
            Button(orbitText("Kaldır","Remove"),role:.destructive) {
                guard let route = plan.current,!route.official else { return }
                update { old in
                    old.custom.removeAll(where:{$0.id == route.id})
                    old.overrides[route.id] = nil
                    old.favorite = nil
                }
            }
        }
    }

    @ViewBuilder private var source:some View {
        if let url = URL(string:CampusRoute.officialPage) {
            Link(orbitText("Sabancı Üniversitesi · Resmî seferler","Sabancı University · Official timetable"),destination:url)
        }
    }

    @ViewBuilder private func details(_ route:CampusRoute,plan:CampusPlan) -> some View {
        let dates = CampusClock.format(route.first,"d MMM yyyy")+" – "+CampusClock.format(route.last,"d MMM yyyy")
        let checked = CampusClock.format(route.checked,"dd.MM.yyyy")
        let now = Date()
        let trip = plan.window(at:now)
        let custom = !(plan.overrides[route.id] ?? [:]).isEmpty
        Text(route.direction).font(.headline)
        if trip.state == .expired {
            Text(CampusPlan.Window.lastDay(route)).foregroundStyle(.orange)
            Text(route.official ? orbitText("Bu saatler artık geçerli değil. Yeni saatleri resmî sayfada bul, sonra elle ekle.",
                                            "These times are no longer valid. Find the new ones on the official page, then add them manually.")
                                : orbitText("Bu saatler artık geçerli değil. Düzenle ile yeni dönemi gir.",
                                            "These times are no longer valid. Choose Edit to enter the new term."))
                .fixedSize(horizontal:false,vertical:true)
            if route.official { source }
        }
        Text(orbitText("Kalkış durağı · ","Departure stop · ")+route.departureStop)
        Text(route.official ? orbitText("Sabancı Üniversitesi · dönem kopyası","Sabancı University · term snapshot") : orbitText("Elle girildi","Entered manually"))
            .font(.callout)
        Text(dates+"\n"+orbitText("Son kontrol · ","Last checked · ")+checked)
            .font(.caption).foregroundStyle(.secondary)
        if custom { Text(orbitText("Özel günler elle düzenlendi.","Date exceptions are edited locally.")).font(.caption).foregroundStyle(.orange) }
        if let reverse = plan.routes.first(where:{$0.name == route.name && $0.outbound != route.outbound && $0.official == route.official}) {
            Button(orbitText("Yönü değiştir","Reverse direction")) { update { $0.favorite = reverse.id } }
        }
        if !route.official {
            HStack {
                Button(orbitText("Düzenle…","Edit…")) { editing = route; adding = true }
                Button(orbitText("Tarifeyi sil","Remove timetable")) { deleting = true }
            }
        }
        Stepper(orbitText("Yürüyüş · \(plan.walk) dk","Walk · \(plan.walk) min"),
                value:Binding(get:{plan.walk},set:{ n in update { $0.walk = n } }),in:0...180)
        Stepper(orbitText("Güvenlik payı · \(plan.buffer) dk","Buffer · \(plan.buffer) min"),
                value:Binding(get:{plan.buffer},set:{ n in update { $0.buffer = n } }),in:0...120)
        if let leave = trip.leave,let departure = trip.departures.first {
            Text(orbitText("Çıkış ","Leave ")+CampusClock.format(leave,"d MMM HH:mm")+"  ·  "+orbitText("Sefer ","Departure ")+CampusClock.format(departure,"d MMM HH:mm"))
                .font(.callout.monospacedDigit())
            if trip.state == .tomorrow || trip.state == .otherDay {
                Text(trip.exception ? orbitText("Özel gün · sonraki sefer","Exception · next service") : orbitText("Bugün başka sefer yok.","No more departures today.")).font(.caption)
            }
            if route.official && ((route.id == "kadikoy-in" && CampusClock.clock(departure) == "02:00") ||
                                  (route.id == "metro-in" && CampusClock.clock(departure) == "00:45")) {
                let hours = route.id == "kadikoy-in" ? orbitText("3,5","3.5") : "3"
                Text(orbitText("Bu gece seferine en az \(hours) saat önce rezervasyon gerekir.","Reserve this night service at least \(hours) hours ahead.")).font(.callout).foregroundStyle(.orange)
            }
        } else if trip.state != .expired { Text(trip.headline).foregroundStyle(.orange) }
        if let missed = trip.missedText { Text(missed).font(.callout) }
        if !tile.isPreview {
            if let alarm = plan.alarm, alarm > now {
                HStack {
                    Text(orbitText("Uyarı · ","Alert · ")+CampusClock.format(alarm,"d MMM HH:mm"))
                    Button(orbitText("Kapat","Turn off")) { update { _ in } }
                }
            } else if trip.alertDate != nil {
                Button(orbitText("Bu sefer için çıkışta bir kez bildir","Notify once when it’s time to leave")) { session.notify(tile) }
                    .disabled(session.alertBusy)
                Text(orbitText("Bildirim izni gerekir. Düzenleme uyarıyı iptal eder.","Requires notification access. Editing cancels the alert."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let note = session.note { Text(note).font(.caption) }
        }
    }

    @ViewBuilder private func exception(_ route:CampusRoute) -> some View {
        let key = CampusRoute.key(holiday)
        let inside = key >= CampusRoute.key(route.first) && key <= CampusRoute.key(route.last)
        DisclosureGroup(orbitText("Tatil veya özel gün","Holiday or exception")) {
            VStack(alignment:.leading,spacing:7) {
                DatePicker(orbitText("Gün","Day"),selection:$holiday,displayedComponents:.date)
                    .environment(\.locale,CampusClock.locale)
                    .environment(\.timeZone,CampusClock.istanbul.timeZone)
                TextField(orbitText("08:30 15:00 · tatilde boş bırak","08:30 15:00 · leave blank for no service"),text:$special)
                HStack {
                    Button(orbitText("Uygula","Apply")) {
                        guard let departures = CampusRoute.parse(special) else { return }
                        update { $0.overrides[route.id,default:[:]][key] = departures }
                    }.disabled(!inside || CampusRoute.parse(special) == nil)
                    if let exceptions = route.special[key] {
                        Text(exceptions.isEmpty ? orbitText("Tatil","Holiday") : CampusRouteEditor.timeString(exceptions)).font(.caption)
                        Button(orbitText("Geri al","Undo")) { update { $0.overrides[route.id]?[key] = nil } }
                    }
                }
                if !inside { Text(orbitText("Dönem dışında.","Outside this term.")).font(.caption) }
            }
        }
    }
}

private struct CampusRouteEditor:View {
    let id:String
    var apply:(CampusRoute)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var name:String
    @State private var stop:String
    @State private var out:Bool
    @State private var starts:Date
    @State private var ends:Date
    @State private var times:[String]
    init(route:CampusRoute?,apply:@escaping (CampusRoute)->Void) {
        id = route?.id ?? UUID().uuidString
        self.apply = apply
        _name = State(initialValue:route?.name ?? "")
        _stop = State(initialValue:route?.station ?? "")
        _out = State(initialValue:route?.outbound ?? true)
        _starts = State(initialValue:route?.first ?? .now)
        _ends = State(initialValue:route?.last ?? CampusClock.istanbul.date(byAdding:.month,value:1,to:.now) ?? .now)
        _times = State(initialValue:(1...7).map { Self.timeString(route?.byDay[$0] ?? []) })
    }
    static func timeString(_ values:[Int]) -> String {
        values.map { String(format:"%02d:%02d",$0/60,$0%60) }.joined(separator:" ")
    }
    var body:some View {
        let cal = CampusClock.istanbul
        let labels = orbitText("Pazar Pazartesi Salı Çarşamba Perşembe Cuma Cumartesi","Sunday Monday Tuesday Wednesday Thursday Friday Saturday").split(separator:" ")
        let dayCount = cal.dateComponents([.day],from:cal.startOfDay(for:starts),to:cal.startOfDay(for:ends)).day ?? -1
        return VStack(alignment:.leading,spacing:12) {
            Text(orbitText("Dönemli tarife","Term timetable")).font(.headline)
            ScrollView {
                VStack(alignment:.leading,spacing:8) {
                    TextField(orbitText("Kampüs dışı güzergâh adı","Off-campus destination"),text:$name)
                    Picker(orbitText("Yön","Direction"),selection:$out) {
                        Text(orbitText("Kampüsten","From campus")).tag(true)
                        Text(orbitText("Kampüse","To campus")).tag(false)
                    }.pickerStyle(.segmented)
                    TextField(orbitText("Kalkış durağı","Departure stop"),text:$stop)
                    DatePicker(orbitText("İlk gün","First day"),selection:$starts,displayedComponents:.date)
                    DatePicker(orbitText("Son gün","Last day"),selection:$ends,displayedComponents:.date)
                    Text(orbitText("İstanbul saati · 08:15 14:30 gibi gir. Sefer yoksa boş bırak.","Istanbul time · Enter 08:15 14:30. Leave blank if no service.")).font(.caption)
                    ForEach([2,3,4,5,6,7,1],id:\.self) { n in
                        HStack {
                            Text(String(labels[n-1])).frame(width:87,alignment:.leading)
                            TextField("HH:mm",text:$times[n-1]).accessibilityLabel(String(labels[n-1]))
                            if CampusRoute.parse(times[n-1]) == nil { Image(systemName:"exclamationmark.circle").foregroundStyle(.red) }
                        }
                    }
                    Button(orbitText("Pazartesiyi hafta içine kopyala","Copy Monday to weekdays")) {
                        for i in 2...5 { times[i] = times[1] }
                    }
                    if !(0...366).contains(dayCount) { Text(orbitText("En çok bir yıllık geçerli bir dönem seç.","Select a valid term of up to one year.")).foregroundStyle(.orange) }
                }.padding(.trailing,6)
            }
            HStack {
                Button(orbitText("Vazgeç","Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(orbitText("Uygula","Apply")) {
                    let dayMap = Dictionary(uniqueKeysWithValues:times.enumerated().map { ($0.offset+1,CampusRoute.parse($0.element) ?? []) })
                    apply(.init(id:id,name:CampusEvent.safeText(name,limit:70),station:CampusEvent.safeText(stop,limit:70),
                                outbound:out,first:cal.startOfDay(for:starts),last:cal.startOfDay(for:ends),checked:.now,byDay:dayMap))
                }.disabled(CampusEvent.safeText(name).isEmpty || CampusEvent.safeText(stop).isEmpty ||
                           !(0...366).contains(dayCount) || times.contains(where:{ CampusRoute.parse($0) == nil }) ||
                           times.allSatisfy({ CampusRoute.parse($0)?.isEmpty == true }))
            }
        }.environment(\.locale,CampusClock.locale).environment(\.timeZone,cal.timeZone).padding(18).frame(width:398,height:min(554,(NSScreen.main?.visibleFrame.height ?? 640)-92))
    }
}
