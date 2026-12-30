import Foundation
import CryptoKit

/// Local-only utility. Private key bytes arrive via stdin and are never serialized.
@main enum PrepareOrbit {
    static func main() {
        do { try run() }
        catch {
            FileHandle.standardError.write(Data("Orbit release validation failed. No assets published.\n".utf8))
            exit(1)
        }
    }

    private static func run() throws {
        let args = CommandLine.arguments
        guard args.count == 3 else { throw OrbitRelease.Problem.invalid }
        let app = URL(fileURLWithPath:args[1], isDirectory:true)
        let folder = URL(fileURLWithPath:args[2], isDirectory:true)
        let file = folder.appendingPathComponent(OrbitRelease.filename)
        let info = try PropertyListSerialization.propertyList(
            from:Data(contentsOf:app.appendingPathComponent("Contents/Info.plist")), format:nil)
        guard let dict = info as? [String:Any], OrbitRelease.configured(dict),
              let pin = dict[OrbitRelease.keyName] as? String,
              let build = Int(dict["CFBundleVersion"] as? String ?? ""), build > 1,
              let version = dict["CFBundleShortVersionString"] as? String,
              let secret = try FileHandle.standardInput.read(upToCount:33), secret.count == 32,
              try FileHandle.standardInput.read(upToCount:1) == nil else { throw OrbitRelease.Problem.invalid }
        let signingKey = try Curve25519.Signing.PrivateKey(rawRepresentation:secret)
        guard signingKey.publicKey.rawRepresentation.base64EncodedString() == pin else {
            throw OrbitRelease.Problem.invalid
        }
        let bytes = try Data(contentsOf:file, options:.mappedIfSafe)
        let release = OrbitRelease(schema:1, product:OrbitRelease.identifier, build:build, version:version,
                                   archive:OrbitRelease.filename, byteCount:bytes.count, sha256:OrbitRelease.digest(bytes))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payload = try encoder.encode(release)
        let data = try encoder.encode(OrbitRelease.Envelope(payload:payload, signature:signingKey.signature(for:payload)))
        try OrbitRelease.checked(data, pin:pin, installed:build-1).verify(bytes)
        try data.write(to:folder.appendingPathComponent(OrbitRelease.manifest), options:.withoutOverwriting)
        print(release.tag)
    }
}
