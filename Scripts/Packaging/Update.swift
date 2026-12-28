import AppKit
import Darwin

// No network updater or privileged installer. Update this user's existing
// ad-hoc Orbit bundle only, never a copy on a mounted volume or another app.
private let fm = FileManager.default
private let folder = URL(fileURLWithPath: "/Applications", isDirectory: true)
private let target = folder.appendingPathComponent("Orbit.app")
private let source = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("dist/Orbit.app")
private let identifier = "local.kiyi.desktop"
private let binary = "Contents/MacOS/Orbit"

private struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) {description = message}
}

private func command(_ path: String, _ args: String...) throws {
    let p = Process()
    p.executableURL = URL(fileURLWithPath:path)
    p.arguments = args
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else {throw Failure(path+" başarısız.")}
}

private func validate(_ app: URL) throws -> Int {
    let infoURL = app.appendingPathComponent("Contents/Info.plist")
    let executable = app.appendingPathComponent(binary)
    guard app.resolvingSymlinksInPath().path == app.path,
          infoURL.resolvingSymlinksInPath().path == infoURL.path,
          executable.resolvingSymlinksInPath().path == executable.path,
          (try fm.attributesOfItem(atPath:app.path)[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
          let info = NSDictionary(contentsOf:infoURL),
          info["CFBundleIdentifier"] as? String == identifier,
          info["CFBundleExecutable"] as? String == "Orbit",
          let build = Int(info["CFBundleVersion"] as? String ?? ""),
          fm.isExecutableFile(atPath:executable.path) else {throw Failure("Beklenen yerel Orbit kopyası bulunamadı.")}
    try command("/usr/bin/codesign", "--verify", "--deep", "--strict", app.path)
    return build
}

private func running() throws -> NSRunningApplication? {
    let list = NSRunningApplication.runningApplications(withBundleIdentifier:identifier).filter { !$0.isTerminated }
    guard let instance = list.first else {return nil}
    guard list.count == 1, instance.bundleURL?.path == target.path,
          instance.executableURL?.path == target.appendingPathComponent(binary).path else {
        throw Failure("Başka bir Orbit kopyası çalışıyor. İşlem durduruldu.")
    }
    return instance
}

private func swap(_ other: URL) throws {
    guard renamex_np(target.path, other.path, UInt32(RENAME_SWAP)) == 0 else {
        throw Failure("Atomik değişim yapılamadı. " + String(cString:strerror(errno)))
    }
}

private func launch() throws {
    try command("/usr/bin/open",target.path)
    let deadline = Date().addingTimeInterval(15)
    while Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        if let current = try running(), current.isFinishedLaunching {
            RunLoop.main.run(until: Date().addingTimeInterval(2))
            if !current.isTerminated {return}
        }
    }
    throw Failure("Orbit’in açıldığı doğrulanamadı.")
}

private func update() throws {
    let old = try validate(target)
    let new = try validate(source)
    guard new >= old else {throw Failure("Daha eski bir pakete dönülmedi.")}
    let active = try running()
    print("Orbit · kurulu derleme \(old) → yerel derleme \(new)")
    if fm.contentsEqual(atPath:source.path, andPath:target.path) {
        print("Orbit zaten güncel.")
        return
    }
    if CommandLine.arguments.dropFirst().first == "--check" {return}
    let area = folder.appendingPathComponent(".OrbitUpdate." + UUID().uuidString, isDirectory:true)
    try fm.createDirectory(at:area, withIntermediateDirectories:false, attributes:[.posixPermissions:0o700])
    let other = area.appendingPathComponent("Orbit.app")
    var keepBackup = false
    defer {
        if keepBackup {print("Önceki imzalı paket korundu. \(other.path)")}
        else {do {try fm.removeItem(at:area)} catch {print("Geçici dizin kaldı. \(area.path)")}}
    }
    try command("/usr/bin/ditto","--norsrc","--noextattr",source.path,other.path)
    guard try validate(other) == new else {throw Failure("Kopya doğrulanamadı.")}
    try command("/usr/bin/diff","-rq",source.path,other.path)
    if let active {
        guard active.terminate() else {throw Failure("Orbit çıkışı reddetti.")}
        let deadline = Date().addingTimeInterval(15)
        while !active.isTerminated && Date() < deadline {RunLoop.main.run(until:Date().addingTimeInterval(0.1))}
        guard active.isTerminated else {throw Failure("Orbit kapanmadı. Zorla kapatma yapılmadı.")}
    }
    do {
        guard try running() == nil, try validate(target) == old else {throw Failure("Kurulu uygulama değişti.")}
        try swap(other)
        keepBackup = true
        guard try validate(target) == new else {throw Failure("Son kontrol başarısız.")}
        try command("/usr/bin/diff","-rq",source.path,target.path)
        if active != nil {try launch()}
        keepBackup = false
        print(active == nil ? "Orbit güncellendi." : "Orbit güncellendi ve yeniden açıldı.")
    } catch {
        if try running() == nil {
            if keepBackup {try swap(other); keepBackup = false}
            if active != nil {try launch()}
        }
        throw error
    }
}

do {try update()} catch {
    FileHandle.standardError.write(Data("Orbit · \(error)\n".utf8))
    exit(1)
}
