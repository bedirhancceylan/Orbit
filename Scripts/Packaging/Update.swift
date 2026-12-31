import AppKit
import Darwin

// No network or elevated privileges here. Update this user's existing
// ad-hoc Orbit bundle only, never a copy on a mounted volume or another app.
private let fm = FileManager.default
#if ORBIT_UPDATE_TESTS
// Tests can only exchange two fixture bundles under their private working directory.
private let folder = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("fixture", isDirectory:true)
#elseif ORBIT_RELEASE_UPDATE
private let folder = PublicInstall.folder
#else
private let folder = URL(fileURLWithPath: "/Applications", isDirectory: true)
#endif
private let target = folder.appendingPathComponent("Orbit.app")
private let source = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("dist/Orbit.app")
private let identifier = "local.kiyi.desktop"
private let binary = "Contents/MacOS/Orbit"

private struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) {description = message}
}

private struct Deferred: Error, CustomStringConvertible {
    let description: String
    init(_ message:String) {description=message}
}

/// macOS keeps one app from changing another until the person allows it.
private struct Refused: Error, CustomStringConvertible {
    let description = "macOS uygulamanın değiştirilmesine izin vermedi."
}

#if ORBIT_RELEASE_UPDATE
/// The last attempt, step by step, and one word about why it ended. Orbit reads
/// the word when it opens again. Build numbers only, nothing about the person.
private enum Report {
    static let reasonKey = "Orbit.Release.Reason"
    #if ORBIT_UPDATE_TESTS
    static let file = PublicInstall.root.appendingPathComponent("update.log")
    static func reason(_ word:String?) { note("reason \(word ?? "none")") }
    #else
    static let file = URL.libraryDirectory.appendingPathComponent("Logs/Orbit-Update.log")
    static func reason(_ word:String?) {
        note("reason \(word ?? "none")")
        let defaults = UserDefaults(suiteName:identifier)
        defaults?.set(word,forKey:reasonKey)
        defaults?.synchronize()
    }
    #endif
    private static var lines = ""
    /// Errors of macOS carry whole paths, and with them the name of the account.
    static func words(_ error:Error) -> String {
        if error is Failure || error is Deferred || error is Refused || error is OrbitRelease.Problem {return "\(error)"}
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }
    static func note(_ text:String) {
        lines += Date().ISO8601Format() + " " + text + "\n"
        try? Data(lines.utf8).write(to:file,options:.atomic)
    }
}
#endif

private func note(_ text:String) {
    print(text)
    #if ORBIT_RELEASE_UPDATE
    Report.note(text)
    #endif
}

// The agent supplies its installed helper and private journal directory.
// Recovery must also work after the checkout and its dist directory are gone.
private struct Developer {
    let checker:URL
    let journal:URL
    var requested: Bool {
        #if ORBIT_RELEASE_UPDATE
        return true
        #else
        return false
        #endif
    }
    init(_ executable:String,_ state:String) throws {
        guard executable.hasPrefix("/"),state.hasPrefix("/") else {throw Failure("Mutlak dosya yolları gerekli.")}
        checker=URL(fileURLWithPath:executable)
        let root=URL(fileURLWithPath:state,isDirectory:true).resolvingSymlinksInPath()
        let attrs=try fm.attributesOfItem(atPath:root.path)
        guard attrs[.type] as? FileAttributeType == .typeDirectory,
              (attrs[.ownerAccountID] as? NSNumber)?.uint32Value==getuid(),
              ((attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0o777) & 0o022 == 0 else {
            throw Failure("Özel güncelleme dizini gerekli.")
        }
        journal=root.appendingPathComponent("installation-transaction.json")
    }
    func requireIdle() throws {
        // A person chose this update in Orbit. The app itself has checked its
        // open edits, and counters continue from the layout it saves on exit.
        if requested {return}
        let task=Process()
        task.executableURL=checker
        #if ORBIT_UPDATE_TESTS && ORBIT_RELEASE_UPDATE
        task.arguments=["--layout",PublicInstall.root.appendingPathComponent("layout.json").path]
        #endif
        try task.run()
        task.waitUntilExit()
        guard task.terminationReason == .exit else {throw Failure("Sayaç denetimi kesildi.")}
        if task.terminationStatus==75 {throw Deferred("Etkin oturum nedeniyle güncelleme ertelendi.")}
        guard task.terminationStatus==0 else {throw Failure("Sayaç durumu doğrulanamadı.")}
    }
}

private func command(_ path: String, _ args: String...) throws {
    let p = Process()
    p.executableURL = URL(fileURLWithPath:path)
    p.arguments = args
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else {throw Failure(path+" başarısız.")}
}

// Paths below are built from getcwd() or /Applications. Compare physical paths
// without Foundation's /private/var -> /var abbreviation. A symlink anywhere
// between the working directory and a bundle member must still fail.
private func isDirectPath(_ url: URL) -> Bool {
    guard let resolved = realpath(url.path, nil) else { return false }
    defer { free(resolved) }
    return String(cString: resolved) == url.path
}

private func validate(_ app: URL) throws -> Int {
    let infoURL = app.appendingPathComponent("Contents/Info.plist")
    let executable = app.appendingPathComponent(binary)
    guard isDirectPath(app), isDirectPath(infoURL), isDirectPath(executable),
          (try fm.attributesOfItem(atPath:app.path)[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
          let info = NSDictionary(contentsOf:infoURL),
          info["CFBundleIdentifier"] as? String == identifier,
          info["CFBundleExecutable"] as? String == "Orbit",
          let build = Int(info["CFBundleVersion"] as? String ?? ""),
          fm.isExecutableFile(atPath:executable.path) else {throw Failure("Beklenen yerel Orbit kopyası bulunamadı.")}
    try command("/usr/bin/codesign", "--verify", "--deep", "--strict", app.path)
    return build
}

/// The kernel's word on a process. AppKit can report an app as open long after it
/// has quit. The updaters up to build 125 waited for AppKit alone, saw no end within
/// 15 seconds and opened the old version again without having replaced anything.
private func alive(_ pid:pid_t) -> Bool {
    var path = [CChar](repeating:0,count:4 * Int(MAXPATHLEN))
    return proc_pidpath(pid,&path,UInt32(path.count)) > 0 || errno != ESRCH
}

private func runs(_ pid:pid_t,_ file:URL) -> Bool {
    var path = [CChar](repeating:0,count:4 * Int(MAXPATHLEN))
    return proc_pidpath(pid,&path,UInt32(path.count)) > 0 && String(cString:path) == file.path
}

private func running() throws -> NSRunningApplication? {
    #if ORBIT_UPDATE_TESTS
    return nil
    #else
    // macOS can describe an app that is just starting or closing incompletely for a
    // moment. Only a copy that is still somewhere else after two seconds stops us.
    let deadline = Date().addingTimeInterval(2)
    while true {
        let list = NSRunningApplication.runningApplications(withBundleIdentifier:identifier).filter { !$0.isTerminated && alive($0.processIdentifier) }
        guard let instance = list.first else {return nil}
        let file = target.appendingPathComponent(binary)
        if list.count == 1, runs(instance.processIdentifier,file) ||
            (instance.bundleURL?.path == target.path && instance.executableURL?.path == file.path) {return instance}
        guard Date() < deadline else {throw Failure("Başka bir Orbit kopyası çalışıyor. İşlem durduruldu.")}
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }
    #endif
}

#if ORBIT_UPDATE_TESTS
private var swaps = 0
#endif
private func swap(_ other: URL) throws {
    #if ORBIT_UPDATE_TESTS
    swaps += 1
    let mode = ProcessInfo.processInfo.environment["ORBIT_TEST_SWAP"]
    if mode == "refuse" || mode == "stuck" && swaps > 1 { throw Refused() }
    #endif
    guard renamex_np(target.path, other.path, UInt32(RENAME_SWAP)) == 0 else {
        let code = errno
        note("swap failed, errno \(code)")
        if code == EPERM || code == EACCES { throw Refused() }
        throw Failure("Atomik değişim yapılamadı. " + String(cString:strerror(code)))
    }
}

#if ORBIT_RELEASE_UPDATE
private var session: Data?
#endif

/// Orbit writes its build here a few seconds after its desk has come up.
private let standing = "Orbit.Release.Stands" as CFString
private func stands(_ build:Int?) -> Bool {
    guard let build else {return false}
    CFPreferencesAppSynchronize(identifier as CFString)
    return CFPreferencesCopyAppValue(standing,identifier as CFString) as? Int == build
}

private func launch(_ build:Int? = nil) throws {
    #if ORBIT_RELEASE_UPDATE
    let offer = session.flatMap { SessionRelay.Offer($0,in:PublicInstall.root) }
    defer { withExtendedLifetime(offer) {} }
    #endif
    // Right after a quit macOS can still take Orbit for running and refuse to open
    // it. That passes. Only a version that never stays open is put back.
    let deadline = Date().addingTimeInterval(45)
    var asked = 0, opened = 0, seen = 0
    while Date() < deadline {
        if (try? running()) == nil {
            // Opened three times and gone each time, often before anybody could see it.
            if seen > 1 || opened > 2 {break}
            asked += 1
            do {try command("/usr/bin/open","-g",target.path); opened += 1}
            catch {note("open \(asked) refused")}
        }
        let wait = Date().addingTimeInterval(3)
        while Date() < wait {
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            guard let current = try? running() else {continue}
            seen += 1
            // The old version goes for good after this. The new one says when its desk
            // stands. A system question can hold it, so silence alone is no failure.
            let limit = Date().addingTimeInterval(build == nil ? (current.isFinishedLaunching ? 2 : 6) : 15)
            while Date() < limit, alive(current.processIdentifier), !stands(build) {
                RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            }
            if alive(current.processIdentifier) {
                note("open after \(asked) requests" + (stands(build) ? ", the desk stands" : ""))
                return
            }
            note("closed again, start \(seen)")
            break
        }
    }
    if try running() != nil {return}
    throw Failure(seen > 0 || opened > 2 ? "Yeni Orbit açılır açılmaz kapandı." : "Orbit’in açıldığı doğrulanamadı.")
}

// A legacy process cannot veto termination based on an unsaved edit, drag or
// just-started timer. Wait for a normal user exit, even when it is in the background.
private func requireLiveHandoff() throws {
    guard let info = NSDictionary(contentsOf:target.appendingPathComponent("Contents/Info.plist")),
          info["OrbitDeveloperHandoff"] as? String == "1" else {
        throw Deferred("Bu Orbit sürümü güvenli devri desteklemiyor. Uygulamanın kapanması beklenecek.")
    }
}

private func closeNormally(_ app:NSRunningApplication, developer:Developer?) throws {
    if developer?.requested == true {
        // Only the explicit Orbit menu action may request a live handoff.
        guard app.processIdentifier == getppid() else {throw Deferred("Orbit değişti.")}
    } else if developer != nil {
        guard !app.isActive else {throw Deferred("Çalışan uygulama korundu.")}
        try requireLiveHandoff()
    }
    let pid=app.processIdentifier
    guard app.terminate() || !alive(pid) else {throw Deferred("Orbit çıkışı reddetti.")}
    let deadline=Date().addingTimeInterval(15)
    while alive(pid) && Date()<deadline {RunLoop.main.run(until:Date().addingTimeInterval(0.1))}
    guard !alive(pid) else {throw Deferred("Orbit kapanmadı. Zorla kapatma yapılmadı.")}
    if !app.isTerminated {note("AppKit still reports the closed Orbit as open")}
}

// RENAME_SWAP exchanges two complete directories on the same file system.
// The two builds may share a version. Directory identity tells us which side
// of the swap an interruption occurred on, including during rollback.
private struct Transaction:Codable {
    let id:UUID
    let original:UInt64
    let replacement:UInt64
    let previousBuild:Int
    let restart:Bool
    var area:URL {folder.appendingPathComponent(".OrbitUpdate."+id.uuidString,isDirectory:true)}
    var other:URL {area.appendingPathComponent("Orbit.app")}

    static func identity(_ app:URL) throws -> UInt64 {
        let attrs=try fm.attributesOfItem(atPath:app.path)
        guard attrs[.type] as? FileAttributeType == .typeDirectory,
              isDirectPath(app),
              let number=attrs[.systemFileNumber] as? NSNumber else {throw Failure("Paket kimliği okunamadı.")}
        return number.uint64Value
    }

    func rollback(_ developer:Developer?) throws {
        let installed=try Self.identity(target)
        if installed==replacement {
            guard try Self.identity(other)==original,try validate(other)==previousBuild else {
                throw Failure("Önceki paket doğrulanamadı.")
            }
            if let app=try running() {
                // Do not close a copy started independently by the user.
                guard developer != nil,restart else {throw Deferred("Çalışan uygulama korundu.")}
                try developer?.requireIdle()
                try closeNormally(app, developer:developer)
            }
            try developer?.requireIdle()
            guard try running()==nil,try Self.identity(target)==replacement else {
                throw Failure("Geri alma sırasında uygulama değişti.")
            }
            try swap(other)
        }
        guard try Self.identity(target)==original,try validate(target)==previousBuild else {
            throw Failure("Önceki kuruluma dönülemedi.")
        }
        if restart,try running()==nil {try launch()}
        print("Önceki Orbit kurulumu doğrulandı.")
    }
}

// Hold both sides of RENAME_SWAP. Standard, developer and GitHub installs
// serialize on the same bundle inode even while their journal paths differ.
private func lockBundle(_ bundle: URL) throws -> Int32 {
    let fd = open(bundle.path,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC)
    guard fd >= 0 else {throw Failure("Orbit açılamadı.")}
    guard flock(fd,LOCK_EX|LOCK_NB)==0 else {
        close(fd)
        throw Deferred("Başka bir güncelleme sürüyor.")
    }
    return fd
}

private func update(_ developer:Developer?,check:Bool) throws {
    let original=try Transaction.identity(target)
    let oldLock = try lockBundle(target)
    defer {close(oldLock)}
    guard try Transaction.identity(target)==original else {throw Failure("Orbit değişti.")}
    let old = try validate(target)
    #if ORBIT_RELEASE_UPDATE
    try PublicInstall.unpack(installed:target, build:old)
    #endif
    let new = try validate(source)
    guard developer?.requested == true ? new > old : new >= old else {throw Failure("Daha eski bir pakete dönülmedi.")}
    _ = try running()
    note("Orbit · kurulu derleme \(old) → yerel derleme \(new)")
    if fm.contentsEqual(atPath:source.path, andPath:target.path) {
        print("Orbit zaten güncel.")
        return
    }
    if check {return}
    let id=UUID()
    let area = folder.appendingPathComponent(".OrbitUpdate." + id.uuidString, isDirectory:true)
    try fm.createDirectory(at:area, withIntermediateDirectories:false, attributes:[.posixPermissions:0o700])
    let other = area.appendingPathComponent("Orbit.app")
    var keepBackup = false
    defer {
        if keepBackup {print("Kurtarma dizini korundu. \(area.path)")}
        else {do {try fm.removeItem(at:area)} catch {print("Geçici dizin kaldı. \(area.path)")}}
    }
    try command("/usr/bin/ditto","--norsrc","--noextattr",source.path,other.path)
    let newLock = try lockBundle(other)
    defer {close(newLock)}
    guard try validate(other) == new else {throw Failure("Kopya doğrulanamadı.")}
    try command("/usr/bin/diff","-rq",source.path,other.path)
    let active=try running()
    if developer?.requested == true {
        #if ORBIT_RELEASE_UPDATE && !ORBIT_UPDATE_TESTS
        guard active?.processIdentifier == getppid(), !OrbitRelease.developerManaged(in:.applicationSupportDirectory)
        else { throw Deferred("Orbit değişti.") }
        #endif
    } else if developer != nil {
        #if ORBIT_UPDATE_TESTS
        let isRunning = ProcessInfo.processInfo.environment["ORBIT_TEST_RUNNING"] == "1"
        #else
        let isRunning = active != nil
        #endif
        if isRunning {try requireLiveHandoff()}
        if active?.isActive == true {
            throw Deferred("Orbit kullanımda. Güncelleme arka planda yeniden denenecek.")
        }
    }
    let transaction=Transaction(id:id,original:original,replacement:try Transaction.identity(other),
                                previousBuild:old,restart:active != nil)
    try developer?.requireIdle()
    if let developer {try JSONEncoder().encode(transaction).write(to:developer.journal,options:.atomic)}
    #if ORBIT_RELEASE_UPDATE
    var stuck = false
    #endif
    do {
        #if ORBIT_RELEASE_UPDATE
        // There and back while Orbit is still open. If macOS refuses, nobody loses
        // the open desk for an update that cannot happen.
        try swap(other)
        stuck = true
        for _ in 0..<10 where stuck {
            do {try swap(other); stuck = false} catch {Thread.sleep(forTimeInterval:0.2)}
        }
        guard !stuck else {throw Failure("Deneme takası geri alınamadı.")}
        note("replacing is allowed")
        #endif
        if let active {
            #if ORBIT_RELEASE_UPDATE
            guard try Transaction.identity(target)==original, try validate(target)==old else {throw Failure("Orbit değişti.")}
            #endif
            try closeNormally(active, developer:developer)
            note("closed")
            // Orbit flushes the latest timer and focus state on normal exit.
            try developer?.requireIdle()
        }
        guard try running()==nil,try Transaction.identity(target)==original,try validate(target)==old else {
            throw Failure("Kurulu uygulama değişti.")
        }
        // Checking the signature takes a moment, and somebody may have opened Orbit meanwhile.
        guard try running()==nil else {throw Deferred("Orbit yeniden açıldı.")}
        try swap(other)
        #if ORBIT_UPDATE_TESTS
        switch ProcessInfo.processInfo.environment["ORBIT_TEST_SWAP"] {
        case "fail": throw Failure("Test")
        case "interrupt": _exit(77)
        default: break
        }
        #endif
        guard try validate(target) == new else {throw Failure("Son kontrol başarısız.")}
        try command("/usr/bin/diff","-rq",source.path,target.path)
        if active != nil {
            CFPreferencesSetAppValue(standing,nil,identifier as CFString)
            CFPreferencesAppSynchronize(identifier as CFString)
            try launch(new)
        }
        if let developer {try fm.removeItem(at:developer.journal)}
        note(active == nil ? "Orbit güncellendi." : "Orbit güncellendi ve yeniden açıldı.")
    } catch {
        keepBackup=true
        #if ORBIT_RELEASE_UPDATE
        note("stopped · \(Report.words(error))")
        Report.reason(stuck ? "changed" : error is Refused ? "refused" : error is Deferred ? "busy" : (try? Transaction.identity(target)) == transaction.replacement ? "start" : "changed")
        // Both versions are complete, the old one is open and the new one opens next.
        // Closing the desk now would help nobody.
        if stuck {throw error}
        #endif
        try transaction.rollback(developer)
        if let developer {try fm.removeItem(at:developer.journal)}
        keepBackup=false
        throw error
    }
}

private func run() throws -> Int32 {
    let args=Array(CommandLine.arguments.dropFirst())
    #if ORBIT_RELEASE_UPDATE
    guard args.first == "--github", args.count == 1 || args == ["--github",SessionRelay.argument] else {
        throw Failure("Beklenmeyen güncelleme parametresi.")
    }
    if args.count == 2 {session = try FileHandle.standardInput.readToEnd()}
    try PublicInstall.requireContext(target)
    Report.reason(nil)
    #if !ORBIT_UPDATE_TESTS
    guard try running()?.processIdentifier == getppid() else {throw Deferred("Orbit değişti.")}
    defer {
        if !fm.fileExists(atPath:PublicInstall.root.appendingPathComponent("installation-transaction.json").path) {
            try? fm.removeItem(at:PublicInstall.root)
        }
    }
    #endif
    let helper = target.appendingPathComponent(PublicInstall.helpers + "OrbitBusy")
    let user=try Developer(helper.path,PublicInstall.root.path)
    try update(user,check:false)
    return 0
    #else
    if args.isEmpty || (args.count==1 && ["","--check","--build"].contains(args[0])) {
        try update(nil,check:args.first=="--check")
        return 0
    }
    guard args.count==3,["--developer","--recover-developer"].contains(args[0]) else {
        throw Failure("Beklenmeyen güncelleme parametresi.")
    }
    let developer=try Developer(args[1],args[2])
    let fd=open(developer.journal.deletingLastPathComponent().path,O_RDONLY|O_DIRECTORY|O_NOFOLLOW)
    guard fd>=0 else {throw Failure("Güncelleme dizini açılamadı.")}
    defer {close(fd)}
    guard flock(fd,LOCK_EX|LOCK_NB)==0 else {throw Deferred("Başka bir güncelleme sürüyor.")}
    if fm.fileExists(atPath:developer.journal.path) {
        guard args[0]=="--recover-developer" else {throw Deferred("Önce bekleyen güncelleme kurtarılmalı.")}
        let tx=try JSONDecoder().decode(Transaction.self,from:Data(contentsOf:developer.journal))
        try tx.rollback(developer)
        try fm.removeItem(at:developer.journal)
        try? fm.removeItem(at:tx.area)
        return 76
    }
    if args[0]=="--developer" {try update(developer,check:false)}
    return 0
    #endif
}

do {exit(try run())} catch {
    FileHandle.standardError.write(Data("Orbit · \(error)\n".utf8))
    #if ORBIT_RELEASE_UPDATE
    Report.note("ended · \(Report.words(error))")
    #endif
    exit(error is Refused ? 77:error is Deferred ? 75:1)
}
