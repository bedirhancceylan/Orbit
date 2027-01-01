import SwiftUI

/// Asks one website at an interval whether it answers. The person starts it
/// each time. It ends with the card, the screen lock and a change of the user.
struct DevUptimeTile: View {
    @ObservedObject var tile: Tile
    @State private var session: DevSession
    @State private var text = ""
    @State private var period = 5
    @State private var wrong = false

    init(tile: Tile) {
        self.tile = tile
        _session = State(initialValue: tile.showsExample ? CardSamples.source(.uptime) : .init())
    }

    var body: some View {
        Group {
            if session.id == nil { setup } else {
                SiteFace(address: session.source, history: session.history, period: period, busy: session.busy, example: tile.isPreview,
                         refresh: { session.refresh() }, stop: end)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .disabled(tile.desktop?.writable == false).inert(tile)
        .onAppear { if !tile.isPreview { text = tile.options["publicSource"] ?? "" } }
        .onChange(of: text) { _, _ in wrong = false }
        .onDisappear(perform: end)
        .onReceive(DistributedNotificationCenter.default().publisher(for: .init("com.apple.screenIsLocked"))) { _ in end() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidResignActiveNotification)) { _ in end() }
        .task(id: session.id) { await watch() }
        .onChange(of: session.history.latest.map { SiteAnswer($0).word }) { old, new in
            // A check without news is not read aloud.
            guard !tile.isPreview, !tile.covered, old != nil, let new else { return }
            AccessibilityNotification.Announcement(SiteFace.host(session.source) + ", " + new).post()
        }
    }

    private func watch() async {
        guard !tile.isPreview, let token = session.id else { return }
        let source = session.source
        while !Task.isCancelled, session.id == token {
            session.begin(token)
            var answer: DevService.Result?, problem: DevFailure?
            do { answer = try await DevService.load(kind: .uptime, source: source) } catch {
                problem = .init(cause: error is DevSourceError ? .malformed : .describe(error))
            }
            guard !Task.isCancelled, session.id == token else { return }
            session.finish(token, kind: .uptime, response: answer, error: problem, date: .now, period: period)
            do { try await Task.sleep(for: .seconds(period * 60)) } catch { return }
        }
    }

    private func start() {
        guard !tile.isPreview, session.id == nil else { return }
        let address = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (try? DevService.endpoint(address)) != nil else { wrong = true; return }
        tile.options["publicSource"] = address
        wrong = false
        session.start(address)
    }
    private func end() {
        guard !tile.isPreview else { return }
        session.stop()
        wrong = false
    }
    private func forget() {
        tile.options.removeValue(forKey: "publicSource")
        text = ""
        wrong = false
    }

    private var setup: some View {
        WorkIntro(
            art: .drawing(.uptime, active: false), title: orbitText("Site yanıtı", "Website response"),
            text: orbitText("Küçük bir HTTPS isteği gider, sayfa indirilmez. Site IP adresini görür. Adres bu Mac’te kalır, her seferinde sen başlatırsın.",
                            "Sends a small HTTPS request, no page is loaded. The site sees your IP. The address stays on this Mac, you start each time."),
            label: orbitText("Adres ve kontrol aralığı", "Address and interval"),
            error: wrong ? orbitText("https:// ile başlayan, ? ve # içermeyen bir adres yaz", "Enter an https:// address without ? or #") : nil,
            primary: (title: orbitText("Bağlan", "Connect"), symbol: nil, perform: { start() }),
            enabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ) {
            HStack(spacing: 8) {
                WorkField(prompt: "https://…", text: $text, label: orbitText("Kontrol edilecek adres", "Address to check"),
                          clear: tile.options["publicSource"] == nil ? nil : (title: orbitText("Adresi unut", "Forget address"), action: { forget() }), submit: start)
                SiteInterval(period: $period)
            }
        }
    }
}

/// 5 dk with a native menu. It stands beside the address, in the same shape.
private struct SiteInterval: View {
    @Binding var period: Int
    @State private var over = false
    @FocusState private var focused: Bool
    @State private var ring = false
    private let size = CGSize(width: 78, height: WidgetSize.buttonHeight)

    var body: some View {
        Menu {
            ForEach(SiteChecks.periods, id: \.self) { value in
                Toggle(SiteChecks.every(value), isOn: Binding(get: { period == value }, set: { _ in period = value }))
            }
        } label: { Color.clear.frame(width: size.width, height: size.height).contentShape(Rectangle()) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: size.width, height: size.height)
            .focused($focused).keyboardMark($ring, focused: focused)
            .overlay {
                HStack(spacing: 5) {
                    Text(OrbitFormat.current.minutes(period))
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                }.workType(13, WorkInk.white, .semibold).frame(width: size.width, height: size.height)
                    .background(over ? WorkInk.track : WorkInk.plate, in: Capsule())
                    .overlay { Capsule().strokeBorder(WorkInk.ice, lineWidth: 2).opacity(ring ? 1 : 0) }
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            .widgetInput().onHover { over = $0 }
            .accessibilityLabel(orbitText("Kontrol aralığı", "Check every")).accessibilityValue(SiteChecks.every(period))
            .help(orbitText("Kontrol aralığı", "Check every") + " · " + OrbitFormat.current.minutes(period))
    }
}

/// Does the site answer? The word comes first, the time of each answer below it.
struct SiteFace: View {
    let address: String
    let history: DevSiteHistory
    let period: Int
    var busy = false
    var example = false
    var now = Date.now
    /// One check of the chart, chosen with the pointer, the keyboard or VoiceOver.
    @State var pointed: Int? = nil
    let refresh: () -> Void
    let stop: () -> Void

    static func host(_ address: String) -> String { (try? DevService.endpoint(address))?.host ?? address }

    var body: some View {
        let checks = SiteChecks(history), answer = history.latest.map(SiteAnswer.init)
        VStack(alignment: .leading, spacing: 0) {
            WorkHeader(Self.host(address), middle: true, hint: address) {
                WorkButton(orbitText("Şimdi kontrol et", "Check now"), symbol: "arrow.clockwise", iconOnly: true, size: .regular, busy: busy, action: refresh)
                WorkButton(orbitText("İzlemeyi durdur", "Stop monitoring"), symbol: "stop.fill", iconOnly: true, size: .regular, action: stop)
            }
            VStack(alignment: .leading, spacing: 2) {
                let word = answer?.word ?? orbitText("Kontrol ediliyor…", "Checking…")
                Text(verbatim: word).clockType(28, color(answer), minimum: 1).workReading(word, numeric: false).frame(height: 38)
                Text(verbatim: answer?.detail(good: checks.lastGood, now: now) ?? "").workType(13, WorkInk.gray, minimum: 0.9).monospacedDigit().frame(height: 18)
            }.accessibilityElement(children: .combine).padding(.top, 10)
            HStack {
                Text(orbitText("Yanıt süresi", "Response time")).workType(12, WorkInk.white, .semibold)
                Spacer(minLength: 8)
                if let usual = checks.usual.map(SiteAnswer.duration) { Text(orbitText("Genelde \(usual)", "Usually \(usual)")).workType(12, WorkInk.gray).monospacedDigit() }
            }.frame(height: 16).padding(.top, 14).accessibilityHidden(true)
            SiteChart(checks: checks, grows: !example, pointed: $pointed).frame(height: 98).padding(.top, 4)
            axis(checks).frame(height: 16).padding(.top, 6).accessibilityHidden(true)
            Spacer(minLength: 0)
            HStack {
                Text(verbatim: checks.summary).workType(13, WorkInk.white, .semibold).monospacedDigit()
                Spacer(minLength: 8)
                Text(verbatim: SiteChecks.every(period)).workType(12, WorkInk.gray).monospacedDigit()
            }.frame(height: 20)
        }
    }

    private func color(_ answer: SiteAnswer?) -> Color {
        switch answer?.tone {
        case .good: return WorkInk.mint
        case .caution: return WorkInk.gold
        case .bad: return WorkInk.ember
        case .unchecked, nil: return WorkInk.gray
        }
    }

    /// What the chart covers. A chosen bar takes the place of the line.
    @ViewBuilder private func axis(_ checks: SiteChecks) -> some View {
        if let pointed, checks.samples.indices.contains(pointed) {
            Text(verbatim: checks.samples[pointed].map { SiteAnswer($0).brief() } ?? orbitText("Bu aralıkta kontrol yok", "Not checked in this interval"))
                .workType(12, WorkInk.white, .semibold).monospacedDigit().frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack {
                Text(verbatim: SiteChecks.start(period))
                Spacer(minLength: 8)
                Text(verbatim: WorkAge(kind: .checked, date: history.latest?.date, example: example).text(now))
            }.workType(11, WorkInk.gray).monospacedDigit()
        }
    }
}

/// 24 intervals from left to right. The height of a bar is the time the site took.
private struct SiteChart: View {
    let checks: SiteChecks
    /// False for an example, which never moves by itself.
    let grows: Bool
    @Binding var pointed: Int?
    @State private var keyboard = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: SiteChecks.gap) {
            ForEach(checks.samples.indices, id: \.self) { slot in
                let sample = checks.samples[slot], newest = slot == checks.samples.count - 1
                SiteBar(answer: sample.map(SiteAnswer.init), height: checks.height(sample?.latency ?? 0), bright: newest || slot == pointed, grows: newest && grows)
                    // A bar only moves to its next place. The newest one is a new view and grows.
                    .id(newest ? sample?.date : nil)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).contentShape(Rectangle())
        .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2).padding(-6).opacity(keyboard ? 1 : 0).allowsHitTesting(false) }
        .onContinuousHover { phase in
            switch phase {
            case .active(let point): pointed = SiteChecks.slot(at: point.x)
            case .ended: pointed = nil
            }
        }
        .focusable().focusEffectDisabled().focused($focused).takesKeys($focused)
        .onChange(of: focused) { _, now in
            // The first control of a window that becomes active is not a choice of the person.
            let event = NSApp?.currentEvent
            keyboard = now && event?.type == .keyDown && event?.keyCode == 48
            pointed = keyboard ? checks.step(from: nil, by: 0) : nil
        }
        .onKeyPress(.leftArrow) { move(-1) }
        .onKeyPress(.rightArrow) { move(1) }
        .onKeyPress(.escape) {
            guard keyboard else { return .ignored }
            focused = false
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(orbitText("Son 24 aralık", "Last 24 intervals")).accessibilityValue(spoken)
        .accessibilityAdjustableAction { way in pointed = checks.step(from: pointed, by: way == .decrement ? -1 : 1) }
    }

    private func move(_ way: Int) -> KeyPress.Result {
        keyboard = true
        pointed = checks.step(from: pointed, by: way)
        return .handled
    }
    private var spoken: String {
        if let pointed, let sample = checks.samples[pointed] { return SiteAnswer(sample).brief() }
        let usual = checks.usual.map { orbitText("genelde \($0) milisaniye", "usually \($0) milliseconds") }
        return [checks.summary, usual ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

private struct SiteBar: View {
    let answer: SiteAnswer?
    let height: CGFloat
    let bright: Bool
    @State private var grown: Bool
    @Environment(\.workStill) private var still
    private let width = SiteChecks.barWidth

    init(answer: SiteAnswer?, height: CGFloat, bright: Bool, grows: Bool) {
        self.answer = answer
        self.height = height
        self.bright = bright
        _grown = State(initialValue: !grows)
    }

    var body: some View {
        mark.onAppear {
            guard !grown else { return }
            withAnimation(still ? nil : .easeOut(duration: 0.18)) { grown = true }
        }
    }
    @ViewBuilder private var mark: some View {
        switch answer?.tone {
        case nil: Capsule().fill(WorkInk.track).frame(width: width, height: 3)
        case .good:
            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(WorkInk.mint.opacity(bright ? 1 : 0.62)).frame(width: width, height: grown ? height : 0)
        // Nothing was asked, so there is no mark of a failure either.
        case .unchecked: Capsule().strokeBorder(WorkInk.gray, lineWidth: 1.5).frame(width: width, height: 27)
        case .caution, .bad:
            VStack(spacing: 4) {
                Capsule().frame(width: width, height: 27)
                Circle().frame(width: width, height: width)
            }.foregroundStyle(answer?.tone == .bad ? WorkInk.ember : WorkInk.gold).opacity(grown ? 1 : 0)
        }
    }
}
