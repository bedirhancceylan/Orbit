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
                    list(order.next, order.waiting).disabled(typing)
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

    private func list(_ next: Entry, _ waiting: [Entry]) -> some View {
        VStack(spacing: 8) {
            block(next, alone: waiting.isEmpty)
            if waiting.count == 1 {
                row(waiting[0], tall: true).frame(height: 88)
            } else if !waiting.isEmpty {
                ScrollViewReader { reader in
                    WorkRows(items: waiting, height: 44, visible: 2, lined: true) { row($0, tall: false) }
                        .onChange(of: mark) { _, link in
                            guard let link else { return }
                            withAnimation(still ? nil : .easeOut(duration: 0.18)) { reader.scrollTo(link) }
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
        }.workChange(waiting.map(\.id))
    }
    private func block(_ entry: Entry, alone: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if alone {
                WorkInputDrawing(kind: .reading, active: over, height: 72).padding(.top, 4)
                Spacer(minLength: 0)
            }
            ZStack { words(entry).id(entry.id).transition(.opacity) }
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
        .background(WorkInk.violet.opacity(0.14), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2).opacity(mark == entry.id ? 1 : 0).allowsHitTesting(false) }
        .workChange(entry.id).workChange(mark)
        .workCommands(commands(entry))
    }
    private func words(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                Text(turn.opened == entry.address ? orbitText("Açıldı", "Opened") : orbitText("Sırada", "Up next")).fixedSize()
                if !entry.detail.isEmpty { Text(verbatim: " · " + entry.detail).truncationMode(.middle) }
            }.workType(13, WorkInk.violet, minimum: 1).frame(height: 17).workReading(turn.opened, numeric: false)
            Button { open(entry) } label: {
                Text(verbatim: entry.headline).font(.system(size: 28, weight: .semibold)).tracking(-0.7).foregroundStyle(WorkInk.white)
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).contentShape(Rectangle())
            }
            .buttonStyle(ClockPressure()).disabled(entry.url == nil).frame(height: 70).help(entry.address)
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
        turn.open(entry.address)
    }
    private func read(_ entry: Entry, keyboard: Bool = false) {
        guard !tile.isPreview, let rest = turn.read(entry.address, in: tile.workItems) else { return }
        tile.workItems = rest.items
        notice = .undo(orbitText("Okundu", "Marked as read"), keyboard: keyboard) { tile.workItems = turn.restore(rest.removal, in: tile.workItems) }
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

/// A capsule that shares the width of the block. WorkButton is as wide as its words.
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
                .background(main ? WorkInk.ice : WorkInk.white.opacity(over ? 0.18 : 0.12), in: Capsule()).contentShape(Capsule())
                .animation(still ? nil : .easeOut(duration: 0.12), value: over)
        }.buttonStyle(ClockPressure()).onHover { over = $0 }.help(hint).accessibilityLabel(title)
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
        .buttonStyle(ClockPressure()).disabled(entry.url == nil).focused(focus, equals: entry.id).focusEffectDisabled().onDeleteCommand { read(true) }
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
        Text(verbatim: entry.headline).font(.system(size: 15, weight: .semibold)).foregroundStyle(WorkInk.white)
            .lineLimit(lines).truncationMode(.tail).multilineTextAlignment(.leading)
    }
    private var site: some View {
        Text(verbatim: entry.detail).font(.system(size: 12, weight: .medium)).foregroundStyle(WorkInk.gray).lineLimit(1).truncationMode(.middle)
    }
    /// Always there for Tab, but drawn only while someone is on the row. VoiceOver
    /// has the same command on the row itself.
    private var check: some View {
        let title = orbitText("Okundu", "Mark as read")
        return Button { read(checking) } label: { Color.clear.frame(width: 28, height: 28).contentShape(Circle()) }
            .buttonStyle(ClockPressure()).focused($checking).focusEffectDisabled()
            .overlay {
                Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(WorkInk.white)
                    .frame(width: 24, height: 24).background(WorkInk.plate, in: Circle())
                    .overlay { Circle().strokeBorder(WorkInk.ice, lineWidth: 2).opacity(checking ? 1 : 0) }
                    .opacity(reached ? 1 : 0).allowsHitTesting(false)
            }
            .help(title).accessibilityHidden(true)
    }
}
