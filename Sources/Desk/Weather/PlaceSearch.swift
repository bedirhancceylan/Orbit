import Foundation
import Combine

struct PlaceMatch: Identifiable, Equatable {
    let place: ForecastPlace
    let region: String
    var zone: String?
    var id: String { place.coordinates }

    static let shortcuts = ForecastPlace.presets.map {
        PlaceMatch(place: $0, region: "Türkiye", zone: "Europe/Istanbul")
    }
}

/// The service gets only an explicit search query, never a GPS fix, a tile ID
/// or its label. A separate Connect action authorises forecast requests.
struct PlaceSearch {
    var network: OrbitNetwork = .shared
    static let limit = 15

    static func term(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.utf8.count <= 400, value.count <= 100,
              !value.contains(where: \.isNewline),
              let name = value.components(separatedBy: ",").first,
              name.trimmingCharacters(in: .whitespaces).count >= 2 else { return nil }
        return value
    }

    static func url(_ text: String, english: Bool) throws -> URL {
        guard let name = term(text) else { throw OrbitNetworkError.empty }
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "geocoding-api.open-meteo.com"
        parts.path = "/v1/search"
        parts.queryItems = [.init(name: "name", value: name),
                            .init(name: "count", value: String(limit)),
                            .init(name: "format", value: "json"),
                            .init(name: "language", value: english ? "en" : "tr")]
        // Many query parsers treat a literal '+' as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = parts.url else { throw OrbitNetworkError.malformed }
        return url
    }

    func find(_ text: String, english: Bool) async throws -> [PlaceMatch] {
        let bytes = try await network.data(Self.url(text, english: english), as: .json)
        try Task.checkCancellation()
        return try Self.parse(bytes)
    }

    static func parse(_ bytes: Data) throws -> [PlaceMatch] {
        guard bytes.count <= 256 * 1024 else { throw OrbitNetworkError.tooLarge }
        guard let payload = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              payload["error"] == nil else { throw OrbitNetworkError.malformed }
        // Empty searches may omit "results" altogether.
        if payload["results"] == nil && (payload.isEmpty || payload["generationtime_ms"] != nil) { return [] }
        guard let rows = payload["results"] as? [Any] else { throw OrbitNetworkError.malformed }
        var seen = Set<String>()
        var matches = [PlaceMatch]()
        for case let raw as [String: Any] in rows.prefix(limit) {
            func field(_ key: String) -> String {
                let text = (raw[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return "" }
                return String(text.prefix(80))
            }
            let name = String(field("name").prefix(40))
            guard !name.isEmpty, let latitude = OrbitPayload.number(raw["latitude"], in: -90...90),
                  let longitude = OrbitPayload.number(raw["longitude"], in: -180...180) else { continue }
            let place = ForecastPlace(name: name, latitude: latitude, longitude: longitude)
            guard seen.insert(place.coordinates).inserted else { continue }
            let zone = TimeZone(identifier: field("timezone"))?.identifier
            let country = field("country").isEmpty ? field("country_code") : field("country")
            var labels: [String] = []
            for part in [field("admin2"), field("admin1"), country] where !part.isEmpty && !labels.contains(part) {
                if part != name || part == country { labels.append(part) }
            }
            let detail = labels.isEmpty ? zone ?? place.coordinates : labels.joined(separator: " · ")
            matches.append(.init(place: place, region: detail, zone: zone))
        }
        if !rows.isEmpty && matches.isEmpty { throw OrbitNetworkError.malformed }
        return matches
    }
}

@MainActor final class PlaceSearchSession: ObservableObject {
    @Published var query = "" { didSet { if oldValue != query { cancel() } } }
    @Published private(set) var loading = false
    @Published private(set) var results: [PlaceMatch]?
    @Published private var issue: OrbitNetworkError?
    var problem: String? { issue?.localizedDescription }
    private(set) var request: Task<Void, Never>?
    private let service: PlaceSearch

    init(service: PlaceSearch = PlaceSearch()) { self.service = service }

    func cancel() {
        request?.cancel()
        request = nil
        loading = false
        results = nil
        issue = nil
    }

    func submit() {
        guard !loading, let value = PlaceSearch.term(query) else { return }
        cancel()
        loading = true
        let english = OrbitLanguage.english
        request = Task { [weak self, service] in
            do {
                let rows = try await service.find(value, english: english)
                guard !Task.isCancelled else { return }
                self?.results = rows
            } catch {
                guard !Task.isCancelled else { return }
                self?.issue = OrbitNetworkError.describe(error)
            }
            self?.loading = false
            self?.request = nil
        }
    }

    deinit { request?.cancel() }
}

extension Tile {
    /// Legacy tools only request a reading when the user presses Connect.
    var sourcePlace: ForecastPlace? {
        ForecastPlace.parse(options["query"] ?? "", name: options["queryPlace"] ?? "")
    }
    func chooseSourcePlace(_ place: ForecastPlace) {
        guard place.isValid else { return }
        var copy = options
        copy["query"] = place.coordinates
        copy["queryPlace"] = place.name
        options = copy
    }
}
