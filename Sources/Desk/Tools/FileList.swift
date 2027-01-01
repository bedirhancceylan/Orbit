import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The list behind the apps and the file shelf: what a person put there, what
/// happened to it last and what can be done with one entry. Only paths are
/// stored. A file itself is never copied, moved or deleted.
@MainActor @Observable final class FileList {
    let tile: Tile
    /// Entries that fit on one page.
    let room: Int
    var page = 0
    var notice: WorkNotice?
    /// Not found when someone wanted to open them. They stay marked.
    var missing = Set<String>()
    var running = Set<String>()
    /// Apps that macOS starts at this moment.
    var opening = Set<String>()
    /// Added a moment ago. Only these come down onto the shelf.
    private(set) var arrived = Set<String>()
    /// Added again although it was there already. Its place shows for a moment.
    private(set) var pointed: String?
    /// Counts additions, so that the two marks above end by themselves.
    private(set) var additions = 0
    /// Dropped, chosen or put back since Orbit started. The others are only remembered from before.
    private(set) var given = Set<String>()
    /// The entry under the keyboard, on its name or on its menu.
    @ObservationIgnored var keyboard: String?
    private var names = [String: String]()
    @ObservationIgnored private var click = SingleClick()
    private let reach: FileReach
    /// Somebody looks at the apps now, and something has started or ended since.
    @ObservationIgnored private var looking = false
    @ObservationIgnored private var stale = false
    private var apps: Bool { tile.kind == .apps }

    init(_ tile: Tile, room: Int, reach: FileReach = .shared) {
        self.tile = tile
        self.room = room
        self.reach = reach
        if tile.showsExample, tile.kind == .apps { running = CardSamples.running }
    }

    // MARK: Changes

    func choose() {
        guard !tile.isPreview else { return }
        add(workChoose(apps ? [.applicationBundle] : [.item], folders: !apps, multiple: true))
    }
    func add(_ urls: [URL]) {
        guard !urls.isEmpty, !tile.isPreview else { return }
        let old = tile.workItems
        let new = WorkFileIndex.inserting(urls, into: old, apps: apps)
        guard new != old else {
            refuse(urls, old)
            return
        }
        arrived = Set(new.dropFirst(old.count))
        given.formUnion(arrived)
        pointed = nil
        additions += 1
        tile.workItems = new
        page = (new.count - 1) / room
        if notice?.tone == .bad { notice = nil }
    }
    private func refuse(_ urls: [URL], _ list: [String]) {
        let paths = urls.map { $0.standardizedFileURL.path }
        if let known = paths.first(where: { list.contains($0) }), let index = list.firstIndex(of: known) {
            page = index / room
            arrived = []
            given.formUnion(paths.filter { list.contains($0) })
            pointed = known
            additions += 1
            notice = .failed(already)
        } else if apps {
            notice = .failed(orbitText("Bu bir uygulama değil", "That isn’t an app"))
        }
    }
    private var already: String {
        apps ? orbitText("Bu uygulama zaten listede", "Already in the list") : orbitText("Bu dosya zaten rafta", "Already on the shelf")
    }
    /// Ends the marks of the last addition.
    func settle() async {
        guard additions > 0 else { return }
        do { try await Task.sleep(for: .seconds(1.2)) } catch { return }
        arrived = []
        pointed = nil
    }

    func remove(_ path: String) {
        var list = tile.workItems
        guard !tile.isPreview, let index = list.firstIndex(of: path) else { return }
        let title = name(path)
        list.remove(at: index)
        tile.workItems = list
        missing.remove(path)
        page = min(page, max(0, list.count - 1) / room)
        let text = apps ? orbitText("\(title) çıkarıldı", "\(title) removed") : orbitText("\(title) raftan çıkarıldı", "\(title) taken off the shelf")
        // An entry that is gone cannot say that the keyboard has left it.
        let held = keyboard == path
        if held { keyboard = nil }
        notice = .undo(text, keyboard: held) { [weak self] in self?.restore(path, at: index) }
    }
    func restore(_ path: String, at index: Int) {
        let list = WorkFileIndex.restoring(path, at: index, in: tile.workItems)
        given.insert(path)
        tile.workItems = list
        page = (list.firstIndex(of: path) ?? 0) / room
    }

    /// The person picks where a moved entry is now, or another one for its place.
    func replace(_ path: String) {
        guard !tile.isPreview, tile.workItems.contains(path),
              let picked = workChoose(apps ? [.applicationBundle] : [.item], folders: !apps).first else { return }
        put(picked, for: path)
    }
    func put(_ picked: URL, for path: String) {
        var list = tile.workItems
        guard let index = list.firstIndex(of: path) else { return }
        guard !apps || WorkFileIndex.application(picked) else {
            notice = .failed(orbitText("Bu bir uygulama değil", "That isn’t an app"))
            return
        }
        let target = picked.standardizedFileURL.path
        guard path == target || !list.contains(target) else {
            notice = .failed(already)
            return
        }
        list[index] = target
        given.insert(target)
        tile.workItems = list
        missing.remove(path)
        notice = nil
    }

    // MARK: Use

    func open(_ path: String) {
        guard !tile.isPreview, !opening.contains(path), click.counts(path) else { return }
        let app: FileReach.Check = { FileReach.exists($0) && WorkFileIndex.application(URL(fileURLWithPath: $0)) }
        find(path, apps ? app : FileReach.exists) { [weak self] in self?.start(path) }
    }
    /// The disk has just answered, so nothing here has to wait for it.
    private func start(_ path: String) {
        let url = URL(fileURLWithPath: path)
        guard apps else {
            if !NSWorkspace.shared.open(url) { fail(path) }
            return
        }
        let real = Self.real(url)
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleURL.map(Self.real) == real }) {
            if !app.activate(options: []) { fail(path) }
            return
        }
        opening.insert(path)
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = false
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            DispatchQueue.main.async {
                self.opening.remove(path)
                if error != nil { self.fail(path) }
                self.look()
            }
        }
    }
    func reveal(_ path: String) {
        guard !tile.isPreview else { return }
        find(path, FileReach.exists) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
    }
    /// Goes on when the file is there. The disk is asked away from the main thread, because it may not answer.
    private func find(_ path: String, _ check: @escaping FileReach.Check, then go: @escaping () -> Void) {
        guard path.hasPrefix("/") else {
            lose(path)
            return
        }
        let note = WorkNotice.waiting(name(path)), before = notice?.id
        reach.press(path, on: tile.id, check, slow: { [weak self] in
            if let self, !undoes(since: before) { notice = note }
        }, then: { [weak self] answer in
            guard let self else { return }
            if notice?.id == note.id { notice = nil }
            // Taken off the card in the meantime.
            guard tile.workItems.contains(path) else { return }
            let quiet = undoes(since: before)
            switch answer {
            case .yes:
                found(path)
                go()
            case .no where quiet: missing.insert(path)
            case .no: lose(path)
            case .silent: if !quiet { notice = .unreachable(name(path), app: apps) }
            }
        })
    }
    /// Another entry was taken off while the disk was asked. Only this line can bring it back, so a late answer leaves it.
    private func undoes(since press: UUID?) -> Bool { notice.map { $0.undoes && $0.id != press } ?? false }
    private func found(_ path: String) {
        missing.remove(path)
        if notice?.tone == .bad { notice = nil }
    }
    func lose(_ path: String) {
        let title = name(path)
        missing.insert(path)
        notice = .failed(orbitText("\(title) bulunamadı", "\(title) not found"), button: orbitText("Yeniden seç", "Choose again")) { [weak self] in
            guard let self else { return }
            // The line takes itself away after its button. A message that the choice leaves has to come later.
            DispatchQueue.main.async { self.replace(path) }
        }
    }
    func fail(_ path: String) {
        let title = name(path)
        notice = .failed(orbitText("\(title) açılamadı", "Couldn’t open \(title)"))
    }

    // MARK: Apps

    /// macOS tells when an app starts or quits. Nothing asks for it on a timer.
    func look() {
        guard apps, !tile.isPreview else { return }
        stale = true
        guard !looking else { return }
        looking = true
        // Following the links asks the disk of every app, so it must not happen on the main thread.
        Task {
            while stale {
                stale = false
                let paths = tile.workItems, open = NSWorkspace.shared.runningApplications.compactMap(\.bundleURL)
                let now = await withCheckedContinuation { done in
                    DispatchQueue.global(qos: .userInitiated).async { done.resume(returning: Self.running(paths, open: open)) }
                }
                if now != running { running = now }
            }
            looking = false
        }
    }
    /// Safari stands in the Applications folder as a link, and macOS names the place behind it.
    nonisolated static func running(_ paths: [String], open: [URL]) -> Set<String> {
        let places = Set(open.map(real))
        return Set(paths.filter { places.contains(real(URL(fileURLWithPath: $0))) })
    }
    private nonisolated static func real(_ url: URL) -> String { url.resolvingSymlinksInPath().path }
    func readNames() async {
        guard apps, !tile.isPreview else { return }
        let paths = tile.workItems
        let read = await Task.detached(priority: .utility) { WorkFileIndex.appNames(paths) }.value
        if !Task.isCancelled, read != names { names = read }
    }

    // MARK: Words

    /// The file name until the one of Finder is known. An app goes without its ending.
    func name(_ path: String) -> String {
        let file = path as NSString
        guard apps else { return file.lastPathComponent }
        return names[path] ?? (file.lastPathComponent as NSString).deletingPathExtension
    }
    func commands(_ path: String) -> [WorkCommand] {
        [
            WorkCommand(orbitText("Aç", "Open"), "arrow.up.forward.app") { self.open(path) },
            WorkCommand(orbitText("Finder’da göster", "Show in Finder"), "folder") { self.reveal(path) },
            WorkCommand(orbitText("Yeniden seç…", "Choose again…"), "arrow.triangle.2.circlepath") { self.replace(path) },
            WorkCommand(apps ? orbitText("Listeden çıkar", "Remove from list") : orbitText("Raftan çıkar", "Remove from shelf"),
                        "minus.circle", separated: true) { self.remove(path) }
        ]
    }
}

/// People open a file in Finder with two clicks. Here one is enough, and the
/// second one must not open the file again.
struct SingleClick {
    private var path = ""
    private var date = Date.distantPast
    mutating func counts(_ path: String, at now: Date = .now) -> Bool {
        let again = path == self.path && now.timeIntervalSince(date) < 0.5
        self.path = path
        date = now
        return !again
    }
}

/// What a card says about a disk that takes long or does not answer.
extension WorkNotice {
    static func waiting(_ name: String) -> WorkNotice {
        .note(orbitText("\(name) için diskin yanıtı bekleniyor", "Waiting for the disk with \(name)"))
    }
    static func unreachable(_ name: String, app: Bool = false) -> WorkNotice {
        .failed(app ? orbitText("\(name) uygulamasına ulaşılamıyor", "\(name) can’t be reached")
                    : orbitText("\(name) dosyasına ulaşılamıyor", "\(name) can’t be reached"))
    }
}

/// A path for a tooltip, with ~ in the place of the home folder.
func workPath(_ path: String) -> String { (path as NSString).abbreviatingWithTildeInPath }

/// The message of an empty card. There is no header that could give its place.
struct FileMessage: View {
    let list: FileList
    var body: some View {
        ZStack {
            if let notice = list.notice {
                WorkNoticeLine(notice: notice) { list.notice = nil }.id(notice.id).transition(.opacity)
            }
        }
        .frame(height: WidgetSize.buttonHeight).workChange(list.notice?.id)
    }
}

/// Tells the list which entry has the keyboard.
struct FileKeyboard: ViewModifier {
    let path: String
    let list: FileList
    @FocusState private var within: Bool

    func body(content: Content) -> some View {
        content.focused($within).onChange(of: within) { _, now in
            if now { list.keyboard = path } else if list.keyboard == path { list.keyboard = nil }
        }
        // Another page takes the entry away with the keyboard on it.
        .onDisappear { if list.keyboard == path { list.keyboard = nil } }
    }
}

extension View {
    /// The ring of the keyboard. It stays inside the card and has its accent.
    func fileFocus(_ on: Bool) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2)
                .opacity(on ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

// MARK: Motion

/// One of several things that come to a card as a wave. The first leads, each next one starts a little later.
private struct FileArrival: ViewModifier, Animatable {
    var run: Double
    let index: Int
    let count: Int
    var animatableData: Double { get { run } set { run = newValue } }
    func body(content: Content) -> some View {
        let share = CardArrival.share(run, index, of: count)
        content.opacity(share).scaleEffect(0.96 + 0.04 * share).offset(y: (1 - share) * 8)
    }
}
extension View {
    func fileArrival(_ run: Double, _ index: Int, of count: Int) -> some View { modifier(FileArrival(run: run, index: index, count: count)) }
}
extension AnyTransition {
    /// A file that was just put here comes down to its place. One that is taken off only fades.
    static let fileLanding = AnyTransition.asymmetric(insertion: .offset(y: -12).combined(with: .scale(scale: 0.96)).combined(with: .opacity),
                                                      removal: .scale(scale: 0.96).combined(with: .opacity))
}

// MARK: Dropping

/// The files of one drop. Each is read by itself, all are handed on together and
/// in the order in which they were dropped.
@MainActor private final class FileDropBatch {
    private var urls: [URL?]
    private var waiting: Int
    private let done: ([URL]) -> Void

    init(_ providers: [NSItemProvider], done: @escaping ([URL]) -> Void) {
        urls = Array(repeating: nil, count: providers.count)
        waiting = providers.count
        self.done = done
        for (index, provider) in providers.enumerated() {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                DispatchQueue.main.async { self.take(url, at: index) }
            }
        }
    }
    private func take(_ url: URL?, at index: Int) {
        if let url, url.isFileURL { urls[index] = url }
        waiting -= 1
        if waiting == 0 { done(urls.compactMap { $0 }) }
    }
}

private struct FileDrop: ViewModifier {
    @ObservedObject var tile: Tile
    @Binding var over: Bool
    let receive: ([URL]) -> Void

    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity)
            // The whole card takes the files, not only the room inside its edge.
            .padding(WidgetSize.inset).contentShape(Rectangle())
            .onDrop(of: [.fileURL], isTargeted: $over) { providers in
                guard !tile.isPreview, !providers.isEmpty else { return false }
                _ = FileDropBatch(providers, done: receive)
                return true
            }
            .padding(-WidgetSize.inset)
            .workDropRim(over, radius: tile.cardRadius)
    }
}

extension View {
    func fileDrop(_ tile: Tile, over: Binding<Bool>, receive: @escaping ([URL]) -> Void) -> some View {
        modifier(FileDrop(tile: tile, over: over, receive: receive))
    }
}
