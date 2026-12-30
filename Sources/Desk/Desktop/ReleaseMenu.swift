import AppKit
import Engine

struct ReleaseOffer: Sendable {
    let release: OrbitRelease
    let manifest: Data

    var label: String { orbitText("Yeni sürüm mevcut","Update available") }
    var help: String {
        let build = String(release.build)
        return orbitText("Orbit " + release.version + " · Derleme " + build + "\nİndir, doğrula ve Orbit’i yeniden başlat.",
                         "Orbit " + release.version + " · Build " + build + "\nDownload, verify and restart Orbit.")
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
            return offer.label + " · " + offer.release.version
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

extension Desktop {
    @MainActor func startReleaseChecks() {
        let info = Bundle.main.infoDictionary ?? [:]
        guard info["CFBundleIdentifier"] as? String == OrbitRelease.identifier,
              info["OrbitDeveloperHandoff"] == nil, info["OrbitDeveloperCommit"] == nil,
              !OrbitRelease.developerManaged(in:.applicationSupportDirectory) else { return }
        releaseState = releaseSettings == nil ? .unavailable : .ready
        guard releaseSettings != nil else { return }
        checkRelease(manual:false)
        let poll: @MainActor @Sendable () -> Void = { [weak self] in self?.checkRelease(manual:false) }
        let timer = Timer(timeInterval:6*3600, repeats:true) { _ in
            MainActor.assumeIsolated { poll() }
        }
        timer.tolerance = 300
        timer.fireDate = Date.now.addingTimeInterval(6*3600)
        RunLoop.main.add(timer, forMode:.common)
        releaseTimer = timer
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
        alert.runModal()
    }

    @MainActor private func showCheckResult(_ result: ReleaseMenuState) {
        guard case .available(let offer) = result else {
            switch result {
            case .current: releaseNotice(orbitText("Orbit güncel.","Orbit is up to date."))
            case .notPublished: releaseNotice(orbitText("Henüz bir sürüm yayınlanmadı.","No release has been published yet."))
            default: releaseNotice(result.title)
            }
            return
        }
        closeHub()
        let alert = NSAlert()
        alert.messageText = result.title
        alert.informativeText = orbitText("Orbit güncellemeyi GitHub’dan indirip doğruladıktan sonra yeniden başlayacak.",
                                          "Orbit will download the update from GitHub, verify it and restart.")
        alert.addButton(withTitle:orbitText("Güncelle ve yeniden başlat","Update and Restart"))
        alert.addButton(withTitle:orbitText("Daha sonra","Later")).keyEquivalent = "\u{1b}"
        if alert.runModal() == .alertFirstButtonReturn { installRelease(offer) }
    }

    @MainActor func checkRelease(manual:Bool) {
        guard hasStarted, !quitting, let prior = releaseState, !prior.busy else { return }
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
            if manual { self.showCheckResult(result) }
        }
    }

    @MainActor private var readyForRelease: Bool {
        NSApp.modalWindow == nil && editing == nil && !retryingSave && saveIssue == nil &&
            !discardOnQuit && prepareForDeveloperUpdate() && saveIssue == nil
    }

    @MainActor func allowReleaseHandoff() -> Bool {
        releaseState?.installing != true || readyForRelease
    }

    @MainActor private func deferRelease(_ offer:ReleaseOffer) {
        releaseState = .available(offer)
        releaseNotice(orbitText("Oturumun korunuyor. Çalışan veya duraklatılmış sayaçları bitirip açık düzenlemeleri kaydettikten sonra güncellemeyi yeniden seç.",
                                "Your session is safe. Finish running or paused timers and save open edits, then choose the update again."))
    }

    @MainActor private func installRelease(_ offer:ReleaseOffer) {
        guard let settings = releaseSettings else { releaseState = .unavailable; return }
        let app = Bundle.main.bundleURL
        guard ["/Applications/Orbit.app", URL.homeDirectory.appendingPathComponent("Applications/Orbit.app").path].contains(app.path) else {
            releaseNotice(ReleaseMenuState.outsideApplications.title)
            return
        }
        guard FileManager.default.isWritableFile(atPath:app.deletingLastPathComponent().path) else {
            releaseNotice(orbitText("Bu klasöre yazılamıyor. Orbit’i kendi Uygulamalar klasörüne taşı.",
                                    "This folder is read-only. Move Orbit to your user's Applications folder."))
            return
        }
        guard readyForRelease else { deferRelease(offer); return }
        // A slow poll must not overwrite download or handoff state.
        releaseCheckID = nil
        releaseState = .downloading
        Task { @MainActor [weak self] in
            do {
                let folder = try await Self.stageRelease(offer,pin:settings.pin,build:settings.build)
                var handedOff = false
                defer { if !handedOff { try? FileManager.default.removeItem(at:folder) } }
                guard let self, !self.quitting else { return }
                guard self.releaseSettings != nil, self.readyForRelease else { self.deferRelease(offer); return }
                let task = Process()
                task.executableURL = app.appendingPathComponent("Contents/Helpers/OrbitRelease")
                task.currentDirectoryURL = folder
                task.arguments = ["--github"]
                task.standardOutput = FileHandle.nullDevice
                task.standardError = FileHandle.nullDevice
                task.terminationHandler = { [weak self] task in
                    let deferred = task.terminationReason == .exit && task.terminationStatus == 75
                    Task { @MainActor in
                        guard let self, !self.quitting else { return }
                        if deferred { self.deferRelease(offer) }
                        else {
                            self.releaseState = .invalid
                            self.releaseNotice(ReleaseMenuState.invalid.title)
                        }
                    }
                }
                self.releaseState = .installing
                try task.run()
                handedOff = true
            } catch {
                guard let self, !self.quitting else { return }
                let state:ReleaseMenuState = error is URLError ? .offline:.invalid
                self.releaseState = state
                self.releaseNotice(state.title)
            }
        }
    }

    private nonisolated static func stageRelease(_ offer:ReleaseOffer, pin:String, build:Int) async throws -> URL {
        let next = try OrbitRelease.checked(offer.manifest, pin:pin, installed:build)
        let bytes = try await ReleaseDownload.fetch(.package(next))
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
