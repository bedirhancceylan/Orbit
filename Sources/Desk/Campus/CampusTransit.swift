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

extension CampusPlan.Window {
    /// The largest words of the card. In the last hour the minutes count, before that the time to leave does.
    enum Lead:Equatable { case minutes(Int), time(Date,day:String?), words(String) }
    var lead:Lead {
        guard [.waiting,.tomorrow,.otherDay].contains(state),let minutes,let leave else { return .words(headline) }
        if minutes < 60 { return .minutes(minutes) }
        switch state {
        case .tomorrow: return .time(leave,day:orbitText("Yarın","Tomorrow"))
        case .otherDay: return .time(leave,day:CampusClock.format(leave,"d MMM"))
        default: return .time(leave,day:nil)
        }
    }
    /// Goes on with the sentence of the large words: after the minutes the time, after the time how long it still takes.
    var beside:String? {
        guard let leave,let minutes else { return nil }
        let stamp = CampusClock.format(leave,"HH:mm"), wait = CampusPlan.wait(minutes)
        switch lead {
        case .minutes: return orbitText("Saat ","At ")+stamp
        case .time: return orbitText("\(wait) sonra çık","Leave in \(wait)")
        case .words: return orbitText("Çıkış ","Leave ")+stamp
        }
    }
    /// What a card without a departure can say below its headline.
    func hint(_ route:CampusRoute?) -> String? {
        switch state {
        case .choose: return orbitText("Ne zaman çıkman gerektiğini gösterir","Shows when you have to leave")
        case .later: return route.map { orbitText("İlk gün: ","First day: ")+CampusClock.format($0.first,"d MMMM yyyy") }
        default: return notes(route).first
        }
    }
    /// Without these times the card cannot do its work, so the way to them is its main action.
    var needsTimes:Bool { [.choose,.invalid,.expired].contains(state) }
}

struct ShuttleFace:View {
    @ObservedObject var tile:Tile
    var body:some View {
        Group {
            if tile.isPreview { face(.example,at:CampusPlan.exampleMoment) }
            else { TimelineView(.everyMinute) { tick in face(tile.campusPlan,at:tick.date) } }
        }
        .task { if !tile.isPreview { tile.campus.validateAlert(tile) } }
    }
    func face(_ model:CampusPlan,at now:Date) -> some View {
        ShuttleCard(model:model,now:now) { tile.desktop?.show(tile) }
    }
}

/// The last hour before the time to leave. The dot is now and the right end is that time, never the place of a bus.
struct DepartureLine:View,Animatable {
    /// False before the last hour. Then only the line is there.
    let counts:Bool
    var progress:Double
    /// Where the arrival of the card stands.
    var run = 1.0
    /// One ring that leaves the dot when the time has come, from 0 to 1.
    var ring = 0.0
    let color:Color
    var animatableData:AnimatablePair<Double,AnimatablePair<Double,Double>> {
        get { .init(progress,.init(run,ring)) }
        set { (progress,run,ring) = (newValue.first,newValue.second.first,newValue.second.second) }
    }
    /// The middle of the dot. It never leaves the line, also when a spring goes a little too far.
    nonisolated static func place(_ progress:Double,run:Double,width:CGFloat) -> CGFloat {
        4+max(0,width-8)*CGFloat(min(1,max(0,progress))*CardArrival.share(run,1,of:3))
    }

    var body:some View {
        GeometryReader { room in
            let x = Self.place(progress,run:run,width:room.size.width)
            ZStack(alignment:.leading) {
                Capsule().fill(WorkInk.track).frame(height:4)
                if counts {
                    Capsule().fill(color).frame(width:x,height:4)
                    Circle().stroke(color,lineWidth:1.5).frame(width:8,height:8).scaleEffect(1+2*ring)
                        .opacity(ring > 0 && ring < 1 ? 1-ring:0).offset(x:x-4)
                    Circle().fill(color).frame(width:8,height:8).offset(x:x-4)
                }
            }.frame(height:8)
        }.frame(height:8).accessibilityHidden(true)
    }
}

/// Where to, when to leave and which departures follow. The whole card opens the timetable.
private struct ShuttleCard:View {
    let model:CampusPlan
    let now:Date
    let open:()->Void
    @State private var over = false
    @State private var ring = 0.0
    @Environment(\.cardIsLive) private var live
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body:some View {
        let trip = model.window(at:now), route = model.current
        let armed = (model.alarm ?? .distantPast) > now
        Button(action:open) {
            Arriving(ready:true) { run in
                VStack(alignment:.leading,spacing:0) {
                    heading(route,armed:armed)
                    Group {
                        if trip.leave == nil { idle(trip,route:route,there:run > 0) }
                        else { ride(trip,route:route,run:run) }
                    }.padding(.top,16).transition(.opacity)
                }
                .cardInset(textBelow:trip.leave != nil)
                .frame(width:WidgetSize.wide.size.width,height:WidgetSize.wide.size.height,alignment:.topLeading)
                .contentShape(Rectangle())
                .animation(CardLook.motion(.change,reduced:reduced),value:trip.leave == nil)
            }
        }
        .buttonStyle(CardPress()).onHover { over = $0 }
        .onChange(of:trip.state == .go) { _,due in
            // Once, at the minute in which it is time.
            guard due,live,!reduced else { ring = 0; return }
            withAnimation(.timingCurve(0.23,1,0.32,1,duration:0.6)) { ring = 1 }
        }
        .accessibilityLabel(spoken(trip,route:route,armed:armed))
        .accessibilityHint(orbitText("Tarifeyi ve çıkış ayarlarını aç","Open timetable and departure settings"))
    }

    private func heading(_ route:CampusRoute?,armed:Bool) -> some View {
        HStack(spacing:6) {
            Image(systemName:"bus.fill").font(.system(size:13,weight:.medium)).foregroundStyle(WorkInk.gray)
            if let route {
                ViewThatFits(in:.horizontal) {
                    Text(route.direction).cardText(.title,WorkInk.white).fixedSize()
                    Text(route.direction).cardText(.label,WorkInk.white).fixedSize()
                    Text((route.outbound ? "→ ":"← ")+route.name).cardText(.label,WorkInk.white,minimum:0.9)
                }.layoutPriority(1)
            } else {
                Text(orbitText("Kampüsten Çıkış","Campus Shuttle")).cardText(.title,WorkInk.white)
            }
            // The whole card can be pressed. The pointer says so.
            Image(systemName:"chevron.right").font(.system(size:11,weight:.medium)).foregroundStyle(WorkInk.gray)
                .opacity(over ? 1:0).animation(CardLook.motion(.press,reduced:reduced),value:over)
            Spacer(minLength:0)
            if armed {
                Image(systemName:"bell.fill").font(.system(size:12,weight:.medium)).foregroundStyle(WorkInk.ice)
                    .transition(.scale(scale:0.96).combined(with:.opacity))
            }
        }.frame(height:18).animation(CardLook.motion(.change,reduced:reduced),value:armed)
    }

    // MARK: A departure

    private func tint(_ trip:CampusPlan.Window) -> Color { trip.state == .reduced ? WorkInk.gold:WorkInk.ice }

    private func ride(_ trip:CampusPlan.Window,route:CampusRoute?,run:Double) -> some View {
        let notes = trip.notes(route), progress = trip.departureProgress(at:now)
        return VStack(alignment:.leading,spacing:0) {
            HStack(alignment:.firstTextBaseline,spacing:6) {
                lead(trip,role:notes.isEmpty ? .hero:.figure,run:run)
                Spacer(minLength:0)
                if let beside = trip.beside { Text(beside).cardText(.label,WorkInk.gray).fixedSize() }
            }
            // The words may become another kind of words. Nothing below them moves.
            .frame(height:notes.isEmpty ? 44:28).animation(CardLook.motion(.change,reduced:reduced),value:progress == nil)
            ForEach(notes,id:\.self) { note in Text(note).cardText(.note,WorkInk.gray).padding(.top,2) }
            Spacer(minLength:4)
            DepartureLine(counts:progress != nil,progress:progress ?? 0,run:run,ring:ring,color:tint(trip))
                .animation(CardLook.travel(reduced:reduced),value:progress)
                .animation(CardLook.motion(.change,reduced:reduced),value:trip.state)
            departures(trip).padding(.top,10)
        }
    }

    @ViewBuilder private func lead(_ trip:CampusPlan.Window,role:CardLook.Role,run:Double) -> some View {
        switch trip.lead {
        case .minutes(let left):
            if OrbitFormat.current.english { aside("Leave in") }
            CardNumber(run:run,value:Double(left),unit:orbitText("dk","min"),role:role,color:WorkInk.white,quiet:WorkInk.gray) {
                OrbitFormat.current.number($0)
            }
            if !OrbitFormat.current.english { aside("sonra çık") }
        case .time(let time,let day):
            if let day { aside(day) }
            Text(CampusClock.format(time,"HH:mm")).cardText(role,WorkInk.white)
        case .words(let words):
            Text(words).cardText(.figure,tint(trip))
        }
    }
    private func aside(_ words:String) -> some View {
        Text(words).font(.system(size:17,weight:.medium)).lineLimit(1).fixedSize().foregroundStyle(WorkInk.gray)
    }

    /// When one has left, the next one moves to its place and another one follows from the right.
    private func departures(_ trip:CampusPlan.Window) -> some View {
        HStack(spacing:12) {
            Text(orbitText("Sefer","Departs")).foregroundStyle(WorkInk.gray)
            ForEach(trip.departures,id:\.self) { time in
                Text(stamp(time)).foregroundStyle(time == trip.departures.first ? WorkInk.white:WorkInk.gray)
                    .transition(.asymmetric(insertion:.offset(x:14).combined(with:.opacity),removal:.offset(x:-14).combined(with:.opacity)))
            }
            Spacer(minLength:0)
        }
        .font(CardLook.Role.label.font).monospacedDigit().lineLimit(1).frame(height:16)
        .animation(CardLook.travel(reduced:reduced),value:trip.departures)
    }
    private func stamp(_ time:Date) -> String {
        CampusClock.format(time,CampusClock.istanbul.isDate(time,inSameDayAs:now) ? "HH:mm":"EEE HH:mm")
    }

    // MARK: No departure

    private func idle(_ trip:CampusPlan.Window,route:CampusRoute?,there:Bool) -> some View {
        VStack(alignment:.leading,spacing:0) {
            Text(trip.headline).cardText(.figure,WorkInk.white).workWave(there,0,of:3)
            if let hint = trip.hint(route) { Text(hint).cardText(.label,WorkInk.gray).padding(.top,2).workWave(there,1,of:3) }
            Spacer(minLength:4)
            remedy(trip).workWave(there,2,of:3)
        }
    }
    private func remedy(_ trip:CampusPlan.Window) -> some View {
        let main = trip.needsTimes, plate = CardLook.corner(36)
        return Text(trip.remedy).font(CardLook.Role.label.font).lineLimit(1).foregroundStyle(main ? WorkInk.black:WorkInk.white)
            .padding(.horizontal,16).frame(height:36)
            .background(.white.opacity(over ? (main ? 0.18:0.06):0),in:plate).background(main ? WorkInk.ice:WorkInk.plate,in:plate)
            .animation(CardLook.motion(.press,reduced:reduced),value:over)
    }

    private func spoken(_ trip:CampusPlan.Window,route:CampusRoute?,armed:Bool) -> String {
        var parts = [route?.direction ?? orbitText("Kampüsten Çıkış","Campus Shuttle"),trip.headline]
        if trip.leave == nil {
            if let hint = trip.hint(route) { parts.append(hint) }
            parts.append(trip.remedy)
        } else {
            parts += trip.notes(route)
            if let beside = trip.beside { parts.append(beside) }
            parts.append(orbitText("Sefer ","Departs ")+trip.departures.map { stamp($0) }.joined(separator:", "))
        }
        if armed { parts.append(orbitText("Uyarı açık","Alert on")) }
        return parts.joined(separator:". ")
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
