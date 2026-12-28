import AppKit
import Foundation

/// Exercise a private, re-signed copy only. Never quit by name, by bundle
/// identifier alone, or by discovery of an existing user's window.
private enum Check:Error {
    case isolation, badFixture, unexpectedArchive, unexpectedExit, launchTimeout, quitTimeout
    case prematureLayout, accountCreated, backupChanged, identityMismatch
}

private let files=FileManager.default
private let project=URL(fileURLWithPath:files.currentDirectoryPath).resolvingSymlinksInPath()
private let profileFolder="Library/Application Support/KiyiDesktop"
private let sandbox="/usr/bin/sandbox-exec"

private func rows(_ bytes:Data,version:Int) throws -> [String] {
    guard let doc=try JSONSerialization.jsonObject(with:bytes) as? [String:Any],
          doc["version"] as? Int==version,
          let items=doc["items"] as? [[String:Any]],items.count==24,
          let preferences=doc["preferences"] as? [String:Any],preferences["hidden"] as? Bool==true,
          doc["quarantine"]==nil else {throw Check.unexpectedArchive}
    let ids=items.compactMap{$0["id"] as? String}
    guard Set(ids).count==24,ids.allSatisfy({UUID(uuidString:$0) != nil}) else{throw Check.badFixture}
    if version==1 {
        guard items.allSatisfy({($0["options"] as? [String:Any])?.isEmpty==true}),
              doc["board"]==nil,doc["focus"]==nil else{throw Check.badFixture}
    }
    return ids
}

private func exercise() throws {
    guard CommandLine.arguments.count==2 else {throw Check.isolation}
    let bundleID=CommandLine.arguments[1], prefix="local.orbit.lifecycle.qa"
    let env=ProcessInfo.processInfo.environment
    guard bundleID.hasPrefix(prefix),UUID(uuidString:String(bundleID.dropFirst(prefix.count))) != nil,
          let home=env["CFFIXED_USER_HOME"],env["HOME"]==home else{throw Check.isolation}
    let area=URL(fileURLWithPath:home).deletingLastPathComponent().resolvingSymlinksInPath()
    let app=area.appendingPathComponent("dist/Orbit.app")
    let executable=app.appendingPathComponent("Contents/MacOS/Orbit")
    guard area.deletingLastPathComponent().path==project.appendingPathComponent(".build").path,
          area.lastPathComponent.hasPrefix("Lifecycle."),area.appendingPathComponent("home").path==home,
          URL.applicationSupportDirectory.path.hasPrefix(home+"/"),
          let bundle=Bundle(url:app),bundle.bundleIdentifier==bundleID,
          bundle.object(forInfoDictionaryKey:"OrbitServiceURL")==nil,
          executable.resolvingSymlinksInPath().path==executable.path,
          bundle.executableURL?.path==executable.path,
          NSRunningApplication.runningApplications(withBundleIdentifier:bundleID).isEmpty else{throw Check.isolation}

    let fresh=area.appendingPathComponent("fresh")
    let legacy=area.appendingPathComponent("legacy")
    for location in [fresh,legacy] {
        guard !files.fileExists(atPath:location.path) else{throw Check.isolation}
        try files.createDirectory(at:location.appendingPathComponent("tmp"),withIntermediateDirectories:true)
        try files.createDirectory(at:location.appendingPathComponent(profileFolder),withIntermediateDirectories:true)
    }
    let freshFolder=fresh.appendingPathComponent(profileFolder)
    let legacyFolder=legacy.appendingPathComponent(profileFolder)
    let layout=legacyFolder.appendingPathComponent("layout.json")
    let original=layout.appendingPathExtension("pre-orbit")
    let fixture=try Data(contentsOf:project.appendingPathComponent("Scripts/Fixtures/LegacyLayout.json"))
    let ids=try rows(fixture,version:1)

    func verifyUntouched() throws {
        let freshFiles=try files.contentsOfDirectory(atPath:freshFolder.path)
        guard !freshFiles.contains(where:{$0.hasPrefix("layout.json")}) else{throw Check.prematureLayout}
        guard ![freshFolder,legacyFolder].contains(where:{files.fileExists(atPath:$0.appendingPathComponent("account.json").path)})
        else{throw Check.accountCreated}
    }

    func launchAndQuit(_ location:URL) throws {
        let child=Process()
        child.executableURL=URL(fileURLWithPath:sandbox)
        child.arguments=["-p","(version 1)(allow default)(deny network-outbound (remote ip \"*:*\"))",
                         executable.path,"-ApplePersistenceIgnoreState","YES"]
        child.environment=["HOME":location.path,"CFFIXED_USER_HOME":location.path,
                           "TMPDIR":location.appendingPathComponent("tmp").path+"/",
                           "PATH":"/usr/bin:/bin:/usr/sbin:/sbin"]
        child.currentDirectoryURL=area
        child.standardInput=FileHandle.nullDevice
        child.standardOutput=FileHandle.nullDevice
        child.standardError=FileHandle.nullDevice
        try child.run()
        // On a failed assertion clean up only the child spawned by this test.
        defer {if child.isRunning {child.terminate()}}
        let start=ProcessInfo.processInfo.systemUptime
        var ready:NSRunningApplication?
        repeat {
            RunLoop.main.run(until:.now+0.08)
            guard child.isRunning else {throw Check.unexpectedExit}
            try verifyUntouched()
            guard let instance=NSRunningApplication(processIdentifier:child.processIdentifier),
                  instance.bundleIdentifier==bundleID,
                  instance.executableURL?.resolvingSymlinksInPath().path==executable.path,
                  instance.isFinishedLaunching,instance.activationPolicy == .regular else{continue}
            guard ProcessInfo.processInfo.systemUptime-start>1.5 else{continue}
            if location==legacy && !files.fileExists(atPath:original.path) {continue}
            ready=instance
            break
        } while ProcessInfo.processInfo.systemUptime-start<14
        guard let instance=ready else{throw Check.launchTimeout}
        guard child.isRunning,instance.processIdentifier==child.processIdentifier,
              instance.bundleIdentifier==bundleID,instance.executableURL?.resolvingSymlinksInPath().path==executable.path,
              instance.terminate() else{throw Check.isolation}
        let deadline=ProcessInfo.processInfo.systemUptime+10
        while child.isRunning && ProcessInfo.processInfo.systemUptime<deadline {RunLoop.main.run(until:.now+0.08)}
        guard !child.isRunning else{throw Check.quitTimeout}
        guard child.terminationReason == .exit,child.terminationStatus==0 else{throw Check.unexpectedExit}
        try verifyUntouched()
    }

    print("Orbit "+(bundle.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "")+" · ayrı test kimliği ve geçici kullanıcı dizinleri · dış ağ kapalı")
    try launchAndQuit(fresh)
    print("✓ İlk açılış ve normal çıkış · giriş yapılmadan hesap veya düzen yazılmadı")
    try fixture.write(to:layout,options:.withoutOverwriting)
    for pass in 1...2 {
        try launchAndQuit(legacy)
        guard try rows(Data(contentsOf:layout),version:2)==ids else{throw Check.identityMismatch}
        guard try Data(contentsOf:original)==fixture else{throw Check.backupChanged}
        print("✓ Orbit.app · \(pass). başlatma ve normal çıkış, sürüm 2 düzeni, 24/24 kimlik, birebir v1 yedeği")
    }
}

do {try exercise()} catch {
    FileHandle.standardError.write(Data("Lifecycle · \(error)\n".utf8))
    exit(1)
}
