import SwiftUI
import EventKit

struct InkGapSettings:View {
    private enum Page {case home,manual,calendar,departure}
    @ObservedObject var tile:Tile
    @ObservedObject var session:CampusSession
    let close:(()->Void)?
    @Environment(\.colorScheme) private var scheme
    @State private var page:Page = .home
    @State private var draft:GapBusyDraft?
    @State private var removed:CampusEvent?
    @State private var rejected=false
    @FocusState private var startField:Bool?

    init(tile:Tile,close:(()->Void)?=nil) {
        self.tile=tile
        self.session=tile.campus
        self.close=close
    }

    private var colors:GapPalette {GapPalette(dark:scheme == .dark)}
    private var surface:Color {.rgb(scheme == .dark ? 0x20232a:0xffffff)}
    private var inset:Color {.rgb(scheme == .dark ? 0x14161b:0xeff2f6)}
    private var format:OrbitFormat {OrbitFormat.current}
    private var now:Date {tile.desktop?.focus.now() ?? .now}
    private var agenda:CampusAgenda {tile.campusAgenda}
    private var enabled:Bool {!tile.isPreview && !session.badAgenda && tile.desktop?.writable != false}
    private var shuttles:[Tile] {tile.desktop?.gapShuttles() ?? []}
    private var upcoming:Bool {
        guard let desk=tile.desktop else {return false}
        return desk.current.placements.contains {row in
            guard let item=desk.item(row.id) else {return false}
            return item.panel == .calendar && item.mode=="upcoming" && !item.isPreview
        }
    }

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            top
            if session.badAgenda {
                error(orbitText("Ajanda okunamadı. Kayıtlar korundu.","Can’t read this agenda. Records retained."))
            } else {
                switch page {
                case .home: home
                case .manual: if let draft {manual(draft)}
                case .calendar: calendarPage
                case .departure: departures
                }
            }
            if rejected {error(orbitText("Aralık değişti","Window changed"))}
        }
        .buttonStyle(.plain).font(.system(size:14,weight:.medium))
        .frame(maxWidth:.infinity,alignment:.leading).padding(close == nil ? 0:16)
        .frame(width:close==nil ? nil:352).foregroundStyle(colors.text)
        .background(surface).disabled(tile.isPreview || tile.desktop?.writable==false)
        .environment(\.locale,format.locale)
        .onChange(of:tile.options["interrupted"]) {_,key in if key=="1" {back();close?()}}
    }
    private var name:String {
        switch page {
        case .home:return orbitText("Planım","My plans")
        case .manual:return orbitText("Ne zaman meşgulsün?","When are you busy?")
        case .calendar:return orbitText("Takvim bağla","Connect calendar")
        case .departure:return orbitText("Çıkışı hesaba kat","Include departure")
        }
    }
    private var top:some View {
        HStack(spacing:5) {
            if page != .home {
                Button(action:back) {Image(systemName:"chevron.left").frame(width:32,height:32).contentShape(Rectangle())}
                    .accessibilityLabel(orbitText("Geri","Back"))
            }
            Text(name).font(.system(size:18,weight:.semibold)).tracking(-0.45)
                .lineLimit(2).minimumScaleFactor(0.87).layoutPriority(1)
            Spacer(minLength:0)
            if page != .home || close != nil {
                Button {
                    if page == .home {close?()} else {back()}
                } label:{
                    Text(page == .manual ? orbitText("Vazgeç","Cancel"):orbitText("Bitti","Done"))
                        .foregroundStyle(colors.ink).frame(minWidth:42,minHeight:32)
                }.keyboardShortcut(.cancelAction)
            }
        }
    }
    private func back() {
        page = .home
        draft=nil
        startField=nil
        rejected=false
    }
    private func begin(_ event:CampusEvent?=nil) {
        guard enabled else {return}
        draft=GapBusyDraft(at:now,editing:event)
        rejected=false
        page = .manual
    }
    private func update(_ action:(inout CampusAgenda)->Bool) {
        var value=tile.campusAgenda
        guard enabled,action(&value) else {rejected=true;return}
        tile.campusAgenda=value
        back()
    }
    private func error(_ message:String)->some View {
        Text(message).font(.system(size:13,weight:.medium)).foregroundStyle(colors.warning)
            .fixedSize(horizontal:false,vertical:true)
    }
    private func action(_ title:String,icon:String?=nil,primary:Bool=false,work:@escaping ()->Void)->some View {
        Button(action:work) {
            HStack(spacing:6) {
                if let icon {Image(systemName:icon)}
                Text(title).lineLimit(2).minimumScaleFactor(0.87).multilineTextAlignment(.center)
            }.font(.system(size:title.count>14 ? 13:14,weight:.medium))
                .frame(maxWidth:.infinity,minHeight:36).padding(.horizontal,4)
                .foregroundStyle(primary ? colors.onInk:colors.text)
                .background(primary ? colors.ink:inset,in:RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(primary ? .clear:colors.ruler,lineWidth:1))
                .contentShape(Rectangle())
        }
    }
    private var manualOnly:Bool {tile.options["gapManualOnly"]=="1"}
    private var manualBinding:Binding<Bool> {
        Binding(get:{manualOnly},set:{flag in
            tile.options["gapManualOnly"]=flag ? "1":nil
            if flag {tile.options["gapDepartureOnly"]=nil}
        })
    }
    private var departureBinding:Binding<Bool> {
        Binding(get:{tile.options["gapDepartureOnly"]=="1"},set:{flag in
            guard tile.timer.phase == .ready else {return}
            if flag {
                guard let departure=tile.gapDeparture,let card=shuttles.first(where:{$0.id==departure.card}),
                      departure.checked(in:card.campusPlan,at:now)==departure else {rejected=true;return}
                tile.options["gapManualOnly"]=nil
            }
            tile.options["gapDepartureOnly"]=flag ? "1":nil
        })
    }
    private var problem:String? {
        guard !manualOnly,!departureBinding.wrappedValue else {return nil}
        if session.accessError != nil {return orbitText("Erişim kapalı","Access off")}
        if session.importFailed {return session.note ?? orbitText("Dosya okunamadı","Can’t read file")}
        if session.partialCalendar {return orbitText("Takvim eksik okundu","Calendar incomplete")}
        if session.importBusy || session.reading {return orbitText("Takvim okunuyor…","Reading calendar…")}
        if tile.desktop?.gapPlan(for:tile,at:now).source == .unavailable {
            return orbitText("Planı düzenle","Edit plans")
        }
        return nil
    }
    @ViewBuilder private var home:some View {
        if departureBinding.wrappedValue {
            Text(orbitText("Yalnız çıkışa göre","Use departure only"))
        } else if manualOnly {
            Text(orbitText("Yalnız elle girdiklerim","Use manual entries only"))
        } else {
            if upcoming && tile.options["gapLocalOnly"] != "1" {Text(orbitText("Sıradaki kartları","Upcoming cards"))}
            if agenda.calendarID != nil {Text(orbitText("Apple Takvim","Apple Calendar"))}
            if !agenda.imported.isEmpty {Text(orbitText("Takvim dosyası","Calendar file"))}
        }
        HStack(spacing:8) {
            action(orbitText("Elle ekle","Add manually"),icon:"plus",primary:true) {begin()}
            action(orbitText("Takvim bağla","Connect calendar"),icon:"calendar") {page = .calendar}
        }
        if let source=tile.desktop?.gapCopy(for:tile,at:now)?.card {
            CampusCopyRow(tile:source,session:source.campus,now:now,warning:colors.warning,ink:colors.ink)
        }
        if let problem {
            error(problem)
            Toggle(orbitText("Yalnız elle girdiklerim","Use manual entries only"),isOn:manualBinding)
                .frame(minHeight:32)
        }
        let rows=agenda.localBusyTimes
        if !rows.isEmpty {
            ScrollView {
                LazyVStack(spacing:6) {
                    ForEach(rows) {row in
                        Button {begin(row)} label:{
                            HStack {
                                let same=Calendar.current.isDate(row.start,inSameDayAs:now)
                                Text(same ? orbitText("Bugün","Today"):format.date(row.start,template:"d MMM"))
                                    .font(.system(size:13)).foregroundStyle(colors.sub)
                                Spacer(minLength:0)
                                Text(format.time(row.start)+" – "+format.time(row.end))
                                    .font(.system(size:16,weight:.semibold)).monospacedDigit()
                                    .lineLimit(1).minimumScaleFactor(0.77)
                                Spacer(minLength:0)
                                Image(systemName:"chevron.right")
                            }.padding(.horizontal,12).frame(height:48)
                                .background(inset,in:RoundedRectangle(cornerRadius:12))
                        }
                    }
                }
            }.frame(height:CGFloat(min(3,rows.count))*54-6)
        }
        if let removed {
            action(orbitText("Geri al","Undo"),icon:"arrow.uturn.backward") {
                update{$0.undoBusyRemoval(removed)}
                if !rejected {self.removed=nil}
            }
        }
        if !shuttles.isEmpty || tile.gapDeparture != nil {
            Toggle(orbitText("Çıkışı hesaba kat","Include departure"),isOn:Binding(
                get:{tile.gapDeparture != nil},set:{value in
                    if value {page = .departure}
                    else {tile.gapDeparture=nil;tile.options["gapDepartureOnly"]=nil}
                })).toggleStyle(.switch).frame(minHeight:32).disabled(tile.timer.phase != .ready)
        }
        if tile.gapDeparture != nil,tile.timer.phase == .ready,problem != nil || departureBinding.wrappedValue {
            Toggle(orbitText("Yalnız çıkışa göre","Use departure only"),isOn:departureBinding)
                .frame(minHeight:32)
        }
        if tile.timer.paused,let desk=tile.desktop {
            if let blocker=desk.gapBlocker(tile) {
                Text(blocker.status).foregroundStyle(colors.warning)
                action(blocker.action,icon:"arrow.up.right") {
                    let target=desk.gapDestination(from:tile,matching:blocker)
                    close?()
                    if let target {desk.revealInkFocus(target)}
                }.help(blocker.hint).accessibilityHint(blocker.hint)
            } else {
                Text(orbitText("Çıkış izlenmeyecek","Departure won’t be tracked")).foregroundStyle(colors.sub)
                action(orbitText("Planı kullanmadan sürdür","Resume without plan")) {
                    if desk.resumeGapWithoutPlan(tile) {close?()} else {rejected=true}
                }
            }
        }
    }
    @ViewBuilder private var departures:some View {
        if !shuttles.contains(where:{GapDeparture(card:$0.id,plan:$0.campusPlan,at:now) != nil}) {
            error(orbitText("Çıkış doğrulanamıyor","Departure unavailable"))
        }
        ForEach(shuttles) {source in
            if let route=source.campusPlan.current,let row=GapDeparture(card:source.id,plan:source.campusPlan,at:now) {
                let stop=route.direction+" · "+route.departureStop
                let stamp=orbitText("Çıkış ","Leave ")+format.time(row.leave)+" · "+format.time(row.departure)
                action(stop+"\n"+stamp) {
                    guard tile.timer.phase == .ready,shuttles.contains(where:{$0.id==source.id}),
                          row.checked(in:source.campusPlan,at:now)==row else {rejected=true;return}
                    tile.gapDeparture=row
                    back()
                }
            }
        }
    }
    @ViewBuilder private var calendarPage:some View {
        Text(orbitText("Yalnızca seçilen takvim okunur. Dosya içe aktarıldığı hâliyle kalır.",
                       "Only the selected calendar is read. Files remain snapshots."))
            .font(.callout).foregroundStyle(colors.sub).fixedSize(horizontal:false,vertical:true)
        if upcoming {
            Toggle(orbitText("Sıradaki kartları","Upcoming cards"),isOn:Binding(
                get:{tile.options["gapLocalOnly"] != "1" && !manualOnly},set:{flag in
                    tile.options["gapLocalOnly"]=flag ? nil:"1"
                    if flag {manualBinding.wrappedValue=false}
                })).frame(minHeight:32)
        }
        action(orbitText("Apple Takvim","Apple Calendar"),icon:"calendar") {
            session.refresh(tile,prompt:true,force:true)
        }.disabled(session.reading)
        if !session.calendars.isEmpty && CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event)) {
            Picker(orbitText("Takvim","Calendar"),selection:Binding(
                get:{agenda.calendarID ?? ""},set:{key in
                    if key.isEmpty {session.disconnect(tile)}
                    else {
                        tile.campusAgenda.calendarID=key
                        manualBinding.wrappedValue=false
                        session.refresh(tile,force:true)
                    }
                })) {
                Text(orbitText("Yok","None")).tag("")
                ForEach(session.calendars.keys.sorted(),id:\.self) {key in
                    Text(session.calendars[key] ?? "").tag(key)
                }
            }
        } else if agenda.calendarID != nil {
            action(orbitText("Bağlantıyı kes","Disconnect")) {session.disconnect(tile)}
        }
        action(orbitText("Takvim dosyası","Calendar file"),icon:"doc") {session.importFile(tile)}
            .disabled(session.importBusy)
        if !session.importFailed,let notice=session.note {
            Text(notice).font(.caption).fixedSize(horizontal:false,vertical:true)
        }
        if !agenda.imported.isEmpty {
            ScrollView {
                ForEach(agenda.imported.keys.sorted(),id:\.self) {key in
                    if let date=agenda.imported[key] {
                        HStack {
                            Text("ICS · "+format.date(date,template:"d MMM")+" "+format.time(date))
                            Spacer()
                            Button(orbitText("Kaldır","Remove")) {
                                update { value in
                                    guard value.imported[key]==date else {return false}
                                    value.removeImport(key)
                                    return true
                                }
                            }.frame(minHeight:32).foregroundStyle(colors.ink)
                        }
                    }
                }
            }.frame(height:CGFloat(min(2,agenda.imported.count))*38)
        }
        if let problem {
            error(problem)
            action(orbitText("Elle ekle","Add manually"),icon:"plus") {begin()}
        }
        Toggle(orbitText("Yalnız elle girdiklerim","Use manual entries only"),isOn:manualBinding).frame(minHeight:32)
    }
    private func segment(_ text:String,current:Bool,work:@escaping ()->Void)->some View {
        Button(action:work) {
            HStack(spacing:4) {
                if current {Image(systemName:"checkmark")}
                Text(text).lineLimit(1).minimumScaleFactor(0.82)
            }.font(.system(size:13,weight:.medium)).frame(maxWidth:.infinity,minHeight:32)
                .foregroundStyle(current ? colors.ink:colors.text)
                .background(current ? colors.ink.opacity(0.12):.clear,in:RoundedRectangle(cornerRadius:9))
                .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(current ? colors.ink:.clear,lineWidth:1))
                .contentShape(Rectangle())
        }.accessibilityAddTraits(current ? .isSelected:[])
    }
    @ViewBuilder private func manual(_ value:GapBusyDraft)->some View {
        HStack(spacing:2) {
            segment(orbitText("Bugün","Today"),current:value.dayIndex==0) {draft?.selectDay(0)}
            segment(orbitText("Yarın","Tomorrow"),current:value.dayIndex==1) {draft?.selectDay(1)}
            segment(orbitText("Tarih","Date"),current:value.dayIndex==2) {draft?.selectDay(2)}
        }.padding(3).background(inset,in:RoundedRectangle(cornerRadius:11))
        if value.dayIndex==2 {
            DatePicker(orbitText("Tarih","Date"),selection:Binding(get:{value.day},set:{draft?.day=$0}),
                       displayedComponents:[.date]).frame(minHeight:32)
        }
        HStack(alignment:.top,spacing:8) {
            field(value,start:true)
            field(value,start:false)
        }
        Toggle(orbitText("Ertesi gün biter","Ends next day"),isOn:Binding(
            get:{value.nextDay},set:{draft?.nextDay=$0;draft?.length=nil})).frame(minHeight:32)
        if value.interval==nil {
            error(orbitText("Geçerli bir başlangıç ve daha geç bir bitiş seç.","Choose a valid start and a later end."))
        }
        HStack(spacing:2) {
            ForEach([15,30,60],id:\.self) {length in
                segment(format.minutes(length),current:value.length==length) {draft?.setLength(length)}
            }
        }.padding(3).background(inset,in:RoundedRectangle(cornerRadius:11))
        if let original=value.original {
            action(orbitText("Kaldır","Remove"),icon:"minus.circle") {
                update{$0.removeBusy(original)}
                if !rejected {removed=original}
            }
        }
        let label=value.original==nil ? orbitText("Meşgul ekle","Add busy time"):orbitText("Kaydet","Save")
        action(label,primary:value.interval != nil,work:submit)
            .disabled(value.interval==nil).keyboardShortcut(.defaultAction)
    }
    private func submit() {
        guard page == .manual,let value=draft,let interval=value.interval else {return}
        update{$0.setBusy(from:interval.start,to:interval.end,zone:value.calendar.timeZone,editing:value.original)}
    }
    private func shift(_ amount:Int,start:Bool) {
        let focused=startField==start
        if focused {startField=nil}
        draft?.shift(amount,start:start)
        if focused {
            DispatchQueue.main.async {if page == .manual {startField=start}}
        }
    }
    private func field(_ value:GapBusyDraft,start:Bool)->some View {
        let name=start ? orbitText("Başlangıç","Starts"):orbitText("Bitiş","Ends")
        let choices=value.choices(start)
        return VStack(alignment:.leading,spacing:6) {
            Text(name).font(.system(size:13,weight:.medium))
            TextField(name,text:Binding(get:{start ? draft?.starts ?? "":draft?.ends ?? ""},set:{s in
                guard s != (start ? draft?.starts:draft?.ends) else {return}
                if start {draft?.starts=s;draft?.startFold=0} else {draft?.ends=s;draft?.endFold=0}
                draft?.length=nil
            })).textFieldStyle(.plain).focused($startField,equals:start)
                .font(.system(size:21,weight:.semibold)).monospacedDigit()
                .multilineTextAlignment(.center).frame(maxWidth:.infinity,minHeight:44)
                .background(inset,in:RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(
                    choices.isEmpty ? colors.warning:startField==start ? colors.ink:colors.ruler,lineWidth:startField==start ? 2:1))
                .onKeyPress(.upArrow) {shift(1,start:start);return .handled}
                .onKeyPress(.downArrow) {shift(-1,start:start);return .handled}
                .onAppear {if start {startField=true}}
                .onSubmit(submit)
                .onExitCommand(perform:back)
            HStack(spacing:4) {
                ForEach([-1,1],id:\.self) {by in
                    Button {shift(by,start:start)} label:{
                        Image(systemName:by<0 ? "minus":"plus")
                            .frame(maxWidth:.infinity,minHeight:32)
                            .background(colors.step,in:RoundedRectangle(cornerRadius:9))
                    }.accessibilityLabel(name+(by<0 ? " −1":" +1"))
                }
            }
            if choices.count>1 {
                Picker(name,selection:Binding(get:{start ? value.startFold:value.endFold},set:{i in
                    if start {draft?.startFold=i} else {draft?.endFold=i}
                })) {
                    ForEach(choices.indices,id:\.self) {i in
                        let seconds=value.calendar.timeZone.secondsFromGMT(for:choices[i])
                        Text(String(format:"UTC%+03d:%02d",seconds/3600,abs(seconds/60)%60)).tag(i)
                    }
                }.labelsHidden()
            }
        }.frame(maxWidth:.infinity)
    }
}
