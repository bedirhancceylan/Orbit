import SwiftUI
import WebKit

struct DevSourceTile:View {
    @ObservedObject var tile:Tile
    @State private var text=""
    @State private var period=5
    @State private var session:DevSession
    @State private var validation:DevSourceError?
    @State private var webError:OrbitNetworkError?
    @State private var zoom=0.8
    init(tile:Tile) {
        self.tile=tile
        _session=State(initialValue:tile.showsExample ? CardSamples.source(tile.kind):.init())
    }

    private var repository:Bool {tile.kind == .github || tile.kind == .pulls}
    private var web:Bool {tile.kind == .web}
    private var site:Bool {tile.kind == .uptime}
    private var title:String {
        switch tile.kind {
        case .github:return orbitText("GitHub deposu","GitHub repository")
        case .pulls:return orbitText("Açık PR’lar","Open pull requests")
        case .web:return orbitText("Web görünümü","Web view")
        case .uptime:return orbitText("Site yanıtı","Website response")
        default:return orbitText("Haber akışı","News feed")
        }
    }
    private var action:String {
        switch tile.kind {
        case .web:return orbitText("Sayfayı yükle","Load page")
        case .uptime:return orbitText("İzlemeyi başlat","Start monitoring")
        case .news:return orbitText("Akışı getir","Load feed")
        default:return orbitText("Depoyu getir","Load repository")
        }
    }
    private var disclosure:String {
        switch tile.kind {
        case .github,.pulls:return orbitText("Depo adı GitHub’a gönderilir.","The repository name is sent to GitHub.")
        case .web:return orbitText("Sayfa ve içerik sağlayıcıları IP adresini görebilir.","The page and its content providers can see your IP address.")
        case .uptime:return orbitText("Bu oturumda seçtiğin aralıkla HTTPS HEAD isteği gönderilir.","This session sends HTTPS HEAD requests at the selected interval.")
        default:return orbitText("RSS veya Atom yayıncısı IP adresini görebilir.","The RSS or Atom publisher can see your IP address.")
        }
    }

    var body:some View {
        VStack(alignment:.leading,spacing:11) {
            if session.id==nil {setup}
            else {
                HStack(spacing:7) {
                    Text(repository ? session.source:host).workType(18,WorkInk.white,.bold)
                        .truncationMode(.middle).help(session.source)
                    Spacer(minLength:1)
                    if session.busy {ProgressView().controlSize(.small)}
                    WorkButton(orbitText("Yenile","Refresh"),symbol:"arrow.clockwise",iconOnly:true) {
                        webError=nil
                        session.refresh(web:web)
                    }.disabled(session.busy)
                    WorkButton(site ? orbitText("Durdur","Stop"):orbitText("Kapat","Close"),
                               symbol:site ? "stop.fill":"xmark",iconOnly:!site) {close()}
                }
                if web,let url=try? DevService.endpoint(session.source),let token=session.id {
                    webFace(url,token:token)
                } else if site {
                    DevSiteFace(history:session.history,period:period)
                } else {
                    DevReadout(kind:tile.kind,session:session)
                }
                Spacer(minLength:0)
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        .tint(WorkInk.ice).monospacedDigit()
        .disabled(tile.desktop?.writable==false)
        .inert(tile)
        .onAppear {if !tile.isPreview {text=tile.options["publicSource"] ?? ""}}
        .onChange(of:text){_,_ in validation=nil}
        .onDisappear {close()}
        .onReceive(DistributedNotificationCenter.default().publisher(for:.init("com.apple.screenIsLocked"))){_ in close()}
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)){_ in close()}
        .task(id:session.id) {
            guard !tile.isPreview,!web,let token=session.id else{return}
            let source=session.source,kind=tile.kind
            repeat {
                guard !Task.isCancelled,session.id==token else{return}
                session.begin(token)
                do {
                    let result=try await DevService.load(kind:kind,source:source)
                    guard !Task.isCancelled,session.id==token else{return}
                    session.finish(token,kind:kind,response:result,error:nil,date:.now,period:period)
                } catch {
                    guard !Task.isCancelled,session.id==token else{return}
                    let problem:OrbitNetworkError=error is DevSourceError ? .malformed:.describe(error)
                    session.finish(token,kind:kind,response:nil,error:.init(cause:problem),date:.now,period:period)
                }
                if kind != .uptime {break}
                do {try await Task.sleep(for:.seconds(period*60))}
                catch {return}
            } while !Task.isCancelled && session.id==token
        }
    }

    private var host:String {
        (try? DevService.endpoint(session.source))?.host ?? title
    }
    private var setup:some View {
        VStack(alignment:.leading,spacing:11) {
            HStack(spacing:8) {
                Text(title).workType(22,WorkInk.white,.bold)
                Spacer(minLength:0)
                WorkInputDrawing(kind:tile.kind,height:35)
            }
            Spacer(minLength:0)
            Text(repository ? orbitText("Herkese açık depo","Public repository"):
                    orbitText("Herkese açık adres","Public address")).workType(14,WorkInk.gray)
            HStack(spacing:6) {
                TextField(repository ? orbitText("sahip/depo","owner/repository"):"https://…",text:$text)
                    .textFieldStyle(.roundedBorder).disableAutocorrection(true).widgetInput()
                if tile.options["publicSource"] != nil {
                    WorkButton(orbitText("Adresi unut","Forget address"),symbol:"trash",iconOnly:true) {
                        tile.options.removeValue(forKey:"publicSource")
                        text=""
                        validation=nil
                    }
                }
            }
            if site {
                Picker(orbitText("Aralık","Interval"),selection:$period) {
                    ForEach([1,5,15],id:\.self) {Text(OrbitFormat.current.minutes($0)).tag($0)}
                }.pickerStyle(.segmented)
            }
            if let message=validation?.errorDescription {
                Text(message).font(.callout).foregroundStyle(WorkInk.ember).fixedSize(horizontal:false,vertical:true)
            }
            Text(disclosure+" "+orbitText("Bu Mac’te saklanır. Her açılışta sen başlatırsın.",
                                          "Saved on this Mac. You start it each time."))
                .font(.system(size:13)).foregroundStyle(WorkInk.gray).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:0)
            WorkButton(action,WorkInk.ice,symbol:site ? "play.fill":"arrow.down") {start()}
                .disabled(text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
        }
    }
    @ViewBuilder private func webFace(_ url:URL,token:UUID)->some View {
        if webError != nil {
            Spacer(minLength:0)
            Text(orbitText("Sayfa yüklenemedi.","Couldn’t load the page.")).workType(17,WorkInk.ember)
            WorkButton(orbitText("Tarayıcıda aç","Open in browser"),symbol:"arrow.up.right") {NSWorkspace.shared.open(url)}
        } else {
            Group {
                if tile.isPreview {ExamplePage()}
                else {DevWebPage(url:url,zoom:zoom,error:Binding(get:{webError},set:{if session.id==token {webError=$0}}))}
            }.id(token).clipShape(RoundedRectangle(cornerRadius:12))
            HStack {
                Image(systemName:"textformat.size.smaller")
                WidgetSlider(value:$zoom,in:0.4...1.4,step:0.1).controlSize(.small).accessibilityLabel(orbitText("Ölçek","Zoom"))
                Text(OrbitFormat.current.percent(zoom*100)).workType(13,WorkInk.gray).workReading(zoom)
            }
        }
    }
    private func start() {
        guard !tile.isPreview,session.id==nil else{return}
        let value=text.trimmingCharacters(in:.whitespacesAndNewlines)
        do {
            if repository {_=try DevService.repoName(value)}
            else {_=try DevService.endpoint(value)}
            tile.options["publicSource"]=value
            webError=nil
            validation=nil
            session.start(value,web:web)
        } catch {validation=error as? DevSourceError ?? .invalidURL}
    }
    private func close() {
        session.stop()
        webError=nil
        validation=nil
    }
}

struct DevSiteFace:View {
    let history:DevSiteHistory
    let period:Int
    private var format:OrbitFormat {OrbitFormat.current}
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            if let last=history.latest {
                HStack {
                    Text(orbitText("Son kontrol","Last checked")).workType(14,WorkInk.gray)
                    Spacer()
                    Text(format.time(last.date,seconds:true)).workType(14)
                }
                Text(last.title).workType(42,last.success ? WorkInk.mint:WorkInk.ember,.bold,minimum:0.6)
                if let detail=last.detail {Text(detail).workType(15,WorkInk.gray)}
            } else {Text(orbitText("İlk kontrol bekleniyor","Waiting for the first check")).workType(16,WorkInk.gray)}
            Spacer(minLength:2)
            HStack(spacing:4) {
                ForEach(0..<24,id:\.self) {i in
                    let item=history.samples[i]
                    Group {
                        if let item {
                            if item.success {
                                RoundedRectangle(cornerRadius:3).fill(WorkInk.mint.gradient).frame(height:42)
                            } else {
                                VStack(spacing:4) {
                                    Capsule().fill(item.code==nil ? WorkInk.pink:WorkInk.ember).frame(height:23)
                                    Circle().fill(item.code==nil ? WorkInk.pink:WorkInk.ember).frame(height:8)
                                }
                            }
                        } else {Capsule().fill(WorkInk.track).frame(height:3)}
                    }
                    .frame(maxWidth:.infinity)
                    .workReading(i==23 ? item?.date:nil,numeric:false)
                    .help(item.map{format.time($0.date,seconds:true)+" · "+$0.title} ?? orbitText("Kontrol yok","Not checked"))
                }
            }.frame(height:44)
            HStack {
                Text(orbitText("24 aralık","24 intervals")).workType(13,WorkInk.gray)
                Spacer()
                Text(format.minutes(period)).workType(13,WorkInk.gray)
            }
            if let response=history.lastResponse,history.latest?.code==nil {
                Text(orbitText("Son yanıt","Last response")+" · "+response.title+" · "+format.time(response.date,seconds:true))
                    .workType(13,WorkInk.gray)
            }
        }
    }
}

struct DevReadout:View {
    let kind:Kind
    let session:DevSession
    private var format:OrbitFormat {OrbitFormat.current}
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            if let issue=session.failure {problem(issue)}
            if let result=session.result {
                if let repo=result.repo {
                    HStack(spacing:15) {
                        Label(format.number(Double(repo.stargazers_count),grouping:true),systemImage:"star.fill")
                            .workType(16,WorkInk.gold,.semibold).workReading(repo.stargazers_count)
                        Label(format.number(Double(repo.forks_count),grouping:true),systemImage:"arrow.triangle.branch")
                            .workType(16,WorkInk.ice,.semibold).workReading(repo.forks_count)
                        Spacer(minLength:1)
                        Text(repo.default_branch).workType(14,WorkInk.violet).truncationMode(.middle)
                    }
                } else if let issue=result.metadataError {
                    problem(issue,prefix:orbitText("Özet","Summary"))
                } else if let title=result.feedTitle {
                    Text(title).workType(16,WorkInk.ice,.semibold)
                }
                if let issue=result.listError {
                    problem(issue,prefix:orbitText("Liste","List"))
                } else if result.entries.isEmpty {
                    Text(kind == .pulls ? orbitText("Açık PR yok","No open PRs"):
                            orbitText("İlk sayfada issue yok","No issues on the first page")).workType(15,WorkInk.gray)
                } else {
                    if session.comparison.compared,!session.comparison.added.isEmpty {
                        Text(orbitText("Son bakıştan beri","Since last check")).workType(13,WorkInk.mint)
                    }
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:7) {
                            ForEach(Array(result.entries.enumerated()),id:\.offset){_,item in row(item)}
                        }.padding(.trailing,5)
                    }
                }
                if let date=session.updated {
                    HStack {
                        if kind != .news {Text(orbitText("İlk sayfa","First page")).workType(12,WorkInk.gray)}
                        Spacer()
                        Text(format.time(date,seconds:true)).workType(12,WorkInk.gray)
                    }
                }
            }
        }
    }
    @ViewBuilder private func row(_ item:DevEntry)->some View {
        if let url=item.url {
            Button {
                guard session.result?.entries.contains(item)==true else{return}
                NSWorkspace.shared.open(url)
            } label:{fields(item)}
                .buttonStyle(ClockPressure()).help(url.absoluteString)
        } else {fields(item)}
    }
    private func fields(_ item:DevEntry)->some View {
        VStack(alignment:.leading,spacing:4) {
            HStack {
                Text(item.title).font(.system(size:15,weight:.semibold)).lineLimit(2)
                    .multilineTextAlignment(.leading).foregroundStyle(WorkInk.white)
                    .workReading(item.title,numeric:false)
                Spacer(minLength:4)
                if item.url != nil {Image(systemName:"arrow.up.right").foregroundStyle(WorkInk.ice)}
            }
            if let caption=item.caption {
                HStack {
                    Text(caption).workType(13,WorkInk.gray).workReading(caption,numeric:false)
                    if let id=item.stableID,session.comparison.added.contains(id) {
                        Text(orbitText("Bu listede yeni","New to this list"))
                            .workType(12,WorkInk.mint,.semibold).layoutPriority(1)
                    }
                }
            }
            Divider()
        }.padding(.vertical,3).contentShape(Rectangle())
    }
    private func problem(_ error:DevFailure,prefix:String="")->some View {
        Text((prefix.isEmpty ? "":prefix+" · ")+error.label)
            .font(.system(size:13,weight:.medium)).foregroundStyle(WorkInk.ember)
            .fixedSize(horizontal:false,vertical:true)
    }
}

private struct DevWebPage: NSViewRepresentable {
    let url: URL
    let zoom: Double
    @Binding var error: OrbitNetworkError?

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
        var error: Binding<OrbitNetworkError?>
        init(_ url: URL, error: Binding<OrbitNetworkError?>) { self.url = url; self.error = error }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard action.targetFrame?.isMainFrame == true, action.request.url == url,
                  action.request.httpMethod == "GET", action.navigationType == .other else {
                if action.targetFrame?.isMainFrame == true && action.navigationType == .other {
                    error.wrappedValue = .denied
                }
                decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }
        func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            guard response.isForMainFrame,response.response.url==url,
                  let http=response.response as? HTTPURLResponse,(200...299).contains(http.statusCode),
                  response.canShowMIMEType else {
                if response.isForMainFrame {error.wrappedValue = .connection}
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
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError problem: Error) {
            if (problem as NSError).code != NSURLErrorCancelled { error.wrappedValue = OrbitNetworkError.describe(problem) }
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError problem: Error) {
            error.wrappedValue = OrbitNetworkError.describe(problem)
        }
    }
}
