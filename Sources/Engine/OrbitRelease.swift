import Foundation
import CryptoKit

/// Common contract compiled into the app, the offline publisher and the installer.
/// Neither the signing key nor a download URL is accepted from the network.
public struct OrbitRelease: Codable, Equatable, Sendable {
    public enum Problem: Error { case disabled, invalid, outdated, unavailable, missing }
    public static let identifier = "local.kiyi.desktop"
    public static let keyName = "OrbitUpdatePublicKey"
    public static let manifest = "Orbit-macOS.json"
    public static let filename = "Orbit-macOS.zip"
    public static let manifestLimit = 16 * 1024
    public static let archiveLimit = 192 * 1024 * 1024
    public let schema: Int
    public let product: String
    public let build: Int
    public let version: String
    public let archive: String
    public let byteCount: Int
    public let sha256: String

    public struct Envelope: Codable {
        public let payload: Data
        public let signature: Data
    }

    public static func key(_ value: String?) throws -> Curve25519.Signing.PublicKey {
        guard let value, let raw = Data(base64Encoded: value), raw.count == 32,
              raw.base64EncodedString() == value, Set(raw).count > 1 else { throw Problem.disabled }
        return try Curve25519.Signing.PublicKey(rawRepresentation:raw)
    }

    public static func configured(_ info: [String:Any]) -> Bool {
        info["CFBundleIdentifier"] as? String == identifier &&
        info["CFBundleExecutable"] as? String == "Orbit" &&
        info["OrbitDeveloperHandoff"] == nil && info["OrbitDeveloperCommit"] == nil &&
        (try? key(info[keyName] as? String)) != nil
    }

    public static func developerManaged(in support: URL) -> Bool {
        let base = support.appendingPathComponent("Orbit Developer Update")
        return ["worktree.json", "state.json", "installation-transaction.json", "Orbit Developer Update.app"]
            .contains { FileManager.default.fileExists(atPath:base.appendingPathComponent($0).path) }
    }

    public static func checked(_ bytes: Data, pin: String, installed: Int) throws -> OrbitRelease {
        guard installed > 0, bytes.count <= manifestLimit else { throw Problem.invalid }
        let verifier = try key(pin)
        let decoder = JSONDecoder()
        let envelope = try decoder.decode(Envelope.self, from:bytes)
        guard envelope.signature.count == 64,
              verifier.isValidSignature(envelope.signature, for:envelope.payload) else { throw Problem.invalid }
        let release = try decoder.decode(Self.self, from:envelope.payload)
        guard release.schema == 1, release.product == identifier,
              (1...Int(Int32.max)).contains(release.build),
              release.version.wholeMatch(of: #/[0-9]{1,9}(\.[0-9]{1,9}){0,2}/#) != nil,
              release.archive == filename, (1...archiveLimit).contains(release.byteCount),
              release.sha256.wholeMatch(of: #/[0-9a-f]{64}/#) != nil else { throw Problem.invalid }
        guard release.build > installed else { throw Problem.outdated }
        return release
    }

    public static func digest(_ data: Data) -> String {
        SHA256.hash(data:data).map { String(format:"%02x", $0) }.joined()
    }

    public func verify(_ data: Data) throws {
        guard data.count == byteCount, Self.digest(data) == sha256 else { throw Problem.invalid }
    }

    public var tag: String { "orbit-mac-\(build)" }

    public enum Asset: Sendable {
        case latest
        case package(OrbitRelease)

        private static let releases = "/bedirhancceylan/Orbit/releases/"
        private var path: String {
            switch self {
            case .latest: return Self.releases + "latest/download/" + manifest
            case .package(let release): return Self.releases + "download/" + release.tag + "/" + filename
            }
        }
        public var url: URL { URL(string:"https://github.com" + path)! }
        public var limit: Int {
            switch self {
            case .latest: return manifestLimit
            case .package(let release): return release.byteCount
            }
        }
        public func accepts(_ url: URL) -> Bool {
            guard let parts = URLComponents(url:url, resolvingAgainstBaseURL:false), parts.scheme == "https",
                  parts.user == nil, parts.password == nil, parts.port == nil, parts.fragment == nil else { return false }
            let target = parts.percentEncodedPath
            switch parts.percentEncodedHost {
            case "github.com":
                guard parts.query == nil else { return false }
                if target == path { return true }
                guard case .latest = self else { return false }
                let prefix = Self.releases + "download/orbit-mac-", suffix = "/" + manifest
                guard target.hasPrefix(prefix), target.hasSuffix(suffix) else { return false }
                let build = target.dropFirst(prefix.count).dropLast(suffix.count)
                return (1...10).contains(build.count) && build.allSatisfy { $0.isASCII && $0.isNumber }
            case "release-assets.githubusercontent.com":
                return target.wholeMatch(of: #/\/github-production-release-asset\/[0-9]+\/[A-Za-z0-9-]+/#) != nil
            default: return false
            }
        }
    }
}
