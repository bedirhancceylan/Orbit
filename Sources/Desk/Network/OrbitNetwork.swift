import Foundation
import ImageIO

enum OrbitNetworkError: LocalizedError, Equatable {
    case offline, timeout, connection, denied, empty, malformed, tooLarge, limited, server(Int), status(Int)
    var errorDescription:String? {
        switch self {
        case .offline: return orbitText("Çevrimdışısın. İnternete bağlanınca yeniden dene.","Offline. Reconnect before retrying.")
        case .timeout: return orbitText("Yanıt zaman aşımına uğradı.","The request timed out.")
        case .connection: return orbitText("Kaynağa bağlanılamadı.","Could not reach the source.")
        case .denied: return orbitText("Kaynak erişimi reddetti.","Access denied by the source.")
        case .empty: return orbitText("Kaynak sonuç döndürmedi.","The source returned no results.")
        case .malformed: return orbitText("Yanıtın biçimi veya değerleri geçersiz.","Invalid response format or values.")
        case .tooLarge: return orbitText("Yanıt boyut sınırını aştı.","Response exceeds the size limit.")
        case .limited: return orbitText("İstek sınırı doldu. Bir süre sonra yeniden dene.","Rate limited. Try again later.")
        case .server(let code): return orbitText("Sunucu hatası","Server error") + " · HTTP \(code)"
        case .status(let code): return orbitText("İstek karşılanamadı","Request failed") + " · HTTP \(code)"
        }
    }
    static func describe(_ error:Error) -> Self {
        guard let urlError = error as? URLError else { return (error as? Self) ?? .connection }
        switch urlError.code {
        case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff: return .offline
        case .timedOut: return .timeout
        case .userAuthenticationRequired, .userCancelledAuthentication, .noPermissionsToReadFile: return .denied
        default: return .connection
        }
    }
}

/// Only public, anonymous GETs and HEADs. The URL includes the exact provider
/// and query. Each caller has its own cancellation even on a shared flight.
actor OrbitNetwork {
    static let shared = OrbitNetwork()
    enum Format: Hashable, Sendable {
        case json, xml, radarPNG, coverImage, status, catalog
        var limit:Int { self == .radarPNG ? 1_048_576 : 4_194_304 }
        func accepts(_ type:String) -> Bool {
            switch self {
            case .status: return true
            case .json: return type == "application/json" || type.hasSuffix("+json")
            case .xml: return type == "text/xml" || type == "application/xml" || type.hasSuffix("+xml")
            case .radarPNG: return type == "image/png"
            case .coverImage: return type == "image/jpeg" || type == "image/png"
            // The iTunes lookup labels its JSON as a script.
            case .catalog: return type == "text/javascript" || type == "application/json"
            }
        }
    }
    struct Request: Hashable, Sendable {
        let url: URL
        let format: Format
        var scope = "anonymous"
    }
    struct Reply: Sendable {
        let status:Int
        var mime:String?
        var retryAfter:String?
        var body = Data()
    }
    typealias Transport = @Sendable (Request) async throws -> Reply
    typealias Wait = @Sendable (Double) async throws -> Void
    private let send:Transport
    private let wait:Wait
    private let now:@Sendable () -> Date
    private struct Flight {
        let id:UUID
        let task:Task<Void,Never>
        var clients:[UUID:CheckedContinuation<Reply,Error>]
    }
    private var flights:[Request:Flight] = [:]
    var clientCount:Int { flights.values.reduce(0) { $0 + $1.clients.count } }
    private var cooldown:[Request:Date] = [:]

    init(send:@escaping Transport = { try await OrbitHTTP.read($0) },
         wait:@escaping Wait = { try await Task.sleep(for:.seconds($0)) },
         now:@escaping @Sendable () -> Date = { Date() }) {
        self.send = send
        self.wait = wait
        self.now = now
    }

    /// Read the server's existing Retry-After deadline for this exact
    /// request and scope. A missing or expired deadline is unknown.
    func retryDate(for request:Request)->Date? {
        guard let until=cooldown[request],until.timeIntervalSinceReferenceDate.isFinite,until>now() else{return nil}
        return until
    }

    func data(_ url:URL, as format:Format) async throws -> Data {
        try await fetch(.init(url:url,format:format)).body
    }

    func fetch(_ key:Request) async throws -> Reply {
        try Task.checkCancellation()
        guard key.url.scheme?.lowercased() == "https", let host = key.url.host, !host.isEmpty,
              key.url.user == nil, key.url.password == nil, key.url.fragment == nil else { throw OrbitNetworkError.denied }
        let client = UUID()
        let reply = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (pending:CheckedContinuation<Reply,Error>) in
                if flights[key] != nil {
                    flights[key]?.clients[client] = pending
                    return
                }
                let instant = now()
                cooldown = cooldown.filter { $0.value > instant }
                if cooldown[key] != nil {
                    pending.resume(throwing:OrbitNetworkError.limited)
                    return
                }
                let id = UUID()
                let task = Task {
                    let result:Result<Reply,Error>
                    do { result = .success(try await load(key)) }
                    catch { result = .failure(error) }
                    finish(key,id:id,result:result)
                }
                flights[key] = Flight(id:id,task:task,clients:[client:pending])
            }
        } onCancel: {
            Task { await self.cancel(key,client:client) }
        }
        try Task.checkCancellation()
        return reply
    }

    private func cancel(_ key:Request,client:UUID) {
        guard let pending = flights[key]?.clients.removeValue(forKey:client) else { return }
        if flights[key]?.clients.isEmpty == true { flights.removeValue(forKey:key)?.task.cancel() }
        pending.resume(throwing:CancellationError())
    }
    private func finish(_ key:Request,id:UUID,result:Result<Reply,Error>) {
        guard flights[key]?.id == id, let flight = flights.removeValue(forKey:key) else { return }
        for pending in flight.clients.values { pending.resume(with:result) }
    }

    private func load(_ request:Request) async throws -> Reply {
        let backoff = [0.5,1.5]
        for attempt in 0...backoff.count {
            try Task.checkCancellation()
            let reply:Reply
            do { reply = try await send(request) }
            catch {
                try Task.checkCancellation()
                if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
                let problem = OrbitNetworkError.describe(error)
                let retry = problem == .timeout || (error as? URLError)?.code == .networkConnectionLost
                guard retry, request.format != .status, attempt < backoff.count else { throw problem }
                try await wait(backoff[attempt])
                continue
            }
            try Task.checkCancellation()
            if request.format == .status { return reply }
            switch reply.status {
            case 200:
                guard reply.body.count <= request.format.limit else { throw OrbitNetworkError.tooLarge }
                guard !reply.body.isEmpty else { throw OrbitNetworkError.empty }
                let type = reply.mime?.components(separatedBy:";").first?.lowercased().trimmingCharacters(in:.whitespaces) ?? ""
                guard request.format.accepts(type) else { throw OrbitNetworkError.malformed }
                if request.format == .radarPNG { try OrbitPayload.checkRadar(reply.body) }
                return reply
            case 204,404,410: throw OrbitNetworkError.empty
            case 401,403,407: throw OrbitNetworkError.denied
            case 429,500,502,503,504:
                let limited = reply.status == 429
                let interval = Self.delay(reply.retryAfter,now:now()) ?? 0
                if limited && interval > 0 { cooldown[request] = now()+interval }
                guard attempt < backoff.count, interval <= 8 else {
                    throw limited ? OrbitNetworkError.limited : OrbitNetworkError.server(reply.status)
                }
                try await wait(max(interval,backoff[attempt]))
            case 500...599: throw OrbitNetworkError.server(reply.status)
            default: throw OrbitNetworkError.status(reply.status)
            }
        }
        throw OrbitNetworkError.connection
    }
    static func delay(_ value:String?,now:Date) -> Double? {
        guard let text = value?.trimmingCharacters(in:.whitespacesAndNewlines) else { return nil }
        if let number = Double(text), number.isFinite, number >= 0 { return number }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier:"en_US_POSIX")
        formatter.timeZone = .gmt
        formatter.dateFormat = "EEE',' dd MMM yyyy HH':'mm':'ss z"
        return formatter.date(from:text).map { max(0,$0.timeIntervalSince(now)) }
    }
}

private final class OrbitHTTP: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session:URLSession, task:URLSessionTask, willPerformHTTPRedirection response:HTTPURLResponse,
                    newRequest request:URLRequest, completionHandler:@escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
    func urlSession(_ session:URLSession, task:URLSessionTask, didReceive challenge:URLAuthenticationChallenge,
                    completionHandler:@escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust {
            completionHandler(.performDefaultHandling,nil)
        } else { completionHandler(.cancelAuthenticationChallenge,nil) }
    }
    static func read(_ key:OrbitNetwork.Request) async throws -> OrbitNetwork.Reply {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 15
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.httpShouldSetCookies = false
        let session = URLSession(configuration:config,delegate:OrbitHTTP(),delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url:key.url)
        request.setValue("Orbit-Desktop", forHTTPHeaderField:"User-Agent")
        if key.format == .status { request.httpMethod = "HEAD" }
        let (bytes, response) = try await session.bytes(for:request)
        guard let http = response as? HTTPURLResponse else { throw OrbitNetworkError.malformed }
        var reply = OrbitNetwork.Reply(status:http.statusCode,mime:http.mimeType,retryAfter:http.value(forHTTPHeaderField:"Retry-After"))
        if key.format == .status || http.statusCode != 200 { return reply }
        guard http.expectedContentLength <= key.format.limit else { throw OrbitNetworkError.tooLarge }
        for try await byte in bytes {
            guard reply.body.count < key.format.limit else { throw OrbitNetworkError.tooLarge }
            if reply.body.count.isMultiple(of:16384) { try Task.checkCancellation() }
            reply.body.append(byte)
        }
        return reply
    }
}

enum OrbitPayload {
    static func checkRadar(_ data:Data) throws {
        guard data.starts(with:[137,80,78,71,13,10,26,10]),
              let source = CGImageSourceCreateWithData(data as CFData,nil),
              CGImageSourceGetStatus(source) == .statusComplete,
              let meta = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              meta[kCGImagePropertyPixelWidth] as? Int == 256,
              meta[kCGImagePropertyPixelHeight] as? Int == 256,
              CGImageSourceCreateImageAtIndex(source,0,nil) != nil else { throw OrbitNetworkError.malformed }
    }
    static func json(_ bytes:Data) throws -> Any {
        guard let body = try? JSONSerialization.jsonObject(with:bytes) else { throw OrbitNetworkError.malformed }
        if let values = body as? [Any], values.isEmpty { throw OrbitNetworkError.empty }
        if let values = body as? [String:Any], values.isEmpty { throw OrbitNetworkError.empty }
        return body
    }
    // JSONSerialization bridges booleans to NSNumber. A true value is never a measurement.
    static func number(_ raw:Any?,in bounds:ClosedRange<Double>) -> Double? {
        guard let value = raw as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
              bounds.contains(value.doubleValue) else { return nil }
        return value.doubleValue
    }
    static func numbers(_ raw:Any?,in bounds:ClosedRange<Double>) throws -> [Double] {
        guard let values = raw as? [Any], !values.isEmpty else { throw OrbitNetworkError.malformed }
        return try values.map {
            guard let value = number($0,in:bounds) else { throw OrbitNetworkError.malformed }
            return value
        }
    }
    static func optionalNumbers(_ raw:Any?,in bounds:ClosedRange<Double>) throws -> [Double?] {
        guard let values = raw as? [Any], !values.isEmpty else { throw OrbitNetworkError.malformed }
        return try values.map {
            if $0 is NSNull { return nil }
            guard let value = number($0,in:bounds) else { throw OrbitNetworkError.malformed }
            return value
        }
    }
}
