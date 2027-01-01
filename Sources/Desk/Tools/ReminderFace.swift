import SwiftUI

/// Whether macOS lets Orbit read the lists.
enum ReminderAccess: Equatable { case undecided, granted, denied }

/// The face of the reminders card. It answers what is next and when, with the
/// two actions right below. It reads nothing and saves nothing itself, so every
/// state can be drawn from plain values.
struct ReminderFace: View {
    enum Phase: Equatable { case closed(ReminderAccess), unreadable, open }
    enum Command: Equatable { case connect, settings, refresh, hide, ask(String, ReminderChange), confirm, cancel }

    let phase: Phase
    var items: [WorkReminderItem] = []
    var now = Date.now
    var example = false
    var loading = false
    var question: ReminderQuestion?
    /// Knows whether the text that leaves the stage is a reminder that was just finished.
    var leave = ReminderLeave()
    @Binding var chosen: String?
    @Binding var byPriority: Bool
    @Binding var notice: WorkNotice?
    let act: (Command) -> Void
    @AccessibilityFocusState private var spoken: Bool
    @Environment(\.workStill) private var still
    /// The eye follows a click. What a key did is there at once.
    private var calm: Bool { still || NSApp?.currentEvent?.type == .keyDown }

    var body: some View {
        switch phase {
        case .closed(let access): closed(access)
        case .unreadable: unreadable
        case .open:
            if let stage = ReminderStage(ReminderOrder.sorted(items, byPriority: byPriority), chosen: chosen) { list(stage) } else { empty }
        }
    }

    // MARK: The list

    /// The reminders come with a click on the card, the next one first and then the others as a wave.
    private func list(_ stage: ReminderStage) -> some View {
        let layout = ReminderLayout(count: items.count), places = stage.rows.map(\.id)
        return Arriving(ready: true) { run in
            VStack(alignment: .leading, spacing: 0) {
                header
                stageText(stage).frame(height: layout.stage).workPart(run, 0, of: 5).padding(.vertical, ReminderLayout.gap)
                // A second click on the same place must not meet the next question.
                buttons(stage.item).frame(height: ReminderLayout.button).workPart(run, 1, of: 5).allowsHitTesting(!loading)
                if layout.rows > 0 {
                    Rectangle().fill(WorkInk.track).frame(height: 1).padding(.top, 6).padding(.bottom, 7).accessibilityHidden(true)
                    WorkRows(items: stage.rows, height: ReminderLayout.row, visible: layout.rows) { item in
                        row(item).workPart(run, 2 + (places.firstIndex(of: item.id) ?? 0), of: 5)
                    }.disabled(question != nil)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // The rows make room for one that comes back and close up behind one that goes to the stage.
            .animation(CardLook.travel(reduced: calm), value: places)
        }
        .onChange(of: chosen) { _, _ in spoken = true }
        .onChange(of: question?.id) { _, _ in spoken = true }
    }

    private var header: some View {
        WorkHeader(orbitText("Anımsatıcılar", "Reminders"), detail: count, notice: $notice) {
            if loading { ProgressView().controlSize(.small).frame(width: 16, height: 16) }
            WorkMenu(orbitText("Liste seçenekleri", "List options"), commands)
                .disabled(question != nil).opacity(question == nil ? 1 : 0.42)
        }
    }
    private var count: Text {
        let open = Text(verbatim: orbitText("\(items.count) açık", "\(items.count) open"))
        if example { return open + Text(verbatim: " · " + WorkAge(example: true).text()) }
        let late = items.filter { $0.late(now) }.count
        guard late > 0 else { return open }
        let word = " · " + orbitText("\(late) gecikmiş", "\(late) overdue")
        return open + Text(verbatim: word).fontWeight(.semibold).foregroundStyle(WorkInk.ember)
    }
    private var commands: [WorkCommand] {
        [WorkCommand(orbitText("Tarihe göre sırala", "Sort by due date"), checked: !byPriority) { sort(false) },
         WorkCommand(orbitText("Önceliğe göre sırala", "Sort by priority"), checked: byPriority) { sort(true) },
         WorkCommand(orbitText("Yenile", "Refresh"), "arrow.clockwise", enabled: !loading, separated: true) { act(.refresh) },
         hide]
    }
    private var hide: WorkCommand { WorkCommand(orbitText("Listeyi gizle", "Hide list"), "eye.slash") { act(.hide) } }
    private func sort(_ priority: Bool) {
        byPriority = priority
        // Another order has another first one.
        chosen = nil
    }

    private func stageText(_ stage: ReminderStage) -> some View {
        let words = question.map { ReminderWords($0, now: now) } ?? ReminderWords(stage, byPriority: byPriority, now: now)
        let key = question?.id.uuidString ?? stage.item.id
        let change: Animation? = leave.recent && !calm ? .linear(duration: ReminderPassage.length) : CardLook.motion(.change, reduced: calm)
        return ZStack(alignment: .leading) {
            ReminderText(words: words).frame(maxWidth: .infinity, alignment: .leading).id(key).transition(ReminderPassage(leave: leave, key: key))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle()).animation(change, value: key).help(help(stage.item))
        .accessibilityElement(children: .ignore).accessibilityLabel(words.spoken).accessibilityFocused($spoken)
    }

    @ViewBuilder private func buttons(_ item: WorkReminderItem) -> some View {
        if let question {
            HStack(spacing: 8) {
                ReminderButton(title: orbitText("Vazgeç", "Cancel")) { act(.cancel) }.frame(width: 108).keyboardShortcut(.cancelAction)
                ReminderButton(title: question.change.name, main: true) { act(.confirm) }
            }
        } else if item.readOnly {
            HStack(spacing: 6) {
                Image(systemName: "lock.fill").font(.system(size: 12))
                Text(orbitText("Bu liste değiştirilemiyor.", "This list is read only."))
            }.workType(13, WorkInk.gray).frame(maxWidth: .infinity).accessibilityElement(children: .combine)
        } else {
            HStack(spacing: 8) {
                // It keeps its width when it stands alone. A second click then meets Cancel.
                button(item, .complete, WorkInk.mint).frame(width: 108)
                if ReminderChange.offered(item, now: now).contains(.tomorrow) { button(item, .tomorrow, WorkInk.white) }
                else { Spacer(minLength: 0) }
            }
        }
    }
    private func button(_ item: WorkReminderItem, _ change: ReminderChange, _ tint: Color) -> some View {
        ReminderButton(title: change.name, symbol: change.symbol, tint: tint) { act(.ask(item.id, change)) }
    }

    private func row(_ item: WorkReminderItem) -> some View {
        let due = item.due.flatMap { ReminderDue($0, now: now) }
        let ways: [ReminderChange] = question != nil || loading ? [] : ReminderChange.offered(item, now: now)
        return WorkRow(title: item.title, detail: due?.short, place: .trailing(150), height: ReminderLayout.row, help: help(item),
                       action: (orbitText("Ayrıntıyı göster", "Show details"), { chosen = item.id })) {
            ReminderMark(item: item, late: item.late(now))
        }
        .workCommands(ways.map { change in WorkCommand(change.name, change.symbol) { act(.ask(item.id, change)) } })
    }
    /// The complete title and date, the list and what the marks mean.
    private func help(_ item: WorkReminderItem) -> String {
        let date = item.due.flatMap { WorkReminderPlan.label($0) }
        let when = [item.late(now) ? orbitText("Gecikti", "Overdue") : nil, date].compactMap { $0 }.joined(separator: " · ")
        let priority = item.priority > 0 ? ReminderStage.priority(item.priority) : nil
        let place = [item.list, priority ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        return [item.title, when, place].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    // MARK: Without a list

    private var empty: some View {
        Arriving(ready: true) { run in
            WorkIntro(art: .symbol("checkmark.circle", WorkInk.mint), title: orbitText("Açık anımsatıcı yok", "No open reminders"), text: "", style: .answer,
                      menu: [WorkCommand(orbitText("Yenile", "Refresh"), "arrow.clockwise", enabled: !loading) { act(.refresh) }, hide]).workPart(run, 0, of: 1)
        }
    }
    private var unreadable: some View {
        WorkIntro(art: .symbol("exclamationmark.triangle", WorkInk.ember), title: orbitText("Liste okunamadı", "Couldn’t read the list"),
                  text: orbitText("Anımsatıcılar yanıt vermedi.", "Reminders did not answer."), style: .failure,
                  primary: (orbitText("Tekrar dene", "Retry"), nil, { act(.refresh) }), busy: loading, menu: [hide])
    }
    private func closed(_ access: ReminderAccess) -> some View {
        let title: String, text: String, action: String
        switch access {
        case .undecided:
            title = orbitText("Listelerini burada gör", "See your lists here")
            text = orbitText("Orbit yalnızca istediğinde Anımsatıcılar’ı okur.", "Orbit reads Reminders only when you ask.")
            action = orbitText("Erişim iste", "Request access")
        case .granted:
            title = orbitText("Listen gizli", "Your list is hidden")
            text = orbitText("Kilit veya uykudan sonra liste kapalı kalır.", "The list stays closed after lock or sleep.")
            action = orbitText("Listemi göster", "Show my list")
        case .denied:
            title = orbitText("Anımsatıcılar erişimi kapalı", "Reminders access is off")
            text = orbitText("İzni Sistem Ayarları’ndan açabilirsin.", "You can allow it in System Settings.")
            action = orbitText("Ayarları aç", "Open Settings")
        }
        return WorkIntro(art: .drawing(.reminders, active: false), title: title, text: text,
                         primary: (action, nil, { act(access == .denied ? .settings : .connect) }), busy: loading)
    }
}

/// Remembers which question was saved as finished. The list is read again right after it, so the card cannot tell it from
/// its own values any more while the text still leaves.
final class ReminderLeave {
    private(set) var key: String?
    /// A clock that nobody can set.
    private var moment = -Double.infinity
    func finish(_ question: ReminderQuestion) {
        key = question.id.uuidString
        moment = ProcessInfo.processInfo.systemUptime
    }
    /// The next text waits for the one that leaves with its check.
    var recent: Bool { ProcessInfo.processInfo.systemUptime - moment < ReminderPassage.length }
}

/// One text of the stage follows another. A reminder that was just finished draws its check, leaves with it and then lets
/// the next one in.
struct ReminderPassage: Transition {
    /// For a finished one. The others take the time of every change.
    nonisolated static let length = 0.6
    let leave: ReminderLeave
    /// Of the text that this one moves. Only the question that was saved draws a check.
    let key: String
    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(ReminderMove(value: phase.value, finished: phase == .didDisappear ? leave.key == key : leave.recent))
    }
}

/// `value` is below zero before a text comes and above it after the text has left.
struct ReminderMove: ViewModifier, Animatable {
    var value: Double
    let finished: Bool
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    /// How much of the text and of the check is there. The check is complete before the text begins to go.
    nonisolated static func parts(_ value: Double, finished: Bool) -> (text: Double, check: Double) {
        func share(_ part: Double) -> Double { min(1, max(0, part)) }
        guard finished else { return (share(1 - abs(value)), 0) }
        return value < 0 ? (share(1 + value * 2.5), 0) : (share((0.8 - value) / 0.3), share(value / 0.4))
    }
    func body(content: Content) -> some View {
        let parts = Self.parts(value, finished: finished), way: CGFloat = value < 0 ? 8 : -8
        content.offset(y: way * CGFloat(1 - parts.text)).opacity(parts.text)
            .overlay(alignment: .topTrailing) {
                if parts.check > 0 {
                    CheckMark().trim(from: 0, to: parts.check).stroke(WorkInk.mint, style: .init(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 30, height: 23).padding(.top, 20).padding(.trailing, 8).opacity(parts.text).accessibilityHidden(true)
                }
            }
    }
}

/// The texts of the stage: what it is, when it is due, and its title. Without a
/// date the title is the large line.
private struct ReminderText: View {
    let words: ReminderWords
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                if words.flagged { Image(systemName: "flag.fill").font(.system(size: 11)).foregroundStyle(WorkInk.gold) }
                kicker.workType(13, WorkInk.gray, minimum: 0.92).monospacedDigit()
            }.frame(height: 16)
            if let value = words.value {
                HStack(spacing: 8) {
                    if words.arrow { Image(systemName: "arrow.right").font(.system(size: 20, weight: .semibold)).foregroundStyle(WorkInk.gray) }
                    Text(verbatim: value).cardText(.figure, WorkInk.white, minimum: 1)
                }.frame(height: 34)
                Text(verbatim: words.title).font(.system(size: 15, weight: .semibold)).foregroundStyle(WorkInk.white)
                    .lineLimit(2).multilineTextAlignment(.leading).padding(.top, 2)
            } else {
                Text(verbatim: words.title).font(CardLook.Role.figure.font).tracking(CardLook.Role.figure.tracking).foregroundStyle(WorkInk.white)
                    .lineLimit(2).multilineTextAlignment(.leading).padding(.top, 2)
            }
        }
    }
    private var kicker: Text {
        let status = Text(verbatim: words.status)
        let beside = Text(verbatim: words.kicker)
        guard words.late else { return status + beside }
        return status.fontWeight(.semibold).foregroundStyle(WorkInk.ember) + beside
    }
}

/// What kind of entry a row holds. The colour says that its time has passed. A
/// plain one has a dot, because a ring would promise to complete it.
private struct ReminderMark: View {
    let item: WorkReminderItem
    let late: Bool
    var body: some View {
        Group {
            if item.priority > 0 {
                Image(systemName: "flag.fill").font(.system(size: 11)).foregroundStyle(late ? WorkInk.ember : WorkInk.gold)
            } else if item.readOnly {
                Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(late ? WorkInk.ember : WorkInk.gray)
            } else {
                Circle().fill(late ? WorkInk.ember : WorkInk.gray).frame(width: 6, height: 6)
            }
        }.frame(width: 16, height: 16).accessibilityHidden(true)
    }
}

/// A button of the stage. It fills its place, so the two keep their edges when a
/// question opens.
private struct ReminderButton: View {
    let title: String
    var symbol: String?
    var tint = WorkInk.white
    /// The one that saves.
    var main = false
    let action: () -> Void
    @State private var over = false
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint) }
                Text(verbatim: title)
            }
            .workType(13, main ? WorkInk.black : WorkInk.white, .semibold, minimum: 0.86).padding(.horizontal, 8)
            .frame(maxWidth: .infinity).frame(height: WidgetSize.buttonHeight)
            .background(main ? WorkInk.ice : over ? WorkInk.track : WorkInk.plate, in: Capsule()).contentShape(Capsule())
            .animation(still || reduced ? nil : .easeOut(duration: 0.12), value: over)
        }
        .buttonStyle(CardPress()).accessibilityLabel(title).help(title).onHover { over = $0 }
    }
}
