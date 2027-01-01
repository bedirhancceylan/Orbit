import Combine
import AppKit
import EventKit

struct StudyReminder:Identifiable {
    var id:String
    var name:String
    var finished:Date?
    var version:Date?
    var allowsWrite:Bool
    func check(_ current:StudyReminder) throws {
        guard current.id == id, current.version != nil, current.version == version, current.name == name,
              current.finished == finished, current.allowsWrite else { throw StudyIssue.changed }
    }
    init(id:String,name:String,finished:Date?,version:Date?,allowsWrite:Bool) {
        self.id = id; self.name = name; self.finished = finished
        self.version = version; self.allowsWrite = allowsWrite
    }
    init(_ value:EKReminder) {
        id = value.calendarItemIdentifier
        name = String((value.title ?? "").prefix(200))
        finished = value.isCompleted ? (value.completionDate ?? value.lastModifiedDate ?? .distantPast) : nil
        version = value.lastModifiedDate
        allowsWrite = value.calendar?.allowsContentModifications == true
    }
}

@MainActor
final class StudySession:ObservableObject {
    private weak var tile: Tile?
    @Published private var problem:(()->String)?
    var message:String {problem?() ?? ""}
    @Published private(set) var remote:[StudyReminder] = []
    @Published private(set) var connected = false
    @Published private(set) var fetching = false
    @Published private var permissionMessage:(()->String?)?
    var authorization:String? {permissionMessage?()}
    private var store:EKEventStore?
    private var fetchToken:Any?
    private var request = UUID()
    private var observers = Set<AnyCancellable>()
    private var previousTap:(UUID,Date)?

    // Never put these notes in StudyAction, Record, the clipboard or a search index.
    private struct ResumeKey:Hashable {
        let card:UUID
        let task:UUID
    }
    private var notes:[ResumeKey:String] = [:]
    private var closed=false
    @Published private(set) var resumeGeneration=UUID()
    static let resumeLimit=200

    init(tile:Tile) { self.tile = tile }
    func shutdown() {
        closed=true
        clearResumeNotes()
        disconnect()
    }

    func clearResumeNotes() {
        notes.removeAll()
        // Revoke even editors with unsaved text. Old callbacks cannot restore it.
        resumeGeneration=UUID()
    }

    func resumeRow(_ id:UUID) -> StudyAction? {
        guard !closed,let tile,tile.panel == .three,!tile.isPreview,tile.desktop?.isDesktopIdle != true,
              let board=tile.readableStudyBoard else { return nil }
        let matches=board.rows.filter { $0.id==id }
        guard matches.count==1,let row=matches.first,row.remoteID==nil else {return nil}
        return row
    }

    func focusCandidate(_ id:UUID) -> StudyAction? {
        guard let tile,tile.desktop?.writable != false,let row=resumeRow(id),row.finished==nil else {return nil}
        return row
    }

    func linkedTask(for timer:Tile) -> StudyAction? {
        guard let tile,!timer.isPreview,timer.timer.phase != .ready,
              let key=timer.options["inkTaskID"],let id=UUID(uuidString:key),key==id.uuidString,
              timer.options["inkTaskCardID"].map({$0==tile.id.uuidString}) ?? true else {return nil}
        return resumeRow(id)
    }

    func replace(_ old:UUID,with choice:StudyBoard.Replacement,now:Date = .now) {
        guard !closed,let tile,!tile.isPreview,tile.desktop?.isDesktopIdle != true,
              tile.desktop?.writable != false else {return}
        edit {board in
            if !board.replace(old,with:choice,now:now) {problem={StudyIssue.changed.localizedDescription}}
            else {problem=nil}
        }
    }


    func hasResumePoint(for row:StudyAction) -> Bool {
        guard !notes.isEmpty,row.remoteID==nil else { return false }
        return resumeNote(for:row.id) != nil
    }

    func resumeNote(for id:UUID) -> String? {
        guard let tile,resumeRow(id) != nil else { return nil }
        return notes[ResumeKey(card:tile.id,task:id)]
    }

    @discardableResult func keepResumeNote(_ value:String,for id:UUID,generation:UUID) -> Bool {
        guard generation==resumeGeneration,let tile,resumeRow(id) != nil,
              value.count<=Self.resumeLimit else { return false }
        let key=ResumeKey(card:tile.id,task:id)
        let text=value.trimmingCharacters(in:.whitespacesAndNewlines)
        if text.isEmpty {
            notes[key]=nil
            resumeGeneration=UUID()
        } else {
            objectWillChange.send()
            notes[key]=text
        }
        return true
    }

    func name(_ row:StudyAction) -> String {
        guard let key = row.remoteID else { return row.title }
        return remote.first(where:{$0.id==key})?.name ?? orbitText("Anımsatıcıyı bağla","Reconnect reminder")
    }
    func edit(_ action:(inout StudyBoard) -> Void) {
        guard let tile,!tile.isPreview else { return }
        guard let original=tile.readableStudyBoard else { problem={StudyIssue.failed.localizedDescription}; return }
        var board=original
        action(&board)
        guard board != original else { return }
        tile.studyBoard=board
        guard tile.readableStudyBoard==board else { problem={StudyIssue.failed.localizedDescription}; return }
        let kept=Set(board.rows.lazy.filter { $0.remoteID == nil }.map(\.id))
        let removed=original.rows.filter { $0.remoteID == nil && !kept.contains($0.id) }
        if !removed.isEmpty {
            for row in removed { notes[ResumeKey(card:tile.id,task:row.id)]=nil }
            resumeGeneration=UUID()
        }
    }

    func mark(_ row:StudyAction, done:Bool, now:Date = .now) {
        guard let tile,!tile.isPreview else { return }
        if let (id,last) = previousTap, id == row.id, abs(now.timeIntervalSince(last)) < 0.32 { return }
        previousTap = (row.id,now)
        guard var board=tile.readableStudyBoard,
              let current=board.rows.first(where:{$0.id==row.id}), current.remoteID==row.remoteID else {
            problem={StudyIssue.changed.localizedDescription}
            return
        }
        do {
            try board.setDone(row.id,done:done,now:now) { key, value in
                try persist(key,done:value)
            }
            tile.studyBoard = board
            problem = nil
        } catch {
            let issue=error as? StudyIssue ?? .failed
            problem={issue.localizedDescription}
        }
    }

    static func permission(_ status:EKAuthorizationStatus) -> String? {
        switch status {
        case .fullAccess: return nil
        case .notDetermined: return orbitText("Henüz izin istenmedi.", "Permission has not been requested.")
        case .restricted: return orbitText("Erişim kısıtlandı.","Access is restricted.")
        case .denied: return orbitText("Erişim reddedildi. Sistem Ayarları’ndan izin verebilirsin.", "Access denied. Review permission in System Settings.")
        default: return StudyIssue.denied.localizedDescription
        }
    }
    func connect() {
        guard let tile, !tile.isPreview, !connected, !fetching else { return }
        let status = EKEventStore.authorizationStatus(for:.reminder)
        guard status == .fullAccess || status == .notDetermined else { permissionMessage = { Self.permission(status) }; return }
        let key = UUID()
        request = key
        fetching = true
        Task { [weak self] in
            let service = EKEventStore()
            if status == .notDetermined { _ = try? await service.requestFullAccessToReminders() }
            guard let self, self.request == key else { return }
            self.fetching = false
            let access=EKEventStore.authorizationStatus(for:.reminder)
            self.permissionMessage = { Self.permission(access) }
            guard self.authorization == nil else { return }
            self.store = service
            self.connected = true
            let notifications = NotificationCenter.default
            notifications.publisher(for:.EKEventStoreChanged,object:service)
                .merge(with:notifications.publisher(for:NSApplication.didBecomeActiveNotification))
                .receive(on:DispatchQueue.main)
                .sink { [weak self] _ in self?.refresh() }
                .store(in:&self.observers)
            self.refresh()
        }
    }
    func disconnect() {
        request = UUID()
        if let fetchToken { store?.cancelFetchRequest(fetchToken) }
        fetchToken = nil
        store = nil
        remote = []
        connected = false
        fetching = false
        permissionMessage = nil
        observers.removeAll()
    }
    private func permitted() -> Bool {
        let status = EKEventStore.authorizationStatus(for:.reminder)
        guard status != .fullAccess else { return true }
        disconnect()
        permissionMessage = { orbitText("Bağlantı kesildi. ","Disconnected. ") + (Self.permission(status) ?? "") }
        return false
    }
    func refresh() {
        guard let store, permitted() else { return }
        let key = UUID()
        request = key
        if let fetchToken { store.cancelFetchRequest(fetchToken) }
        fetching = true
        let selected = Set(tile?.studyBoard.rows.compactMap(\.remoteID) ?? [])
        let query = store.predicateForReminders(in:nil)
        fetchToken = store.fetchReminders(matching:query) { [weak self] items in
            DispatchQueue.main.async {
                guard let self, self.request == key, self.permitted() else { return }
                self.fetchToken = nil
                self.fetching = false
                guard let items else {
                    self.remote = []
                    self.problem = { orbitText("Liste okunamadı.","Could not read the list.") }
                    return
                }
                var available = [StudyReminder]()
                var known = Set<String>()
                for item in items where selected.contains(item.calendarItemIdentifier) || (!item.isCompleted && available.count < 200) {
                    if known.insert(item.calendarItemIdentifier).inserted { available.append(StudyReminder(item)) }
                }
                self.remote = available
                self.edit { board in
                    for index in board.rows.indices {
                        guard let id = board.rows[index].remoteID,
                              let match = available.first(where:{$0.id==id}) else { continue }
                        if match.finished == nil && board.rows[index].finished != nil { board.reopen(index,now:.now) }
                        else { board.rows[index].finished = match.finished }
                    }
                }
            }
        }
    }
    private func persist(_ key:String,done:Bool) throws {
        guard let store, permitted(), let snapshot = remote.first(where:{$0.id==key}),
              let current = store.calendarItem(withIdentifier:key) as? EKReminder else { throw StudyIssue.denied }
        guard current.refresh() else { throw StudyIssue.changed }
        try snapshot.check(StudyReminder(current))
        let previous = current.isCompleted
        let when = current.completionDate
        current.isCompleted = done
        do {
            try store.save(current,commit:true)
            refresh()
        } catch {
            current.isCompleted = previous
            current.completionDate = when
            store.reset(); refresh()
            throw StudyIssue.failed
        }
    }
}
