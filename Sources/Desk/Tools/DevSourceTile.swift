import SwiftUI
import WebKit

struct DevSourceTile: View {
    @ObservedObject var tile: Tile
    @State private var text = ""
    @State private var active = ""
    @State private var period = 5
    @State private var requestID: UUID?
    @State private var waiting = false
    @State private var result: DevService.Result?
    @State private var error: String?
    @State private var lastCheck: Date?
    @State private var history = [Int]()
    @State private var zoom = 0.8

    private var repository: Bool { tile.kind == .github || tile.kind == .pulls }
    private var action: String {
        switch tile.kind {
        case .web: return "Sayfayı yükle"
        case .uptime: return "İzlemeyi başlat"
        case .news: return "Akışı getir"
        default: return "GitHub’dan getir"
        }
    }
    private var disclosure: String {
        switch tile.kind {
        case .github: return "Yıldız, fork, ana dal ve açık issue’lar için depo adı api.github.com’a gönderilir."
        case .pulls: return "Açık pull request’leri görmek için depo adı api.github.com’a gönderilir."
        case .web: return "WebKit sayfayı ve kaynaklarını yükler. Site ve içerik sağlayıcıları IP adresini görebilir. JavaScript ve bağlantı geçişleri kapalıdır."
        case .uptime: return "Bu oturum boyunca adrese seçtiğin aralıkla HTTPS HEAD isteği gönderilir. Sunucu IP adresini görebilir."
        default: return "RSS veya Atom kaynağına HTTPS isteği gönderilir. Yayıncı IP adresini görebilir."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(tile.kind.name, systemImage: tile.kind.icon).font(.headline).lineLimit(1)
                Spacer()
                if !active.isEmpty {
                    if waiting { ProgressView().controlSize(.small) }
                    Button { error = nil; requestID = UUID() } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.borderless).disabled(waiting).help("Şimdi yenile")
                    Button(tile.kind == .uptime ? "Durdur" : "Kapat") { close() }.controlSize(.small)
                }
            }
            if active.isEmpty {
                Spacer(minLength: 0)
                if tile.isPreview {
                    Image(systemName: tile.kind.icon).font(.system(size: 38)).foregroundStyle(tile.tint)
                        .frame(width: 68, height: 68).background(tile.tint.opacity(0.12), in: Circle())
                } else {
                    HStack(spacing: 5) {
                        TextField(repository ? "sahip/depo" : "https://…", text: $text)
                            .textFieldStyle(.roundedBorder).disableAutocorrection(true).widgetInput()
                        if tile.options["publicSource"] != nil {
                            Button {
                                tile.options.removeValue(forKey: "publicSource"); text = ""; error = nil
                            } label: { Image(systemName: "trash") }.buttonStyle(.borderless).help("Adresi unut")
                        }
                    }
                    if tile.kind == .uptime {
                        Picker("Aralık", selection: $period) {
                            ForEach([1, 5, 15], id: \.self) { Text("\($0) dk").tag($0) }
                        }.pickerStyle(.segmented)
                    }
                }
                Text(disclosure).font(.callout).fixedSize(horizontal: false, vertical: true)
                Label("Yalnızca herkese açık adres gir. Değer bu Mac’te saklanır. Her açılışta yeniden onay gerekir.",
                      systemImage: "hand.raised")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let error { warning(error) }
                Spacer(minLength: 0)
                if !tile.isPreview {
                    Button(action) { start() }.buttonStyle(.borderedProminent)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            } else {
                Text(active).lineLimit(1).truncationMode(.middle).font(.caption).foregroundStyle(.secondary).help(active)
                if let error { warning(error) }
                if tile.kind == .web, let url = try? DevService.endpoint(active) {
                    DevWebPage(url: url, zoom: zoom, error: $error)
                        .id(requestID).clipShape(RoundedRectangle(cornerRadius: 9))
                    HStack {
                        Image(systemName: "textformat.size.smaller")
                        WidgetSlider(value: $zoom, in: 0.4...1.4, step: 0.1).controlSize(.small).accessibilityLabel("Ölçek")
                        Text(zoom.formatted(.percent.precision(.fractionLength(0)))).font(.caption)
                    }
                } else {
                    if tile.kind == .uptime { monitor }
                    else if let result { entries(result) }
                    Spacer(minLength: 0)
                    if let lastCheck {
                        HStack {
                            Text(orbitText("Son başarılı yanıt · ","Last response · ") + lastCheck.formatted(date: .omitted, time: .standard))
                            Spacer()
                            if tile.kind == .uptime { Text("\(period) dk aralıkla") }
                        }.font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .tint(tile.tint).monospacedDigit()
        .onAppear { if !tile.isPreview { text = tile.options["publicSource"] ?? "" } }
        .onDisappear { close() }
        .task(id: requestID) {
            guard !tile.isPreview, tile.kind != .web, let id = requestID, !active.isEmpty else { return }
            repeat {
                error = nil; waiting = true
                do {
                    let response = try await DevService.load(kind: tile.kind, source: active)
                    guard !Task.isCancelled, id == requestID else { return }
                    result = response
                    lastCheck = Date()
                    if let code = response.statusCode { append(code) }
                } catch {
                    guard !Task.isCancelled, id == requestID else { return }
                    self.error = error.localizedDescription
                    if tile.kind == .uptime { append(0) }
                }
                waiting = false
                if tile.kind != .uptime { break }
                try? await Task.sleep(for: .seconds(period * 60))
            } while !Task.isCancelled && id == requestID
        }
    }
    private func warning(_ message: String) -> some View {
        Text(message).font(.caption).lineLimit(2).foregroundStyle(.orange).help(message)
    }
    private func start() {
        guard !tile.isPreview else { return }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if repository { _ = try DevService.repoName(value) }
            else { _ = try DevService.endpoint(value) }
            tile.options["publicSource"] = value
            active = value; error = nil; requestID = UUID()
        } catch { self.error = error.localizedDescription }
    }
    private func close() {
        active = ""; requestID = nil; waiting = false; error = nil
        result = nil; history = []; lastCheck = nil
    }
    private func append(_ code: Int) { history = Array((history + [code]).suffix(24)) }
    private func color(_ code: Int) -> Color {
        (200...299).contains(code) ? .mint : (300...399).contains(code) ? .orange : .red
    }
    private var monitor: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let code = result?.statusCode {
                HStack {
                    Circle().fill(color(code)).frame(width: 14)
                    Text("HTTP \(code)").font(.system(size: 25, weight: .semibold, design: .rounded))
                    Spacer()
                    if let latency = result?.latency { Text("\(latency) ms").font(.headline) }
                }
            }
            HStack(spacing: 4) {
                ForEach(0..<24, id: \.self) { i in
                    let status = i < history.count ? history[i] : nil
                    Capsule().fill(status.map(color) ?? Color.secondary.opacity(0.13))
                        .frame(height: 32).help(status.map { $0 == 0 ? "Bağlantı hatası" : "HTTP \($0)" } ?? "")
                }
            }
            Text("2xx başarı · 3xx yönlendirme · diğer sonuçlar kırmızı. HEAD desteği sunucuya bağlıdır.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    @ViewBuilder private func entries(_ result: DevService.Result) -> some View {
        if let repo = result.repo {
            HStack {
                Label(repo.stargazers_count.formatted(), systemImage: "star.fill")
                Spacer()
                Label(repo.forks_count.formatted(), systemImage: "arrow.triangle.branch")
                Spacer()
                Text(repo.default_branch).lineLimit(1)
            }.font(.headline).foregroundStyle(tile.tint)
        }
        if result.entries.isEmpty {
            Text("Bu yanıtta gösterilebilir kayıt yok.").foregroundStyle(.secondary)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(result.entries.enumerated()), id: \.offset) { _, item in
                        Button {
                            if let url = item.url { NSWorkspace.shared.open(url) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.title).font(.body.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                                    if let detail = item.detail {
                                        Text(detail).font(.caption).lineLimit(1).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer(minLength: 4)
                                if item.url != nil { Image(systemName: "arrow.up.right").foregroundStyle(.tint) }
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(item.url == nil).help(item.url?.absoluteString ?? item.title)
                        Divider()
                    }
                }.padding(.trailing, 4)
            }
        }
    }
}

private struct DevWebPage: NSViewRepresentable {
    let url: URL
    let zoom: Double
    @Binding var error: String?

    func makeCoordinator() -> Coordinator { Coordinator(url, error: $error) }
    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.mediaTypesRequiringUserActionForPlayback = .all
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.pageZoom = zoom
        view.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) { view.pageZoom = zoom }
    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.navigationDelegate = nil
        view.stopLoading()
    }
    @MainActor final class Coordinator: NSObject, WKNavigationDelegate {
        let url: URL
        var error: Binding<String?>
        init(_ url: URL, error: Binding<String?>) { self.url = url; self.error = error }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard action.targetFrame?.isMainFrame == true, action.request.url == url,
                  action.request.httpMethod == "GET", action.navigationType == .other else {
                if action.targetFrame?.isMainFrame == true && action.navigationType == .other {
                    error.wrappedValue = "Yönlendirme engellendi. Son adresi doğrudan gir."
                }
                decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }
        func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge,
                     completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
            if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust {
                completionHandler(.performDefaultHandling, nil)
            } else { completionHandler(.cancelAuthenticationChallenge, nil) }
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError problem: Error) {
            if (problem as NSError).code != NSURLErrorCancelled { error.wrappedValue = problem.localizedDescription }
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError problem: Error) {
            error.wrappedValue = problem.localizedDescription
        }
    }
}
