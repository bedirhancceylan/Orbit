import SwiftUI
import WebKit

/// The page itself. Nothing of it is kept, no script runs and no link, form or
/// redirect leads away from the address that the person has typed.
struct DevWebPage: NSViewRepresentable {
    enum Answer { case appeared, finished, failed(DevWebProblem), redirected, ended }
    let url: URL
    let zoom: Double
    /// A new one asks for the page again. The old page stays until the new one is there.
    let token: UUID
    let report: (UUID, Answer) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(url, token: token, report: report) }
    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.mediaTypesRequiringUserActionForPlayback = .all
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.pageZoom = zoom
        context.coordinator.load(view)
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {
        if view.pageZoom != zoom { view.pageZoom = zoom }
        context.coordinator.report = report
        guard context.coordinator.token != token else { return }
        context.coordinator.token = token
        context.coordinator.load(view)
    }
    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.navigationDelegate = nil
        view.stopLoading()
    }

    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        let url: URL
        var token: UUID
        var report: (UUID, Answer) -> Void
        /// The card has asked for the page and WebKit has not decided yet.
        private var asked = false
        init(_ url: URL, token: UUID, report: @escaping (UUID, Answer) -> Void) {
            self.url = url
            self.token = token
            self.report = report
        }
        func load(_ view: WKWebView) {
            asked = true
            view.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
        }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            // Asking for the same address again may count as a reload. A page that
            // reloads itself is still stopped.
            let own = action.navigationType == .other || (asked && action.navigationType == .reload)
            guard action.targetFrame?.isMainFrame == true, action.request.url == url, action.request.httpMethod == "GET", own else {
                if action.targetFrame?.isMainFrame == true && action.navigationType == .other { report(token, .redirected) }
                decisionHandler(.cancel)
                return
            }
            asked = false
            decisionHandler(.allow)
        }
        func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            guard response.isForMainFrame else {
                decisionHandler(.cancel)
                return
            }
            var problem: DevWebProblem?
            if response.response.url != url {
                problem = .redirect
            } else if let http = response.response as? HTTPURLResponse {
                problem = DevWebProblem.reply(http.statusCode) ?? (response.canShowMIMEType ? nil : .unreadable)
            } else {
                problem = .refused
            }
            if let problem {
                report(token, .failed(problem))
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
        func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge,
                     completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
            if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust {
                completionHandler(.performDefaultHandling, nil)
            } else { completionHandler(.cancelAuthenticationChallenge, nil) }
        }
        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { report(token, .appeared) }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { report(token, .finished) }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError problem: Error) { failed(problem) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError problem: Error) { failed(problem) }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { report(token, .ended) }
        /// A load that gives way to the next one has not failed. One that the card
        /// stopped itself (102) has already been reported with its reason.
        private func failed(_ problem: Error) {
            let error = problem as NSError
            if error.code == NSURLErrorCancelled || (error.domain == "WebKitErrorDomain" && error.code == 102) { return }
            report(token, .failed(.network(.describe(problem))))
        }
    }
}
