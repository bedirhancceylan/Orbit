import Foundation

/// One program that waits for connections on one port. It can listen on
/// several addresses and with several processes. A person sees it once.
struct LocalServer: Identifiable, Equatable {
    let port: Int
    let program: String
    let addresses: [String]
    let processes: [Int]
    let url: URL?

    var id: String { "\(port) " + program }
    /// Reached from the network as soon as one of its addresses is.
    var shared: Bool { !addresses.allSatisfy(Self.near) }
    /// Databases and debuggers answer, but never with a page.
    private static let silent: Set<Int> = [3306, 5432, 6379, 9229, 27017]
    var browsable: Bool { url != nil && !Self.silent.contains(port) }

    /// Only programs on this Mac reach these addresses.
    static func near(_ address: String) -> Bool { address.hasPrefix("127.") || ["[::1]", "localhost"].contains(address) }

    static func merge(_ rows: [SystemReadings.Listener]) -> [LocalServer] {
        struct Place: Hashable {
            let port: Int
            let program: String
        }
        return Dictionary(grouping: rows) { Place(port: $0.port, program: name($0.program)) }.map { place, rows -> LocalServer in
            // The older address opens in every browser.
            let links = rows.sorted { !$0.address.hasPrefix("[") && $1.address.hasPrefix("[") }.compactMap(\.url)
            return LocalServer(port: place.port, program: place.program, addresses: Set(rows.map(\.address)).sorted(),
                               processes: Set(rows.map(\.pid)).sorted(), url: links.first)
        }.sorted { ($0.port, $0.program) < ($1.port, $1.program) }
    }

    /// lsof writes the space of a name as \x20.
    static func name(_ raw: String) -> String { raw.replacingOccurrences(of: "\\x20", with: " ") }

    // MARK: The filter

    private static let usual: Set<Int> = [80, 443, 5000, 5432, 6379, 9000, 9229, 27017]
    private static let ranges = [3000...4999, 5173...5199, 8000...8999]
    /// Parts of macOS that listen on the same ports. lsof cuts names after nine letters.
    private static let system = ["ControlCe", "rapportd", "sharingd", "identitys"]

    /// Probably started by the person for a project.
    var development: Bool {
        (Self.usual.contains(port) || Self.ranges.contains { $0.contains(port) }) && !Self.system.contains { program.hasPrefix($0) }
    }

    // MARK: Words

    var reach: String { shared ? orbitText("Ağa açık", "On network") : orbitText("Yalnız bu Mac", "This Mac only") }
    /// Node · 127.0.0.1:3000 · PID 501
    var detail: String {
        program + " · " + addresses.map { "\($0):\(port)" }.joined(separator: ", ") + " · PID " + processes.map(String.init).joined(separator: ", ")
    }
    var spoken: String {
        [orbitText("Bağlantı noktası \(port)", "Port \(port)"), program, shared ? orbitText("ağa açık", "open to the network") : orbitText("yalnız bu Mac", "only this Mac"),
         browsable ? orbitText("tarayıcıda açılır", "opens in browser") : ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// What is known about the servers of this Mac. One failed reading keeps the list.
struct ServerReading: Equatable {
    enum State { case waiting, known, failed }
    private(set) var state = State.waiting
    private(set) var servers: [LocalServer] = []
    private var missed = false

    init() {}
    init(_ rows: [SystemReadings.Listener]) { take(rows) }

    /// Whether the program still waits on its port. Another one can have taken it
    /// since the card was read. Without an answer the row counts.
    static func holds(_ server: LocalServer, in rows: [SystemReadings.Listener]?) -> Bool {
        rows.map { LocalServer.merge($0).contains { $0.id == server.id } } ?? true
    }

    mutating func take(_ rows: [SystemReadings.Listener]?) {
        if let rows {
            servers = LocalServer.merge(rows)
            state = .known
            missed = false
        } else if state == .known, !missed {
            missed = true
        } else {
            servers = []
            state = .failed
        }
    }
}
