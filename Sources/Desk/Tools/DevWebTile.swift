import SwiftUI

/// One public web page on the desktop. It loads only after a press and again
/// only on request. Lock, sleep and hiding the card close it.
struct DevWebTile: View {
    @ObservedObject var tile: Tile
    @State private var visit: DevWebVisit
    /// The saved address is being changed.
    @State private var typing: Bool
    @State private var draft: String
    @State private var refused: String?
    @State private var notice: WorkNotice?
    /// Percent. A page is shown a little smaller at first, so that it fits.
    @State private var zoom = 80
    /// Names the day of the last load right after midnight too.
    @State private var now = Date.now
    static let zooms = Array(stride(from: 40, through: 140, by: 10))

    /// The states are given only for the pictures of them.
    init(tile: Tile, visit: DevWebVisit? = nil, typing: Bool = false, draft: String = "", refused: String? = nil, notice: WorkNotice? = nil) {
        self.tile = tile
        _visit = State(initialValue: visit ?? (tile.showsExample ? DevWebVisit.sample : DevWebVisit()))
        _typing = State(initialValue: typing)
        _draft = State(initialValue: draft)
        _refused = State(initialValue: refused)
        _notice = State(initialValue: notice)
    }

    private var address: String { tile.options["publicSource"] ?? "" }
    private var loadText: String { orbitText("Sayfayı yükle", "Load page") }
    private var openText: String { orbitText("Tarayıcıda aç", "Open in browser") }
    private var changeText: String { orbitText("Adresi değiştir", "Change address") }
    private var forgetText: String { orbitText("Adresi unut", "Forget address") }

    var body: some View {
        let url = try? DevWebAddress.page(address)
        ZStack {
            if let url, !typing {
                switch visit.phase {
                case .ready: ready(url).transition(.opacity)
                case .failed: failure(url).transition(.opacity)
                case .loading, .loaded, .refreshing, .stale: page(url).transition(.opacity)
                }
            } else {
                setup(saved: url != nil).transition(.opacity)
            }
        }
        .workChange(visit.phase == .ready).workChange(visit.phase == .failed).workChange(typing).workChange(url)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tint(WorkInk.ice).buttonStyle(.borderless)
        .disabled(tile.desktop?.writable == false)
        .inert(tile)
        .onChange(of: draft) { refused = nil }
        .onChange(of: visit.phase) { _, phase in announce(phase) }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in now = .now }
        .workHideSensitive(leave)
        .onDisappear(perform: leave)
    }

    // MARK: The page

    private func page(_ url: URL) -> some View {
        VStack(spacing: 6) {
            WorkHeader(url.host ?? address, detail: status, middle: true, hint: [address, age.help(now)].filter { !$0.isEmpty }.joined(separator: "\n"), notice: $notice) {
                WorkButton(orbitText("Yenile", "Refresh"), symbol: "arrow.clockwise", iconOnly: true, size: .regular, busy: visit.phase == .refreshing) { visit.load() }
                    .keyboardRest(visit.busy, dim: visit.phase == .refreshing ? 1 : 0.42)
                WorkMenu(orbitText("Sayfa seçenekleri", "Page options"), commands(url))
            }
            ZStack {
                WorkInk.plate
                if !visit.shown {
                    VStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(orbitText("Yükleniyor…", "Loading…")).cardText(.label, WorkInk.gray)
                    }.accessibilityHidden(true).transition(.opacity)
                }
                if tile.isPreview {
                    if visit.shown { ExamplePage() }
                } else if let token = visit.token {
                    // The page rises into its frame with its first content.
                    DevWebPage(url: url, zoom: Double(zoom) / 100, token: token, report: receive).takesKeys().opacity(visit.shown ? 1 : 0).offset(y: visit.shown ? 0 : 8)
                }
            }
            .frame(height: 240).clipShape(RoundedRectangle(cornerRadius: WidgetSize.radius - CardLook.inset, style: .continuous)).workChange(visit.shown)
        // The card already leaves 16 points around its content, and the header two above its buttons.
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, CardLook.inset - WidgetSize.inset - 2).frame(maxHeight: .infinity, alignment: .top)
    }
    private var age: WorkAge {
        WorkAge(kind: .loaded, date: visit.loaded, failed: visit.problem != nil, offline: visit.problem?.offline == true, reason: visit.problem?.text, example: visit.example)
    }
    private var status: Text {
        if visit.loaded == nil { return Text(orbitText("Yükleniyor…", "Loading…")) }
        guard age.caution(now) else { return Text(verbatim: age.text(now)) }
        return Text("\(Image(systemName: "exclamationmark.triangle.fill")) \(age.text(now))").foregroundStyle(WorkInk.gold)
    }
    private func commands(_ url: URL) -> [WorkCommand] {
        [
            WorkCommand(orbitText("Ölçek", "Zoom"), children: Self.zooms.map { step in
                WorkCommand(OrbitFormat.current.percent(Double(step)), checked: step == zoom) { zoom = step }
            }),
            WorkCommand(openText, "arrow.up.right") { browse(url) },
            WorkCommand(orbitText("Sayfayı kapat", "Close page"), "xmark", separated: true) { visit.close() },
            WorkCommand(changeText, "pencil") { change() },
            WorkCommand(orbitText("Etkileşimli içerik kapalı. Bazı sayfalar eksik görünebilir.", "Interactive content is off. Some pages may look incomplete."), enabled: false, separated: true),
            WorkCommand(forgetText, "trash", destructive: true, separated: true) { forget() }
        ]
    }

    // MARK: Without a page

    private func ready(_ url: URL) -> some View {
        let path = DevWebAddress.path(url)
        let privacy = orbitText("Sayfa ve içerik sağlayıcıları IP adresini görebilir. Sen başlatmadan yüklenmez.",
                                "The page and its content providers can see your IP address. It loads only when you start it.")
        return WorkIntro(art: .drawing(.web, active: false), title: url.host ?? address, text: path.isEmpty ? privacy : path + "\n" + privacy,
                         primary: (loadText, "arrow.down", { start(address) }),
                         menu: [WorkCommand(changeText, "pencil") { change() }, WorkCommand(forgetText, "trash", destructive: true, separated: true) { forget() }])
            .truncationMode(.middle).help(address)
    }
    private func failure(_ url: URL) -> some View {
        let problem = visit.problem ?? .ended
        var next: WorkIntro<EmptyView>.Command = (title: orbitText("Tekrar dene", "Retry"), symbol: "arrow.clockwise", perform: { visit.load() })
        // The same request would only be redirected again.
        if problem == .redirect { next = (title: changeText, symbol: "pencil", perform: change) }
        return WorkIntro(art: .symbol(problem.offline ? "wifi.slash" : "exclamationmark.triangle", WorkInk.ember),
                         title: orbitText("Sayfa açılmadı", "Couldn’t open the page"), text: (url.host ?? address) + "\n" + problem.text, style: .failure,
                         primary: next,
                         secondary: (openText, "arrow.up.right", { browse(url) }),
                         menu: [WorkCommand(changeText, "pencil") { change() }, WorkCommand(orbitText("Sayfayı kapat", "Close page"), "xmark") { visit.close() },
                                WorkCommand(forgetText, "trash", destructive: true, separated: true) { forget() }])
            .help(address)
    }
    /// The first address, or another one in the place of the saved one.
    private func setup(saved: Bool) -> some View {
        let back: WorkIntro<EmptyView>.Command = (title: orbitText("Vazgeç", "Cancel"), symbol: nil, perform: endTyping)
        return WorkIntro(art: .drawing(.web, active: false), title: orbitText("Web sayfası", "Web page"),
                  text: orbitText("Sayfa ve içerik sağlayıcıları IP adresini görebilir. Adres bu Mac’te saklanır.",
                                  "The page and its content providers can see your IP address. The address is saved on this Mac."),
                  label: orbitText("Herkese açık bir https:// adresi yapıştır.", "Paste a public https:// address."), error: refused,
                  primary: (loadText, "arrow.down", { start(draft) }), enabled: !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  secondary: saved ? back : nil) {
            if saved {
                WorkTypingField(prompt: "https://…", text: $draft, clear: (forgetText, forget), submit: { start(draft) }, cancel: endTyping)
            } else {
                WorkField(prompt: "https://…", text: $draft, submit: { start(draft) })
            }
        }
        .help(refused == nil ? "" : DevSourceError.invalidURL.errorDescription ?? "")
        .overlay(alignment: .top) {
            // There is no header here, so the way back to the address lies on the picture.
            if let notice {
                WorkNoticeLine(notice: notice) { self.notice = nil }.padding(.leading, 14).padding(.trailing, 6).frame(height: 44)
                    .background(WorkInk.track, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).id(notice.id).transition(.opacity)
            }
        }.workChange(notice?.id)
    }

    // MARK: What a press does

    private func start(_ text: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tile.isPreview, !value.isEmpty, !visit.busy else { return }
        guard (try? DevWebAddress.page(value)) != nil else {
            refused = DevWebAddress.problem(value)
            AccessibilityNotification.Announcement(refused ?? "").post()
            return
        }
        tile.options["publicSource"] = value
        endTyping()
        notice = nil
        visit.close()
        visit.load()
    }
    private func change() {
        guard !tile.isPreview else { return }
        visit.close()
        draft = address
        typing = true
    }
    private func endTyping() {
        typing = false
        draft = ""
        refused = nil
    }
    private func forget() {
        let old = address
        guard !tile.isPreview, !old.isEmpty else { return }
        visit.close()
        endTyping()
        tile.options.removeValue(forKey: "publicSource")
        notice = .undo(orbitText("Adres unutuldu", "Address forgotten")) { tile.options["publicSource"] = old }
    }
    private func browse(_ url: URL) {
        if !tile.isPreview { NSWorkspace.shared.open(url) }
    }
    private func receive(_ id: UUID, _ answer: DevWebPage.Answer) {
        let moment = Date.now
        now = moment
        switch answer {
        case .appeared: visit.appeared(id)
        case .finished: visit.finished(id, at: moment)
        case .failed(let problem): visit.failed(id, problem)
        case .redirected: visit.redirected(id, at: moment)
        case .ended: visit.ended(id)
        }
    }
    private func announce(_ phase: DevWebVisit.Phase) {
        guard !tile.isPreview, !tile.covered else { return }
        switch phase {
        case .loaded: AccessibilityNotification.Announcement(age.text(now)).post()
        case .stale: AccessibilityNotification.Announcement([age.text(now), visit.problem?.text].compactMap(\.self).joined(separator: ". ")).post()
        case .failed: AccessibilityNotification.Announcement([orbitText("Sayfa açılmadı", "Couldn’t open the page"), visit.problem?.text].compactMap(\.self).joined(separator: ". ")).post()
        case .ready, .loading, .refreshing: break
        }
    }
    private func leave() {
        guard !tile.isPreview else { return }
        visit.close()
        endTyping()
        notice = nil
    }
}
