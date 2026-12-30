import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Keychain ties an item to the exact build that wrote it, so a new build can
/// not read the saved session of the old one. The old build gives the session
/// to its updater, and the updater offers it to the build that opens next. It
/// only passes through pipes, never through a file, an argument, the
/// environment or a log. The new build saves it in Keychain as its own item.
public enum SessionRelay {
    public static let argument = "--session"
    public static let key = "Orbit.Release.Session"
    static let name = "session", limit = 2048

    /// Keeps the session within reach for as long as it lives.
    public final class Offer {
        private let file: Int32
        private let path: String
        public init?(_ session: Data, in folder: URL) {
            guard (1...SessionRelay.limit).contains(session.count) else { return nil }
            path = folder.appendingPathComponent(SessionRelay.name).path
            guard mkfifo(path, 0o600) == 0 else { return nil }
            // Open for both directions. Neither side then waits for the other.
            file = open(path, O_RDWR | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
            guard file >= 0, session.withUnsafeBytes({ write(file, $0.baseAddress, $0.count) }) == session.count else {
                if file >= 0 { close(file) }
                unlink(path)
                return nil
            }
        }
        deinit { close(file); unlink(path) }
    }

    /// Takes the offer once. Returns at once when there is none.
    public static func collect(from folder: URL) -> Data? {
        let file = open(folder.appendingPathComponent(name).path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard file >= 0 else { return nil }
        defer { close(file) }
        var info = stat()
        guard fstat(file, &info) == 0, info.st_mode & S_IFMT == S_IFIFO, info.st_uid == getuid(),
              info.st_mode & 0o077 == 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: limit)
        let count = read(file, &bytes, limit)
        return count > 0 ? Data(bytes.prefix(count)) : nil
    }

    /// The folder of an update has a random name inside the caches of this user.
    public static func trusted(_ path: String, caches: URL = .cachesDirectory) -> URL? {
        let folder = URL(fileURLWithPath: path, isDirectory: true), prefix = "local.kiyi.desktop.Release."
        guard folder.lastPathComponent.hasPrefix(prefix),
              UUID(uuidString: String(folder.lastPathComponent.dropFirst(prefix.count))) != nil,
              folder.deletingLastPathComponent().resolvingSymlinksInPath().path == caches.resolvingSymlinksInPath().path
        else { return nil }
        return folder
    }
}
