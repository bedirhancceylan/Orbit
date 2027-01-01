import SwiftUI
import Engine
import UserNotifications

struct StudyNoticeSettings: View {
    @ObservedObject var tile:Tile
    var useSwitch=false
    @State private var pending = false
    var body: some View {
        VStack(alignment:.leading,spacing:4) {
            let option=Binding(get:{tile.options["timerNotify"]=="1"},set:enable)
            if useSwitch {
                HStack {
                    Label(orbitText("Bitişte bildir","Notify when done"),systemImage:"bell.fill")
                    Spacer()
                    Toggle(orbitText("Bitişte bildir","Notify when done"),isOn:option)
                        .labelsHidden().toggleStyle(.switch).controlSize(.small).tint(ClockInk.mint).disabled(pending)
                }
            } else {
                Toggle(orbitText("Bitişte bildirim","Completion notification"),isOn:option).disabled(pending)
            }
            if let warning {
                Text(warning).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
    private var warning:String? {
        switch tile.options["timerNotify"] {
        case "denied": return orbitText("Bildirimler kapalı. macOS Bildirimler ayarından Orbit’e izin verebilirsin.","Notifications are off. Allow Orbit in macOS Notifications.")
        case "failed": return orbitText("Bildirim gönderilemedi. Tekrar açmayı dene.","Notification unavailable. Try enabling it again.")
        case "1": return orbitText("Yalnızca Orbit açıkken.","Only while Orbit is running.")
        default: return nil
        }
    }
    private func enable(_ value:Bool) {
        guard !tile.isPreview else { return }
        if !value {
            tile.options["timerNotify"] = nil
            tile.timerNoticeToken = nil
            if let id = tile.timer.runID { StudyAlerts.cancel(id) }
            return
        }
        guard StudyAlerts.available else { tile.options["timerNotify"] = "failed"; return }
        pending = true
        Task { @MainActor in
            defer { pending = false }
            let center = UNUserNotificationCenter.current()
            let status = await center.notificationSettings().authorizationStatus
            do {
                let accepted: Bool
                if status == .notDetermined { accepted = try await center.requestAuthorization(options:[.alert]) }
                else { accepted = status == .authorized || status == .provisional }
                tile.options["timerNotify"] = accepted ? "1" : "denied"
            } catch { tile.options["timerNotify"] = "failed" }
        }
    }
}

struct CreditButton: View {
    @ObservedObject var store:FocusStore
    let tile:Tile
    let id:UUID
    var body: some View {
        let saved = store.archive.sessions[id]?.completed == true
        Button(saved ? orbitText("Çalışmaya eklendi","Added to study") : orbitText("Çalışma olarak kaydet","Log as study")) {
            store.credit(tile)
        }.disabled(saved)
    }
}

/// The same card as a plain timer, for a topic. A focus has the accent, a break is neutral.
struct FocusFace: View {
    @ObservedObject var tile: Tile
    @State private var details = false
    @Namespace private var plates
    private enum Control:Hashable { case ring, below }
    @FocusState private var focused:Control?
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var still:Bool { reduced || tile.isPreview }
    private var tint:Color { InkColor.hex(tile.timer.ringing ? CardLook.caution : tile.studyBreak ? CardLook.quiet : CardLook.accent) }

    var body: some View {
        TimerFrames(tile:tile) { date in
            let done = tile.timer.phase == .finished
            Arriving(ready:true) { run in
                ZStack(alignment:.topLeading) {
                    ring(run,at:date)
                    DialPlay(running:tile.timer.running,ringing:tile.timer.ringing,tint:tint,still:still) { tile.toggleInstalledTimer() }
                        .focused($focused,equals:.ring).accessibilityLabel(action).help(action)
                        .position(x:DialLayout.transport.midX,y:DialLayout.transport.midY)
                    time(run,at:date)
                    DialReset(marked:false) { if !tile.isPreview { tile.reset() } }
                        .opacity(tile.timer.phase == .ready ? 0.42 : 1).animation(CardLook.motion(.change,reduced:still),value:tile.timer.phase == .ready)
                        .accessibilityLabel(orbitText("Sıfırla","Reset")).position(x:DialLayout.reset.midX,y:DialLayout.reset.midY)
                    choices(done)
                }
            }.frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
                // The round button has the same action and is always there.
                .keyboardPass($focused,when:done) {$0 == .below && !done ? .ring:nil}
        }.buttonStyle(.plain).allowsHitTesting(!tile.isPreview).accessibilityHidden(tile.isPreview)
    }
    private func ring(_ run:Double,at date:Date) -> some View {
        Group {
            if tile.isPreview { DialTrace(progress:tile.timer.ringing ? 1 : tile.timer.fraction(at:date),tint:tint) }
            else { DialRun(run:run,timer:tile.timer,now:date,tint:tint,reduced:reduced) }
        }.frame(width:DialLayout.ring,height:DialLayout.ring).position(x:DialLayout.transport.midX,y:DialLayout.transport.midY)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func time(_ run:Double,at date:Date) -> some View {
        let area = DialLayout.duration, over = tile.timer.ringing || tile.timer.phase == .finished
        return Button { if !tile.isPreview { details = true } } label: {
            VStack(alignment:.leading,spacing:2.5) {
                CounterFigure(run:run,seconds:tile.timer.remaining(at:date),running:tile.timer.running,still:still,zoom:WidgetSize.sheetZoom)
                    .frame(height:area.height)
                HStack(alignment:.firstTextBaseline,spacing:5) {
                    // A session that came to its end draws its check once.
                    if over { DoneCheck(tint:tint,still:still).frame(width:9,height:7).accessibilityHidden(true) }
                    Text(caption).font(.system(size:DialLayout.sheet(13),weight:.medium))
                        .lineLimit(2).minimumScaleFactor(0.9).foregroundStyle(InkColor.hex(CardLook.quiet))
                }
            }.frame(width:area.width,height:66,alignment:.topLeading).contentShape(Rectangle())
        }.buttonStyle(CardPress()).popover(isPresented:$details) { FocusSettingsPanel(tile:tile) }
            .help(tile.studyLabel + " · " + orbitText("Konu, süre ve geçmiş","Topic, duration and history")).position(x:area.midX,y:area.minY+33)
    }
    /// The plans, or the one thing that comes after a finished session. Both stand on the same edges.
    private func choices(_ done:Bool) -> some View {
        let first = DialLayout.preset(0), width = WidgetSize.sheetWidth-2*DialLayout.inset
        return HStack(spacing:DialLayout.sheet(8)) {
            if done {
                Button { tile.toggleInstalledTimer() } label: {
                    Text(action).font(.system(size:DialLayout.sheet(13),weight:.semibold)).foregroundStyle(InkColor.hex(CardLook.onAccent))
                        .frame(maxWidth:.infinity).frame(height:DialLayout.control)
                        .background(InkColor.hex(CardLook.accent),in:RoundedRectangle(cornerRadius:DialLayout.corner,style:.continuous))
                        .contentShape(Rectangle())
                }.buttonStyle(CardPress()).focused($focused,equals:.below).transition(.opacity)
            } else {
                preset(25,5)
                preset(50,10)
                preset(0,0)
            }
        }.frame(width:width,height:first.height).position(x:WidgetSize.sheetWidth/2,y:first.midY)
            .animation(CardLook.motion(.change,reduced:still),value:done)
            .animation(DialLayout.glide(still:still),value:[tile.studyWork,tile.studyRest])
    }
    private var action:String {
        if tile.timer.running { return orbitText("Duraklat","Pause") }
        if tile.timer.paused { return orbitText("Devam et","Resume") }
        if tile.timer.ringing { return orbitText("Sustur","Silence") }
        if tile.timer.phase == .finished && !tile.studyBreak { return orbitText("Molayı başlat","Start break") }
        return orbitText("Odaklan","Start focus")
    }
    private var caption:String {
        if tile.timer.ringing || tile.timer.phase == .finished { return orbitText("Tamamlandı","Finished") }
        let tag = tile.studyBreak ? orbitText("Mola","Break") : tile.studyLabel
        if tile.timer.paused { return orbitText("Durdu · ","Paused · ")+tag }
        return tag
    }
    private func preset(_ work:Int,_ rest:Int) -> some View {
        let custom = work == 0
        let plan=tile.taskPlanOverride ?? TaskStudyPlan(work:tile.studyWork,rest:tile.studyRest)
        let active = custom ? ![(1500,300),(3000,600)].contains(where: { plan.work == $0.0 && plan.rest == $0.1 }) : plan.work == work*60 && plan.rest == rest*60
        let width = (WidgetSize.sheetWidth-2*DialLayout.inset-2*DialLayout.sheet(8))/3
        return DialChip(title:custom ? orbitText("Özel","Custom") : "\(work)/\(rest)",selected:active,width:width,plates:plates) {
            if custom { details = true } else { tile.configureStudy(work:work*60,rest:rest*60) }
        }.disabled(!custom && (tile.timer.running || tile.timer.paused || tile.timer.ringing))
    }
}

struct FocusSummary: View {
    @ObservedObject var store:FocusStore
    let open:()->Void
    var body: some View {
        TimelineView(.periodic(from:.now,by:store.light == .work ? 1 : 60)) { _ in
            summary
        }
    }
    private var summary: some View {
        let (today,week) = store.summary()
        let byTopic=Dictionary(today.map {(StudyTopic.id(StudyTopic.named($0.key)),$0.value)},uniquingKeysWith:+)
        return VStack(alignment:.leading,spacing:6) {
            HStack {
                Button(action:open) {
                    Label(orbitText("Günlük çalışma","Study history"),systemImage:"chart.bar.xaxis")
                }
                Spacer()
                Text(orbitText("Bugün","Today")).frame(width:80,alignment:.trailing)
                Text(orbitText("Son 7 gün","Last 7 days")).frame(width:90,alignment:.trailing)
            }.font(.caption)
            ForEach(week.keys.sorted(),id:\.self) { title in
                let topic=StudyTopic.named(title)
                HStack {
                    StudyDot(slot:store.palette()[topic])
                    Text(StudyTopic.title(topic)).lineLimit(1)
                    Spacer()
                    Text(duration(byTopic[StudyTopic.id(topic)])).frame(width:80,alignment:.trailing)
                    Text(duration(week[title])).frame(width:90,alignment:.trailing)
                }.monospacedDigit()
            }
            if week.isEmpty { Text(orbitText("Bu hafta henüz çalışma yok.","No study time this week.")).font(.caption).foregroundStyle(.secondary) }
        }.font(.callout)
    }
    private func duration(_ seconds:Double?) -> String {
        let n = Int((seconds ?? 0).rounded(.down))
        return String(format:"%d:%02d:%02d",n/3600,(n/60)%60,n%60)
    }
}
