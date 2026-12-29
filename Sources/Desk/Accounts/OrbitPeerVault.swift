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

    private func verify(_ url: URL, isDirectory: Bool) throws {
        let values = try FileManager.default.attributesOfItem(atPath: url.path)
        guard values[.type] as? FileAttributeType == (isDirectory ? .typeDirectory : .typeRegular),
              values[.ownerAccountID] as? UInt32 == getuid(),
              let mode = values[.posixPermissions] as? Int, mode & 0o777 == (isDirectory ? 0o700 : 0o600),
              isDirectory || ((values[.referenceCount] as? Int) ?? 0) == 1,
              (values[.size] as? Int ?? 0) <= 32_768 else { throw OrbitPeerWire.Failure.unavailable }
    }

    func load() throws -> OrbitPeerStorage {
        let fm = FileManager.default
        guard fm.fileExists(atPath: folder.path) else { return .init() }
        try verify(folder, isDirectory: true)
        guard fm.fileExists(atPath: file.path) else { return .init() }
        try verify(file, isDirectory: false)
        let saved = try JSONDecoder().decode(OrbitPeerStorage.self, from: Data(contentsOf: file))
        guard saved.valid else { throw OrbitPeerWire.Failure.invalid }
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
    }
}
