import SwiftUI

/// Three, four or five whole rows fill the same room. More files scroll.
struct FolderRoom: Equatable {
    static let height: CGFloat = 236
    static let gap: CGFloat = 4
    let visible: Int

    init(_ count: Int) { visible = min(5, max(3, count)) }
    var row: CGFloat { (Self.height - CGFloat(visible - 1) * Self.gap) / CGFloat(visible) }
    var icon: CGFloat { visible == 3 ? 52 : visible == 4 ? 40 : 32 }
}

/// What the card knows about its folder. A failed reading keeps the last list.
struct FolderReading: Equatable {
    enum Answer: Equatable, Sendable { case list([WorkFileIndex.Entry]), gone, denied }
    struct Loss: Equatable {
        let source: String
        /// macOS keeps the folder from Orbit. Otherwise it moved or its disk is gone.
        let denied: Bool
        /// When the list was read that is still on the card.
        let listed: Date?
    }
    private(set) var listing = WorkFileIndex.Snapshot()
    /// Arrived since the person looked last. Kept in memory only.
    private(set) var fresh = Set<String>()
    private(set) var loss: Loss?

    init() {}
    /// An example starts with its marks.
    init(_ listing: WorkFileIndex.Snapshot) {
        self.listing = listing
        fresh = listing.newPaths
    }
    static func read(_ path: String) -> Answer {
        do {
            return .list(try WorkFileIndex.folder(path))
        } catch {
            return (error as? CocoaError)?.code == .fileReadNoPermission ? .denied : .gone
        }
    }
    /// Nil until this folder was read for the first time.
    func entries(_ source: String) -> [WorkFileIndex.Entry]? { listing.source == source ? listing.entries : nil }
    func trouble(in source: String) -> Loss? { loss?.source == source ? loss : nil }

    mutating func take(_ answer: Answer, source: String, last: Date?) {
        guard case .list(let items) = answer else {
            loss = Loss(source: source, denied: answer == .denied, listed: entries(source) == nil ? nil : last)
            return
        }
        if listing.source != source { fresh = [] }
        listing.update(items, source: source)
        fresh = fresh.union(listing.newPaths).intersection(items.map(\.path))
        loss = nil
    }
    /// One file was opened, or the person has looked at all of them.
    mutating func seen(_ path: String? = nil) {
        if let path { fresh.remove(path) } else { fresh = [] }
    }
    /// A pointer that only crosses the card on its way has seen nothing.
    static func visited(from start: Date?, to end: Date) -> Bool { start.map { end.timeIntervalSince($0) >= 1 } ?? false }

    /// The row that the arrow keys go to.
    static func next(_ step: Int, from path: String?, in entries: [WorkFileIndex.Entry]) -> String? {
        guard let path, let index = entries.firstIndex(where: { $0.path == path }), entries.indices.contains(index + step) else { return nil }
        return entries[index + step].path
    }
}

/// The files of one folder by name. Orbit reads the names and sizes of its first
/// level every five seconds while the card is in sight, never what is in a file.
struct FolderTile: View {
    private struct Key: Equatable {
        let path: String
        let revision: UUID
        let visible: Bool
    }
    /// Moments that change without anything new to draw.
    private final class Moments {
        var read: Date?
        var entered: Date?
        var click = SingleClick()
    }
    /// For all folder cards together, so two of them never wait for the same share twice.
    private static let reader = DiskReader(FolderReading.read)
    @ObservedObject var tile: Tile
    @State private var reading: FolderReading
    @State private var notice: WorkNotice?
    /// The first reading takes long enough to say so.
    @State private var slow: Bool
    @State private var moments = Moments()
    @State private var visible = false
    @State private var revision = UUID()
    @FocusState private var row: String?
    @Environment(\.workStill) private var still

    init(tile: Tile, reading: FolderReading? = nil, slow: Bool = false, notice: WorkNotice? = nil) {
        self.tile = tile
        let example = tile.showsExample ? tile.options["source"].map { FolderReading(CardSamples.folder($0)) } : nil
        _reading = State(initialValue: reading ?? example ?? FolderReading())
        _slow = State(initialValue: slow)
        _notice = State(initialValue: notice)
    }
    private var source: String { tile.options["source"] ?? "" }
    private var key: Key { Key(path: source, revision: revision, visible: visible && !tile.isPreview) }
    private var waiting: Bool { !source.isEmpty && reading.entries(source) == nil && reading.trouble(in: source) == nil }

    var body: some View {
        ZStack(alignment: .top) {
            if source.isEmpty {
                WorkIntro(art: .drawing(.folder, active: false), title: orbitText("Bir klasörü göz önünde tut", "Keep a folder in view"),
                          text: orbitText("İçindekiler burada listelenir. Orbit dosyaları değiştirmez.", "Its contents are listed here. Orbit doesn’t change your files."),
                          primary: (orbitText("Klasör seç", "Choose folder"), "folder", { choose() }))
            } else {
                VStack(spacing: 16) {
                    header
                    // The first reading brings the rows. A later one only moves what has changed.
                    Arriving(ready: reading.entries(source) != nil) { content($0).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top) }
                }
            }
        }
        .padding(WidgetSize.inset).contentShape(Rectangle())
        .onHover { visit($0) }
        .padding(-WidgetSize.inset)
        .background { if !tile.isPreview { MeterVisibility(visible: $visible) } }
        .task(id: key) { await watch(key) }
        .task(id: waiting) {
            guard waiting else {
                slow = false
                return
            }
            guard !slow, !tile.isPreview else { return }
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            slow = true
        }
        .onDisappear {
            revision = UUID()
            visible = false
        }
    }

    // MARK: Face

    private var header: some View {
        let path = source, loss = reading.trouble(in: path)
        let reason = loss.map { $0.denied ? refusal : absence }
        return WorkHeader((path as NSString).lastPathComponent, detail: detail(path, loss), middle: true,
                          hint: [reason, workPath(path)].compactMap { $0 }.joined(separator: "\n"), notice: $notice) {
            WorkButton(orbitText("Finder’da aç", "Open in Finder"), symbol: "arrow.up.forward.app", iconOnly: true, size: .regular) { show(path) }
            WorkMenu(orbitText("Klasör seçenekleri", "Folder options"), options(path))
        }
        .frame(height: 36).workReading(reading.entries(path)?.count)
    }
    /// How much there is and what is new. While the folder is lost: since when.
    private func detail(_ path: String, _ loss: FolderReading.Loss?) -> Text {
        // An empty line keeps the name in its place until there is something to say.
        let blank = Text(verbatim: " ")
        guard let entries = reading.entries(path) else {
            return loss == nil && slow ? Text(verbatim: orbitText("Okunuyor…", "Reading…")) : blank
        }
        if let loss {
            let time = loss.listed.map { orbitText(" · Son liste ", " · Listed ") + WorkWhen.short($0) } ?? ""
            let sign = Text(Image(systemName: "exclamationmark.triangle.fill"))
            return (sign + Text(verbatim: " " + orbitText("Ulaşılamıyor", "Unavailable") + time)).foregroundStyle(WorkInk.gold)
        }
        let format = OrbitFormat.current
        let count = Text(verbatim: format.number(Double(entries.count), grouping: true) + orbitText(" öğe", entries.count == 1 ? " item" : " items"))
        guard !reading.fresh.isEmpty else { return count }
        let news = Text(verbatim: " · " + format.number(Double(reading.fresh.count), grouping: true) + orbitText(" yeni", " new"))
        return count + news.fontWeight(.semibold).foregroundStyle(WorkInk.mint)
    }
    private var absence: String { orbitText("Taşınmış ya da diski çıkarılmış olabilir.", "It may have moved, or its disk was removed.") }
    private var refusal: String { orbitText("Orbit’in bu klasörü okuma izni yok.", "Orbit isn’t allowed to read this folder.") }

    @ViewBuilder private func content(_ run: Double) -> some View {
        if let entries = reading.entries(source) {
            if entries.isEmpty {
                WorkIntro(art: .drawing(.folder, active: false), title: orbitText("Bu klasör boş", "This folder is empty"),
                          text: orbitText("Yeni dosyalar burada görünür.", "New files show up here."))
            } else {
                files(entries, lost: reading.trouble(in: source) != nil, run)
            }
        } else if let loss = reading.trouble(in: source) {
            WorkIntro(art: .symbol("exclamationmark.triangle", WorkInk.ember), title: orbitText("Klasöre ulaşılamıyor", "Can’t reach the folder"),
                      text: loss.denied ? refusal : absence, style: .failure,
                      primary: (orbitText("Klasör seç", "Choose folder"), "folder", { choose() }), secondary: remedy(loss))
        } else {
            ZStack { if slow { ProgressView().controlSize(.small) } }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    private func remedy(_ loss: FolderReading.Loss) -> WorkIntro<EmptyView>.Command {
        if loss.denied { return (orbitText("İzni aç", "Open Settings"), nil, { allow() }) }
        return (orbitText("Tekrar dene", "Retry"), "arrow.clockwise", { revision = UUID() })
    }
    private func files(_ entries: [WorkFileIndex.Entry], lost: Bool, _ run: Double) -> some View {
        let room = FolderRoom(entries.count), first = entries.prefix(room.visible).map(\.path)
        return ScrollViewReader { reader in
            WorkRows(items: entries, height: room.row, gap: FolderRoom.gap, visible: room.visible) { entry in
                item(entry, room).disabled(lost).focused($row, equals: entry.path)
                    .fileArrival(run, first.firstIndex(of: entry.path) ?? first.count, of: first.count).transition(.fileLanding)
            }
            .onMoveCommand { way in
                let step = way == .up ? -1 : way == .down ? 1 : 0
                guard step != 0, let next = FolderReading.next(step, from: row, in: entries) else { return }
                reader.scrollTo(next)
                // A row that was out of sight exists only after the scroll.
                DispatchQueue.main.async { row = next }
            }
        }
        .animation(CardLook.travel(reduced: still), value: entries).workChange(lost)
    }
    private func item(_ entry: WorkFileIndex.Entry, _ room: FolderRoom) -> some View {
        let name = (entry.path as NSString).lastPathComponent
        var detail = entry.folder ? orbitText("Klasör", "Folder") : nil
        if let size = entry.size { detail = WorkFileIndex.size(size) }
        return WorkRow(title: name, middle: true, detail: detail, place: room.visible == 5 ? .trailing(130) : .below,
                       fresh: reading.fresh.contains(entry.path), height: room.row, help: name, commands: commands(entry.path),
                       action: (entry.folder ? orbitText("Klasörü açar", "Opens the folder") : orbitText("Dosyayı açar", "Opens the file"), { open(entry.path) }), lead: {
            FolderIcon(path: entry.path, side: room.icon, scale: CGFloat(tile.scale), example: tile.showsExample, live: !tile.isPreview) { open(entry.path) }
        })
    }

    // MARK: Commands

    private func options(_ path: String) -> [WorkCommand] {
        var list = [WorkCommand(orbitText("Finder’da aç", "Open in Finder"), "arrow.up.forward.app") { show(path) },
                    WorkCommand(orbitText("Klasörü değiştir…", "Change folder…"), "folder") { choose() }]
        if !reading.fresh.isEmpty {
            list.append(WorkCommand(orbitText("Yeni işaretlerini kaldır", "Clear new marks"), "checkmark", separated: true) { reading.seen() })
        }
        return list
    }
    private func commands(_ path: String) -> [WorkCommand] {
        [WorkCommand(orbitText("Aç", "Open"), "arrow.up.forward.app") { open(path) },
         WorkCommand(orbitText("Finder’da göster", "Show in Finder"), "folder") { reveal(path) }]
    }
    private func choose() {
        guard !tile.isPreview, let url = workChoose([], folders: true).first else { return }
        tile.options["source"] = url.path
        revision = UUID()
        notice = nil
    }
    private func show(_ path: String) {
        guard !tile.isPreview else { return }
        find(path, FileReach.readable, lost: { fail(path) }) {
            if NSWorkspace.shared.open(URL(fileURLWithPath: path)) { done() } else { fail(path) }
        }
    }
    private func open(_ path: String) {
        guard !tile.isPreview, moments.click.counts(path) else { return }
        find(path) {
            if reading.fresh.contains(path) { reading.seen(path) }
            if NSWorkspace.shared.open(URL(fileURLWithPath: path)) { done() } else { fail(path) }
        }
    }
    private func reveal(_ path: String) {
        guard !tile.isPreview else { return }
        find(path) {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            done()
        }
    }
    private func find(_ path: String, then go: @escaping () -> Void) {
        let name = (path as NSString).lastPathComponent
        find(path, FileReach.exists, lost: { notice = .failed(orbitText("\(name) bulunamadı", "\(name) not found")) }, then: go)
    }
    /// The disk is asked away from the main thread, because it may not answer.
    private func find(_ path: String, _ check: @escaping FileReach.Check, lost: @escaping () -> Void, then go: @escaping () -> Void) {
        let name = (path as NSString).lastPathComponent, folder = source, note = WorkNotice.waiting(name)
        FileReach.shared.press(path, on: tile.id, shown: { [weak tile] in tile?.isOnDesk == true }, check, slow: { notice = note }, then: { answer in
            if notice?.id == note.id { notice = nil }
            // The card shows another folder by now.
            guard folder == source else { return }
            switch answer {
            case .yes: go()
            case .no: lost()
            case .silent: notice = .unreachable(name)
            }
        })
    }
    private func fail(_ path: String) {
        let name = (path as NSString).lastPathComponent
        notice = .failed(orbitText("\(name) açılamadı", "Couldn’t open \(name)"))
    }
    private func done() { if notice != nil { notice = nil } }
    private func allow() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") { NSWorkspace.shared.open(url) }
    }

    // MARK: Reading

    private func watch(_ target: Key) async {
        guard target.visible, !target.path.isEmpty else { return }
        while !Task.isCancelled {
            guard let answer = await Self.reader.read(target.path), !Task.isCancelled, target == key else { return }
            var next = reading
            next.take(answer, source: target.path, last: moments.read)
            if next.loss == nil { moments.read = .now }
            // The same list again draws nothing.
            if next != reading { reading = next }
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
        }
    }
    /// The marks of new files end when the pointer leaves after a look at the card.
    private func visit(_ inside: Bool) {
        guard !tile.isPreview else { return }
        if inside {
            moments.entered = .now
        } else {
            if FolderReading.visited(from: moments.entered, to: .now), !reading.fresh.isEmpty { reading.seen() }
            moments.entered = nil
        }
    }
}

/// A click on the icon opens the file. Pulling it takes a copy along, while a
/// drag at the name moves the card.
private struct FolderIcon: View {
    let path: String
    let side: CGFloat
    let scale: CGFloat
    /// An example names files that do not exist. Its icons come from the type.
    let example: Bool
    let live: Bool
    let open: () -> Void
    @State private var picture: CGImage?

    var body: some View {
        FileIcon(path: path, byType: example, app: false, side: side * scale) { picture = $0 }
            .frame(width: side, height: side)
            .overlay {
                if live {
                    ShelfDrag(urls: [URL(fileURLWithPath: path, isDirectory: false)], picture: picture, click: open)
                        .widgetInput().pointerStyle(.grabIdle).help(orbitText("Aç veya dışarı sürükle", "Open or drag out"))
                }
            }
    }
}
