import Foundation

struct OrbitPeerRecord: Codable, Identifiable, Equatable {
    let id: UUID
    let alias: String
    let key: Data
    let issuer: Bool
    var sharing = false
    var received: UInt64 = 0
    var incoming: OrbitPeerWire.Channel { .init(key, issuer ? .ba : .ab) }
    var outgoing: OrbitPeerWire.Channel { .init(key, issuer ? .ab : .ba) }

    static func localName(_ raw: String) -> String? {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...28).contains(clean.count), clean.utf8.count <= 128,
              clean.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) })
        else { return nil }
        return clean
    }
}

struct OrbitPeerStorage: Codable {
    var people: [OrbitPeerRecord] = []
    var attempts: [Date] = []
    var sent: UInt64 = 0
    var retryAfter = Date.distantPast

    var valid: Bool {
        people.count <= 3 && Set(people.map(\.key)).count == people.count &&
        Set(people.map(\.id)).count == people.count && people.allSatisfy {
            $0.key.count == 32 && OrbitPeerRecord.localName($0.alias) == $0.alias
        } && attempts.count <= 220
    }

    /// Times taken while the clock stood far ahead would hold every message back
    /// until that day. Nothing valid is more than 30 seconds ahead, so start
    /// again from the clock. Used messages still count for one more day.
    mutating func settle(at now: Date) {
        let current = UInt64(max(0, now.timeIntervalSince1970 * 1_000))
        if sent > current + 30_000 { sent = current }
        for i in people.indices where people[i].received > current + 30_000 { people[i].received = current }
        if let newest = attempts.max(), newest > now + 30 {
            // A service limit was set right after an attempt. Keep its length.
            if retryAfter > now { retryAfter -= newest.timeIntervalSince(now) }
            attempts = attempts.map { min($0, now) }
        }
        retryAfter = min(retryAfter, now + 86_400)
    }

    mutating func reserve(at now: Date, priority: Bool) -> Bool {
        attempts.removeAll { now.timeIntervalSince($0) >= 86_400 }
        guard now >= retryAfter, attempts.count < (priority ? 220 : 212) else { return false }
        attempts.append(now)
        return true
    }
}

/// Orbit is also distributed with changing ad-hoc signatures. Keep this
/// installation's pair keys in a private, backup-excluded directory, separate
/// from layout, exports, settings, Keychain and private-server credentials.
/// This protects against other OS users, not other software run by this user.
struct OrbitPeerVault {
    let folder: URL
    static var local: Self {
        Self(folder: URL.applicationSupportDirectory.appending(path: "Orbit-Peers", directoryHint: .isDirectory))
    }
    private var file: URL { folder.appendingPathComponent("pairs-v1.json") }

    // Beside the folder, so a folder that refuses changes cannot refuse this too.
    private var aside: URL {
        folder.deletingLastPathComponent().appendingPathComponent(folder.lastPathComponent + ".off")
    }

    private func verify(_ url: URL, isDirectory: Bool) throws {
        let values = try FileManager.default.attributesOfItem(atPath: url.path)
        guard values[.type] as? FileAttributeType == (isDirectory ? .typeDirectory : .typeRegular),
              values[.ownerAccountID] as? UInt32 == getuid(),
              let mode = values[.posixPermissions] as? Int, isDirectory ? mode & 0o777 == 0o700 : [0o600, 0o400].contains(mode & 0o777),
              isDirectory || ((values[.referenceCount] as? Int) ?? 0) == 1,
              (values[.size] as? Int ?? 0) <= 32_768 else { throw OrbitPeerWire.Failure.unavailable }
    }

    /// Marks a withdrawal the pair file could not take. A read-only file needs
    /// neither free space nor a writable folder, and older builds refuse to
    /// open it, so they share nothing. Only if that fails, an empty file beside
    /// the folder says the same. Neither holds a name, key or identifier.
    func withhold() -> Bool {
        if (try? verify(file, isDirectory: false)) != nil { _ = chmod(file.path, 0o400) }
        return withheld || FileManager.default.createFile(atPath: aside.path, contents: nil,
                                                          attributes: [.posixPermissions: 0o600])
    }

    var withheld: Bool {
        let fm = FileManager.default
        let mode = (try? fm.attributesOfItem(atPath: file.path))?[.posixPermissions] as? Int
        return mode.map { $0 & 0o777 == 0o400 } == true || fm.fileExists(atPath: aside.path)
    }

    /// With a mark in place nobody is permitted. It does not say who was
    /// withdrawn, and a missing permission can be given again.
    func load() throws -> OrbitPeerStorage {
        let fm = FileManager.default
        guard fm.fileExists(atPath: folder.path) else { return .init() }
        try verify(folder, isDirectory: true)
        guard fm.fileExists(atPath: file.path) else { return .init() }
        try verify(file, isDirectory: false)
        var saved = try JSONDecoder().decode(OrbitPeerStorage.self, from: Data(contentsOf: file))
        guard saved.valid else { throw OrbitPeerWire.Failure.invalid }
        if withheld { for i in saved.people.indices { saved.people[i].sharing = false } }
        return saved
    }

    func save(_ record: OrbitPeerStorage) throws {
        guard record.valid else { throw OrbitPeerWire.Failure.invalid }
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try verify(folder, isDirectory: true)
        var values = URLResourceValues(), directory = folder
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        if fm.fileExists(atPath: file.path) { try verify(file, isDirectory: false) }
        let temp = folder.appendingPathComponent(UUID().uuidString)
        guard fm.createFile(atPath: temp.path, contents: try JSONEncoder().encode(record),
                            attributes: [.posixPermissions: 0o600]) else { throw OrbitPeerWire.Failure.unavailable }
        defer { try? fm.removeItem(at: temp) }
        try verify(temp, isDirectory: false)
        guard rename(temp.path, file.path) == 0 else { throw OrbitPeerWire.Failure.unavailable }
        // The new file replaced the first mark. Only now may the second go.
        if fm.fileExists(atPath: aside.path) { try? fm.removeItem(at: aside) }
    }
}
