import AppKit
import Engine

struct ReleaseOffer: Sendable {
    let release: OrbitRelease
    let manifest: Data

    var label: String { orbitText("Yeni sürüm mevcut","Update available") }
    /// Versions up to 125 share the name 4.4.0. Since then the build is its last part.
    var number: String { Self.number(release.version,release.build) }
    static func number(_ version:String,_ build:Int) -> String {
        version.hasSuffix(".\(build)") ? version : "\(version) (\(build))"
    }
    /// What is running right now.
    static var installed: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return number(info["CFBundleShortVersionString"] as? String ?? "",Int(info["CFBundleVersion"] as? String ?? "") ?? 0)
    }
    var help: String {
        return orbitText("Orbit " + number + "\nİndir, doğrula ve Orbit’i yeniden başlat.",
                         "Orbit " + number + "\nDownload, verify and restart Orbit.")
    }
}

enum ReleaseMenuState {
    case ready, checking, current, offline, unavailable, invalid, notPublished, outsideApplications
    case available(ReleaseOffer), downloading, installing

    var title: String {
        switch self {
        case .ready: return orbitText("Güncellemeleri denetle…","Check for Updates…")
        case .checking: return orbitText("Güncellemeler denetleniyor…","Checking for updates…")
        case .current: return orbitText("Orbit güncel · Tekrar denetle","Orbit is up to date · Check again")
        case .offline: return orbitText("Güncelleme alınamadı · Yeniden dene","Update unavailable · Retry")
        case .unavailable: return orbitText("Bu pakette güncelleme kapalı","Updates disabled for this build")
        case .invalid: return orbitText("Güncelleme doğrulanamadı · Tekrar denetle","Update not verified · Check again")
        case .notPublished: return orbitText("Henüz yayın yok · Tekrar denetle","No release yet · Check again")
        case .outsideApplications: return orbitText("Orbit’i Uygulamalar’a taşı","Move Orbit to Applications")
        case .available(let offer):
            return offer.label + " · " + offer.number
        case .downloading: return orbitText("Güncelleme indiriliyor…","Downloading update…")
        case .installing: return orbitText("Orbit yeniden başlatılıyor…","Restarting Orbit…")
        }
    }
    var offer: ReleaseOffer? {
        if case .available(let offer) = self { return offer }
        return nil
    }
    var isOffer: Bool { offer != nil }

    // Keep an already authenticated offer actionable while silently polling.
    // A revoked, missing, invalid or superseded manifest still replaces it.
    func afterCheck(_ result: ReleaseMenuState, manual: Bool) -> ReleaseMenuState {
        if !manual, isOffer, case .offline = result { return self }
        return result
    }
    var installing: Bool { if case .installing = self { return true }; return false }
    var busy: Bool {
        switch self { case .checking,.downloading,.installing: return true; default: return false }
    }
}

/// Left behind by the version that starts an update and read once by the
/// version that opens next, so that Orbit can say how it went.
struct ReleaseReceipt: Equatable {
    static let key = "Orbit.Release.Handoff"
    /// One word from the updater about why it stopped. Its steps stand in Logs/Orbit-Update.log.
    static let reasonKey = "Orbit.Release.Reason"
    static func reason(_ defaults:UserDefaults = .standard) -> String {
        defer { defaults.removeObject(forKey:reasonKey) }
        switch defaults.string(forKey:reasonKey) {
        case "refused": return refused
        case "start": return orbitText("Yeni sürüm açılamadığı için önceki sürüm geri kondu.","The new version did not start, so the previous one was put back.")
        default: return ""
        }
    }
    /// macOS asks the person before one app may replace another, and Orbit replaces itself with a helper.
    static var refused: String {
        orbitText("macOS, Orbit’in kendini yenilemesine izin vermedi. Sistem Ayarları → Gizlilik ve Güvenlik → Uygulama Yönetimi’nde Orbit’i aç ve yeniden dene.",
                  "macOS did not let Orbit replace itself. Turn on Orbit in System Settings → Privacy & Security → App Management, then try again.")
    }
    let from: Int
    let to: Int

    func save(_ defaults:UserDefaults = .standard) { defaults.set([from,to],forKey:Self.key) }
    static func clear(_ defaults:UserDefaults = .standard) { defaults.removeObject(forKey:key) }
    static func take(_ defaults:UserDefaults = .standard) -> ReleaseReceipt? {
        defer { clear(defaults) }
        guard let pair = defaults.array(forKey:key) as? [Int], pair.count == 2, pair[0] > 0, pair[1] > pair[0] else { return nil }
        return .init(from:pair[0],to:pair[1])
    }
    static let lastKey = "Orbit.Release.Last"
    /// Whether this is the first start of a newer build. Versions up to 115 leave no
    /// receipt, and up to 125 none remembered which build ran last. Then a desk that
    /// was there before says that Orbit is not new here.
    static func arrived(_ installed:Int,newcomer:Bool,_ defaults:UserDefaults = .standard) -> Bool {
        let last = defaults.integer(forKey:lastKey)
        defaults.set(installed,forKey:lastKey)
        return last == 0 ? !newcomer : last < installed
    }
    /// The updater keeps the old version until this names the new build.
    static let standingKey = "Orbit.Release.Stands"
    static let settling: TimeInterval = 3
    func succeeded(_ installed:Int) -> Bool { installed >= to }
    func text(version:String,installed:Int,reason:String = "") -> String {
        let now = ReleaseOffer.number(version,installed)
        return succeeded(installed) ? orbitText("Orbit güncellendi. Şu anki sürüm \(now).","Orbit is updated. You now have \(now).")
            : [orbitText("Güncelleme kurulamadı. Orbit \(now) ile açıldı, verilerin yerinde.","The update was not installed. Orbit opened as \(now) and your data is unchanged."),
               reason].filter { !$0.isEmpty }.joined(separator:" ")
    }
}

extension Desktop {
    /// An update ends with a notice that names the version. After a failed
    /// one the catalog opens too, because the person has to act.
    @MainActor private func announceRelease(_ settings:(pin:String, build:Int)) {
        rememberReleaseNews()
        // A version that does not survive its first seconds must leave the receipt to
        // the one that takes its place.
        let newcomer = firstRun
        DispatchQueue.main.asyncAfter(deadline:.now() + ReleaseReceipt.settling) { [weak self] in
            MainActor.assumeIsolated { self?.tellRelease(settings,newcomer:newcomer) }
        }
    }
    /// Told once the desk or the first login has stood for a moment.
    @MainActor func reportStanding() {
        guard let build = releaseSettings?.build else { return }
        DispatchQueue.main.asyncAfter(deadline:.now() + ReleaseReceipt.settling) {
            UserDefaults.standard.set(build,forKey:ReleaseReceipt.standingKey)
        }
    }
    @MainActor private func tellRelease(_ settings:(pin:String, build:Int),newcomer:Bool) {
        guard !quitting else { return }
        let reason = ReleaseReceipt.reason(), arrived = ReleaseReceipt.arrived(settings.build,newcomer:newcomer)
        guard let receipt = ReleaseReceipt.take() ?? (arrived ? ReleaseReceipt(from:settings.build - 1,to:settings.build)
            : reason.isEmpty ? nil : ReleaseReceipt(from:settings.build,to:settings.build + 1)) else { return }
        ReleasePause.end()
        let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
        let text = receipt.text(version:version,installed:settings.build,reason:reason), succeeded = receipt.succeeded(settings.build)
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.quitting else { return }
            if succeeded { self.showReleaseNotice(.updated(ReleaseOffer.number(version,settings.build))) }
            else {
                self.show()
                self.message = text
                self.showReleaseNotice(.failed(text))
            }
        }
    }

    /// What the catalog and the menu say while an update is on its way.
    var releaseActivity: String? {
        switch releaseState {
        case .downloading:
            guard let releaseProgress else { return ReleaseMenuState.downloading.title }
            return orbitText("İndiriliyor · ","Downloading · ") + OrbitFormat.current.percent((releaseProgress * 100).rounded(.down))
        case .installing: return ReleaseMenuState.installing.title
        default: return nil
        }
    }

    @MainActor func startReleaseChecks() {
        let info = Bundle.main.infoDictionary ?? [:]
        guard info["CFBundleIdentifier"] as? String == OrbitRelease.identifier,
              info["OrbitDeveloperHandoff"] == nil, info["OrbitDeveloperCommit"] == nil,
              !OrbitRelease.developerManaged(in:.applicationSupportDirectory) else { return }
        releaseState = releaseSettings == nil ? .unavailable : .ready
        guard let settings = releaseSettings else { return }
        announceRelease(settings)
        pollRelease()
        let poll: @MainActor @Sendable () -> Void = { [weak self] in self?.pollRelease() }
        let timer = Timer(timeInterval:3600, repeats:true) { _ in
            MainActor.assumeIsolated { poll() }
        }
        timer.tolerance = 300
        timer.fireDate = Date.now.addingTimeInterval(3600)
        RunLoop.main.add(timer, forMode:.common)
        releaseTimer = timer
        NSWorkspace.shared.notificationCenter.addObserver(self, selector:#selector(releaseWoke), name:NSWorkspace.didWakeNotification, object:nil)
    }
    @MainActor private func pollRelease() {
        releasePolled = .now
        checkRelease(manual:false)
        countActive()
    }
    /// The timer stands still while the Mac sleeps. The network needs a moment
    /// after waking.
    @MainActor @objc private func releaseWoke() {
        DispatchQueue.main.asyncAfter(deadline:.now() + 30) { [weak self] in
            guard let self, !self.quitting, ActiveCount.overdue(self.releasePolled, at:.now) else { return }
            self.pollRelease()
        }
    }

    private var releaseSettings: (pin:String, build:Int)? {
        let info = Bundle.main.infoDictionary ?? [:]
        guard OrbitRelease.configured(info), !OrbitRelease.developerManaged(in:.applicationSupportDirectory),
              let pin = info[OrbitRelease.keyName] as? String,
              let build = Int(info["CFBundleVersion"] as? String ?? ""), build > 0 else { return nil }
        return (pin,build)
    }

    var catalogOffer: ReleaseOffer? {
        guard let offer = releaseState?.offer, let settings = releaseSettings,
              offer.release.build > settings.build else { return nil }
        return offer
    }

    func addReleaseCommand(to menu:NSMenu) {
        guard let state = releaseState else { return }
        let entry = menu.command(state.title, symbol:state.isOffer ? "arrow.down.circle.fill":"arrow.triangle.2.circlepath") {
            [weak self] in MainActor.assumeIsolated {self?.chooseRelease()}
        }
        entry.toolTip = state.offer?.help
        if state.busy || releaseSettings == nil { entry.action = nil; entry.isEnabled = false }
        if state.isOffer {
            menu.command(ReleaseMenuState.ready.title) { [weak self] in
                MainActor.assumeIsolated { self?.checkRelease(manual:true) }
            }
        }
    }

    @MainActor func chooseRelease() {
        guard let state = releaseState, !state.busy else { return }
        if case .available(let offer) = state { installRelease(offer) }
        else { checkRelease(manual:true) }
    }

    @MainActor private func releaseNotice(_ body:String) {
        guard !quitting else { return }
        closeHub()
        let alert = NSAlert()
        alert.messageText = "Orbit"
        alert.informativeText = body
        alert.addButton(withTitle:orbitText("Tamam","OK"))
        alert.runInFront()
    }

    @MainActor private func showCheckResult(_ result: ReleaseMenuState) {
        guard case .available(let offer) = result else {
            switch result {
            case .current:
                let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
                let number = ReleaseOffer.number(version,releaseSettings?.build ?? 0)
                releaseNotice(orbitText("Orbit güncel. Sürüm \(number).","Orbit is up to date. Version \(number)."))
            case .notPublished: releaseNotice(orbitText("Henüz bir sürüm yayınlanmadı.","No release has been published yet."))
            default: releaseNotice(result.title)
            }
            return
        }
        closeHub()
        ReleasePause.end()
        showReleaseNotice(.offer(offer.number))
    }

    @MainActor func checkRelease(manual:Bool) {
        guard canUpdate, !quitting, let prior = releaseState, !prior.busy else { return }
        guard let settings = releaseSettings else { releaseState = .unavailable; return }
        guard manual || releaseCheckID == nil else { return }
        let id = UUID()
        releaseCheckID = id
        if manual || !prior.isOffer { releaseState = .checking }
        Task { @MainActor [weak self] in
            let result: ReleaseMenuState
            do {
                let manifest = try await ReleaseDownload.fetch(.latest)
                let release = try OrbitRelease.checked(manifest, pin:settings.pin, installed:settings.build)
                result = .available(ReleaseOffer(release:release, manifest:manifest))
            } catch OrbitRelease.Problem.outdated { result = .current }
            catch OrbitRelease.Problem.missing { result = .notPublished }
            catch is URLError { result = .offline }
            catch OrbitRelease.Problem.unavailable { result = .offline }
            catch { result = .invalid }
            guard let self, !self.quitting, self.releaseCheckID == id else { return }
            self.releaseCheckID = nil
            guard self.releaseSettings != nil else { self.releaseState = .unavailable; return }
            self.releaseState = prior.afterCheck(result,manual:manual)
            if manual { self.showCheckResult(result) } else { self.offerRelease() }
        }
    }

    /// A layout that this version cannot read stays exactly as it is. Nothing
    /// can be lost then, and a newer Orbit may be the one that reads it.
    var canUpdate: Bool { hasStarted || isReadOnly }

    /// Counters keep their end time and their history in the layout, so they
    /// never hold back an update. Only work that a restart would lose does.
    @MainActor var releaseObstacle: String? {
        let unsaved = orbitText("Son değişiklikler kaydedilemedi. Önce kayıt sorununu çöz.","Your last changes are not saved. Solve that first.")
        guard !retryingSave, saveIssue == nil, !discardOnQuit, canUpdate else { return unsaved }
        guard NSApp.modalWindow == nil, editing == nil else {
            return orbitText("Açık düzenlemeyi kaydet veya kapat.","Save or close the open editor.")
        }
        guard !items.contains(where: { $0.timer.ringing }) else { return orbitText("Çalan alarmı kapat.","Turn off the alarm.") }
        guard !isDesktopIdle, !arranging, placement == nil, !panels.values.contains(where: { $0.hasDrag || $0.partOfDrag }) else {
            return orbitText("Masaüstü düzenlemesini bitir.","Finish arranging the desktop.")
        }
        guard !isReadOnly else { return nil }
        flush()
        return failure == nil && saveIssue == nil ? nil : unsaved
    }

    @MainActor func allowReleaseHandoff() -> Bool {
        releaseState?.installing != true || releaseObstacle == nil
    }

    /// Why nothing changed, in words that end the worry about the data.
    static func keeps(_ state:ReleaseMenuState) -> String {
        if case .offline = state {
            return orbitText("İndirme tamamlanamadı. Bağlantını denetle. Kurulu Orbit ve verilerin değişmedi.",
                             "The download did not finish. Check your connection. Your Orbit and your data are unchanged.")
        }
        return orbitText("İndirilen paket doğrulanamadı ve kurulmadı. Kurulu Orbit ve verilerin değişmedi.",
                         "The downloaded package could not be verified and was not installed. Your Orbit and your data are unchanged.")
    }

    @MainActor private func deferRelease(_ offer:ReleaseOffer) {
        ReleaseReceipt.clear()
        releaseProgress = nil
        let reason = releaseObstacle ?? orbitText("Orbit kapanamadı. Birazdan yeniden dene.","Orbit could not close. Try again in a moment.")
        releaseState = .available(offer)
        showReleaseNotice(.waiting(reason))
    }

    /// In a folder for applications, where an update can replace it.
    static func installed(_ app:URL) -> Bool {
        ["/Applications/Orbit.app", URL.homeDirectory.appendingPathComponent("Applications/Orbit.app").path].contains(app.path)
    }

    @MainActor private func installRelease(_ offer:ReleaseOffer) {
        guard let settings = releaseSettings else { releaseState = .unavailable; return }
        let app = Bundle.main.bundleURL
        guard Self.installed(app) else {
            releaseNotice(ReleaseMenuState.outsideApplications.title)
            return
        }
        guard FileManager.default.isWritableFile(atPath:app.deletingLastPathComponent().path) else {
            releaseNotice(orbitText("Bu klasöre yazılamıyor. Orbit’i kendi Uygulamalar klasörüne taşı.",
                                    "This folder is read-only. Move Orbit to your user's Applications folder."))
            return
        }
        guard releaseObstacle == nil else { deferRelease(offer); return }
        if releaseNoticePanel == nil { showReleaseNotice(.offer(offer.number)) }
        // A slow poll must not overwrite download or handoff state.
        releaseCheckID = nil
        releaseProgress = nil
        releaseState = .downloading
        let report: @Sendable (Double) -> Void = { [weak self] share in
            Task { @MainActor in
                guard let self, case .downloading = self.releaseState else { return }
                self.releaseProgress = max(share,self.releaseProgress ?? 0)
            }
        }
        Task { @MainActor [weak self] in
            do {
                let newest = await Self.newest(offer,pin:settings.pin,build:settings.build)
                let folder = try await Self.stageRelease(newest,pin:settings.pin,build:settings.build,progress:report)
                var handedOff = false
                defer { if !handedOff { try? FileManager.default.removeItem(at:folder) } }
                guard let self, !self.quitting else { return }
                guard self.releaseSettings != nil, self.releaseObstacle == nil else { self.deferRelease(newest); return }
                let task = Process()
                task.executableURL = app.appendingPathComponent("Contents/Helpers/OrbitRelease")
                task.currentDirectoryURL = folder
                task.arguments = ["--github"]
                UserDefaults.standard.removeObject(forKey:SessionRelay.key)
                if let session = self.social.travelingSession {
                    // Smaller than the buffer of a pipe, so this never waits.
                    let pipe = Pipe()
                    try pipe.fileHandleForWriting.write(contentsOf:session)
                    try pipe.fileHandleForWriting.close()
                    task.arguments = ["--github",SessionRelay.argument]
                    task.standardInput = pipe
                    UserDefaults.standard.set(folder.path,forKey:SessionRelay.key)
                }
                task.standardOutput = FileHandle.nullDevice
                task.standardError = FileHandle.nullDevice
                task.terminationHandler = { [weak self] task in
                    let deferred = task.terminationReason == .exit && task.terminationStatus == 75
                    let refused = task.terminationReason == .exit && task.terminationStatus == 77
                    Task { @MainActor in
                        guard let self, !self.quitting else { return }
                        if deferred { self.deferRelease(newest) }
                        else {
                            ReleaseReceipt.clear()
                            // It is said here and now, and not again at the next start.
                            UserDefaults.standard.removeObject(forKey:ReleaseReceipt.reasonKey)
                            self.releaseState = refused ? .available(newest) : .invalid
                            self.showReleaseNotice(.failed(refused ? ReleaseReceipt.refused : Self.keeps(.invalid)))
                        }
                    }
                }
                self.releaseProgress = nil
                self.releaseState = .installing
                ReleaseReceipt(from:settings.build,to:newest.release.build).save()
                try task.run()
                handedOff = true
            } catch {
                guard let self, !self.quitting else { return }
                ReleaseReceipt.clear()
                self.releaseProgress = nil
                let state:ReleaseMenuState = error is URLError ? .offline:.invalid
                self.releaseState = state
                self.showReleaseNotice(.failed(Self.keeps(state)))
            }
        }
    }

    /// The offer on screen can be hours old. Install what is newest now, so
    /// the next launch does not start with another update.
    nonisolated static func newest(_ offer:ReleaseOffer, pin:String, build:Int,
                                   fetch:@Sendable () async throws -> Data = { try await ReleaseDownload.fetch(.latest) }) async -> ReleaseOffer {
        guard let manifest = try? await fetch(), let release = try? OrbitRelease.checked(manifest,pin:pin,installed:build),
              release.build > offer.release.build else { return offer }
        return ReleaseOffer(release:release,manifest:manifest)
    }

    private nonisolated static func stageRelease(_ offer:ReleaseOffer, pin:String, build:Int,
                                                 progress:@escaping @Sendable (Double) -> Void) async throws -> URL {
        let next = try OrbitRelease.checked(offer.manifest, pin:pin, installed:build)
        let bytes = try await ReleaseDownload.fetch(.package(next),progress:progress)
        try next.verify(bytes)
        let folder = URL.cachesDirectory.appendingPathComponent("local.kiyi.desktop.Release."+UUID().uuidString, isDirectory:true)
        try FileManager.default.createDirectory(at:folder, withIntermediateDirectories:false, attributes:[.posixPermissions:0o700])
        do {
            try offer.manifest.write(to:folder.appendingPathComponent(OrbitRelease.manifest), options:.withoutOverwriting)
            try bytes.write(to:folder.appendingPathComponent(OrbitRelease.filename), options:.withoutOverwriting)
            return folder
        } catch {
            try? FileManager.default.removeItem(at:folder)
            throw error
        }
    }
}
