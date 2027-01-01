import SwiftUI

/// Two boards with three places each, measured in the room under the header.
enum ShelfBoards {
    static let room = CGSize(width: 288, height: 244)
    static let columns = 3
    static let perPage = 6
    static let slot = CGSize(width: 96, height: 112)
    static let icon: CGFloat = 64
    /// From one board to the next, and from the top of this band to its board.
    static let band: CGFloat = 122
    static let edge: CGFloat = 66

    static func pages(_ count: Int) -> Int { max(1, (count + perPage - 1) / perPage) }
    static func range(_ page: Int, of count: Int) -> Range<Int> {
        let start = min(max(0, page) * perPage, count)
        return start..<min(start + perPage, count)
    }
    /// Files fill the upper board first, from the left.
    static func origin(_ place: Int) -> CGPoint {
        CGPoint(x: CGFloat(place % columns) * slot.width, y: CGFloat(place / columns) * band)
    }
    /// Where the next file will stand. A full page and a page before the last have no such place.
    static func free(_ page: Int, of count: Int) -> Int? {
        let taken = count - page * perPage
        return page == pages(count) - 1 && taken < perPage ? taken : nil
    }
}

/// Files stand on a shelf. An icon is what a person takes out of it. With the
/// rules of a submission the title says whether everything on it fits.
struct ShelfTile: View {
    private struct Key: Equatable {
        let files: [String]
        let visible: Bool
        /// The pointer is on the card.
        let near: Bool
        let asked: Int
        let given: Set<String>
    }
    @ObservedObject var tile: Tile
    @State private var list: FileList
    @State private var dropping: Bool
    /// What is known about the files. Kept in memory only.
    @State private var facts: [String: ShelfFacts]
    @State private var visible = false
    @State private var near = false
    /// Counts the times that somebody asked for a check, and the ones that got their answer.
    @State private var asked = 0
    @State private var answered = 0
    /// The last time that somebody asked and heard what there is to say.
    @State private var told = 0
    @State private var look = ShelfLook()
    /// The first look takes long enough to say so.
    @State private var slow = false
    @State private var editing = false
    /// Only the files that did not pass stand on the shelf.
    @State private var narrowed: Bool
    @Environment(\.workStill) private var still
    /// Where the next page comes from.
    @State private var way = PageWay()
    /// Only a file that was just put there comes down onto its board.
    private static let fall = AnyTransition.asymmetric(insertion: .offset(y: -12).combined(with: .opacity), removal: .opacity)

    init(tile: Tile, list: FileList? = nil, dropping: Bool = false, facts: [String: ShelfFacts] = [:], narrowed: Bool = false) {
        self.tile = tile
        _list = State(initialValue: list ?? FileList(tile, room: ShelfBoards.perPage))
        _dropping = State(initialValue: dropping)
        _facts = State(initialValue: facts)
        _narrowed = State(initialValue: narrowed)
    }

    var body: some View {
        let files = tile.workItems, rules = tile.shelfRules
        let key = Key(files: rules == nil || tile.isPreview ? [] : files, visible: visible, near: near, asked: asked, given: rules == nil ? [] : list.given)
        let waiting = key.files.contains { facts[$0] == nil }
        ZStack(alignment: .top) {
            if files.isEmpty { empty(rules) } else { Arriving(ready: true) { shelf(files, rules, $0) } }
        }
        .fileDrop(tile, over: $dropping) { files in
            way.side = 1
            list.add(files)
        }
        .onHover { near = rules != nil && $0 }
        .background { commands(rules) }
        .overlay(alignment: .topLeading) { panel(rules) }
        .onChange(of: list.additions) { _, _ in narrowed = false }
        .task(id: list.additions) { await list.settle() }
        .task(id: key) { await watch(key) }
        .task(id: waiting) {
            slow = false
            guard waiting else { return }
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            slow = true
        }
    }

    private func empty(_ rules: ShelfRules?) -> some View {
        WorkIntro(art: .drawing(.dropZone, active: dropping), title: orbitText("Elinin altında kalsın", "Keep files within reach"),
                  text: rules.map { orbitText("Bıraktığın dosyalar kontrol edilir.", "The files you drop are checked.") + "\n" + $0.summary }
                      ?? orbitText("Dosyaları buraya bırak. Raf yalnızca yerlerini hatırlar.", "Drop files here. The shelf only remembers where they are."),
                  primary: (orbitText("Dosya ekle", "Add files"), "plus", { list.choose() }),
                  menu: rules == nil ? [] : checks(rules, separated: false))
            .overlay(alignment: .top) { FileMessage(list: list) }
    }

    /// A click always asks for the next page, also from the last one to the first. A key shows its page at once.
    private func turn(_ page: Int, _ pages: Int) {
        way.side = page == (min(list.page, pages - 1) + 1) % pages ? 1 : -1
        withTransaction(PagePassage.change(still: still, after: NSApp?.currentEvent?.type)) { list.page = page }
    }
    private func shelf(_ all: [String], _ rules: ShelfRules?, _ run: Double) -> some View {
        let notes = all.reduce(into: [String: [ShelfNote]]()) { found, path in found[path] = facts[path].flatMap { rules?.notes($0) } }
        let verdict = rules.flatMap { ShelfVerdict($0, all.map { facts[$0] }) }
        let marked = all.filter { notes[$0]?.isEmpty == false }, untouched = all.allSatisfy { notes[$0]?.contains(.waiting) == true }
        // On one page they are all in sight anyway.
        let choice = ShelfBoards.pages(all.count) > 1 && !marked.isEmpty && marked.count < all.count
        let files = choice && narrowed ? marked : all
        let pages = ShelfBoards.pages(files.count), page = min(list.page, pages - 1)
        let range = ShelfBoards.range(page, of: files.count)
        let captions = PersonalFileCaption.captions(for: files)
        return VStack(spacing: rules == nil ? 12 : 8) {
            WorkHeader(verdict?.title ?? orbitText("Dosya rafı", "File shelf"), detail: rules.map { Text(verbatim: detail($0, verdict, narrowed: choice && narrowed)) },
                       ink: verdict.map { color($0) }, hint: rules.map { help($0, verdict, choice: choice) },
                       open: choice ? { narrowed.toggle(); list.page = 0 } : nil, opened: narrowed, notice: $list.notice) {
                HStack(spacing: 10) {
                    if pages > 1 { WorkPager(page: Binding(get: { list.page }, set: { turn($0, pages) }), count: pages) }
                    WorkButton(orbitText("Dosya ekle", "Add files"), symbol: "plus", iconOnly: true, size: .regular) { list.choose() }
                }
            }
            ZStack(alignment: .topLeading) {
                if range.count <= ShelfBoards.columns { hint }
                ZStack(alignment: .topLeading) {
                    ForEach(Array(files[range].enumerated()), id: \.element) { place, path in
                        let origin = ShelfBoards.origin(place)
                        ShelfSlot(path: path, caption: captions[range.lowerBound + place], scale: CGFloat(tile.scale), list: list,
                                  rules: rules, notes: notes[path], untouched: untouched, more: checks(rules, separated: true))
                            .fileArrival(run, place, of: range.count).offset(x: origin.x, y: origin.y - 2)
                            .transition(list.arrived.contains(path) ? Self.fall : AnyTransition.opacity)
                    }
                }.id(page).transition(PagePassage(way: way))
                if dropping, files.count == all.count, let free = ShelfBoards.free(page, of: files.count) {
                    let origin = ShelfBoards.origin(free)
                    outline.transition(.scale(scale: 0.96).combined(with: .opacity)).offset(x: origin.x + 16, y: origin.y + 2)
                }
                ForEach(0..<2, id: \.self) { board in
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(WorkInk.track)
                        .frame(width: ShelfBoards.room.width, height: 4)
                        .offset(y: CGFloat(board) * ShelfBoards.band + ShelfBoards.edge)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .frame(width: ShelfBoards.room.width, height: ShelfBoards.room.height, alignment: .topLeading)
            .animation(CardLook.travel(reduced: still), value: files).animation(CardLook.travel(reduced: still), value: page).workChange(dropping)
        }
        .workChange(facts)
        .onChange(of: choice) { _, now in if !now { narrowed = false } }
    }
    /// The empty lower board says what the card is for.
    private var hint: some View {
        Text(orbitText("Dosyaları buraya bırak", "Drop files here")).workType(13, WorkInk.gray)
            .frame(width: ShelfBoards.room.width, height: 20).offset(y: ShelfBoards.band + 30)
            .opacity(dropping ? 0 : 1).allowsHitTesting(false)
    }
    /// The place that a file over the card will get.
    private var outline: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WorkInk.plate)
            .overlay { Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundStyle(WorkInk.ice) }
            .frame(width: ShelfBoards.icon, height: ShelfBoards.icon)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    // MARK: Check

    private func color(_ verdict: ShelfVerdict) -> Color {
        switch verdict.tone {
        case .good: return WorkInk.mint
        case .bad: return WorkInk.ember
        case .open: return WorkInk.gold
        }
    }
    /// The rules, or what else there is to say about the files.
    private func detail(_ rules: ShelfRules, _ verdict: ShelfVerdict?, narrowed: Bool) -> String {
        if narrowed { return orbitText("Yalnız uygun olmayanlar", "Only what didn’t pass") }
        if slow { return orbitText("Kontrol ediliyor…", "Checking…") }
        return verdict?.detail ?? rules.summary
    }
    private func help(_ rules: ShelfRules, _ verdict: ShelfVerdict?, choice: Bool) -> String {
        guard choice else { return rules.fullSummary }
        let action = narrowed ? orbitText("Tüm dosyaları göster", "Show all files") : orbitText("Yalnız uygun olmayanları göster", "Show only what didn’t pass")
        return [verdict?.title, verdict?.detail, rules.fullSummary, action].compactMap { $0 }.joined(separator: "\n")
    }
    /// What every menu of the card offers about the check.
    private func checks(_ rules: ShelfRules?, separated: Bool) -> [WorkCommand] {
        let edit = WorkCommand(orbitText("Teslim kontrolü…", "Submission check…"), "checklist", separated: separated) { if !tile.isPreview { editing = true } }
        // Checks also what waits for the pointer, for everybody who uses the keyboard.
        return rules == nil ? [edit] : [edit, WorkCommand(orbitText("Yeniden kontrol et", "Check again"), "arrow.clockwise") { asked += 1 }]
    }
    /// The commands for a right click beside the files, and what the check needs to know about the card.
    private func commands(_ rules: ShelfRules?) -> some View {
        Color.clear.workCommands(checks(rules, separated: false))
            .background { if rules != nil, !tile.isPreview { MeterVisibility(visible: $visible) } }
            .padding(-WidgetSize.inset).accessibilityHidden(true)
    }
    private func panel(_ rules: ShelfRules?) -> some View {
        Color.clear.frame(width: 120, height: 36).allowsHitTesting(false).accessibilityHidden(true)
            .popover(isPresented: $editing, arrowEdge: .bottom) {
                ShelfRulesPanel(current: rules, save: { new in
                    editing = false
                    list.setRules(new)
                    asked += 1
                }, close: { editing = false })
            }
    }
    /// Every five seconds while the card is in sight, mostly without opening a file. Without the
    /// person at the card nothing is opened that was not opened before.
    private func watch(_ key: Key) async {
        guard key.visible, !key.files.isEmpty else { return }
        while !Task.isCancelled {
            let wanted = key.asked != answered
            let (fresh, complete) = await look.facts(key.files, known: facts, atHand: key.near || wanted, given: key.given)
            guard !Task.isCancelled else { return }
            // The same answer again draws nothing.
            if fresh != facts { facts = fresh }
            // While a disk does not answer, the files behind it still wait for the check that was asked for.
            if wanted, complete { answered = key.asked }
            if wanted, told != key.asked {
                told = key.asked
                let verdict = tile.shelfRules.flatMap { ShelfVerdict($0, key.files.map { fresh[$0] }) }
                if let verdict { AccessibilityNotification.Announcement(verdict.title).post() }
            }
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
        }
    }
}

private struct ShelfSlot: View {
    let path: String
    let caption: PersonalFileCaption
    let scale: CGFloat
    let list: FileList
    let rules: ShelfRules?
    /// Nothing without rules or before the first look. Empty means that the file passed.
    let notes: [ShelfNote]?
    /// Every file waits for its first check. The title says that once, so no file repeats it.
    let untouched: Bool
    let more: [WorkCommand]
    @State private var over = false
    @State private var picture: CGImage?
    @FocusState private var focused: Bool
    @Environment(\.workStill) private var still

    private var missing: Bool { list.missing.contains(path) || notes?.first == .missing }
    private var shown: Bool { over || focused }
    /// The first problem, and how many more there are.
    private var problem: (text: String, color: Color)? {
        guard let rules, let notes = untouched ? notes?.filter({ $0 != .waiting }) : notes, let first = notes.first else { return nil }
        return (rules.short(first) + (notes.count > 1 ? " +\(notes.count - 1)" : ""), first.isProblem ? WorkInk.ember : WorkInk.gold)
    }
    private var result: String {
        guard let rules, let notes else { return missing ? orbitText("Bulunamadı", "Not found") : "" }
        return notes.isEmpty ? orbitText("Uygun", "Passes") : notes.map(rules.full).joined(separator: ". ")
    }

    var body: some View {
        let commands = list.commands(path) + more
        ZStack(alignment: .topLeading) {
            icon.offset(x: (ShelfBoards.slot.width - ShelfBoards.icon) / 2, y: 4)
            name.offset(x: 4, y: 77)
        }
        .frame(width: ShelfBoards.slot.width, height: ShelfBoards.slot.height, alignment: .topLeading)
        .contentShape(Rectangle()).fileFocus(focused)
        .overlay(alignment: .topTrailing) {
            WorkMenu(caption.spoken + " · " + orbitText("seçenekler", "options"), size: .small, shown: shown, commands)
        }
        .modifier(FileKeyboard(path: path, list: list))
        .workHover(Binding(get: { over || list.pointed == path }, set: { over = $0 }), inset: 0)
        .workCommands(commands)
        .animation(still ? nil : .easeOut(duration: 0.12), value: shown)
    }

    /// Pulling the icon takes a copy of the file along, a click opens it. Its
    /// name does the same for the keyboard and for VoiceOver.
    private var icon: some View {
        FileIcon(path: path, byType: list.tile.showsExample, app: false, side: ShelfBoards.icon * scale) { picture = $0 }
            .frame(width: ShelfBoards.icon, height: ShelfBoards.icon).opacity(missing ? 0.42 : 1)
            .overlay {
                if !list.tile.isPreview {
                    ShelfDrag(urls: [URL(fileURLWithPath: path, isDirectory: false)], picture: picture) { list.open(path) }
                        .widgetInput().pointerStyle(.grabIdle).help(orbitText("Aç veya dışarı sürükle", "Open or drag out"))
                }
            }
            .accessibilityHidden(true)
    }
    private var name: some View {
        Button { list.open(path) } label: {
            VStack(spacing: 0) {
                Text(verbatim: caption.name).foregroundStyle(missing ? WorkInk.ember : WorkInk.white)
                    .lineLimit(caption.folder == nil && problem == nil ? 2 : 1)
                if let problem {
                    Text(verbatim: problem.text).foregroundStyle(problem.color).lineLimit(1).minimumScaleFactor(0.917).padding(.horizontal, -2)
                } else if let folder = caption.folder {
                    Text(verbatim: folder).foregroundStyle(WorkInk.gray).lineLimit(1)
                }
            }
            // The ending of a long name stays readable.
            .font(.system(size: 12, weight: .medium)).truncationMode(.middle).multilineTextAlignment(.center)
            .frame(width: ShelfBoards.slot.width - 8, height: 31, alignment: .top).contentShape(Rectangle())
        }
        .buttonStyle(CardPress(dims: true)).focused($focused).focusEffectDisabled()
        .onDeleteCommand { list.remove(path) }
        .help(problem == nil ? workPath(path) : workPath(path) + "\n" + result).accessibilityLabel(caption.spoken)
        .accessibilityValue(result)
        .accessibilityHint(orbitText("Dosyayı açar", "Opens the file"))
    }
}
