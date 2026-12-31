import Foundation

/// Why a page is not on the card, in words for a person and without a code.
enum DevWebProblem: Equatable {
    case network(OrbitNetworkError)
    /// The card stops redirects on purpose, so the address stays the one that was typed.
    case redirect
    case missing, server, refused, unreadable, ended

    /// Nil for an answer that brings a page.
    static func reply(_ code: Int) -> DevWebProblem? {
        switch code {
        case 200...299: return nil
        case 300...399: return .redirect
        case 401, 403, 407: return .network(.denied)
        case 404, 410: return .missing
        case 429: return .network(.limited)
        case 500...599: return .server
        default: return .refused
        }
    }
    var offline: Bool { self == .network(.offline) }
    var text: String {
        switch self {
        case .network(let error): return error.errorDescription ?? orbitText("Sayfa yüklenemedi.", "Couldn’t load the page.")
        case .redirect: return orbitText("Sayfa başka bir adrese yönlendiriyor. Son adresi gir.", "This page redirects. Enter its final address.")
        case .missing: return orbitText("Bu adreste bir sayfa yok.", "There is no page at this address.")
        case .server: return orbitText("Sitenin sunucusu şu anda yanıt veremiyor. Daha sonra yeniden dene.", "The site’s server can’t answer right now. Try again later.")
        case .refused: return orbitText("Site bu sayfayı göndermedi.", "The site did not send this page.")
        case .unreadable: return orbitText("Bu adresteki içerik bir web sayfası değil.", "The content at this address is not a web page.")
        case .ended: return orbitText("Sayfa beklenmedik biçimde kapandı.", "The page closed unexpectedly.")
        }
    }
}

/// One page, from the press on Load until it is closed. Every answer names the
/// load that asked for it, so a late one changes nothing. A refresh that fails
/// keeps the page and its time.
struct DevWebVisit: Equatable {
    enum Phase { case ready, loading, loaded, refreshing, stale, failed }
    /// The load whose answers count. Nil while no page is open.
    private(set) var token: UUID?
    private(set) var busy = false
    /// When the page on the card was complete.
    private(set) var loaded: Date?
    /// A part of the page can be seen.
    private(set) var shown = false
    private(set) var problem: DevWebProblem?
    /// The drawn page of the catalog, which has no time.
    private(set) var example = false

    static var sample: DevWebVisit {
        var visit = DevWebVisit()
        let id = visit.load()
        visit.finished(id, at: .now)
        visit.example = true
        return visit
    }
    var phase: Phase {
        guard token != nil else { return .ready }
        if busy { return loaded == nil ? .loading : .refreshing }
        if problem != nil { return loaded == nil ? .failed : .stale }
        return .loaded
    }

    /// The first load, a refresh or another try. A person starts each of them.
    @discardableResult mutating func load() -> UUID {
        if busy, let token { return token }
        let id = UUID()
        token = id
        busy = true
        problem = nil
        return id
    }
    /// The new page takes the place of the old one, so the old time is over too.
    mutating func appeared(_ id: UUID) {
        guard token == id else { return }
        shown = true
        if busy { loaded = nil }
    }
    mutating func finished(_ id: UUID, at date: Date) {
        guard token == id else { return }
        busy = false
        shown = true
        loaded = date
        problem = nil
    }
    /// WebKit reports a load that the card has stopped a second time, without a
    /// reason. The first word counts.
    mutating func failed(_ id: UUID, _ reason: DevWebProblem) {
        guard token == id, busy || problem == nil else { return }
        busy = false
        problem = reason
        if loaded == nil { shown = false }
    }
    /// Some addresses hold no page but only the way to another one. That is no
    /// result. A page that has been read for a while stays, and its jump is
    /// stopped like a link.
    mutating func redirected(_ id: UUID, at date: Date) {
        guard token == id else { return }
        if !busy {
            guard let loaded, date.timeIntervalSince(loaded) < 3 else { return }
            self.loaded = nil
        }
        failed(id, .redirect)
    }
    mutating func ended(_ id: UUID) {
        guard token == id else { return }
        loaded = nil
        shown = false
        busy = false
        problem = .ended
    }
    mutating func close() { self = .init() }
}

/// The address of the web card. The rules are those of the other sources.
enum DevWebAddress {
    /// WebKit writes the scheme and the host small and drops the usual port. An
    /// address that keeps them would look like a redirect to itself.
    static func page(_ text: String) throws -> URL {
        let url = try DevService.endpoint(text)
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.scheme = "https"
        parts.percentEncodedHost = parts.percentEncodedHost?.lowercased()
        if parts.port == 443 { parts.port = nil }
        return parts.url ?? url
    }
    /// One short line for the person. The full rule stands in its help text.
    static func problem(_ text: String) -> String {
        if text.contains("?") || text.contains("#") { return orbitText("? veya # içeren adresler desteklenmiyor.", "Addresses with ? or # aren’t supported.") }
        if text.lowercased().hasPrefix("http://") { return orbitText("Adres https:// ile başlamalı.", "Start the address with https://.") }
        return orbitText("Geçerli bir https:// adresi gir.", "Enter a valid https:// address.")
    }
    /// The path for one line, without percent codes. Empty for the front page.
    static func path(_ url: URL, limit: Int = 36) -> String {
        let plain = (URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath ?? "").plainAddress
        if plain == "/" { return "" }
        return plain.count > limit ? "\(plain.prefix(limit / 2))…\(plain.suffix(limit / 2))" : plain
    }
}
