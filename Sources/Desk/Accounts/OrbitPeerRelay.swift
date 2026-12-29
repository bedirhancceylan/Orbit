import Foundation

protocol OrbitPeerRelay: Sendable {
    typealias Packet = OrbitPeerWire.Envelope
    typealias Receiver = @MainActor @Sendable (Packet?) -> Void
    func publish(_ packet: Packet) async throws
    /// nil marks the ntfy "open" event. A closed or failed link throws.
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
                let data: Data
                switch raw {
                case .data(let bytes): data = bytes
                case .string(let text): data = Data(text.utf8)
                @unknown default: continue
                }
                guard !Task.isCancelled, let item = try? JSONDecoder().decode(Event.self, from: data) else { continue }
                if item.event == "open" { await receive(nil) }
                if item.event == "message", topics.contains(item.topic), let text = item.message,
                   text.utf8.count == 92 {
                    await receive(Packet(topic: item.topic, message: text))
                }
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
