import CoreGraphics
import Foundation

/// A few covers in memory, never on disk. The next song of the same album and
/// a song that comes back show their cover at once.
@MainActor final class PlaybackCovers {
    static let shared = PlaybackCovers()
    static let limit = 16
    private var images: [String: CGImage] = [:]
    private var order: [String] = []

    /// Spotify names the picture itself. Music only names the album. A song
    /// without either is never mixed up with another one.
    nonisolated static func key(_ track: PersonalMusicTrack) -> String? {
        let id = track.identity
        if id.source == .spotify { return track.artworkURL?.absoluteString }
        if !id.album.isEmpty, !id.artist.isEmpty { return "album\n" + id.artist + "\n" + id.album }
        return id.id.isEmpty ? nil : "song\n" + id.id
    }
    subscript(_ track: PersonalMusicTrack) -> CGImage? {
        get {
            guard let key = Self.key(track), let image = images[key] else { return nil }
            order.removeAll { $0 == key }
            order.append(key)
            return image
        }
        set {
            guard let key = Self.key(track) else { return }
            order.removeAll { $0 == key }
            images[key] = newValue
            guard newValue != nil else { return }
            order.append(key)
            while order.count > Self.limit { images.removeValue(forKey: order.removeFirst()) }
        }
    }
    var count: Int { images.count }
    func removeAll() { images = [:]; order = [] }
}

/// Music has no local picture for many songs that stream. Apple's public
/// catalog has it. Only asked after the person has turned online covers on.
enum AppleCatalog {
    struct Hint: Equatable, Sendable { let title: String; let album: String; let store: Int }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var hint: Hint?

    /// The number of the album travels in Music's own announcement.
    static func remember(_ info: [AnyHashable: Any]?) {
        let next = hint(info)
        lock.withLock { hint = next }
    }
    static func hint(_ info: [AnyHashable: Any]?) -> Hint? {
        guard let text = info?["Store URL"] as? String, text.utf8.count < 512, let title = info?["Name"] as? String,
              let store = URLComponents(string: text)?.queryItems?.first(where: { $0.name == "p" })?.value.flatMap({ Int($0) }),
              (1...9_999_999_999).contains(store) else { return nil }
        return .init(title: PersonalMusicTrack.clean(title), album: PersonalMusicTrack.clean(info?["Album"] as? String), store: store)
    }

    static func request(_ track: PersonalMusicTrack, hint: Hint?, country: String?) -> URL? {
        guard track.identity.source == .apple, !track.identity.album.isEmpty else { return nil }
        let known = hint.flatMap { $0.title == track.title && $0.album == track.identity.album ? $0.store : nil }
        guard known != nil || !track.artist.isEmpty else { return nil }
        var parts = URLComponents(string: "https://itunes.apple.com/" + (known == nil ? "search" : "lookup"))!
        parts.queryItems = known.map { [.init(name: "id", value: String($0))] } ??
            [.init(name: "term", value: track.artist + " " + bare(track.identity.album)), .init(name: "media", value: "music"),
             .init(name: "entity", value: "album"), .init(name: "limit", value: "10")]
        if let country, country.count == 2, country.allSatisfy({ $0.isASCII && $0.isLetter }) {
            parts.queryItems?.append(.init(name: "country", value: country.uppercased()))
        }
        return parts.url
    }

    private struct Reply: Decodable {
        struct Album: Decodable { let collectionName: String?; let artistName: String?; let artworkUrl100: String? }
        let results: [Album]
    }
    /// The first album that really is this one. A search may return any album.
    static func picture(_ data: Data, for track: PersonalMusicTrack, exact: Bool) -> URL? {
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { return nil }
        let album = plain(bare(track.identity.album)), artist = plain(track.artist)
        for row in reply.results {
            guard let text = row.artworkUrl100, let url = large(text) else { continue }
            if exact { return url }
            let name = plain(bare(row.collectionName ?? "")), by = plain(row.artistName ?? "")
            guard !name.isEmpty, name == album, !by.isEmpty, by == artist || artist.contains(by) || by.contains(artist) else { continue }
            return url
        }
        return nil
    }
    static func large(_ text: String) -> URL? {
        guard text.utf8.count < 400, let parts = URLComponents(string: text), parts.scheme == "https", parts.query == nil, parts.user == nil,
              parts.port == nil, let host = parts.host, host.hasSuffix(".mzstatic.com"), parts.path.hasPrefix("/image/thumb/"),
              text.hasSuffix("/100x100bb.jpg") else { return nil }
        return URL(string: text.replacingOccurrences(of: "/100x100bb.jpg", with: "/600x600bb.jpg"))
    }
    /// "Album (Deluxe Edition)" and "Song - Single" name the same record.
    static func bare(_ album: String) -> String {
        var text = album
        for mark in [" (", " [", " - Single", " - EP"] {
            if let range = text.range(of: mark), range.lowerBound > text.startIndex { text = String(text[..<range.lowerBound]) }
        }
        return text
    }
    private static func plain(_ text: String) -> String {
        String(text.replacingOccurrences(of: "ı", with: "i").folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }

    static func load(_ track: PersonalMusicTrack) async -> CGImage? {
        let hint = lock.withLock { Self.hint }
        guard let url = request(track, hint: hint, country: Locale.current.region?.identifier),
              let data = try? await OrbitNetwork.shared.data(url, as: .catalog), !Task.isCancelled,
              let picture = picture(data, for: track, exact: url.path == "/lookup"),
              let bytes = try? await OrbitNetwork.shared.data(picture, as: .coverImage), !Task.isCancelled else { return nil }
        return PlaybackArtwork.thumbnail(bytes)
    }
}
