import CryptoKit
import Foundation

/// Binary v1. Only the pair capability and directional keys identify a channel.
/// No aliases, file names, counters, session times or account credentials.
enum OrbitPeerWire {
    enum Kind: UInt8 {
        case request = 1, approve, deny, remove, study, rest, clear
        var active: Bool { self == .study || self == .rest }
        var priority: Bool { self == .clear || self == .remove || self == .deny }
    }
    struct Envelope: Equatable, Sendable {
        let topic: String
        let message: String
    }
    struct Frame {
        let kind: Kind
        let milliseconds: UInt64
        let applicant: Data?
        var sent: Date { Date(timeIntervalSince1970: Double(milliseconds) / 1_000) }
    }
    enum Direction: String { case join, ab, ba }
    struct Channel {
        let topic: String
        private let key: SymmetricKey

        init(_ root: Data, _ direction: Direction) {
            let route = derive(root, direction.rawValue + "/topic")
            topic = "or1_" + encode(route.prefix(24))
            key = SymmetricKey(data: derive(root, direction.rawValue + "/key"))
        }

        func seal(_ kind: Kind, milliseconds: UInt64, applicant: Data? = nil) throws -> Envelope {
            guard (kind == .request) == (applicant != nil),
                  applicant == nil || applicant?.count == 32 else { throw Failure.invalid }
            let clear = Data([kind.rawValue]) + bytes(milliseconds) + (applicant ?? Data(count: 32))
            let box = try AES.GCM.seal(clear, using: key, authenticating: Data(topic.utf8))
            guard let combined = box.combined else { throw Failure.invalid }
            return Envelope(topic: topic, message: encode(combined))
        }

        func open(_ packet: Envelope, now: Date) -> Frame? {
            guard packet.topic == topic, let raw = decode(packet.message, count: 69),
                  let box = try? AES.GCM.SealedBox(combined: raw),
                  let clear = try? AES.GCM.open(box, using: key, authenticating: Data(topic.utf8)),
                  clear.count == 41, let kind = Kind(rawValue: clear[0]),
                  kind == .request || clear.suffix(32).allSatisfy({ $0 == 0 }) else { return nil }
            let frame = Frame(kind: kind, milliseconds: integer(clear.dropFirst().prefix(8)),
                              applicant: kind == .request ? Data(clear.suffix(32)) : nil)
            let age = now.timeIntervalSince(frame.sent)
            guard age >= -30, age < (kind.active ? 300 : 600) else { return nil }
            return frame
        }
    }

    enum Failure: Error { case invalid, unavailable }
    struct Invitation {
        let ticket: Data
        let expiry: Date
        let secret: Curve25519.KeyAgreement.PrivateKey
        let issuer: Bool
        let shared: Data?
        var text: String { "orbit1-" + encode(ticket) }
        var channel: Channel { Channel(ticket, .join) }
        var publicKey: Data { secret.publicKey.rawRepresentation }

        init(now: Date) {
            let privateKey = Curve25519.KeyAgreement.PrivateKey()
            let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
            let end = UInt32(now.timeIntervalSince1970) + 600
            ticket = bytes(end) + salt + privateKey.publicKey.rawRepresentation
            expiry = Date(timeIntervalSince1970: Double(end))
            secret = privateKey
            issuer = true
            shared = nil
        }

        init(text: String, now: Date) throws {
            guard text.hasPrefix("orbit1-"), let raw = decode(String(text.dropFirst(7)), count: 52)
                else { throw Failure.invalid }
            let end = Date(timeIntervalSince1970: Double(integer(raw.prefix(4)) as UInt32))
            guard end > now, end <= now + 630 else { throw Failure.invalid }
            let privateKey = Curve25519.KeyAgreement.PrivateKey()
            shared = try pair(privateKey, Data(raw.suffix(32)), ticket: raw)
            secret = privateKey
            ticket = raw
            expiry = end
            issuer = false
        }

        func accept(_ applicant: Data) throws -> Data {
            guard issuer, applicant != publicKey else { throw Failure.invalid }
            return try pair(secret, applicant, ticket: ticket)
        }
    }

    static func check(_ shared: Data) -> String {
        let number: UInt32 = integer(derive(shared, "check").prefix(4))
        return String(format: "%06u", number % 1_000_000)
    }

    private static func pair(_ secret: Curve25519.KeyAgreement.PrivateKey, _ other: Data,
                             ticket: Data) throws -> Data {
        let publicKey = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: other)
        let agreement = try secret.sharedSecretFromKeyAgreement(with: publicKey)
        guard agreement.withUnsafeBytes({ $0.contains { $0 != 0 } }) else { throw Failure.invalid }
        let key = agreement.hkdfDerivedSymmetricKey(using: SHA256.self, salt: ticket,
                    sharedInfo: Data("orbit1/pair".utf8), outputByteCount: 32)
        return key.withUnsafeBytes { Data($0) }
    }

    private static func derive(_ root: Data, _ label: String) -> Data {
        let key = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: root),
            salt: Data("orbit1".utf8), info: Data(label.utf8), outputByteCount: 32)
        return key.withUnsafeBytes { Data($0) }
    }

    private static func bytes<T: FixedWidthInteger>(_ n: T) -> Data {
        withUnsafeBytes(of: n.bigEndian) { Data($0) }
    }

    private static func integer<T: FixedWidthInteger>(_ data: Data) -> T {
        data.reduce(T.zero) { ($0 << 8) | T($1) }
    }

    private static func encode(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private static func decode(_ text: String, count: Int) -> Data? {
        guard text.utf8.count == (count * 8 + 5) / 6 else { return nil }
        let plain = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let padding = String(repeating: "=", count: (4 - plain.utf8.count % 4) % 4)
        guard let data = Data(base64Encoded: plain + padding), data.count == count,
              encode(data) == text else { return nil }
        return data
    }
}
