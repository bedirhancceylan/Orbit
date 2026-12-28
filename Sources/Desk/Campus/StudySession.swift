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
    @Published var message = ""
    @Published private(set) var remote:[StudyReminder] = []
    @Published private(set) var connected = false
    @Published private(set) var fetching = false
    @Published private(set) var authorization:String?
    private var store:EKEventStore?
    private var fetchToken:Any?
    private var request = UUID()
    private var observers = Set<AnyCancellable>()
    private var previousTap:(UUID,Date)?

    init(tile:Tile) { self.tile = tile }
    func shutdown() { disconnect() }

    func name(_ row:StudyAction) -> String {
        guard let key = row.remoteID else { return row.title }
        return remote.first(where:{$0.id==key})?.name ?? orbitText("Anımsatıcıyı bağla","Reconnect reminder")
    }
    func edit(_ action:(inout StudyBoard) -> Void) {
        guard let tile,!tile.isPreview else { return }
        var board = tile.studyBoard
        action(&board)
        if board != tile.studyBoard { tile.studyBoard = board }
    }

    func mark(_ row:StudyAction, done:Bool, now:Date = .now) {
        guard let tile,!tile.isPreview else { return }
        if let (id,last) = previousTap, id == row.id, abs(now.timeIntervalSince(last)) < 0.32 { return }
        previousTap = (row.id,now)
        var board = tile.studyBoard
        do {
            try board.setDone(row.id,done:done,now:now) { key, value in
                try persist(key,done:value)
            }
            tile.studyBoard = board
            message = ""
        } catch { message = (error as? StudyIssue ?? .failed).localizedDescription }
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
        guard status == .fullAccess || status == .notDetermined else { authorization = Self.permission(status); return }
        let key = UUID()
        request = key
        fetching = true
        Task { [weak self] in
            let service = EKEventStore()
            if status == .notDetermined { _ = try? await service.requestFullAccessToReminders() }
            guard let self, self.request == key else { return }
            self.fetching = false
            self.authorization = Self.permission(EKEventStore.authorizationStatus(for:.reminder))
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
        authorization = nil
        observers.removeAll()
    }
    private func permitted() -> Bool {
        let status = EKEventStore.authorizationStatus(for:.reminder)
        guard status != .fullAccess else { return true }
        disconnect()
        authorization = orbitText("Bağlantı kesildi. ","Disconnected. ") + (Self.permission(status) ?? "")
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
                    self.message = orbitText("Liste okunamadı.","Could not read the list.")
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
                        board.rows[index].finished = match.finished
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
