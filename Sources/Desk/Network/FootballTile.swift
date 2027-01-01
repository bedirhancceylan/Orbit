import SwiftUI

/// The matches of one league. The person picks the league and connects.
/// Nothing is sent before that, and a click on a match sends nothing either.
struct FootballTile: View {
    @ObservedObject var tile: Tile
    @State private var session: SourceSession
    @State private var choosing = false
    /// The league of the matches on the card.
    @State private var loaded: String?
    private var code: String { FootballLeague.code(tile.options["query"]) }

    init(tile: Tile, session: SourceSession? = nil) {
        self.tile = tile
        _session = State(initialValue: session ?? SourceSession(example: tile.isPreview ? SourceExamples.reading(.football) : nil))
    }

    var body: some View {
        Group {
            if let reading = session.reading {
                if tile.isPreview { face(reading, now: MatchExamples.now, clock: MatchExamples.clock()) }
                else { TimelineView(.everyMinute) { minute in face(reading, now: minute.date, clock: MatchClock()) } }
            } else { setup }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .disabled(tile.desktop?.writable == false).inert(tile)
        .sourceSession(session, tile, input: code)
        // Another league came from outside, for example with an older layout.
        .onChange(of: code) { _, now in if now != loaded { end() } }
    }

    private func face(_ reading: Reading, now: Date, clock: MatchClock) -> some View {
        FootballFace(matches: reading.matches, code: code, league: reading.display().sub, now: now, read: session.updated, clock: clock,
                     age: { session.age(limit: $0, example: tile.isPreview) }, busy: session.busy, automatic: session.automatic,
                     choosing: $choosing, refresh: { load(code) }) { panel }
    }

    private func load(_ league: String) {
        choosing = false
        if league != code { tile.options["query"] = league }
        // The matches of another league never stand under the new name.
        if league != loaded { session.clear() }
        loaded = league
        session.refresh(.football, league)
    }
    private func end() {
        loaded = nil
        session.clear()
    }

    private var panel: some View {
        FootballPanel(code: code, connected: session.reading != nil, busy: session.busy, automatic: Binding(get: { session.automatic }, set: { session.automatic = $0 }),
                      age: session.age(example: false), issue: session.issue.map(Self.reason), load: load) {
            choosing = false
            end()
        }
    }

    private var setup: some View {
        let empty = Self.isEmpty(session.issue)
        return WorkIntro(
            art: .symbol("soccerball", tile.tint), title: empty ? orbitText("Bu haftada maç yok", "No matches this week") : orbitText("Maçlar", "Football Scores"),
            text: orbitText("Seçtiğin lig kodu OpenLigaDB’ye gönderilir. Bağlantıyı sen başlatırsın.", "The league code is sent to OpenLigaDB. You start the connection."),
            error: empty ? nil : session.issue.map(Self.reason),
            primary: (title: session.issue == nil ? orbitText("Bağlan", "Connect") : orbitText("Tekrar dene", "Retry"), symbol: nil, perform: { load(code) }),
            busy: session.busy
        ) { FootballChoice(code: code, choosing: $choosing) { tile.options["query"] = $0 } panel: { panel }.disabled(session.busy) }
    }

    /// The league exists, but its matchday has no matches. That is an answer, not a failure.
    static func isEmpty(_ issue: SourceIssue?) -> Bool {
        if case .input(.noMatches)? = issue { return true }
        return false
    }
    static func reason(_ issue: SourceIssue) -> String {
        switch issue {
        case .input(.invalidLeague): return orbitText("Bu kodda bir lig bulunamadı.", "No league has this code.")
        case .service(.server), .service(.status): return orbitText("OpenLigaDB şu anda yanıt vermiyor.", "OpenLigaDB is not answering right now.")
        default: return issue.message
        }
    }
}

/// The league before the first connection: three names and the way to a code.
private struct FootballChoice<Panel: View>: View {
    let code: String
    @Binding var choosing: Bool
    let choose: (String) -> Void
    @ViewBuilder let panel: () -> Panel
    private var place: Int { FootballLeague.known.firstIndex { $0.code == code } ?? -1 }
    private var other: String {
        if place >= 0 { return orbitText("Başka lig…", "Another league…") }
        return code.count > 14 ? code : orbitText("Lig kodu · ", "League code · ") + code
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Text(orbitText("Lig seç", "Choose a league")).workType(13, WorkInk.gray)
                Spacer(minLength: 0)
                WorkButton(other, size: .regular, quiet: true) { choosing = true }
                    .popover(isPresented: $choosing, arrowEdge: .bottom, content: panel)
            }.frame(height: 26)
            SystemSegments(FootballLeague.known.map(\.name), selection: Binding(get: { place }, set: { choose(FootballLeague.known[$0].code) }))
                .accessibilityElement(children: .contain).accessibilityLabel(orbitText("Lig", "League"))
        }
    }
}

/// Everything about the source of the card. A new league is asked for only
/// with the button, so each connection stays a decision of the person.
private struct FootballPanel: View {
    let connected: Bool
    let busy: Bool
    @Binding var automatic: Bool
    let age: WorkAge
    let issue: String?
    let load: (String) -> Void
    let close: () -> Void
    /// Empty while a code is typed.
    @State private var pick: String
    @State private var typed: String

    init(code: String, connected: Bool, busy: Bool, automatic: Binding<Bool>, age: WorkAge, issue: String?, load: @escaping (String) -> Void, close: @escaping () -> Void) {
        self.connected = connected
        self.busy = busy
        _automatic = automatic
        self.age = age
        self.issue = issue
        self.load = load
        self.close = close
        let known = FootballLeague.known.contains { $0.code == code }
        _pick = State(initialValue: known ? code : "")
        _typed = State(initialValue: known ? "" : code)
    }
    private var league: String { pick.isEmpty ? typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() : pick }
    private var valid: Bool { (try? Feed.address(.football, input: league)) != nil }

    var body: some View {
        WorkSourcePanel(title: orbitText("Lig seç", "Choose a league"), automatic: $automatic, connected: connected, age: age, issue: issue, close: close) {
            Picker(orbitText("Lig", "League"), selection: $pick) {
                ForEach(FootballLeague.known) { Text(verbatim: $0.name).tag($0.code) }
                Text(orbitText("Başka lig", "Another league")).tag("")
            }.pickerStyle(.radioGroup).labelsHidden()
            if pick.isEmpty {
                TextField(orbitText("Lig kodu", "League code"), text: $typed).textFieldStyle(.roundedBorder).disableAutocorrection(true).onSubmit(apply)
            }
            Button(connected ? orbitText("Maçları getir", "Get matches") : orbitText("Bağlan", "Connect"), action: apply)
                .keyboardShortcut(.defaultAction).disabled(!valid || busy)
        }.tint(.blue)
    }
    private func apply() {
        guard valid, !busy else { return }
        load(league)
    }
}

/// One match large, the others in pages of three below it.
struct FootballFace<Panel: View>: View {
    let matches: [LeagueMatch]
    let code: String
    /// The full name of the league, as it came with the matches.
    let league: String
    let now: Date
    let read: Date?
    let clock: MatchClock
    /// The age of the matches for a time after which they are called old.
    let age: (TimeInterval?) -> WorkAge
    var busy = false
    var automatic = false
    @Binding var choosing: Bool
    let refresh: () -> Void
    @ViewBuilder let panel: () -> Panel
    @State private var chosen: MatchKey?
    /// Nil follows the large match.
    @State private var page: Int?
    @State private var notice: WorkNotice?
    /// Where the next page of the table comes from.
    @State private var way = PageWay()
    @Namespace private var plates
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var quiet: Bool { still || reduced }
    /// What a key did is there at once.
    private var keys: Bool { NSApp?.currentEvent?.type == .keyDown }

    init(matches: [LeagueMatch], code: String, league: String, now: Date, read: Date?, clock: MatchClock, age: @escaping (TimeInterval?) -> WorkAge,
         busy: Bool = false, automatic: Bool = false, choosing: Binding<Bool>, chosen: MatchKey? = nil, page: Int? = nil, refresh: @escaping () -> Void,
         @ViewBuilder panel: @escaping () -> Panel) {
        self.matches = matches
        self.code = code
        self.league = league
        self.now = now
        self.read = read
        self.clock = clock
        self.age = age
        self.busy = busy
        self.automatic = automatic
        _choosing = choosing
        self.refresh = refresh
        self.panel = panel
        _chosen = State(initialValue: chosen)
        _page = State(initialValue: page)
    }

    var body: some View {
        Arriving(ready: !matches.isEmpty) { run in
            VStack(alignment: .leading, spacing: 0) {
                header
                if let index = FootballTable.main(matches, chosen: chosen, now: now, read: read) {
                    let match = matches[index], alone = matches.count == 1
                    ZStack(alignment: .topLeading) {
                        FootballScore(match: match, phase: match.phase(now: now, read: read), now: now, clock: clock)
                            .id(match.key).transition(.opacity)
                    }
                    .animation(keys ? nil : CardLook.motion(.change, reduced: quiet), value: match.key)
                    .sourceArrival(run, 0, of: FootballTable.rows + 1).padding(.top, alone ? 60 : 16)
                    if !alone { table(index, run) }
                }
                Spacer(minLength: 0)
                // The licence asks for the source next to the data. An example has none.
                if !age(nil).example {
                    SourceAttribution(credit: .football, hasResult: false, close: {}, open: follow).frame(height: 22)
                }
            }
        // The card already leaves 16 points around its content, and the header two above its button.
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, CardLook.inset - WidgetSize.inset - 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        // A score of a match in progress is old much sooner than a final one.
        let running = matches.contains { FootballTable.runs($0, now: now, read: read) }
        let age = self.age(running ? 1200 : nil), caution = age.caution(now), title = FootballLeague.title(code, name: league)
        let day = FootballTable.matchday(matches).map { orbitText("\($0). hafta", "Matchday \($0)") }
        let detail = [caution ? nil : day, age.text(now)].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
        let hint = [league.isEmpty ? title : league, age.help(now), orbitText("Ligi değiştir", "Change league")].filter { !$0.isEmpty }.joined(separator: "\n")
        return WorkHeader(title, detail: Text(verbatim: detail).foregroundStyle(caution ? WorkInk.gold : WorkInk.gray), hint: hint, open: { choosing = true }, notice: $notice) {
            WorkButton(orbitText("Yenile", "Refresh"), symbol: "arrow.clockwise", iconOnly: true, size: .regular, busy: busy, automatic: automatic, action: refresh)
        }.popover(isPresented: $choosing, arrowEdge: .bottom, content: panel)
    }

    private func table(_ index: Int, _ run: Double) -> some View {
        let pages = FootballTable.pages(matches.count)
        let shown = min(page ?? FootballTable.page(of: index), pages - 1)
        return VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(WorkInk.track).frame(height: 1)
            HStack {
                Text(orbitText("Tüm maçlar", "All matches")).cardText(.label, WorkInk.gray).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                WorkPager(page: Binding(get: { shown }, set: { next in
                    way.side = FootballTable.side(from: shown, to: next, of: pages)
                    page = next
                }), count: pages)
            }.frame(height: 20).padding(.top, 4).padding(.bottom, 2)
            ZStack(alignment: .top) {
                VStack(spacing: 1) {
                    ForEach(FootballTable.range(shown, of: matches.count), id: \.self) { i in
                        FootballRow(match: matches[i], phase: matches[i].phase(now: now, read: read), clock: clock, selected: i == index, plates: plates) {
                            page = shown
                            chosen = matches[i].key
                        }.sourceArrival(run, i % FootballTable.rows + 1, of: FootballTable.rows + 1)
                    }
                }.id(shown).transition(PagePassage(way: way))
            }.frame(height: 86, alignment: .top)
                // The plate of the chosen match slides, and a page follows the way of the pointer.
                .animation(keys ? nil : CardLook.travel(reduced: quiet), value: index).animation(keys ? nil : CardLook.travel(reduced: quiet), value: shown)
        }.padding(.top, 7)
    }

    /// The message stands in the header, so the table never moves.
    private func follow(_ url: URL) -> Bool {
        if !NSWorkspace.shared.open(url) { notice = .failed(SourceCredit.failure(english: OrbitLanguage.english)) }
        return true
    }
}

private struct FootballScore: View {
    let match: LeagueMatch
    let phase: MatchPhase
    let now: Date
    let clock: MatchClock

    private var tone: Color {
        switch phase {
        case .live: return WorkInk.mint
        case .upcoming: return WorkInk.white
        case .final, .open: return WorkInk.gray
        case .postponed, .last: return WorkInk.gold
        case .started: return WorkInk.ember
        }
    }
    /// A goal of this side. The losing side turns gray after the final whistle.
    private func color(_ own: Int?, _ other: Int?) -> Color {
        guard phase == .final, let own, let other else { return WorkInk.white }
        return own < other ? WorkInk.gray : WorkInk.white
    }

    var body: some View {
        let kickoff = phase == .upcoming ? match.time : nil
        let goals = kickoff == nil ? match.goals : nil, scored = [.live, .last, .final].contains(phase) ? goals : nil
        let home = color(scored?.home, scored?.away), away = color(scored?.away, scored?.home), room: CGFloat = kickoff == nil ? 236 : 140
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: FootballWords.state(match, phase, now: now, clock: clock)).cardText(.label, tone, minimum: 0.9).frame(height: 16)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    FootballName(name: match.home, short: match.homeShort, size: 15, weight: .semibold, color: home).frame(width: room, height: 30, alignment: .leading)
                    FootballName(name: match.away, short: match.awayShort, size: 15, weight: .semibold, color: away).frame(width: room, height: 30, alignment: .leading)
                }
                Spacer(minLength: 0)
                if let kickoff { start(kickoff) } else {
                    VStack(alignment: .trailing, spacing: 2) {
                        FootballGoals(count: scored?.home, color: home)
                        FootballGoals(count: scored?.away, color: away)
                    }
                }
            }.frame(height: 62)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel(FootballWords.spoken(match, phase, clock: clock))
        .help(FootballWords.help(match, clock: clock))
    }

    private func start(_ time: Date) -> some View {
        let parts = clock.parts(time)
        return VStack(alignment: .trailing, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if parts.first, let half = parts.half { Text(verbatim: half).cardText(.label, WorkInk.gray) }
                Text(verbatim: parts.number).cardText(.figure, WorkInk.white)
                if !parts.first, let half = parts.half { Text(verbatim: half).cardText(.label, WorkInk.gray) }
            }.fixedSize().frame(height: 40)
            Text(orbitText("Başlama · yerel saat", "Kick-off, your time")).cardText(.note, WorkInk.gray).frame(height: 16)
        }.offset(y: -2)
    }
}

/// The goals of one side. Another one rolls in, and for a moment the number stands out.
private struct FootballGoals: View {
    let count: Int?
    let color: Color
    @State private var scored = 0
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        ZStack(alignment: .trailing) {
            if let count {
                CardNumber(value: Double(count), role: .figure, color: color) { OrbitFormat.current.number($0) }.transition(.opacity)
            } else {
                Text(verbatim: "–").cardText(.figure, WorkInk.gray).transition(.opacity)
            }
        }
        .animation(CardLook.motion(.change, reduced: still || reduced), value: count == nil)
        .phaseAnimator([1.0, 1.16], trigger: scored) { number, scale in
            number.scaleEffect(scale, anchor: .trailing)
        } animation: { _ in CardLook.motion(.change, reduced: false) }
        .frame(height: 30)
        // The first score of a match is no goal that somebody could have seen.
        .onChange(of: count) { old, new in
            if let old, let new, new > old, !still, !reduced { scored += 1 }
        }
    }
}

/// The full name, then the short one, and only then a name that is cut.
private struct FootballName: View {
    let name: String
    let short: String?
    let size: CGFloat
    var weight = Font.Weight.medium
    var color = WorkInk.white
    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(verbatim: name)
            if let short { Text(verbatim: short) }
            Text(verbatim: name)
        }.font(.system(size: size, weight: weight)).foregroundStyle(color).lineLimit(1).truncationMode(.tail)
    }
}

/// One match of the table. A click only shows it large.
private struct FootballRow: View {
    let match: LeagueMatch
    let phase: MatchPhase
    let clock: MatchClock
    let selected: Bool
    let plates: Namespace.ID
    let choose: () -> Void
    @State private var over = false
    @FocusState private var focused: Bool
    @State private var ring = false

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 0) {
                FootballName(name: match.home, short: match.homeShort, size: 13).frame(width: 86, alignment: .leading)
                HStack(spacing: 5) {
                    // Without it a running match looks like a finished one.
                    if phase == .live { Circle().fill(WorkInk.mint).frame(width: 5, height: 5) }
                    Text(verbatim: FootballWords.middle(match, phase, clock: clock))
                        .cardText(.label, phase == .postponed ? WorkInk.gold : WorkInk.white, minimum: 0.88)
                }.frame(width: 92)
                FootballName(name: match.away, short: match.awayShort, size: 13).frame(width: 86, alignment: .trailing)
            }.padding(.horizontal, 8).frame(height: 28).contentShape(Rectangle())
        }
        .buttonStyle(ClockPressure()).focused($focused).focusEffectDisabled().keyboardMark($ring, focused: focused)
        .accessibilityLabel(FootballWords.spoken(match, phase, clock: clock)).accessibilityAddTraits(selected ? .isSelected : [])
        .background {
            if selected { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(WorkInk.plate).matchedGeometryEffect(id: "plate", in: plates) }
        }
        .workHover($over, inset: 0, radius: 9)
        .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2).opacity(ring ? 1 : 0).allowsHitTesting(false) }
        .help(FootballWords.help(match, clock: clock))
    }
}
