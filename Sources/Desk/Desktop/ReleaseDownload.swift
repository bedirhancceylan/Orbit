import Engine
import Foundation

/// A fresh, credential-free session per asset. URLSession dispatches this
/// delegate on its own serial queue. Stop at the signed length even if the
/// server omits Content-Length or compresses the response.
final class ReleaseDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let asset: OrbitRelease.Asset
    private let result: CheckedContinuation<Data,Error>
    private let progress: (@Sendable (Double) -> Void)?
    private var percent = -1
    private var redirects = 0
    private var bytes = Data()
    private var problem: OrbitRelease.Problem?

    private init(_ asset: OrbitRelease.Asset, _ result: CheckedContinuation<Data,Error>, _ progress: (@Sendable (Double) -> Void)?) {
        self.asset = asset
        self.result = result
        self.progress = progress
    }

    static func fetch(_ asset: OrbitRelease.Asset, configuration config:URLSessionConfiguration = .ephemeral,
                      progress: (@Sendable (Double) -> Void)? = nil) async throws -> Data {
        try await withCheckedThrowingContinuation { result in
            let downloader = ReleaseDownload(asset, result, progress)
            config.httpCookieStorage = nil
            config.httpShouldSetCookies = false
            config.urlCache = nil
            config.urlCredentialStorage = nil
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            config.timeoutIntervalForRequest = 25
            config.timeoutIntervalForResource = 240
            var request = URLRequest(url:asset.url)
            request.setValue("Orbit-macOS", forHTTPHeaderField:"User-Agent")
            request.setValue("identity", forHTTPHeaderField:"Accept-Encoding")
            let session = URLSession(configuration:config, delegate:downloader, delegateQueue:nil)
            session.dataTask(with:request).resume()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        redirects += 1
        guard redirects <= 3, let source = response.url, asset.accepts(source),
              let next = request.url, asset.accepts(next), request.httpMethod == "GET" else {
            problem = .invalid
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse, let url = http.url, asset.accepts(url),
              http.statusCode == 200, response.expectedContentLength <= asset.limit else {
            if problem == nil { problem = (response as? HTTPURLResponse)?.statusCode == 404 ? .missing : .unavailable }
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard problem == nil, data.count <= asset.limit - bytes.count else {
            problem = .invalid
            dataTask.cancel()
            return
        }
        bytes.append(data)
        let done = 100 * bytes.count / max(1,asset.limit)
        if let progress, done > percent {
            percent = done
            progress(min(1,Double(done) / 100))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        defer { session.finishTasksAndInvalidate() }
        if let problem { result.resume(throwing:problem) }
        else if let error { result.resume(throwing:error) }
        else if bytes.isEmpty { result.resume(throwing:OrbitRelease.Problem.invalid) }
        else { result.resume(returning:bytes) }
    }
}
