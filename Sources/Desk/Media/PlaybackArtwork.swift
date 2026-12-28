import Foundation
import ImageIO
import UniformTypeIdentifiers

enum PlaybackArtwork {
    /// Spotify supplies a CDN URL rather than embedded cover bytes. Allow only
    /// the canonical image path. Never look up the track or send its title.
    static func spotifyURL(_ text: String) -> URL? {
        let prefix = "https://i.scdn.co/image/"
        guard text.hasPrefix(prefix), text.utf8.count <= 128 else { return nil }
        let key = text.dropFirst(prefix.count)
        guard (32...64).contains(key.utf8.count), key.utf8.allSatisfy({
            (48...57).contains($0) || (97...102).contains($0) || (65...70).contains($0)
        }) else { return nil }
        return URL(string: text)
    }

    static func thumbnail(_ data: Data) -> CGImage? {
        guard !data.isEmpty, data.count <= 12 * 1024 * 1024,
              let image = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache:false] as CFDictionary),
              CGImageSourceGetStatus(image) == .statusComplete,
              let type = CGImageSourceGetType(image) as String?,
              [UTType.jpeg, .png, .tiff, .heic].contains(where: { $0.identifier == type }),
              let info = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              (2...8192).contains(width), (2...8192).contains(height), width * height <= 40_000_000 else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceShouldCacheImmediately: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 440]
        return CGImageSourceCreateThumbnailAtIndex(image, 0, options as CFDictionary)
    }

    static func load(_ track: PersonalMusicTrack) async -> CGImage? {
        guard !Task.isCancelled else { return nil }
        switch track.identity.source {
        case .apple: return PersonalMusicEvents.appleArtwork(for: track.identity)
        case .spotify:
            guard let text = track.artworkURL?.absoluteString, let url = spotifyURL(text),
                  let data = try? await OrbitNetwork.shared.data(url, as: .coverImage), !Task.isCancelled else { return nil }
            return thumbnail(data)
        }
    }
}
