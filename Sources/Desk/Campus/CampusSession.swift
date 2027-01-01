import SwiftUI
import EventKit
import UserNotifications
import UniformTypeIdentifiers

extension Tile {
    var campusPlan: CampusPlan {
        get { campus.plan(options["campusPlan"]) }
        set { if let data = try? JSONEncoder().encode(newValue) { options["campusPlan"] = String(decoding:data,as:UTF8.self) } }
    }
    var campusAgenda: CampusAgenda {
        get { campus.agenda(options["campusAgenda"]) }
        set { if let data = try? JSONEncoder().encode(newValue) { options["campusAgenda"] = String(decoding:data,as:UTF8.self) } }
    }
    var campusSourceText: String {
        if panel == .shuttle {
            if isPreview && campusPlan.favorite == nil { return orbitText("Örnek","Sample") }
            switch campusPlan.window(at:.now).state {
            case .expired, .invalid: return orbitText("Güncel değil","Out of date")
            case .choose: return orbitText("Güzergâh seç","Choose a route")
            default: return campusPlan.current?.official == true ? orbitText("Resmî tarife · kopya","Official snapshot") : orbitText("Yerel","Local")
            }
        }
        if campusAgenda.calendarID != nil && !isPreview {
            if !CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event)) { return orbitText("İzin gerekli","Permission required") }
            return campus.accessError == nil ? orbitText("Bağlı","Connected") : orbitText("Güncel değil","Out of date")
        }
        if isPreview && campusAgenda.saved.isEmpty { return orbitText("Örnek","Sample") }
        return orbitText("Yerel","Local")
    }
}

enum CampusAccess {
    static func canRead(_ status:EKAuthorizationStatus) -> Bool { status == .fullAccess }
    static func message(_ status:EKAuthorizationStatus) -> String {
        switch status {
        case .fullAccess: return orbitText("Takvim okuma izni açık","Calendar reading is allowed")
        case .restricted: return orbitText("Takvim erişimi kısıtlı.","Calendar access is restricted.")
        case .denied: return orbitText("Takvim izni kapalı. Sistem Ayarları → Gizlilik ve Güvenlik → Takvimler.","Calendar access denied. System Settings → Privacy & Security → Calendars.")
        case .writeOnly: return orbitText("Yalnız yazma izniyle takvim okunamaz. Tam erişim gerekli.","Write-only does not allow reading. Full access is required.")
        default: return orbitText("Takvim henüz bağlanmadı.","No calendar connected yet.")
        }
    }
}

extension CampusEvent {
    // The adapter accepts only the fields rendered by Orbit. Availability is
    // conservative: unsupported, tentative and unknown statuses all block.
    static func reading(id:String,title:String,room:String,start:Date,end:Date,allDay:Bool,
                        zone:TimeZone,availability:EKEventAvailability,status:EKEventStatus) -> CampusEvent? {
        guard status != .canceled,end>=start,!allDay || end>start else {return nil}
        let name=safeText(title)
        return CampusEvent(id:id,source:"ek",title:name.isEmpty ? orbitText("Etkinlik","Event"):name,
            room:safeText(room,limit:96),kind:.guess(name),start:start,end:end,allDay:allDay,timeZone:zone.identifier,
            available:availability == .free ? true:nil,guessedAllDay:allDay ? true:nil)
    }
}

private struct CampusReading {
    var calendars:[String:String] = [:]
    var rows:[CampusEvent] = []
    var missing = false
    var partial = false
}

private actor CampusReader {
    private let store = EKEventStore()
    func request() async throws {
        if EKEventStore.authorizationStatus(for:.event) == .notDetermined {
            _ = try await store.requestFullAccessToEvents()
        }
    }
    func read(_ identifier:String?, at date:Date) -> CampusReading {
        var result = CampusReading()
        guard CampusAccess.canRead(EKEventStore.authorizationStatus(for:.event)),!Task.isCancelled else { return result }
        let calendars = store.calendars(for:.event)
        for cal in calendars {
            let text = CampusEvent.safeText(cal.title,limit:70)
            result.calendars[cal.calendarIdentifier] = text.isEmpty ? orbitText("Takvim","Calendar"):text
        }
        guard let identifier else { return result }
        guard let selected = calendars.first(where:{$0.calendarIdentifier == identifier}) else {
            result.missing = true
            return result
        }
        guard let until = Calendar.current.date(byAdding:.day,value:120,to:date) else { return result }
        let predicate = store.predicateForEvents(withStart:date,end:until,calendars:[selected])
        let records=store.events(matching:predicate)
        result.partial=CampusSession.isPartial(count:records.count)
        for event in records.prefix(CampusSession.readLimit) where event.status != .canceled {
            if Task.isCancelled { return CampusReading() }
            guard let start=event.startDate,let end=event.endDate else {result.partial=true;continue}
            let key=CampusEvent.key(identifier,event.calendarItemIdentifier,event.occurrenceDate ?? start)
            guard let row=CampusEvent.reading(id:key,title:event.title ?? "",room:event.location ?? "",
                start:start,end:end,allDay:event.isAllDay,zone:event.timeZone ?? .current,
                availability:event.availability,status:event.status) else {result.partial=true;continue}
            result.rows.append(row)
        }
        return result
    }
}

/// One per Tile. All views share the EventKit request, transient data and notification owner.
final class CampusSession: ObservableObject {
    static let readLimit=2000
    static func isPartial(count:Int) -> Bool {count>=readLimit}
    static func canRefresh(preview:Bool,visible:Bool,idle:Bool) -> Bool {!preview && visible && !idle}
    @Published private(set) var partialCalendar=false
    @Published private(set) var live:[CampusEvent] = []
    @Published private(set) var calendars:[String:String] = [:]
    @Published private var accessMessage:(()->String)?
    var accessError:String? { accessMessage?() }
    @Published private(set) var updated:Date?
    @Published private var noteMessage:(()->String)?
    var note:String? { noteMessage?() }
    @Published private(set) var reading = false
    @Published private(set) var importBusy = false
    @Published private(set) var importFailed = false
    /// The copy whose last new reading failed. Its events and its date stay.
    @Published private(set) var failedCopy:String?
    @Published private(set) var alertBusy = false
    private var selected:String?
    private var readTask:Task<Void,Never>?
    private var fileTask:Task<Void,Never>?
    private var alarmTask:Task<Void,Never>?
    private var requestID = UUID()
    private var reader:CampusReader?
    private var cachedPlan:(String,CampusPlan)?
    private var cachedAgenda:(String,CampusAgenda)?
    var badPlan:Bool { cachedPlan?.1.favorite == "#unreadable" }
    private(set) var badAgenda = false

    func plan(_ text:String?) -> CampusPlan {
        guard let text else { cachedPlan = nil; return .init() }
        if let cachedPlan,cachedPlan.0 == text { return cachedPlan.1 }
        let value = (try? JSONDecoder().decode(CampusPlan.self,from:Data(text.utf8))) ?? CampusPlan(favorite:"#unreadable")
        cachedPlan = (text,value)
        return value
    }
    func agenda(_ text:String?) -> CampusAgenda {
        guard let text else { cachedAgenda = nil; badAgenda = false; return .init() }
        if let cachedAgenda,cachedAgenda.0 == text { return cachedAgenda.1 }
        let value = try? JSONDecoder().decode(CampusAgenda.self,from:Data(text.utf8))
        badAgenda = value == nil
        let result = value ?? CampusAgenda()
        cachedAgenda = (text,result)
        return result
    }

    // Stale results from the previous source must never authorize a focus session. While the same source is read
    // again its last result still counts, or Nova would empty and arrive anew with every reading.
    func hasGapReading(_ key:String,at date:Date)->Bool {
        guard !partialCalendar,selected==key,calendars[key] != nil,let updated,accessError==nil else{return false}
        return (-1...180).contains(date.timeIntervalSince(updated))
    }

    private func clearCalendar() {
        readTask?.cancel(); requestID = UUID()
        selected = nil; live = []; partialCalendar=false; calendars = [:]; updated = nil; reading = false; reader = nil
    }
    @MainActor func disconnect(_ tile:Tile) {
        clearCalendar()
        accessMessage = nil
        tile.campusAgenda.calendarID = nil
    }
    @MainActor func refresh(_ tile:Tile, prompt:Bool=false, force:Bool=false) {
        guard !tile.isPreview,!badAgenda,tile.desktop?.isDesktopIdle != true else { return }
        let id = tile.campusAgenda.calendarID
        guard prompt || id != nil || !calendars.isEmpty else { return }
        let access = EKEventStore.authorizationStatus(for:.event)
        guard CampusAccess.canRead(access) || (prompt && access == .notDetermined) else {
            clearCalendar()
            accessMessage = { CampusAccess.message(access) }
            return
        }
        if selected == id {
            if reading { return }
            if !force,let updated,Date.now.timeIntervalSince(updated) < 300 { return }
        } else {
            live = []; updated = nil; partialCalendar=false
        }
        let token = UUID()
        requestID = token
        readTask?.cancel()
        reading = true; selected = id
        accessMessage = nil
        let provider = reader ?? CampusReader()
        reader = provider
        readTask = Task { @MainActor [weak self,weak tile] in
            if prompt {
                do { try await provider.request() }
                catch {
                    guard self?.requestID == token else { return }
                    self?.clearCalendar()
                    self?.accessMessage = { orbitText("Takvim izni alınamadı.","Calendar access could not be granted.") }
                    return
                }
            }
            let results = await provider.read(id,at:.now)
            guard let self,let tile,!Task.isCancelled,requestID == token,tile.campusAgenda.calendarID == id else { return }
            let status = EKEventStore.authorizationStatus(for:.event)
            guard CampusAccess.canRead(status) else {
                clearCalendar()
                accessMessage = { CampusAccess.message(status) }
                return
            }
            partialCalendar=results.partial
            updated = Date(); live = results.rows; calendars = results.calendars; reading = false
            if results.missing { accessMessage = { orbitText("Kaynak bulunamadı. Takvimi yeniden seç.","Calendar unavailable. Select it again.") } }
            else if results.calendars.isEmpty { accessMessage = { orbitText("Okunabilir takvim yok.","No readable calendars.") } }
        }
    }
    @MainActor func importFile(_ tile:Tile, replacing:String?=nil) {
        guard !importBusy,!badAgenda,!tile.isPreview else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if let type = UTType(filenameExtension:"ics") { panel.allowedContentTypes = [type] }
        if replacing != nil {
            panel.message = orbitText("Yeni indirdiğin takvim dosyasını seç. Orbit kopyasını bu dosyadan günceller.",
                                      "Choose the calendar file you downloaded again. Orbit updates its copy from it.")
        }
        guard panel.runInFront() == .OK, let url = panel.url,url.isFileURL else { return }
        read(url,for:tile,replacing:replacing)
    }
    @MainActor func read(_ url:URL,for tile:Tile,replacing:String?=nil) {
        guard !importBusy,!badAgenda,!tile.isPreview else { return }
        importBusy = true
        importFailed = false
        failedCopy = nil
        noteMessage = nil
        let source = replacing ?? CampusEvent.digest(url.standardizedFileURL.path)
        let known = tile.campusAgenda.imported[source] != nil
        fileTask = Task { @MainActor [weak self,weak tile] in
            defer { self?.importBusy = false }
            do {
                let work = Task.detached(priority:.utility) {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let info = try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey])
                    guard info.isRegularFile == true,(info.fileSize ?? Int.max) <= CampusICS.bytes else { throw CampusICS.Failure.size }
                    let file = try FileHandle(forReadingFrom:url)
                    defer { try? file.close() }
                    guard let data = try file.read(upToCount:CampusICS.bytes+1) else { throw CampusICS.Failure.malformed }
                    return try CampusICS.decode(data,source:source)
                }
                let batch = try await withTaskCancellationHandler(operation:{ try await work.value },onCancel:{ work.cancel() })
                guard !Task.isCancelled,let tile, let self else { return }
                var model = tile.campusAgenda
                guard !badAgenda,!tile.isPreview,tile.desktop?.isDesktopIdle != true,tile.desktop?.writable != false,
                      replacing.map({model.imported[$0] != nil}) ?? true else {throw CampusICS.Failure.malformed}
                try model.merge(batch,at:.now)
                tile.campusAgenda = model
                let imported=batch.events.count,skipped=batch.skippedTasks
                noteMessage = {
                    skipped>0 ? CampusICS.notice(imported:imported,skipped:skipped):
                        orbitText("Anlık kopya güncellendi.","Calendar snapshot updated.")
                }
            } catch {
                guard !Task.isCancelled else { return }
                // An earlier copy is still there and says how old it is. Only a
                // file that never arrived leaves the plans unknown.
                if known {self?.failedCopy=source} else {self?.importFailed=true}
                if let reason = error as? CampusICS.Failure {
                    switch reason {
                    case .size: self?.noteMessage = { orbitText("Takvim sınırı aşıldı. Önceki kayıtlar korundu.","Calendar limit reached. Existing entries were kept.") }
                    case .empty: self?.noteMessage = { orbitText("Bu dosyada okunabilen etkinlik yok.","No supported events in this file.") }
                    case .unsupported: self?.noteMessage = { orbitText("Saat dilimi veya tekrar desteklenmiyor. Apple Takvim’i bağlayabilirsin.","Unsupported time zone or recurrence. Connect Apple Calendar instead.") }
                    case .malformed: self?.noteMessage = { orbitText("Geçersiz takvim. Önceki kayıtlar korundu.","Invalid calendar. Existing entries were kept.") }
                    }
                } else { self?.noteMessage = { orbitText("Dosya okunamadı. Yeniden seç.","File unavailable. Select it again.") } }
            }
        }
    }

    func remove(_ tile:Tile) {
        clearCalendar()
        fileTask?.cancel()
        if tile.panel == .shuttle { cancelAlert(tile) }
    }
    private func alertID(_ tile:Tile) -> String { "orbit.shuttle."+tile.id.uuidString }
    private var packaged:Bool { Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil }
    func cancelAlert(_ tile:Tile) {
        let hadRequest = alertBusy || tile.campusPlan.alarm != nil
        alarmTask?.cancel(); alertBusy = false; noteMessage = nil
        if !tile.isPreview && packaged && hadRequest {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:[alertID(tile)])
        }
    }
    @MainActor func validateAlert(_ tile:Tile) {
        guard !tile.isPreview, packaged else { return }
        let plan = tile.campusPlan
        if badPlan {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:[alertID(tile)])
        } else if let alarm = plan.alarm, alarm > Date(), !plan.keeps(alarm:alarm) {
            cancelAlert(tile)
            tile.campusPlan.alarm = nil
        }
    }
    /// A covered card says that it is time, not for which shuttle.
    static func alertBody(_ trip:CampusPlan.Window,covered:Bool) -> String? {
        trip.alertText.map { covered ? orbitText("Çıkış zamanı","Time to leave") : $0 }
    }
    /// The words of an alert that waits already follow the cover. Its time stays.
    @MainActor func refreshAlert(_ tile:Tile) {
        guard packaged, !tile.isPreview, tile.campusPlan.alarm != nil else { return }
        let key = alertID(tile)
        Task { @MainActor [weak tile] in
            let center = UNUserNotificationCenter.current()
            if tile?.covered == true { center.removeDeliveredNotifications(withIdentifiers:[key]) }
            guard let waiting = await center.pendingNotificationRequests().first(where:{ $0.identifier == key }),
                  let tile, let alarm = tile.campusPlan.alarm else { return }
            let trip = tile.campusPlan.window(at:.now)
            guard trip.alertDate == alarm, let body = Self.alertBody(trip,covered:tile.covered) else { return }
            let content = UNMutableNotificationContent()
            content.title = "Orbit"
            content.body = body
            try? await center.add(.init(identifier:key,content:content,trigger:waiting.trigger))
        }
    }
    @MainActor func notify(_ tile:Tile) {
        guard !alertBusy,!tile.isPreview, let when = tile.campusPlan.window(at:.now).alertDate else { return }
        guard packaged else { noteMessage = { orbitText("Bildirim için Orbit.app’i aç.","Launch Orbit.app to enable notifications.") }; return }
        let key = alertID(tile)
        let preceding = alarmTask
        alertBusy = true
        alarmTask = Task { @MainActor [weak self,weak tile] in
            await preceding?.value
            guard !Task.isCancelled else { return }
            let center = UNUserNotificationCenter.current()
            defer { if !Task.isCancelled { self?.alertBusy = false } }
            do {
                let status = await center.notificationSettings().authorizationStatus
                var authorized = status == .authorized || status == .provisional
                if status == .notDetermined { authorized = try await center.requestAuthorization(options:[.alert]) }
                guard !Task.isCancelled else { return }
                guard authorized else {
                    self?.noteMessage = { orbitText("Bildirim izni kapalı. Sistem Ayarları → Bildirimler → Orbit.","Alerts disabled. System Settings → Notifications → Orbit.") }
                    return
                }
                guard let tile else { return }
                let trip = tile.campusPlan.window(at:.now)
                guard trip.alertDate == when,let body = Self.alertBody(trip,covered:tile.covered) else { return }
                let content = UNMutableNotificationContent()
                content.title = "Orbit"
                // The time stays true if a sleeping Mac shows the alert late.
                content.body = body
                let components = CampusClock.istanbul.dateComponents([.timeZone,.year,.month,.day,.hour,.minute],from:when)
                let trigger = UNCalendarNotificationTrigger(dateMatching:components,repeats:false)
                try await center.add(.init(identifier:key,content:content,trigger:trigger))
                guard !Task.isCancelled,tile.campusPlan.window(at:.now).alertDate == when else {
                    center.removePendingNotificationRequests(withIdentifiers:[key])
                    return
                }
                tile.campusPlan.alarm = when
                self?.noteMessage = nil
            } catch { if !Task.isCancelled { self?.noteMessage = { orbitText("Bildirim zamanlanamadı.","Could not schedule the alert.") } } }
        }
    }
    deinit { readTask?.cancel(); fileTask?.cancel(); alarmTask?.cancel() }
}
