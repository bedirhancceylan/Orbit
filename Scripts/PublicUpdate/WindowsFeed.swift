import Foundation
import CryptoKit

/// Run on the signing host after jpackage has smoke-tested the Windows zip.
/// Share the trust anchor and build number across the two platform feeds.
@main enum WindowsFeed {
    static func main() {
        do { try prepare() } catch {
            FileHandle.standardError.write(Data("Could not sign Windows update.\n".utf8))
            exit(1)
        }
    }

    private static func prepare() throws {
        guard CommandLine.arguments.count == 3 else { throw OrbitRelease.Problem.invalid }
        let app = URL(fileURLWithPath:CommandLine.arguments[1])
        let directory = URL(fileURLWithPath:CommandLine.arguments[2])
        let archive = "Orbit-Windows.zip"
        let zip = directory.appendingPathComponent(archive)
        let properties = try zip.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        let settings = try PropertyListSerialization.propertyList(from:
            Data(contentsOf:app.appendingPathComponent("Contents/Info.plist")),format:nil)
        guard properties.isRegularFile==true,properties.isSymbolicLink==false,
              let size=properties.fileSize, (1...OrbitRelease.archiveLimit).contains(size),
              let info=settings as? [String:Any],OrbitRelease.configured(info),
              let pin=info[OrbitRelease.keyName] as? String,
              let number=Int(info["CFBundleVersion"] as? String ?? ""),number>1,
              let version=info["CFBundleShortVersionString"] as? String,
              version.wholeMatch(of:#/[0-9]{1,9}(\.[0-9]{1,9}){0,2}/#) != nil,
              let bytes=try FileHandle.standardInput.read(upToCount:33),bytes.count==32,
              try FileHandle.standardInput.read(upToCount:1)==nil else {throw OrbitRelease.Problem.invalid}
        let signing=try Curve25519.Signing.PrivateKey(rawRepresentation:bytes)
        guard signing.publicKey.rawRepresentation.base64EncodedString()==pin else {throw OrbitRelease.Problem.invalid}
        let data=try Data(contentsOf:zip,options:.mappedIfSafe)
        guard data.count==size,data.starts(with:[0x50,0x4b,3,4]) else {throw OrbitRelease.Problem.invalid}
        let release=OrbitRelease(schema:1,product:"local.kiyi.desktop.windows",build:number,version:version,
                                 archive:archive,byteCount:size,sha256:OrbitRelease.digest(data))
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys,.withoutEscapingSlashes]
        let payload=try encoder.encode(release)
        let signature=try signing.signature(for:payload)
        guard try OrbitRelease.key(pin).isValidSignature(signature,for:payload) else {throw OrbitRelease.Problem.invalid}
        let envelope=try encoder.encode(OrbitRelease.Envelope(payload:payload,signature:signature))
        try envelope.write(to:directory.appendingPathComponent("Orbit-Windows.json"),options:.withoutOverwriting)
    }
}
