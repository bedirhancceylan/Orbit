import SwiftUI

/// Panel 27. My status and my total for today, then my friends or the last week.
struct FriendsFace: View {
    @ObservedObject var tile: Tile
    var body: some View {
        Group {
            if !tile.isPreview, let desk = tile.desktop {
                StudyStatusCard(model: desk.social, circle: desk.social.circle, focus: desk.focus, desk: desk)
            } else {
                StudyStatusFace(status: .example)
            }
        }.padding(WidgetSize.inset).allowsHitTesting(!tile.isPreview).workMotion(tile)
    }
}

private struct StudyStatusCard: View {
    @ObservedObject var model: Community
    @ObservedObject var circle: OrbitPeerCircle
    @ObservedObject var focus: FocusStore
    let desk: Desktop
    @State private var visible = false
    @State private var previousOrder: [String] = []

    var body: some View {
        let seconds = model.localSeconds, studying = model.localState == .study
        // Seconds count only in the first minute. Later the face changes with the minute.
        TimelineView(StudyTicks(live: visible, seconds: seconds, counting: studying)) { _ in
            StudyStatusFace(status: status, circle: circle, actions: .init(
                timer: { if let active = model.currentCounter, let tile = desk.item(active.id) { desk.show(tile) } },
                history: { desk.showFocusHistory() }, account: { desk.showCommunity() }))
        }
        .background { MeterVisibility(visible: $visible) }
        .onChange(of: model.friends.map(\.id), initial: true) { _, _ in
            previousOrder = CircleOrder.rows(model.friends, after: previousOrder).map(\.id)
        }
        .onDisappear { previousOrder.removeAll() }
    }

    private var status: StudyStatus {
        var status = StudyStatus()
        if let counter = model.currentCounter, desk.item(counter.id) != nil {
            status.own = model.localState == .study ? .study : model.localState == .rest ? .rest : .paused
        }
        status.total = model.localSeconds
        status.people = StudyStatus.people(circle.people, model.friends, after: previousOrder, stale: model.offline)
        status.allowed = circle.allowed
        status.offline = !circle.people.isEmpty && (circle.offline || (!circle.connected && circle.issue == .disconnected))
        if model.origin != nil { status.server = .init(sharing: model.sharing, offline: model.offline) }
        status.requests = model.incoming
        if status.showsWeek {
            let week = focus.week(containing: focus.now())
            status.zone = focus.archive.calendar.timeZone
            status.days = week.dates.map { day in
                .init(date: day, seconds: Int(focus.day(day).values.reduce(0, +)), today: day == week.today)
            }
        }
        return status
    }
}

/// Redraws when the shown number can change, never while the card is hidden.
struct StudyTicks: TimelineSchedule, Equatable {
    let live: Bool
    /// The total at the moment when the schedule is made.
    let seconds: Int
    let counting: Bool

    func entries(from start: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        guard live else { return AnySequence(CollectionOfOne(start)) }
        guard counting else { return AnySequence(sequence(first: start) { $0 + 60 }) }
        let known = max(0, seconds)
        return AnySequence(sequence(state: 0) { (passed: inout Int) -> Date? in
            defer { passed += known + passed < 60 ? 1 : 60 - (known + passed) % 60 }
            return start + Double(passed)
        })
    }
}

/// What the parts of the card open. Without actions it is a picture.
struct StudyStatusActions {
    var timer: () -> Void = {}
    var history: () -> Void = {}
    var account: () -> Void = {}
}

struct StudyStatusFace: View {
    let status: StudyStatus
    /// Nil in the catalog. The pane for paired friends needs it.
    var circle: OrbitPeerCircle?
    var actions = StudyStatusActions()
    @State var page = 0
    @State private var managing = false
    @State private var opener: Control?
    @State private var overStatus = false
    @State private var overTotal = false
    @State private var overWeek = false
    @State private var overFoot = false
    @FocusState private var focused: Control?
    @Environment(\.workStill) private var still
    private enum Control: Hashable { case person(String), foot }

    var body: some View {
        let people = status.visible(page)
        ZStack(alignment: .topLeading) {
            own
            total.padding(.top, 34)
            if status.people.isEmpty {
                week(barHeight: 76).padding(.top, 114)
            } else {
                VStack(spacing: 0) {
                    ForEach(people) { person in
                        row(person, line: person.id != people.last?.id).transition(.opacity)
                    }
                }
                .padding(.top, 112)
                .animation(still ? nil : .easeOut(duration: 0.18), value: people.map(\.id))
                if status.showsWeek { week(barHeight: 34).padding(.top, status.showsBars ? 168 : 212) }
            }
            foot.padding(.top, 256)
        }
        .frame(width: WidgetSize.square.content.width, height: WidgetSize.square.content.height, alignment: .topLeading)
        .buttonStyle(ClockPressure())
        .onChange(of: managing) { _, open in
            guard !open else { return }
            focused = opener
            opener = nil
        }
        .onChange(of: status.pages) { _, pages in page = min(page, pages - 1) }
    }

    private func manage(_ control: Control) {
        guard circle != nil else { return }
        opener = control
        managing = true
    }

    // MARK: Me

    private var tint: Color {
        switch status.own {
        case .study: return WorkInk.mint
        case .rest: return WorkInk.gold
        case .none, .paused: return WorkInk.gray
        }
    }

    private var own: some View {
        HStack(spacing: 8) {
            if status.own == .none {
                state.help(orbitText("Bir sayaç başlattığında durumun burada görünür.", "Start a timer to show your status here."))
                    .accessibilityElement(children: .combine)
            } else {
                Button(action: actions.timer) { state }.onHover { overStatus = $0 }
                    .help(orbitText("Sayacı aç", "Open timer")).accessibilityLabel(status.status).accessibilityHint(orbitText("Sayacı aç", "Open timer"))
            }
            Spacer(minLength: 0)
            if let server = status.server {
                let title = orbitText("Özel sunucu ve hesap", "Private server and account")
                WorkButton(title, symbol: server.sharing ? "dot.radiowaves.left.and.right" : "lock.fill", iconOnly: true, size: .regular,
                           hint: title + " · " + (server.offline ? orbitText("Bağlantı yok", "Offline") : server.sharing ? orbitText("Paylaşılıyor", "Sharing") : orbitText("Özel", "Private")),
                           action: actions.account)
            }
        }.frame(height: 32)
    }
    private var state: some View {
        HStack(spacing: 8) {
            Circle().fill(tint).frame(width: 10, height: 10)
            Text(verbatim: status.status).workType(15, tint, .semibold).workReading(status.status, numeric: false)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(WorkInk.gray)
                .opacity(overStatus && status.own != .none ? 1 : 0).accessibilityHidden(true)
        }.frame(height: 30).contentShape(Rectangle()).workChange(status.own)
    }

    private var total: some View {
        let caption = orbitText("Bugün · Tüm sayaçlar", "Today · All timers"), value = FriendState.duration(status.total)
        return Button(action: actions.history) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: value).clockType(40, WorkInk.white, .semibold, minimum: 0.7).workReading(value).frame(height: 48)
                Text(verbatim: caption).workType(13, WorkInk.gray).frame(height: 18)
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .workHover($overTotal).help(orbitText("Günlük çalışma", "Study history"))
        .accessibilityLabel(caption).accessibilityValue(OrbitFormat.current.spoken(minutes: status.total / 60))
        .accessibilityHint(orbitText("Günlük çalışma", "Study history"))
    }

    // MARK: Week

    private func week(barHeight: CGFloat) -> some View {
        let top = status.days.map(\.seconds).max() ?? 0
        return Button(action: actions.history) {
            VStack(spacing: 0) {
                HStack {
                    Text(orbitText("Ders Odak · Son 7 gün", "Study Focus · Last 7 days")).workType(13, WorkInk.gray)
                    Spacer(minLength: 10)
                    Text(verbatim: StudyStatus.duration(status.week)).workType(13, WorkInk.white, .semibold).monospacedDigit().fixedSize()
                }.frame(height: 22)
                if status.showsBars {
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(status.days, id: \.date) { day in
                            VStack(spacing: 4) {
                                bar(day, top: top, room: barHeight)
                                Text(verbatim: name(day.date, "EEE")).workType(11, day.today ? WorkInk.white : WorkInk.gray, minimum: 0.9).frame(height: 14)
                            }.frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.top, 4).animation(still ? nil : .easeOut(duration: 0.25), value: status.days)
                }
            }.contentShape(Rectangle())
        }
        .workHover($overWeek).help(orbitText("Günlük çalışma", "Study history"))
        .accessibilityLabel(orbitText("Ders Odak · Son 7 gün", "Study Focus · Last 7 days")).accessibilityValue(spokenWeek)
        .accessibilityHint(orbitText("Günlük çalışma", "Study history"))
    }
    /// A day without study is a line. It never looks like a small amount.
    private func bar(_ day: StudyStatus.Day, top: Int, room: CGFloat) -> some View {
        let empty = day.seconds == 0
        let height: CGFloat = empty ? 3 : max(6, room * CGFloat(day.seconds) / CGFloat(max(1, top)))
        let ink: Color = empty ? WorkInk.track : day.today ? WorkInk.ice : WorkInk.ice.opacity(0.45)
        return RoundedRectangle(cornerRadius: empty ? 1.5 : 8, style: .continuous).fill(ink)
            .frame(width: 28, height: height).frame(height: room, alignment: .bottom)
    }
    private func name(_ day: Date, _ template: String) -> String { OrbitFormat.current.date(day, zone: status.zone, template: template) }
    private var spokenWeek: String {
        let format = OrbitFormat.current, sum = format.spoken(minutes: status.week / 60)
        guard status.showsBars else { return sum }
        return ([sum] + status.days.map { name($0.date, "EEEE") + " " + format.spoken(minutes: $0.seconds / 60) }).joined(separator: ", ")
    }

    // MARK: Friends

    private func row(_ person: StudyStatus.Person, line: Bool) -> some View {
        Button { if person.hosted { actions.account() } else { manage(.person(person.id)) } } label: {
            StudyStatusRow(person: person).overlay(alignment: .bottomTrailing) {
                if line { Rectangle().fill(WorkInk.track).frame(width: 244, height: 1) }
            }
        }
        .focused($focused, equals: .person(person.id))
        .help(person.name).accessibilityLabel(person.spoken)
        .accessibilityHint(person.hosted ? orbitText("Özel sunucu ve hesap", "Private server and account") : orbitText("Arkadaşlarını yönet", "Manage friends"))
    }

    @ViewBuilder private var foot: some View {
        HStack(spacing: 10) {
            if status.people.isEmpty {
                let asks = status.requests > 0
                Button { if asks { actions.account() } else { manage(.foot) } } label: {
                    footLabel.frame(maxWidth: .infinity).frame(height: 32).background(overFoot ? WorkInk.track : WorkInk.plate, in: Capsule()).contentShape(Capsule())
                }.modifier(footButton)
            } else {
                Button { if footOpensAccount { actions.account() } else { manage(.foot) } } label: { footLabel.frame(height: 32).contentShape(Rectangle()) }
                    .modifier(footButton)
                Spacer(minLength: 0)
                WorkPager(page: $page.animation(still ? nil : .easeOut(duration: 0.18)), count: status.pages)
            }
        }.frame(height: 32)
    }
    private var footOpensAccount: Bool {
        switch status.foot {
        case .requests: return true
        case .sharing(_, _, let hosted): return hosted
        case .offline: return !status.offline
        case .add: return false
        }
    }
    private var footButton: FootButton {
        let hint = footOpensAccount ? orbitText("Özel sunucu ve hesap", "Private server and account") : orbitText("Arkadaşlarını yönet", "Manage friends")
        return FootButton(over: $overFoot, managing: $managing, circle: circle, hint: hint, focused: $focused, control: .foot)
    }
    private var footLabel: some View {
        let symbol: String, text: String, ink: Color
        switch status.foot {
        case .add: (symbol, text, ink) = ("person.badge.plus", orbitText("Arkadaş ekle", "Add friend"), WorkInk.white)
        case .requests(let count): (symbol, text, ink) = ("person.badge.plus", orbitText("\(count) istek", count == 1 ? "1 request" : "\(count) requests"), WorkInk.white)
        case .offline: (symbol, text, ink) = ("wifi.slash", orbitText("Bağlantı yok · Yeniden deneniyor", "Offline · Retrying"), WorkInk.gold)
        case .sharing(let words, let on, _): (symbol, text, ink) = (on ? "person.2.fill" : "lock.fill", words, on ? WorkInk.mint : WorkInk.gray)
        }
        return HStack(spacing: 6) {
            Image(systemName: symbol)
            Text(verbatim: text).lineLimit(1).minimumScaleFactor(0.9)
        }.font(.system(size: 13, weight: .semibold)).foregroundStyle(ink)
    }

    /// The pane for paired friends opens from the foot, wherever it was asked for.
    private struct FootButton: ViewModifier {
        @Binding var over: Bool
        @Binding var managing: Bool
        let circle: OrbitPeerCircle?
        let hint: String
        let focused: FocusState<Control?>.Binding
        let control: Control
        func body(content: Content) -> some View {
            content.focused(focused, equals: control).onHover { over = $0 }.help(hint).accessibilityHint(hint)
                .popover(isPresented: $managing) {
                    if let circle { OrbitPeerPane(circle: circle) { managing = false } }
                }
        }
    }
}

/// One friend: the sign, the name, the status and a daily total if there is one.
private struct StudyStatusRow: View {
    let person: StudyStatus.Person
    @State private var over = false
    private static let nobody = UUID()
    private var ink: Color {
        if person.stale { return WorkInk.gray }
        return person.state == .study ? WorkInk.mint : person.state == .rest ? WorkInk.gold : WorkInk.gray
    }

    var body: some View {
        let state: OrbitPeerCircle.Kind? = person.stale ? nil : person.state == .study ? .study : person.state == .rest ? .rest : nil
        HStack(spacing: 12) {
            OrbitPeerGlyph(person: .init(id: Self.nobody, alias: "", sharing: false, status: state), side: 32)
            Text(verbatim: person.name).workType(15, WorkInk.white, .semibold, minimum: 1).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 1) {
                Text(verbatim: person.label).workType(13, ink).workReading(person.label, numeric: false)
                if let duration = person.duration { Text(verbatim: duration).workType(12, WorkInk.gray).monospacedDigit() }
            }.fixedSize()
        }
        .opacity(person.stale ? 0.55 : 1).frame(height: 44).contentShape(Rectangle()).workHover($over)
    }
}
