import SwiftUI

private struct ThreeActivity<Content:View>:View {
    @ObservedObject var tile:Tile
    @ObservedObject var desk:Desktop
    @ObservedObject var store:FocusStore
    @ViewBuilder var rows:()->Content
    var body:some View {
        if desk.isDesktopIdle {
            Color.clear.accessibilityHidden(true)
        } else if !tile.isPreview,let timer=desk.linkedStudyTimer(for:tile),
                  let row=tile.studySession.linkedTask(for:timer) {
            StudyTaskActive(tile:tile,timer:timer,row:row,square:true)
        } else {rows()}
    }
}

private struct ThreeDraft:ViewModifier {
    @ObservedObject var tile:Tile
    @ObservedObject var session:StudySession
    let id:UUID
    @Binding var selection:UUID?
    func body(content:Content) -> some View {
        content
            .popover(isPresented:Binding(get:{selection==id && session.focusCandidate(id) != nil},set:{open in
                if !open && selection==id {selection=nil}
            })) {
                if let row=session.focusCandidate(id) {
                    StudyTaskSession(tile:tile,row:row)
                }
            }
            .onChange(of:session.resumeGeneration) {_,_ in selection=nil}
    }
}


struct ThreeFace:View {
    @ObservedObject var tile:Tile
    @ObservedObject private var session:StudySession
    @State private var resumeID:UUID?
    @State private var focusID:UUID?
    @State private var over:UUID?
    @State private var overHead=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    private static let row:CGFloat=60
    private var sample:Bool { tile.isPreview }
    private var edit:String { orbitText("Görevleri düzenle","Edit tasks") }
    init(tile:Tile) {
        self.tile = tile
        self.session = tile.studySession
    }
    var body:some View {
        TimelineView(.everyMinute) { context in
            // It stands around everything that a locked screen takes away, so the card arrives once.
            Arriving(ready:true) { run in
                if !sample,let desk=tile.desktop {
                    ThreeActivity(tile:tile,desk:desk,store:desk.focus) {list(context.date,run)}
                } else {list(context.date,run)}
            }
        }
        // In the points of the card. The sheet of this panel is smaller and grows with the card.
        .frame(width:WidgetSize.width,height:WidgetSize.square.height)
        .scaleEffect(1/WidgetSize.sheetZoom).frame(width:WidgetSize.sheetWidth,height:WidgetSize.sheetWidth)
        .buttonStyle(CardPress())
        .allowsHitTesting(!sample).accessibilityHidden(sample)
    }

    private func list(_ now:Date,_ run:Double) -> some View {
        let rows = sample ? StudyBoard.example.rows : tile.studyBoard.today(now)
        return VStack(alignment:.leading,spacing:0) {
            head(rows,run)
            Spacer(minLength:0)
            VStack(spacing:0) {
                ForEach(Array(rows.enumerated()),id:\.element.id) { index,row in
                    cardRow(row).frame(height:Self.row)
                        .overlay(alignment:.top) { if index > 0 { line } }
                        .arrives(run,index+1,of:4)
                        .transition(.asymmetric(insertion:.offset(y:12).combined(with:.opacity),removal:.opacity))
                }
                if rows.count < 3 {
                    add(first:rows.isEmpty).frame(height:Self.row)
                        .overlay(alignment:.top) { if !rows.isEmpty { line } }
                        .arrives(run,rows.count+1,of:4)
                }
            }.frame(height:3*Self.row,alignment:.top)
                // A task that goes away leaves, and the others close the gap.
                .animation(CardLook.travel(reduced:reduced),value:rows.map(\.id))
        }.padding(.horizontal,CardLook.inset).padding(.top,CardLook.inset-3).padding(.bottom,8)
    }
    /// Between two tasks, below their words.
    private var line:some View {
        Rectangle().fill(.white.opacity(0.08)).frame(height:1).padding(.leading,34)
    }

    private func head(_ rows:[StudyAction],_ run:Double) -> some View {
        let done = rows.filter { $0.finished != nil }.count
        return VStack(alignment:.leading,spacing:14) {
            HStack(alignment:.top,spacing:12) {
                Button { tile.desktop?.show(tile) } label: {
                    VStack(alignment:.leading,spacing:6) {
                        Text(orbitText("Bugün","Today")).cardText(.label)
                        if rows.isEmpty {
                            Text(orbitText("En çok üç görev seç","Choose up to three tasks")).cardText(.title).frame(height:44)
                        } else {
                            CardNumber(run:run,value:Double(done),unit:"/ \(rows.count)") { OrbitFormat.current.number($0) }
                        }
                    }.contentShape(Rectangle())
                }.workHover($overHead).help(edit).accessibilityLabel(edit)
                    .accessibilityValue(orbitText("\(rows.count) görevden \(done) tanesi tamamlandı","\(done) of \(rows.count) tasks done"))
                Spacer(minLength:0)
                if !session.message.isEmpty || session.authorization != nil {
                    Button { tile.desktop?.show(tile) } label: {
                        Text(orbitText("Bağlantıyı kontrol et","Check connection")).cardText(.label,InkColor.hex(CardLook.caution)).contentShape(Rectangle())
                    }
                } else { finish(!rows.isEmpty && done == rows.count) }
            }
            ZStack {
                TaskSteps(done:Double(max(1,rows.count)),count:max(1,rows.count)).fill(.white.opacity(0.1))
                TaskSteps(done:Double(done),run:run,count:max(1,rows.count)).fill(InkColor.hex(CardLook.accent))
                    .animation(CardLook.travel(reduced:reduced),value:done)
            }.frame(height:4).accessibilityHidden(true)
        }
    }
    /// The one moment of the day at which nothing is open any more. Its check follows the one of the last task.
    private func finish(_ all:Bool) -> some View {
        HStack(spacing:6) {
            CheckMark().trim(from:0,to:all ? 1:0)
                .stroke(InkColor.hex(CardLook.accent),style:.init(lineWidth:2,lineCap:.round,lineJoin:.round)).frame(width:11,height:9)
            Text(orbitText("Hepsi tamam","All done")).cardText(.label,InkColor.hex(CardLook.text)).opacity(all ? 1:0)
        }.animation(CardLook.motion(.arrive,reduced:reduced)?.delay(all ? 0.3:0),value:all).accessibilityHidden(!all)
    }

    private func add(first:Bool) -> some View {
        let ink = InkColor.hex(first ? CardLook.accent:CardLook.quiet)
        return Button { tile.desktop?.show(tile) } label:{
            HStack(spacing:0) {
                Image(systemName:"plus").font(.system(size:13,weight:.medium)).foregroundStyle(ink)
                    .frame(width:22,height:22).background(.white.opacity(0.07),in:Circle()).padding(.trailing,12)
                Text(orbitText("Görev seç","Choose a task")).cardText(.title,ink)
                Spacer(minLength:0)
            }.frame(maxHeight:.infinity).contentShape(Rectangle())
        }
    }

    private func cardRow(_ row:StudyAction) -> some View {
        let ready = row.remoteID == nil || session.remote.contains(where:{$0.id == row.remoteID})
        return HStack(spacing:0) {
            StudyCheck(row:row,session:session).disabled(!ready).padding(.leading,-6).padding(.trailing,6)
            Button { tile.desktop?.show(tile) } label:{
                VStack(alignment:.leading,spacing:3) {
                    TaskTitle(text:session.name(row),done:row.finished != nil)
                    if !row.course.isEmpty || row.remoteID != nil {
                        Text(row.course.isEmpty ? orbitText("Anımsatıcılar","Reminders") : row.course)
                            .cardText(.note,InkColor.hex(CardLook.quiet))
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                    .contentShape(Rectangle())
            }.accessibilityHint(edit)
            if !sample && session.hasResumePoint(for:row) {
                StudyResumeMarker { resumeID=row.id }
            }
            if !sample,session.focusCandidate(row.id) != nil {
                let label=orbitText("Bu işle çalış","Focus on this")
                Button {focusID=row.id} label:{
                    Image(systemName:"timer").font(.system(size:16)).foregroundStyle(InkColor.hex(over == row.id ? CardLook.text:CardLook.quiet))
                        .frame(width:32,height:32).contentShape(Rectangle())
                }.padding(.trailing,-8).accessibilityLabel(label+" · "+session.name(row)).help(label)
            }
        }
        .background {
            RoundedRectangle(cornerRadius:12,style:.continuous).fill(.white.opacity(over == row.id ? 0.05:0))
                .padding(.horizontal,-10).padding(.vertical,3).animation(CardLook.motion(.press,reduced:reduced),value:over)
        }
        .onHover { over = $0 ? row.id:over == row.id ? nil:over }
        .studyResumePopover(tile:tile,id:row.id,selection:$resumeID,focus:$focusID)
        .modifier(ThreeDraft(tile:tile,session:session,id:row.id,selection:$focusID))
    }
}

extension StudyAction {
    // Avoid copying a private third-party reminder title to the focus archive.
    var focusLabel:String {
        if !course.isEmpty { return course }
        return remoteID == nil ? String(title.prefix(44)) : orbitText("Anımsatıcı","Reminder")
    }
}

private struct StudyCheck:View {
    let row:StudyAction
    @ObservedObject var session:StudySession
    @State private var confirming = false
    @Environment(\.isEnabled) private var enabled
    var body:some View {
        let done = row.finished != nil
        Button {
            if row.remoteID != nil { confirming = true }
            else { session.mark(row,done:!done) }
        } label:{
            TaskMark(done:done).opacity(enabled ? 1:0.42).frame(width:34,height:34).contentShape(Rectangle())
        }.buttonStyle(CardPress())
        .accessibilityLabel(session.name(row))
        .accessibilityValue(done ? orbitText("Tamamlandı","Completed") : orbitText("Açık","Open"))
        .help(done ? orbitText("Geri al","Undo") : orbitText("Tamamla","Complete"))
        .confirmationDialog(orbitText("Anımsatıcılar da güncellensin mi?","Update Reminders too?"),isPresented:$confirming) {
            Button(done ? orbitText("Geri al","Undo") : orbitText("Tamamla","Complete")) { session.mark(row,done:!done) }
            Button(orbitText("Vazgeç","Cancel"),role:.cancel) {}
        } message:{
            Text(orbitText("Bu seçim, bağlı görevdeki tamamlanma durumunu da değiştirir.","This also changes the completion status of the linked task."))
        }
    }
}

/// How long a task may take, if the person wants to say it.
private struct StudyEstimatePicker:View {
    @Binding var minutes:Int?
    var body:some View {
        Picker(orbitText("Tahmini süre","Estimated time"),selection:$minutes) {
            Text(orbitText("Yok","None")).tag(Int?.none)
            ForEach(StudyAction.lengths(with:minutes),id:\.self) { value in
                Text(OrbitFormat.current.duration(minutes:value)).tag(Int?.some(value))
            }
        }.pickerStyle(.menu)
    }
}

struct ThreeSettings:View {
    @ObservedObject var tile:Tile
    @ObservedObject private var session:StudySession
    @State private var task = ""
    @State private var subject = ""
    @State private var estimate:Int?
    @State private var replacement:StudyBoard.Replacement?
    @State private var resumeID:UUID?
    @State private var focusID:UUID?
    init(tile:Tile) {
        self.tile = tile
        self.session = tile.studySession
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                TextField(orbitText("Yeni görev","New task"),text:$task)
                    .textFieldStyle(.roundedBorder).onSubmit(add)
                TextField(orbitText("Ders","Course"),text:$subject)
                    .textFieldStyle(.roundedBorder).frame(width:78)
                Button(orbitText("Ekle","Add"),action:add).disabled(clean.isEmpty)
            }.disabled(tile.isPreview || tile.readableStudyBoard == nil)
            StudyEstimatePicker(minutes:$estimate).fixedSize()
                .disabled(tile.isPreview || tile.readableStudyBoard == nil)
            Text(orbitText("İsteğe bağlı. Süre yazarsan Nova boş zamanına sığan işi önerir.","Optional. With a time, Nova offers the tasks that fit your free time."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if tile.readableStudyBoard == nil {
                Text(StudyIssue.failed.localizedDescription).font(.callout).foregroundStyle(WorkInk.gold)
            } else {
                if !session.message.isEmpty {
                    Text(session.message).font(.callout).foregroundStyle(WorkInk.gold)
                }
                TimelineView(.everyMinute) { clock in
                    VStack(alignment:.leading,spacing:8) { taskGroups(clock.date) }
                }.environment(\.locale,CampusClock.locale)
                Divider()
                reminders
            }
        }
        .popover(item:$replacement) { choice in
            VStack(alignment:.leading,spacing:8) {
                Text(orbitText("Hangisinin yerine?","Replace which task?")).font(.headline)
                ForEach(Array(choice.current.enumerated()),id:\.element.id) {index,row in
                    Button {
                        session.replace(row.id,with:choice)
                        replacement=nil
                    } label:{
                        HStack(spacing:8) {
                            Text(String(index+1)).monospacedDigit().frame(width:20)
                            VStack(alignment:.leading,spacing:2) {
                                Text(session.name(row)).lineLimit(2)
                                if !row.course.isEmpty {Text(row.course).font(.caption).foregroundStyle(.secondary)}
                            }
                            Spacer(minLength:0)
                        }.frame(minHeight:32).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Button(orbitText("Vazgeç","Cancel")) {replacement=nil}
                    .keyboardShortcut(.cancelAction)
            }.padding(16).frame(width:276)
        }
        .onChange(of:session.resumeGeneration) {_,_ in replacement=nil}
    }
    private var clean:String { task.trimmingCharacters(in:.whitespacesAndNewlines) }
    private func add() {
        guard !tile.isPreview, tile.readableStudyBoard != nil, !clean.isEmpty else { return }
        let now=Date.now
        var candidate:UUID?
        session.edit {board in
            let count=board.rows.count
            board.add(clean,course:subject,now:now,minutes:estimate)
            if board.rows.count>count {candidate=board.rows.last?.id}
        }
        guard let candidate,let saved=tile.readableStudyBoard,saved.rows.contains(where:{$0.id==candidate}) else {return}
        replacement=saved.replacement(for:candidate,now:now)
        task = ""
        // The next task must not inherit a length that nobody gave it.
        estimate = nil
    }
    @ViewBuilder private func taskGroups(_ now:Date) -> some View {
        let board = tile.studyBoard
        let today = board.today(now)
        let pinned = Set(today.map(\.id))
        let other = board.rows.filter { $0.finished == nil && !pinned.contains($0.id) }
        let old = board.rows.filter { $0.finished != nil && !pinned.contains($0.id) }
            .sorted { ($0.finished ?? .distantPast) > ($1.finished ?? .distantPast) }
        HStack {
            Text(orbitText("Bugün","Today")).font(.headline)
            Spacer()
            Text("\(today.count)/3").monospacedDigit()
        }
        if today.isEmpty { Text(orbitText("En çok üç görev seç.","Choose up to three tasks.")).font(.callout) }
        ForEach(today) { row in
            entry(row,now:now,active:true,full:false,archived:false)
        }
        if !other.isEmpty {
            Text(orbitText("Diğer görevler","Other tasks")).font(.headline)
            LazyVStack {
                ForEach(other) { row in
                    entry(row,now:now,active:false,full:today.count == 3,archived:false)
                }
            }
        }
        if !old.isEmpty {
            DisclosureGroup(orbitText("Son tamamlananlar","Recently completed")) {
                ForEach(old.prefix(20)) { row in
                    entry(row,now:now,active:false,full:false,archived:true)
                }
            }
        }
    }
    private func estimated(_ minutes:Int) -> String {
        let time=OrbitFormat.current.duration(minutes:minutes)
        return orbitText("tahmini "+time,"about "+time)
    }
    private func entry(_ row:StudyAction,now:Date,active:Bool,full:Bool,archived:Bool) -> some View {
        let available = row.remoteID == nil || session.remote.contains(where:{$0.id == row.remoteID})
        return HStack(spacing:6) {
            StudyCheck(row:row,session:session).disabled(!available)
            VStack(alignment:.leading,spacing:2) {
                Text(session.name(row)).strikethrough(row.finished != nil).lineLimit(2)
                let details = [row.course,row.estimate.map(estimated) ?? ""].filter { !$0.isEmpty }
                if !details.isEmpty { Text(details.joined(separator:" · ")).font(.caption).foregroundStyle(.secondary) }
                if let event=tile.desktop?.assignment(for:row) {
                    Text(event.pastDue(at:now) ? event.timeLeft(at:now):event.deadlineStamp(at:now))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if row.assignmentKey != nil && row.finished != nil {
                    Text(orbitText("Orbit'te tamamlandı","Completed in Orbit")).font(.caption)
                }
                if row.start > now {
                    Text(OrbitFormat.current.date(row.start,template:"d MMM yyyy")).font(.caption).foregroundStyle(.secondary)
                } else if let date = row.finished, archived {
                    Text(OrbitFormat.current.date(date,template:"d MMM yyyy")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if session.hasResumePoint(for:row) {
                StudyResumeMarker { resumeID=row.id }
            }
            if !archived {
                Button {
                    if full {
                        replacement=tile.readableStudyBoard?.replacement(for:row.id,now:.now)
                    } else {
                        session.edit {board in
                            guard board.today(.now).contains(where:{$0.id==row.id})==active else {return}
                            _=board.select(row.id,now:.now)
                        }
                    }
                } label:{
                    Image(systemName:active ? "pin.fill" : "pin")
                }.disabled(tile.isPreview).help(active ? orbitText("Sabitlemeyi kaldır","Unpin") : orbitText("Bugüne sabitle","Pin for today"))
                .accessibilityLabel(active ? orbitText("Sabitlemeyi kaldır","Unpin") : orbitText("Bugüne sabitle","Pin for today"))
            }
            Menu {
                if session.resumeRow(row.id) != nil {
                    Button(StudyResumeEditor.title) { resumeID=row.id }
                }
                if active {
                    Button(orbitText("Yukarı","Move up")) { session.edit { $0.move(row.id,by:-1,now:now) } }
                    Button(orbitText("Aşağı","Move down")) { session.edit { $0.move(row.id,by:1,now:now) } }
                }
                if !archived && row.finished == nil {
                    Button(orbitText("Yarın göster","Show tomorrow")) { session.edit { $0.snooze(row.id,now:now) } }
                    if session.focusCandidate(row.id) != nil {
                        Button(orbitText("Bu işle çalış","Focus on this")) {focusID=row.id}
                    }
                    if row.remoteID == nil {
                        StudyEstimatePicker(minutes:Binding(get:{row.estimate},set:{ value in session.edit { $0.setEstimate(row.id,value) } }))
                            .disabled(tile.isPreview)
                    }
                }
                if row.remoteID != nil {
                    Button(orbitText("Yalnızca Orbit’ten ayır","Unlink from Orbit only")) {
                        session.edit { $0.rows.removeAll { $0.id == row.id } }
                    }
                }
                if row.finished != nil {
                    Button(orbitText("Tamamlamayı geri al","Undo completion")) {
                        session.mark(row,done:false)
                    }.disabled(!available || row.remoteID != nil)
                }
            } label:{ Image(systemName:"ellipsis.circle") }.menuStyle(.borderlessButton).fixedSize()
                .accessibilityLabel(orbitText("Görev seçenekleri","Task options"))
        }
        .studyResumePopover(tile:tile,id:row.id,selection:$resumeID,focus:$focusID)
        .modifier(ThreeDraft(tile:tile,session:session,id:row.id,selection:$focusID))
    }

    @ViewBuilder private var reminders:some View {
        Text(orbitText("Apple Anımsatıcılar","Apple Reminders")).font(.headline)
        if tile.isPreview {
            Text(orbitText("Bağlantı için önce masaüstüne ekle.","Place the widget before connecting.")).font(.caption)
        } else {
            if session.connected {
                HStack {
                    Button(orbitText("Yenile","Refresh")) { session.refresh() }.disabled(session.fetching)
                    Button(orbitText("Bağlantıyı kes","Disconnect")) { session.disconnect() }
                }
                let selected = Set(tile.studyBoard.rows.compactMap(\.remoteID))
                let choices = session.remote.filter { $0.finished == nil && !selected.contains($0.id) }
                if choices.isEmpty && !session.fetching { Text(orbitText("Başka açık görev yok.","No other open tasks.")).font(.caption) }
                else {
                    Menu(orbitText("Görev bağla","Link task")) {
                        ForEach(choices) { item in
                            Button(item.name) { session.edit { $0.add("",course:"",now:.now,remoteID:item.id) } }
                        }
                    }
                }
            } else {
                Text(orbitText("Yalnızca bu oturum için tam erişim ister. Bağlı bir görevi işaretlerken Anımsatıcılar’a yazmak için onay sorulur. Erteleme yalnız Orbit’te geçerlidir.","Full access is required. The connection lasts for this session. Updating a linked task asks for confirmation. Snoozing applies to Orbit only."))
                    .font(.caption).fixedSize(horizontal:false,vertical:true)
                Button(orbitText("Anımsatıcılar’a bağlan…","Connect Reminders…")) { session.connect() }.disabled(session.fetching)
            }
            if session.fetching { ProgressView().controlSize(.small) }
            if let reason = session.authorization { Text(reason).font(.caption).foregroundStyle(WorkInk.gold) }
        }
    }
}
