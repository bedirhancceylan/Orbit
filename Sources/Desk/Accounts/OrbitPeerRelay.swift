import Foundation
import Synchronization

/// Local delivery context only. The encrypted envelope and POST are unchanged.
enum OrbitPeerEvent: Sendable {
    case open(time: Int64?)
    case message(OrbitPeerWire.Envelope, time: Int64?)
}

protocol OrbitPeerRelay: Sendable {
    typealias Packet = OrbitPeerWire.Envelope
    typealias Receiver = @MainActor @Sendable (OrbitPeerEvent) -> Void
    func publish(_ packet: Packet) async throws
    /// A closed or failed link throws. Each new listen has its own service clock.
    func listen(topics: [String], receive: @escaping Receiver) async throws
}

enum OrbitPeerRelayError: Error { case disconnected, limited(TimeInterval) }

/// The URL is deliberately fixed. The relay never sees aliases or plaintext.
/// ntfy may cache encrypted packets and observe IPs, random topics and traffic times.
final class OrbitPeerHTTPS: OrbitPeerRelay {
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    private let session: URLSession
    init() {
        let options = URLSessionConfiguration.ephemeral
        options.urlCache = nil
        options.httpShouldSetCookies = false
        options.httpCookieStorage = nil
        options.urlCredentialStorage = nil
        options.requestCachePolicy = .reloadIgnoringLocalCacheData
        options.timeoutIntervalForRequest = 90
        options.timeoutIntervalForResource = 24 * 3600
        session = URLSession(configuration: options, delegate: NoRedirects(), delegateQueue: nil)
    }
    deinit { session.invalidateAndCancel() }

    private static func topic(_ value: String) -> Bool {
        value.utf8.count == 36 && value.hasPrefix("or1_") && value.utf8.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }
    }

    private static func check(_ response: URLResponse?) throws {
        guard let http = response as? HTTPURLResponse else { throw OrbitPeerRelayError.disconnected }
        if http.statusCode == 429 {
            let wait = Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 900
            throw OrbitPeerRelayError.limited(max(60, min(wait, 86400)))
        }
        guard (200...299).contains(http.statusCode) else { throw OrbitPeerRelayError.disconnected }
    }

    func publish(_ packet: Packet) async throws {
        guard Self.topic(packet.topic), packet.message.utf8.count == 92,
              let url = URL(string: "https://ntfy.sh/" + packet.topic)
        else { throw OrbitPeerWire.Failure.invalid }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("text/plain", forHTTPHeaderField: "Content-Type")
        request.setValue("no", forHTTPHeaderField: "X-Firebase")
        request.httpBody = Data(packet.message.utf8)
        let (data, response) = try await session.data(for: request)
        try Self.check(response)
        let published = try JSONDecoder().decode(Event.self, from: data)
        guard published.topic == packet.topic, published.event == "message",
              published.message == packet.message else { throw OrbitPeerRelayError.disconnected }
    }

    private struct Event: Decodable {
        let event: String
        let topic: String
        let message: String?
        let time: ServiceSecond?
    }

    // A bad clock must not discard a valid invitation, clear or removal.
    private struct ServiceSecond: Decodable {
        let value: Int64?
        init(from decoder: Decoder) throws {
            let raw = try? decoder.singleValueContainer().decode(Int64.self)
            // Positive Unix seconds through year 9999, never milliseconds.
            value = raw.flatMap { (1...253_402_300_799).contains($0) ? $0 : nil }
        }
    }

    static func parse(_ raw: URLSessionWebSocketTask.Message, topics: [String]) -> OrbitPeerEvent? {
        let data: Data
        switch raw {
        case .data(let bytes): data = bytes
        case .string(let text): data = Data(text.utf8)
        @unknown default: return nil
        }
        // JSONDecoder normally chooses one of multiple identical keys. Reject
        // ambiguous seconds even when a key was escaped, without losing controls.
        let decoder = JSONDecoder()
        let timeKeys = Mutex(0)
        decoder.keyDecodingStrategy = .custom { path in
            let key = path.last! // The decoder supplies the current key last.
            if path.count == 1, key.stringValue == "time" { timeKeys.withLock { $0 += 1 } }
            return key
        }
        guard let item = try? decoder.decode(Event.self, from: data) else { return nil }
        let time = timeKeys.withLock { $0 == 1 } ? item.time?.value : nil
        if item.event == "open" { return .open(time: time) }
        guard item.event == "message", topics.contains(item.topic), let text = item.message,
              text.utf8.count == 92 else { return nil }
        return .message(Packet(topic: item.topic, message: text), time: time)
    }

    func listen(topics: [String], receive: @escaping Receiver) async throws {
        guard (1...4).contains(topics.count), topics.allSatisfy(Self.topic),
              let url = URL(string: "wss://ntfy.sh/" + topics.joined(separator: ",") + "/ws?since=10m")
        else { throw OrbitPeerWire.Failure.invalid }
        let socket = session.webSocketTask(with: url)
        socket.maximumMessageSize = 8192
        defer { socket.cancel(with: .goingAway, reason: nil) }
        try await withTaskCancellationHandler {
            socket.resume()
            while !Task.isCancelled {
                let raw: URLSessionWebSocketTask.Message
                do { raw = try await Self.next(socket) }
                catch {
                    if let http = socket.response as? HTTPURLResponse, http.statusCode == 429 {
                        try Self.check(http)
                    }
                    throw error
                }
                guard !Task.isCancelled, let event = Self.parse(raw, topics: topics) else { continue }
                await receive(event)
            }
        } onCancel: {
            socket.cancel(with: .goingAway, reason: nil)
        }
    }

    /// A broken connection can look live until TCP times out. ntfy sends
    /// keepalives, so 110 seconds of complete silence always triggers reconnect.
    private static func next(_ socket: URLSessionWebSocketTask) async throws -> URLSessionWebSocketTask.Message {
        let timeout = Task {
            try await Task.sleep(for: .seconds(110))
            guard !Task.isCancelled else { return }
            socket.cancel(with: .goingAway, reason: nil)
        }
        defer { timeout.cancel() }
        return try await socket.receive()
    }
}
