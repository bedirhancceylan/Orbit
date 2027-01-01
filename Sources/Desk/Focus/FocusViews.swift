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
                        .labelsHidden().toggleStyle(.switch).controlSize(.small).tint(.indigo).disabled(pending)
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

struct FocusFace: View {
    @ObservedObject var tile: Tile
    @State private var details = false
    private enum Control:Hashable { case ring, below }
    @FocusState private var focused:Control?
    var body: some View {
        TimerFrames(tile:tile) { date in
            let timer = tile.timer
            let tint:Color = timer.ringing ? .orange : tile.studyBreak ? Metrics.mint : Metrics.blue
            let done = timer.phase == .finished
            ZStack {
                GaugeRing(value:timer.ringing ? 1 : timer.fraction(at:date),color:tint,width:2.5,track:.white.opacity(0.13))
                    .frame(width:62,height:62).position(x:45,y:47)
                Button { tile.toggleInstalledTimer() } label: {
                    Image(systemName:timer.running ? "pause.fill" : timer.ringing ? "stop.fill" : "play.fill")
                        .font(.system(size:16,weight:.semibold)).offset(x:timer.running || timer.ringing ? 0 : 1)
                        .frame(width:55,height:55).contentShape(Circle())
                }.focused($focused,equals:.ring).accessibilityLabel(action).help(action).position(x:45,y:47)
                Button { if !tile.isPreview { details = true } } label: {
                    VStack(alignment:.leading,spacing:2) {
                        Text(timer.display(at:date)).font(.system(size:29,weight:.semibold,design:.rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.78)
                        Text(caption).font(.system(size:12,weight:.medium))
                            .lineLimit(2).minimumScaleFactor(0.84).foregroundStyle(.white.opacity(0.8))
                    }.frame(width:123,height:64,alignment:.leading).contentShape(Rectangle())
                }.popover(isPresented:$details) { FocusSettingsPanel(tile:tile) }
                    .help(tile.studyLabel + " · " + orbitText("Konu, süre ve geçmiş","Topic, duration and history")).position(x:147,y:46)
                Button { if !tile.isPreview { tile.reset() } } label: {
                    Image(systemName:"arrow.counterclockwise").font(.system(size:16))
                    .frame(width:34,height:42).contentShape(Rectangle())
                }.opacity(timer.phase == .ready ? 0.36 : 0.84)
                    .accessibilityLabel(orbitText("Sıfırla","Reset")).position(x:223,y:47)
                HStack(spacing:6) {
                    if done {
                        Button(action) { tile.toggleInstalledTimer() }.focused($focused,equals:.below)
                            .font(.system(size:13,weight:.semibold,design:.rounded))
                            .frame(maxWidth:.infinity,minHeight:27)
                            .background(tint.opacity(0.32),in:Capsule())
                            .contentShape(Capsule())
                    } else {
                        preset(25,5)
                        preset(50,10)
                        preset(0,0)
                    }
                }.frame(width:226,height:28).position(x:126,y:103)
            }.frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
                // The round button has the same action and is always there.
                .keyboardPass($focused,when:done) {$0 == .below && !done ? .ring:nil}
        }.buttonStyle(.plain).allowsHitTesting(!tile.isPreview).accessibilityHidden(tile.isPreview)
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
        return Button {
            if custom { details = true } else { tile.configureStudy(work:work*60,rest:rest*60) }
        } label: {
            Text(custom ? orbitText("Özel","Custom") : "\(work)/\(rest)")
                .font(.system(size:13,weight:active ? .semibold : .medium,design:.rounded))
                .frame(maxWidth:.infinity,minHeight:27)
                .background(active ? Color.black.opacity(0.14) : .white.opacity(0.08),in:Capsule())
                .overlay(Capsule().strokeBorder(active ? Metrics.blue : .clear,lineWidth:1.4))
                .contentShape(Capsule())
        }.disabled(!custom && (tile.timer.running || tile.timer.paused || tile.timer.ringing))
            .accessibilityAddTraits(active ? .isSelected : [])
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
