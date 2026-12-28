import SwiftUI

struct ThreeFace:View {
    @ObservedObject var tile:Tile
    @ObservedObject private var session:StudySession
    private var sample:Bool { tile.isPreview }
    init(tile:Tile) {
        self.tile = tile
        self.session = tile.studySession
    }
    var body:some View {
        TimelineView(.everyMinute) { context in
            let rows = sample ? StudyBoard.example.rows : tile.studyBoard.today(context.date)
            VStack(spacing:0) {
                HStack {
                    Button { tile.desktop?.show(tile) } label: {
                        Label(orbitText("Bugün","Today"),systemImage:"checklist")
                            .font(.system(size:17,weight:.semibold,design:.rounded))
                    }.accessibilityLabel(orbitText("Görevleri düzenle","Edit tasks"))
                    Spacer()
                    let done = rows.filter { $0.finished != nil }.count
                    Text("\(done)/\(rows.count)").font(.system(size:19,weight:.medium,design:.rounded)).monospacedDigit()
                        .accessibilityLabel(orbitText("\(rows.count) görevden \(done) tanesi tamamlandı","\(done) of \(rows.count) tasks done"))
                }.frame(height:31)
                Spacer(minLength:6)
                ForEach(0..<3,id:\.self) { index in
                    if index > 0 { Rectangle().fill(.white.opacity(0.12)).frame(height:1) }
                    if rows.indices.contains(index) {
                        cardRow(rows[index]).frame(height:60)
                    } else {
                        Button { tile.desktop?.show(tile) } label:{
                            HStack(spacing:11) {
                                Image(systemName:"plus.circle").font(.system(size:19)).frame(width:27)
                                Text(orbitText("Görev seç","Choose a task")).font(.system(size:14,weight:.medium))
                                Spacer()
                            }.frame(height:60).opacity(0.68).contentShape(Rectangle())
                        }
                    }
                }
            }.frame(width:220,height:220)
                .overlay(alignment:.bottom) {
                    if !session.message.isEmpty || session.authorization != nil {
                        Button { tile.desktop?.show(tile) } label: {
                            Label(orbitText("Bağlantıyı kontrol et","Check connection"),systemImage:"exclamationmark.triangle")
                                .font(.caption).padding(6).background(.black.opacity(0.90),in:Capsule())
                        }
                    }
                }
        }.frame(width:252,height:252).buttonStyle(.plain)
    }

    private func cardRow(_ row:StudyAction) -> some View {
        let ready = row.remoteID == nil || session.remote.contains(where:{$0.id == row.remoteID})
        return HStack(spacing:8) {
            StudyCheck(row:row,session:session).disabled(!ready)
            Button { tile.desktop?.show(tile) } label:{
                VStack(alignment:.leading,spacing:3) {
                    Text(session.name(row)).font(.system(size:13.6,weight:.medium)).lineLimit(2)
                        .strikethrough(row.finished != nil)
                        .opacity(row.finished == nil ? 1 : 0.70)
                    if !row.course.isEmpty || row.remoteID != nil {
                        Text(row.course.isEmpty ? orbitText("Anımsatıcılar","Reminders") : row.course)
                            .font(.system(size:11.5,weight:.semibold)).lineLimit(1)
                            .foregroundStyle(row.finished != nil ? Metrics.mint : .white.opacity(0.68))
                    }
                }.multilineTextAlignment(.leading).frame(maxWidth:.infinity,alignment:.leading)
                    .contentShape(Rectangle())
            }
            if ready && row.finished == nil {
                Button {
                    tile.desktop?.startFocus(label:row.focusLabel,minutes:25)
                } label: {
                    Image(systemName:"timer").font(.system(size:16)).opacity(0.8)
                        .frame(width:27,height:32).contentShape(Rectangle())
                }.accessibilityLabel(orbitText("25 dakika odaklan","Focus for 25 minutes")).help(orbitText("25 dakika odaklan","Focus for 25 minutes"))
            }
        }
    }
}

private extension StudyAction {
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
    var body:some View {
        let done = row.finished != nil
        Button {
            if row.remoteID != nil { confirming = true }
            else { session.mark(row,done:!done) }
        } label:{
            Image(systemName:done ? "checkmark.circle.fill" : "circle")
                .font(.system(size:20,weight:.regular))
                .foregroundStyle(done ? Metrics.mint : Color.primary.opacity(0.78))
                .frame(width:27,height:34).contentShape(Rectangle())
        }.buttonStyle(.plain)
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

struct ThreeSettings:View {
    @ObservedObject var tile:Tile
    @ObservedObject private var session:StudySession
    @State private var task = ""
    @State private var subject = ""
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
            }
            if !session.message.isEmpty {
                Text(session.message).font(.callout).foregroundStyle(.orange)
            }
            TimelineView(.everyMinute) { clock in
                taskGroups(clock.date)
            }
            Divider()
            reminders
        }
    }
    private var clean:String { task.trimmingCharacters(in:.whitespacesAndNewlines) }
    private func add() {
        guard !clean.isEmpty else { return }
        session.edit { $0.add(clean,course:subject,now:.now) }
        task = ""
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
            if today.count == 3 { Text(orbitText("Yeni bir seçim için önce bir görevin sabitlemesini kaldır.","Unpin a task before selecting another.")).font(.caption) }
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
    private func entry(_ row:StudyAction,now:Date,active:Bool,full:Bool,archived:Bool) -> some View {
        let available = row.remoteID == nil || session.remote.contains(where:{$0.id == row.remoteID})
        return HStack(spacing:6) {
            StudyCheck(row:row,session:session).disabled(!available)
            VStack(alignment:.leading,spacing:2) {
                Text(session.name(row)).strikethrough(row.finished != nil).lineLimit(2)
                if !row.course.isEmpty { Text(row.course).font(.caption).foregroundStyle(.secondary) }
                if row.start > now {
                    Text(row.start,style:.date).font(.caption).foregroundStyle(.secondary)
                } else if let date = row.finished, archived {
                    Text(date,style:.date).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if !archived {
                Button { session.edit { _ = $0.select(row.id,now:now) } } label:{
                    Image(systemName:active ? "pin.fill" : "pin")
                }.disabled(full).help(active ? orbitText("Sabitlemeyi kaldır","Unpin") : orbitText("Bugüne sabitle","Pin for today"))
                .accessibilityLabel(active ? orbitText("Sabitlemeyi kaldır","Unpin") : orbitText("Bugüne sabitle","Pin for today"))
            }
            Menu {
                if active {
                    Button(orbitText("Yukarı","Move up")) { session.edit { $0.move(row.id,by:-1,now:now) } }
                    Button(orbitText("Aşağı","Move down")) { session.edit { $0.move(row.id,by:1,now:now) } }
                }
                if !archived && row.finished == nil {
                    Button(orbitText("Yarın göster","Show tomorrow")) { session.edit { $0.snooze(row.id,now:now) } }
                    ForEach([25,50],id:\.self) { minutes in
                        Button("\(minutes) " + orbitText("dk odak","min focus")) {
                            tile.desktop?.startFocus(label:row.focusLabel,minutes:minutes)
                        }.disabled(!available || tile.isPreview)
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
            if let reason = session.authorization { Text(reason).font(.caption).foregroundStyle(.orange) }
        }
    }
}
