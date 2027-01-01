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

/// Does the site answer, and how fast? Below it stand the checks of the last intervals.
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

    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let checks = SiteChecks(history), answer = history.latest.map(SiteAnswer.init)
        Arriving(ready: answer != nil) { run in
            VStack(alignment: .leading, spacing: 0) {
                WorkHeader(Self.host(address), middle: true, hint: address) {
                    WorkButton(orbitText("Şimdi kontrol et", "Check now"), symbol: "arrow.clockwise", iconOnly: true, size: .regular, busy: busy, action: refresh)
                    WorkButton(orbitText("İzlemeyi durdur", "Stop monitoring"), symbol: "stop.fill", iconOnly: true, size: .regular, action: stop)
                }
                lead(answer, checks, run).padding(.top, 8)
                HStack(spacing: 8) {
                    Text(orbitText("Yanıt süresi", "Response time")).cardText(.label, WorkInk.gray)
                    Spacer(minLength: 0)
                    if let usual = checks.usual.map({ SiteAnswer.duration($0) }) { Text(orbitText("Genelde \(usual)", "Usually \(usual)")).cardText(.note, WorkInk.gray) }
                }.frame(height: 16).padding(.top, 12).accessibilityHidden(true)
                SiteChart(checks: checks, run: run, pointed: $pointed).frame(height: SiteChecks.room).padding(.top, 4)
                axis(checks).frame(height: 16).padding(.top, 4).accessibilityHidden(true)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Text(verbatim: checks.summary).cardText(.label, WorkInk.white)
                    Spacer(minLength: 0)
                    Text(verbatim: SiteChecks.every(period)).cardText(.note, WorkInk.gray)
                }.frame(height: 20)
            }
        // The card already leaves 16 points around its content.
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, CardLook.inset - WidgetSize.inset)
    }

    /// The time of a good answer is the number of the card. Anything else is a word in its place.
    private func lead(_ answer: SiteAnswer?, _ checks: SiteChecks, _ run: Double) -> some View {
        let word = answer?.word ?? orbitText("Kontrol ediliyor…", "Checking…"), detail = answer?.detail(good: checks.lastGood, now: now) ?? ""
        let time = answer?.tone == .good ? answer?.sample.latency.map { SiteAnswer.figure($0) } : nil
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(verbatim: time == nil ? detail : word).cardText(.label, WorkInk.gray)
                // Draws itself when the site answers again, and leaves with the check after it.
                CheckMark().trim(from: 0, to: checks.recovered ? 1 : 0).stroke(WorkInk.mint, style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 11, height: 9).animation(CardLook.motion(.arrive, reduced: reduced || still)?.delay(0.16), value: checks.recovered)
            }.frame(height: 16)
            ZStack(alignment: .leading) {
                if let time {
                    CardNumber(run: run, value: time.value, unit: time.unit, color: WorkInk.white, quiet: WorkInk.gray) { OrbitFormat.current.number($0, digits: time.digits) }
                        .transition(.opacity)
                } else {
                    Text(verbatim: word).cardText(.figure, color(answer)).id(word).transition(.opacity)
                }
            }.frame(height: 44)
        }
        .animation(CardLook.motion(.change, reduced: reduced || still), value: word)
        .accessibilityElement(children: .ignore).accessibilityLabel([word, detail].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private func color(_ answer: SiteAnswer?) -> Color {
        switch answer?.tone {
        case .good: return WorkInk.white
        case .caution: return WorkInk.gold
        case .bad: return WorkInk.ember
        case .unchecked, nil: return WorkInk.gray
        }
    }

    /// What the chart covers. A chosen bar takes the place of the line.
    @ViewBuilder private func axis(_ checks: SiteChecks) -> some View {
        if let pointed, checks.samples.indices.contains(pointed) {
            Text(verbatim: checks.samples[pointed].map { SiteAnswer($0).brief() } ?? orbitText("Bu aralıkta kontrol yok", "Not checked in this interval"))
                .cardText(.note, WorkInk.white).frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack {
                Text(verbatim: SiteChecks.start(period))
                Spacer(minLength: 8)
                Text(verbatim: WorkAge(kind: .checked, date: history.latest?.date, example: example).text(now))
            }.cardText(.note, WorkInk.gray)
        }
    }
}

/// 24 intervals from left to right. The height of a bar is the time the site took. With a new check every bar moves one
/// place to the left and the new one grows at the right.
private struct SiteChart: View {
    let checks: SiteChecks
    /// Where the arrival of the card stands.
    let run: Double
    @Binding var pointed: Int?
    @State private var keyboard = false
    @FocusState private var focused: Bool
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let places = checks.places, newest = places.last?.sample, good = newest.map { SiteAnswer($0).tone == .good } ?? false
        HStack(alignment: .bottom, spacing: SiteChecks.gap) {
            ForEach(places) { place in
                SiteBar(run: run, slot: place.slot, answer: place.sample.map { SiteAnswer($0) }, height: checks.height(place.sample?.latency ?? 0),
                        bright: place.slot == places.count - 1 || place.slot == pointed)
                    .transition(SiteGrowth())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .overlay(alignment: .trailing) {
            if good {
                NowMark(value: SiteChecks.room - checks.height(newest?.latency ?? 0), color: WorkInk.mint, line: WorkInk.white).opacity(run).transition(.opacity)
            }
        }
        // Another check may come while the bars are still on their way.
        .animation(CardLook.travel(reduced: still || reduced), value: newest?.date)
        .contentShape(Rectangle())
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

/// A new check grows from the ground. One that leaves the chart fades.
private struct SiteGrowth: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content.scaleEffect(x: 1, y: phase == .willAppear ? 0.04 : 1, anchor: .bottom).opacity(phase == .didDisappear ? 0 : 1)
    }
}

private struct SiteBar: View, Animatable {
    var run: Double
    let slot: Int
    let answer: SiteAnswer?
    let height: CGFloat
    /// The newest check, or the chosen one.
    let bright: Bool
    @Environment(\.colorScheme) private var scheme
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }

    var body: some View {
        let width = SiteChecks.barWidth, share = CardArrival.share(run, slot, of: SiteChecks.slots)
        switch answer?.tone {
        case nil: Capsule().fill(WorkInk.track).frame(width: width, height: 3)
        case .good:
            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(bright ? WorkInk.white : SystemPalette(scheme).lilac.opacity(0.5))
                .frame(width: width, height: max(3, height * share))
        // Nothing was asked, so there is no mark of a failure either.
        case .unchecked: Capsule().strokeBorder(WorkInk.gray, lineWidth: 1.5).frame(width: width, height: 27).opacity(share)
        case .caution, .bad:
            VStack(spacing: 4) {
                Capsule().frame(width: width, height: 27)
                Circle().frame(width: width, height: width)
            }.foregroundStyle(answer?.tone == .bad ? WorkInk.ember : WorkInk.gold).opacity(share)
        }
    }
}
