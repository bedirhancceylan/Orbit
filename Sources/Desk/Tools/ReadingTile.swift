import SwiftUI

/// The reading list. One link stands on top as the next thing to read, with the
/// two actions it needs. The others wait below in the order they were added.
struct ReadingTile: View {
    private typealias Entry = WorkReadingQueue.Entry
    @ObservedObject var tile: Tile
    @State private var turn: WorkReadingQueue.Turn
    @State private var typing: Bool
    @State private var draft: String
    @State private var refused: String?
    @State private var notice: WorkNotice?
    /// A link hangs over the card.
    @State private var over: Bool
    /// Shows for a moment where a link stands that was just added or found.
    @State private var mark: String?
    @State private var way = ReadingWay()
    @FocusState private var focus: String?
    /// The keyboard is on “Mark as read” of the link on top.
    @FocusState private var ending: Bool
    @Environment(\.workStill) private var still

    /// The states are given only for the pictures of them.
    init(tile: Tile, turn: WorkReadingQueue.Turn = .init(), typing: Bool = false, draft: String = "", refused: String? = nil, notice: WorkNotice? = nil, over: Bool = false) {
        self.tile = tile
        _turn = State(initialValue: turn)
        _typing = State(initialValue: typing)
        _draft = State(initialValue: draft)
        _refused = State(initialValue: refused)
        _notice = State(initialValue: notice)
        _over = State(initialValue: over)
    }

    private var addText: String { orbitText("Adres ekle", "Add address") }
    private var hint: String { orbitText("Adres yalnızca bu Mac’te kalır.", "The address stays on this Mac.") }
    private var invalid: String { orbitText("Geçerli bir web adresi gir.", "Enter a valid web address.") }

    var body: some View {
        let entries = WorkReadingQueue.entries(tile.workItems)
        Group {
            if let order = turn.order(entries) {
                VStack(spacing: 4) {
                    line(entries.count).frame(height: 36)
                    Arriving(ready: true) { list(order.next, order.waiting, $0) }.disabled(typing)
                        .overlay(alignment: .top) {
                            if typing { WorkTypingHint(text: refused ?? hint, failed: refused != nil).transition(.opacity) }
                        }.workChange(typing)
                }
            } else {
                WorkTypingIntro(kind: .reading, active: over, title: orbitText("Okunacak bir bağlantı bırak", "Drop a link you want to read"),
                                text: orbitText("Ya da adresini yaz.", "Or type its address."), button: addText, prompt: "https://…", hint: hint, refused: refused,
                                draft: $draft, typing: $typing, notice: $notice, submit: { add([draft]) }, cancel: endTyping)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .workDropRim(over, radius: tile.cardRadius)
        .dropDestination(for: URL.self, action: { urls, _ in add(urls.map(\.absoluteString)) }, isTargeted: { over = $0 && !tile.isPreview })
        .onChange(of: draft) { refused = nil }
        .task(id: mark) {
            guard mark != nil else { return }
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { mark = nil }
        }
        .workHideSensitive(clear)
        .onDisappear(perform: clear)
    }

    // MARK: The line on top

    private func line(_ count: Int) -> some View {
        ZStack {
            if over {
                Text(orbitText("Bırak, listeye eklensin", "Drop to add it")).workType(13, WorkInk.ice, .semibold)
                    .frame(maxWidth: .infinity, alignment: .leading).transition(.opacity)
            } else if typing {
                WorkTypingLine(prompt: "https://…", text: $draft, submit: { add([draft]) }, cancel: endTyping).transition(.opacity)
            } else {
                let number = OrbitFormat.current.number(Double(count))
                WorkHeader(orbitText("Okuma listesi", "Reading list"), detail: Text(orbitText("\(number) bağlantı", count == 1 ? "1 link" : "\(number) links")), notice: $notice) {
                    WorkButton(addText, symbol: "plus", iconOnly: true, size: .regular, action: startTyping)
                }.transition(.opacity)
            }
        }.workChange(over).workChange(typing)
    }

    // MARK: The links

    /// The link on top leads, the two places below it follow.
    private func list(_ next: Entry, _ waiting: [Entry], _ run: Double) -> some View {
        VStack(spacing: 8) {
            block(next, alone: waiting.isEmpty).fileArrival(run, 0, of: 3)
            if waiting.count == 1 {
                row(waiting[0], tall: true).frame(height: 88).fileArrival(run, 1, of: 3)
            } else if !waiting.isEmpty {
                ScrollViewReader { reader in
                    WorkRows(items: waiting, height: 44, visible: 2, lined: true) { entry in
                        row(entry, tall: false).fileArrival(run, entry.id == waiting[0].id ? 1 : 2, of: 3).transition(passage(entry))
                    }
                        .onChange(of: mark) { _, link in
                            guard let link else { return }
                            withAnimation(CardLook.travel(reduced: still)) { reader.scrollTo(link) }
                        }
                        .onMoveCommand { way in
                            guard way == .up || way == .down, let index = waiting.firstIndex(where: { $0.id == focus }) else { return }
                            let target = index + (way == .down ? 1 : -1)
                            guard waiting.indices.contains(target) else { return }
                            reader.scrollTo(waiting[target].id)
                            // A row that was out of sight exists only after the list has moved.
                            DispatchQueue.main.async { focus = waiting[target].id }
                        }
                }
            }
        }.animation(CardLook.travel(reduced: still), value: waiting.map(\.id))
    }
    private func passage(_ entry: Entry) -> AnyTransition {
        AnyTransition(ReadingPassage(way: way, link: entry.address)).animation(still ? nil : .linear(duration: CardArrival.length))
    }
    private func block(_ entry: Entry, alone: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if alone {
                WorkInputDrawing(kind: .reading, active: over, height: 72).padding(.top, 4)
                Spacer(minLength: 0)
            }
            ZStack(alignment: .top) { words(entry).id(entry.id).transition(passage(entry)) }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                ReadingAction(title: orbitText("Aç", "Open"), symbol: "arrow.up.right", main: true, hint: orbitText("Tarayıcıda aç", "Open in browser")) { open(entry) }
                    .disabled(entry.url == nil)
                ReadingAction(title: orbitText("Okundu", "Mark as read"), symbol: "checkmark", main: false, hint: orbitText("Listeden çıkar", "Take it off the list")) {
                    // The button stays for the next link. Only the last one takes it along.
                    read(entry, keyboard: ending && alone)
                }.focused($ending)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity).frame(height: alone ? 248 : 152)
        .background(WorkInk.plate, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2).opacity(mark == entry.id ? 1 : 0).allowsHitTesting(false) }
        .animation(CardLook.travel(reduced: still), value: entry.id).workChange(mark)
        .workCommands(commands(entry))
    }
    private func words(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                Text(turn.opened == entry.address ? orbitText("Açıldı", "Opened") : orbitText("Sırada", "Up next")).fixedSize()
                if !entry.detail.isEmpty { Text(verbatim: " · " + entry.detail).truncationMode(.middle) }
            }.workType(13, WorkInk.gray, minimum: 1).frame(height: 17).workReading(turn.opened, numeric: false)
            Button { open(entry) } label: {
                ReadingWords(text: entry.headline, ink: WorkInk.white)
                    .font(CardLook.Role.figure.font).tracking(CardLook.Role.figure.tracking).lineLimit(2).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).contentShape(Rectangle())
            }
            .buttonStyle(CardPress(dims: true)).disabled(entry.url == nil).frame(height: 70).help(entry.address)
            .accessibilityLabel([entry.headline, entry.detail].filter { !$0.isEmpty }.joined(separator: ", ")).accessibilityValue(entry.address)
            .accessibilityHint(orbitText("Tarayıcıda açar", "Opens in the browser"))
        }
    }
    private func row(_ entry: Entry, tall: Bool) -> some View {
        ReadingRow(entry: entry, tall: tall, marked: mark == entry.id, focus: $focus, commands: commands(entry), open: { open(entry) }, read: { read(entry, keyboard: $0) })
    }
    private func commands(_ entry: Entry) -> [WorkCommand] {
        [WorkCommand(orbitText("Aç", "Open"), "arrow.up.right", enabled: entry.url != nil) { open(entry) },
         WorkCommand(orbitText("Okundu", "Mark as read"), "checkmark") { read(entry) }]
    }

    // MARK: What a press does

    private func open(_ entry: Entry) {
        guard !tile.isPreview else { return }
        guard let url = entry.url, NSWorkspace.shared.open(url) else {
            notice = .failed(orbitText("Açılamadı. Yeniden dene.", "Couldn’t open. Try again."))
            return
        }
        // The way back to a link that was just read stays open.
        if notice?.tone == .bad { notice = nil }
        way.read = nil
        turn.open(entry.address)
    }
    private func read(_ entry: Entry, keyboard: Bool = false) {
        guard !tile.isPreview, let rest = turn.read(entry.address, in: tile.workItems) else { return }
        way.read = entry.address
        tile.workItems = rest.items
        notice = .undo(orbitText("Okundu", "Marked as read"), keyboard: keyboard) {
            way.read = nil
            tile.workItems = turn.restore(rest.removal, in: tile.workItems)
        }
    }
    private func startTyping() {
        guard !tile.isPreview else { return }
        notice = nil
        typing = true
    }
    private func endTyping() {
        typing = false
        draft = ""
        refused = nil
    }
    /// For the field and for links that were dropped. The first one stays on top.
    @discardableResult private func add(_ values: [String]) -> Bool {
        let values = values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !tile.isPreview, !values.isEmpty else { return false }
        let list = WorkReadingQueue.adding(values, to: tile.workItems)
        guard let link = list.added.first ?? list.known else {
            if typing { refused = invalid } else { notice = .failed(invalid) }
            if typing { AccessibilityNotification.Announcement(invalid).post() }
            return false
        }
        if !list.added.isEmpty { tile.workItems = list.items }
        endTyping()
        notice = nil
        mark = link
        return true
    }
    private func clear() {
        endTyping()
        notice = nil
        mark = nil
        over = false
    }
}

/// How one link follows another. One that was read gets a line through its words and leaves, any other one only steps
/// aside. The next one comes up as soon as the place is free.
enum ReadingStep {
    /// `way` runs from -1 over 0, where the link stands on the card, to 1, where it has left.
    nonisolated static func look(_ way: Double, read: Bool) -> (strike: Double, opacity: Double, shift: Double) {
        func share(_ value: Double, _ start: Double, _ end: Double) -> Double { min(1, max(0, (value - start) / (end - start))) }
        if way < 0 {
            let left = 1 - share(1 + way, 0.5, 1), come = 1 - left * left * left
            return (0, come, 14 * (1 - come))
        }
        return read ? (share(way, 0, 0.35), 1 - share(way, 0.3, 0.55), 0) : (0, 1 - share(way, 0, 0.3), 0)
    }
}
/// Names the link that was just read. A view that leaves keeps its last picture, so it asks only when it moves.
private final class ReadingWay { var read: String? }

private struct ReadingPassage: Transition {
    let way: ReadingWay
    let link: String
    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(ReadingMove(way: phase.value, read: phase == .didDisappear && way.read == link))
    }
}
private struct ReadingMove: ViewModifier, Animatable {
    var way: Double
    let read: Bool
    var animatableData: Double { get { way } set { way = newValue } }
    func body(content: Content) -> some View {
        let look = ReadingStep.look(way, read: read)
        content.environment(\.readingStrike, look.strike).opacity(look.opacity).offset(y: look.shift)
    }
}
private struct ReadingStrikeKey: EnvironmentKey { static let defaultValue = 0.0 }
private extension EnvironmentValues {
    /// How far the line through a title has come.
    var readingStrike: Double {
        get { self[ReadingStrikeKey.self] }
        set { self[ReadingStrikeKey.self] = newValue }
    }
}
/// The words of a title. The line that ends it lies on a second, clear copy, so it follows every line of the text.
private struct ReadingWords: View {
    let text: String
    let ink: Color
    @Environment(\.readingStrike) private var strike
    var body: some View {
        Text(verbatim: text).foregroundStyle(ink).opacity(1 - 0.4 * strike)
            .overlay(alignment: .topLeading) {
                if strike > 0 {
                    Text(verbatim: text).strikethrough(true, color: ink).foregroundStyle(.clear)
                        .mask(alignment: .leading) { Rectangle().scaleEffect(x: strike, anchor: .leading) }.accessibilityHidden(true)
                }
            }
    }
}

/// Shares the width of the block. WorkButton is as wide as its words.
private struct ReadingAction: View {
    let title: String
    let symbol: String
    let main: Bool
    let hint: String
    let action: () -> Void
    @State private var over = false
    @Environment(\.workStill) private var still

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if !main { Image(systemName: symbol) }
                Text(verbatim: title)
                if main { Image(systemName: symbol) }
            }.workType(13, main ? WorkInk.black : WorkInk.white, .semibold)
                .frame(maxWidth: .infinity).frame(height: WidgetSize.buttonHeight)
                .background(main ? WorkInk.ice : WorkInk.white.opacity(over ? 0.16 : 0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
                .animation(CardLook.motion(.press, reduced: still), value: over)
        }.buttonStyle(CardPress(dims: true)).onHover { over = $0 }.help(hint).accessibilityLabel(title)
    }
}

/// One link that waits. Quiet at rest. The pointer or the keyboard brings the
/// check that takes it off the list, in the place of the site.
private struct ReadingRow: View {
    let entry: WorkReadingQueue.Entry
    /// The only one that waits has the room of two rows.
    let tall: Bool
    let marked: Bool
    let focus: FocusState<String?>.Binding
    let commands: [WorkCommand]
    let open: () -> Void
    /// Tells whether the keyboard was on the row.
    let read: (Bool) -> Void
    @State private var over = false
    @FocusState private var checking: Bool
    private var reached: Bool { over || checking || focus.wrappedValue == entry.id }

    var body: some View {
        Button(action: open) {
            Group {
                if tall {
                    VStack(alignment: .leading, spacing: 3) {
                        title(2)
                        site
                    }.padding(.trailing, 38)
                } else {
                    HStack(spacing: 10) {
                        title(1).frame(maxWidth: .infinity, alignment: .leading)
                        Snug(limit: 96) { site }.frame(minWidth: 28, alignment: .trailing).opacity(reached ? 0 : 1)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(CardPress(dims: true)).disabled(entry.url == nil).focused(focus, equals: entry.id).focusEffectDisabled().onDeleteCommand { read(true) }
        .accessibilityLabel([entry.headline, entry.detail].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityHint(orbitText("Tarayıcıda açar", "Opens in the browser"))
        .overlay(alignment: .trailing) { check }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2).padding(.horizontal, -6)
                .opacity(marked || focus.wrappedValue == entry.id ? 1 : 0).allowsHitTesting(false)
        }
        .workHover($over).workChange(marked).workCommands(commands).help(entry.address)
    }
    private func title(_ lines: Int) -> some View {
        ReadingWords(text: entry.headline, ink: WorkInk.white).font(CardLook.Role.title.font)
            .lineLimit(lines).truncationMode(.tail).multilineTextAlignment(.leading)
    }
    private var site: some View {
        Text(verbatim: entry.detail).font(CardLook.Role.note.font).foregroundStyle(WorkInk.gray).lineLimit(1).truncationMode(.middle)
    }
    /// Always there for Tab, but drawn only while someone is on the row. VoiceOver
    /// has the same command on the row itself.
    private var check: some View {
        let title = orbitText("Okundu", "Mark as read")
        return Button { read(checking) } label: { Color.clear.frame(width: 28, height: 28).contentShape(Circle()) }
            .buttonStyle(CardPress(dims: true)).focused($checking).focusEffectDisabled()
            .overlay {
                Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(WorkInk.white)
                    .frame(width: 24, height: 24).background(WorkInk.plate, in: Circle())
                    .overlay { Circle().strokeBorder(WorkInk.ice, lineWidth: 2).opacity(checking ? 1 : 0) }
                    .opacity(reached ? 1 : 0).allowsHitTesting(false)
            }
            .help(title).accessibilityHidden(true)
    }
}
