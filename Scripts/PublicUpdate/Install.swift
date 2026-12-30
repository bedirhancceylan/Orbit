import Foundation
import Darwin

/// The installer gets no URL, key, build, destination or executable as an
/// argument. It anchors trust to the already installed, verified host.
enum PublicInstall {
    static let root = URL(fileURLWithPath:FileManager.default.currentDirectoryPath, isDirectory:true)
    static let helpers = "Contents/Helpers/"
    private static let files = FileManager.default

    static var folder: URL {
        let local = URL.homeDirectory.appendingPathComponent("Applications", isDirectory:true)
        let executable = CommandLine.arguments[0]
        if executable == local.appendingPathComponent("Orbit.app/Contents/Helpers/OrbitRelease").path { return local }
        return URL(fileURLWithPath:"/Applications", isDirectory:true)
    }

    static func requireContext(_ installed: URL) throws {
        #if !ORBIT_UPDATE_TESTS
        let name = root.lastPathComponent
        let prefix = "local.kiyi.desktop.Release."
        guard name.hasPrefix(prefix), UUID(uuidString:String(name.dropFirst(prefix.count))) != nil,
              root.deletingLastPathComponent().resolvingSymlinksInPath().path == URL.cachesDirectory.resolvingSymlinksInPath().path,
              CommandLine.arguments[0] == installed.appendingPathComponent(helpers + "OrbitRelease").path,
              !OrbitRelease.developerManaged(in:.applicationSupportDirectory) else { throw OrbitRelease.Problem.disabled }
        #endif
        let attributes = try files.attributesOfItem(atPath:root.path)
        guard attributes[.type] as? FileAttributeType == .typeDirectory,
              (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
              (attributes[.posixPermissions] as? NSNumber)?.intValue == 0o700 else { throw OrbitRelease.Problem.invalid }
    }

    private static func read(_ url: URL, limit: Int) throws -> Data {
        let fd = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw OrbitRelease.Problem.invalid }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd,&info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
              info.st_nlink == 1, info.st_size > 0, info.st_size <= limit,
              let data = try FileHandle(fileDescriptor:fd, closeOnDealloc:false).read(upToCount:Int(info.st_size)),
              data.count == info.st_size else { throw OrbitRelease.Problem.invalid }
        return data
    }

    private static func settings(_ app: URL) throws -> [String:Any] {
        let file = app.appendingPathComponent("Contents/Info.plist")
        guard let info = try PropertyListSerialization.propertyList(from:Data(contentsOf:file), format:nil) as? [String:Any],
              OrbitRelease.configured(info) else { throw OrbitRelease.Problem.disabled }
        return info
    }

    static func unpack(installed: URL, build: Int) throws {
        let old = try settings(installed)
        guard let pin = old[OrbitRelease.keyName] as? String else { throw OrbitRelease.Problem.disabled }
        let manifest = try read(root.appendingPathComponent(OrbitRelease.manifest), limit:OrbitRelease.manifestLimit)
        let next = try OrbitRelease.checked(manifest, pin:pin, installed:build)
        let archive = try read(root.appendingPathComponent(OrbitRelease.filename), limit:next.byteCount)
        try next.verify(archive)
        // Extract only the exact bytes verified in memory, never reopen the download.
        let area = root.appendingPathComponent("dist", isDirectory:true)
        let file = root.appendingPathComponent("verified.zip")
        try archive.write(to:file, options:.withoutOverwriting)
        try files.createDirectory(at:area, withIntermediateDirectories:false, attributes:[.posixPermissions:0o700])
        let process = Process()
        process.executableURL = URL(fileURLWithPath:"/usr/bin/ditto")
        process.arguments = ["-x","-k","--norsrc","--noextattr",file.path,area.path]
        try process.run()
        process.waitUntilExit()
        var failed = false
        guard process.terminationReason == .exit, process.terminationStatus == 0,
              try files.contentsOfDirectory(atPath:area.path) == ["Orbit.app"],
              let walker = files.enumerator(at:area, includingPropertiesForKeys:nil,
                                            errorHandler:{ _,_ in failed = true; return false }) else { throw OrbitRelease.Problem.invalid }
        for case let item as URL in walker {
            let attrs = try files.attributesOfItem(atPath:item.path)
            let type = attrs[.type] as? FileAttributeType
            guard type == .typeDirectory || (type == .typeRegular && (attrs[.referenceCount] as? NSNumber)?.intValue == 1)
            else { throw OrbitRelease.Problem.invalid }
        }
        guard !failed else { throw OrbitRelease.Problem.invalid }
        let candidate = area.appendingPathComponent("Orbit.app")
        let info = try settings(candidate)
        guard info[OrbitRelease.keyName] as? String == pin,
              info["CFBundleVersion"] as? String == String(next.build),
              info["CFBundleShortVersionString"] as? String == next.version,
              files.isExecutableFile(atPath:candidate.appendingPathComponent(helpers+"OrbitRelease").path),
              files.isExecutableFile(atPath:candidate.appendingPathComponent(helpers+"OrbitBusy").path)
        else { throw OrbitRelease.Problem.invalid }
    }
}
