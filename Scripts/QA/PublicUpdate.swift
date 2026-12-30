import Foundation
import CryptoKit

@main enum CheckPublicUpdate {
    static func main() throws {
        // A newly generated, disposable key signs only these synthetic packages.
        let key = Curve25519.Signing.PrivateKey()
        let pin = key.publicKey.rawRepresentation.base64EncodedString()
        let bytes = Data("offline fixture".utf8)
        let release = OrbitRelease(schema:1, product:OrbitRelease.identifier, build:16, version:"4.4.1",
                                   archive:OrbitRelease.filename, byteCount:bytes.count, sha256:OrbitRelease.digest(bytes))
        let encoder = JSONEncoder()
        let payload = try encoder.encode(release)
        func envelope(_ data:Data, signedBy signer:Curve25519.Signing.PrivateKey) throws -> Data {
            try encoder.encode(OrbitRelease.Envelope(payload:data,signature:signer.signature(for:data)))
        }
        let manifest = try envelope(payload,signedBy:key)
        let next = try OrbitRelease.checked(manifest,pin:pin,installed:15)
        precondition(next == release)
        try next.verify(bytes)
        precondition((try? OrbitRelease.key("")) == nil)
        precondition((try? OrbitRelease.key(Data(repeating:0,count:32).base64EncodedString())) == nil)
        precondition((try? OrbitRelease.checked(manifest,pin:pin,installed:16)) == nil)
        precondition((try? OrbitRelease.checked(manifest,pin:pin,installed:17)) == nil)
        precondition((try? OrbitRelease.checked(envelope(payload,signedBy:.init()),pin:pin,installed:15)) == nil)
        precondition((try? OrbitRelease.checked(Data(repeating:0,count:16385),pin:pin,installed:15)) == nil)
        precondition((try? next.verify(bytes + Data([0]))) == nil)
        precondition((try? next.verify(Data(repeating:0,count:bytes.count))) == nil)
        for (name,wrong) in [("schema",2), ("product","another.app"), ("build",-1), ("version","test"),
                             ("archive","other.zip"), ("byteCount",OrbitRelease.archiveLimit + 1),
                             ("sha256","00")] as [(String,Any)] {
            var fields = try JSONSerialization.jsonObject(with:payload) as! [String:Any]
            fields[name] = wrong
            let wrongManifest = try envelope(JSONSerialization.data(withJSONObject:fields),signedBy:key)
            precondition((try? OrbitRelease.checked(wrongManifest,pin:pin,installed:15)) == nil)
        }
        let latest = OrbitRelease.Asset.latest
        let package = OrbitRelease.Asset.package(next)
        let base = "https://github.com/bedirhancceylan/Orbit/releases/download/orbit-mac-16/"
        precondition(latest.accepts(latest.url) && latest.accepts(URL(string:base + OrbitRelease.manifest)!))
        precondition(package.url.absoluteString == base + OrbitRelease.filename && package.accepts(package.url))
        precondition(!latest.accepts(package.url) && !package.accepts(latest.url))
        let cdn = URL(string:"https://release-assets.githubusercontent.com/github-production-release-asset/123/abc-abc?sp=r")!
        precondition(latest.accepts(cdn) && package.accepts(cdn))
        for path in ["http://github.com","https://example.org","https://github.com:8443",
                     "https://user@github.com","https://release-assets.githubusercontent.com"] {
            precondition(!latest.accepts(URL(string:path + latest.url.path)!))
        }
        let info: [String:Any] = ["CFBundleIdentifier":OrbitRelease.identifier, "CFBundleExecutable":"Orbit",
                                 OrbitRelease.keyName:pin]
        precondition(OrbitRelease.configured(info))
        for field in ["OrbitDeveloperCommit","OrbitDeveloperHandoff"] {
            var flags = info
            flags[field] = "1"
            precondition(!OrbitRelease.configured(flags))
        }
        let workspace = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let config = workspace.appendingPathComponent("Orbit Developer Update")
        try FileManager.default.createDirectory(at:config,withIntermediateDirectories:false)
        precondition(!OrbitRelease.developerManaged(in:workspace))
        try Data().write(to:config.appendingPathComponent("state.json"))
        precondition(OrbitRelease.developerManaged(in:workspace))
        try Data(pin.utf8).write(to:workspace.appendingPathComponent("pin"),options:.withoutOverwriting)
        try key.rawRepresentation.write(to:workspace.appendingPathComponent("test.key"),options:.withoutOverwriting)
        print("PASS manifest, signatures, payload constraints, sizes, digests, URL policy and developer separation")
    }
}
