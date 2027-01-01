import SwiftUI
import UniformTypeIdentifiers

extension Tile {
    var personalPaths: [String] {
        get { personalData([String].self,"pParked") ?? [] }
        set { savePersonalData(newValue,"pParked") }
    }

    func parkPersonal(_ urls:[URL]) {
        var saved = personalPaths
        var known=Set(saved)
        for url in urls where url.isFileURL && (url.host == nil || url.host == "" || url.host == "localhost") {
            guard known.insert(url.path).inserted else{continue}
            saved.append(url.path)
        }
        personalPaths = saved
    }

    @MainActor func choosePersonal() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = true
        if panel.runInFront() == .OK { parkPersonal(panel.urls) }
    }
}

/// Disambiguate across the whole card, including files on other pages.
/// Use only path components in memory. No file lookup or change to the stored paths.
struct PersonalFileCaption: Equatable {
    let name: String
    let folder: String?
    var spoken: String { folder.map { name + " · " + $0 } ?? name }

    static func captions(for paths: [String]) -> [Self] {
        let names = paths.map { ($0 as NSString).lastPathComponent }
        var result = names.map { Self(name: $0, folder: nil) }
        let groups = Dictionary(grouping: names.indices) { names[$0] }
        for matches in groups.values where matches.count > 1 {
            let folders = Dictionary(grouping: matches) { index in
                let parent = (paths[index] as NSString).deletingLastPathComponent
                return (parent as NSString).lastPathComponent
            }
            for (folder, indices) in folders {
                // Same leaf folder in different trees: number siblings instead of exposing ancestors.
                for (position, index) in indices.enumerated() {
                    let context = indices.count == 1 ? folder : folder + " · " + String(position + 1)
                    result[index] = Self(name: names[index], folder: context)
                }
            }
        }
        return result
    }
}

struct PersonalFileOptions: View {
    @ObservedObject var tile: Tile
    var body: some View {
        let paths = tile.personalPaths
        let captions = PersonalFileCaption.captions(for: paths)
        VStack(alignment: .leading, spacing: 6) {
            Button(orbitText("Dosya ekle…", "Add files…")) { tile.choosePersonal() }
            Text(orbitText("Dosyaları karta sürükleyebilirsin. Karttan kaldırdığın dosya klasöründe kalır.",
                           "Drag files to the card. Removing one leaves the file in its folder."))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(paths.enumerated()), id: \.element) { index, path in
                let caption = captions[index]
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: caption.name)
                        if let folder = caption.folder {
                            Text(verbatim: folder).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1).truncationMode(.middle).help(path)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: caption.spoken))
                    Spacer()
                    Button(orbitText("Kaldır", "Remove")) { tile.personalPaths.removeAll { $0 == path } }
                        .accessibilityLabel(orbitText("Karttan kaldır", "Remove from card") + " · " + caption.spoken)
                }
            }
        }
    }
}

struct PersonalFilePage {
    let index: Int
    let count: Int
    let range: Range<Int>

    init(items: Int, selected: Int) {
        count = max(1, (items + 2) / 3)
        index = min(max(0, selected), count - 1)
        range = index * 3 ..< min(index * 3 + 3, items)
    }

    /// Between the two sides of the card.
    static let room = WidgetSize.width - 2 * CardLook.inset

    // Drops append. An earlier page or a full row must never suggest replacement.
    func layout(receiving: Bool, reduced: Bool) -> (width: CGFloat, slot: Bool) {
        let slot = receiving && !reduced && index == count - 1 && (1...2).contains(range.count)
        return (Self.room / CGFloat(max(1, range.count + (slot ? 1 : 0))), slot)
    }

    func next(_ offset: Int) -> Int {
        (index + count + offset % count) % count
    }
}

/// Files at hand, three on a page. A dropped one lands in its place while the others make room.
struct PersonalFiles: View {
    @ObservedObject var tile: Tile
    @State private var page = 0
    @State private var receiving = false
    @State private var missing = false
    /// The disk of the file gave no answer, which is not the same as a file that moved.
    @State private var silent = false
    @State private var over: String?
    /// Where the next page comes from.
    @State private var way = PageWay()
    @State private var tally = CardNumber.Way()
    @Environment(\.accessibilityReduceMotion) private var reduced
    private let text = InkColor.hex(CardLook.text), raised = InkColor.hex(CardLook.raised), accent = InkColor.hex(CardLook.accent)

    private func open(_ path: String) {
        guard !tile.isPreview, tile.personalPaths.contains(path) else { return }
        FileReach.shared.press(path, on: tile.id, shown: { [weak tile] in tile?.isOnDesk == true }) { answer in
            guard tile.personalPaths.contains(path) else { return }
            silent = answer == .silent
            missing = answer != .yes || !NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
    }
    private func add() { if !tile.isPreview { tile.choosePersonal() } }

    private func paging(_ files: PersonalFilePage, offset: Int) -> some View {
        let title = offset < 0 ? orbitText("Önceki dosyalar", "Previous files") : orbitText("Sonraki dosyalar", "Next files")
        return Button {
            way.side = offset < 0 ? -1 : 1
            withTransaction(PagePassage.change(still: reduced, after: NSApp?.currentEvent?.type)) { page = files.next(offset) }
        } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(InkColor.hex(CardLook.quiet))
                .frame(width: 24, height: 28).contentShape(Rectangle())
        }
        .accessibilityLabel(title).help(title)
    }

    private func header(_ files: PersonalFilePage, count: Int) -> some View {
        HStack(spacing: 4) {
            Button(action: add) {
                HStack(spacing: 8) {
                    Text(orbitText("Dosyalar", "Files")).cardText(.title)
                    if count > 0 {
                        RollingDigits(text: String(count), height: 15, down: tally.falls(Double(count)), still: reduced).cardText(.label)
                    }
                    Spacer(minLength: 0)
                }.frame(height: 28).contentShape(Rectangle())
            }
            // The button at the end of the line does the same and is read instead.
            .focusable(false).accessibilityHidden(true)
            if files.count > 1 {
                paging(files, offset: -1)
                Text(verbatim: "\(files.index + 1)/\(files.count)").cardText(.label)
                    .accessibilityLabel(orbitText("Sayfa", "Page") + " \(files.index + 1) / \(files.count)")
                paging(files, offset: 1)
            }
            if count > 0 {
                Button(action: add) {
                    Image(systemName: "plus").font(.system(size: 13, weight: .semibold)).foregroundStyle(text)
                        .frame(width: 28, height: 28).background(raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .contentShape(Rectangle())
                }
                .padding(.leading, 4)
                .accessibilityLabel(orbitText("Dosya ekle", "Add files"))
                .accessibilityValue(String(count))
                .help(orbitText("Dosya ekle", "Add files"))
            }
        }.frame(height: 28)
    }

    /// All names of a page stand on one line, also when one of them needs its folder below it.
    private func file(_ path: String, caption: PersonalFileCaption, width: CGFloat, folders: Bool) -> some View {
        Button { open(path) } label: {
            VStack(spacing: 0) {
                UtilityArtwork(kind: .document(caption.name), side: folders ? 52 : 64)
                Text(verbatim: caption.name).cardText(.note, text, minimum: 1).padding(.top, 6)
                if let folder = caption.folder { Text(verbatim: folder).cardText(.note, minimum: 1) }
            }
            .lineLimit(1).truncationMode(.middle).padding(.horizontal, 6)
            .frame(height: folders ? 88 : 85, alignment: .top).padding(.bottom, 6)
            .frame(width: width, height: 96, alignment: .bottom)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(raised).padding(.horizontal, 2).opacity(over == path ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .onHover { over = $0 ? path : over == path ? nil : over }
        .help(tile.isPreview ? caption.spoken : path)
        .accessibilityLabel(Text(verbatim: caption.spoken))
        .accessibilityHint(orbitText("Dosyayı açar", "Opens the file"))
    }
    /// The place that the file over the card will get.
    private func slot(_ width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(raised)
            .overlay { Image(systemName: "plus").font(.system(size: 18, weight: .medium)).foregroundStyle(accent) }
            .frame(width: 64, height: 64).padding(.bottom, 27).frame(width: width, height: 96, alignment: .bottom)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func row(_ paths: [String], _ files: PersonalFilePage, _ run: Double) -> some View {
        let captions = PersonalFileCaption.captions(for: paths), layout = files.layout(receiving: receiving, reduced: reduced)
        let folders = captions[files.range].contains { $0.folder != nil }
        return HStack(spacing: 0) {
            ForEach(Array(paths[files.range].enumerated()), id: \.element) { place, path in
                file(path, caption: captions[files.range.lowerBound + place], width: layout.width, folders: folders)
                    .fileArrival(run, place, of: files.range.count).transition(.fileLanding)
            }
            if layout.slot { slot(layout.width).transition(.scale(scale: 0.96).combined(with: .opacity)) }
        }.frame(width: PersonalFilePage.room)
    }

    private var empty: some View {
        Button(action: add) {
            HStack(spacing: 16) {
                UtilityArtwork(kind: .folder, side: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(orbitText("Dosya seç", "Choose files")).cardText(.title)
                    Text(orbitText("veya buraya sürükle", "or drag them here")).cardText(.label)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 88)
            .background(raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous)).contentShape(Rectangle())
        }.padding(.bottom, 8)
    }

    private func content(_ paths: [String]) -> some View {
        let files = PersonalFilePage(items: paths.count, selected: page)
        return Arriving(ready: true) { run in
            VStack(spacing: 12) {
                header(files, count: paths.count)
                if paths.isEmpty { empty }
                else { ZStack { row(paths, files, run).id(files.index).transition(PagePassage(way: way)) }.frame(height: 96) }
            }.padding(.horizontal, CardLook.inset).padding(.top, CardLook.inset).padding(.bottom, 12)
        }
        .buttonStyle(CardPress())
        .overlay {
            RoundedRectangle(cornerRadius: tile.cardRadius, style: .continuous).strokeBorder(accent, lineWidth: 2)
                .opacity(receiving ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
        }
        .animation(CardLook.travel(reduced: reduced), value: paths)
        .animation(CardLook.travel(reduced: reduced), value: receiving)
        .animation(CardLook.motion(.press, reduced: reduced), value: over)
        // Drawn in the real size of the card. The sheet of the older panels is smaller.
        .frame(width: WidgetSize.width, height: WidgetSize.wide.height).scaleEffect(1 / WidgetSize.sheetZoom)
        .frame(width: WidgetSize.wide.sheet.width, height: WidgetSize.wide.sheet.height)
    }

    var body: some View {
        if tile.isPreview {
            content(OrbitLanguage.english ? PersonalSamples.files : ["Fatura.pdf", "Göl.jpg", "Fikirler.md"])
                .allowsHitTesting(false)
        } else {
            content(tile.personalPaths)
                .onDrop(of: [.fileURL], isTargeted: $receiving) { providers in
                    guard !tile.isPreview else { return false }
                    for provider in providers {
                        _ = provider.loadObject(ofClass: URL.self) { url, _ in
                            guard let url, url.isFileURL else { return }
                            DispatchQueue.main.async { tile.parkPersonal([url]) }
                        }
                    }
                    return true
                }
                // A new file stands at the end, so its page comes with it.
                .onChange(of: tile.personalPaths.count) { old, now in
                    guard now > old else { return }
                    way.side = 1
                    withTransaction(PagePassage.change(still: reduced, after: nil)) { page = PersonalFilePage(items: now, selected: now).index }
                }
                .alert(orbitText("Dosya açılamadı", "Couldn’t open file"), isPresented: $missing) {
                    Button(orbitText("Tamam", "OK"), role: .cancel) {}
                } message: {
                    Text(silent ? orbitText("Dosyanın diski yanıt vermiyor.", "The disk of the file doesn’t answer.")
                                : orbitText("Taşındıysa dosyayı yeni konumundan tekrar ekle.",
                                            "If the file moved, add it again from its new location."))
                }
        }
    }
}

/// Opt-in only. Tracking starts with the next change, never a pre-existing
/// item. History and its enabled flag stay in memory, outside the layout file.
@MainActor final class ClipboardSession: ObservableObject {
    struct Input {
        var version: ()->Int
        var types: ()->[String]
        var read: ()->String?
        var blocked: ()->Bool = { false }
    }
    private weak var tile: Tile?
    private let source: Input
    private var clients = Set<UUID>()
    private var version: Int?
    private var watcher: Task<Void,Never>?
    @Published private(set) var entries: [String] = []
    @Published private(set) var denied=false
    init(tile:Tile,input:Input? = nil) {
        self.tile = tile
        source = input ?? Input(
            version:{ NSPasteboard.general.changeCount },
            types:{ NSPasteboard.general.types?.map(\.rawValue) ?? [] },
            read:{ NSPasteboard.general.string(forType:.string) },
            blocked:{
                if #available(macOS 15.4,*) { return NSPasteboard.general.accessBehavior == .alwaysDeny }
                return false
            })
    }
    var active:Bool { watcher != nil }
    func attach(_ client:UUID) {
        if tile?.isPreview == false { clients.insert(client) }
    }
    func detach(_ client:UUID) {
        clients.remove(client)
        if clients.isEmpty { stop() }
    }
    func confirm() {
        guard let tile,!tile.isPreview,!clients.isEmpty,!active else { return }
        denied=source.blocked()
        guard !denied else{return}
        version = source.version()
        watcher = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for:.seconds(1)) } catch { return }
                if !Task.isCancelled { self?.receive() }
            }
        }
        tile.trackingClipboard = true
    }
    func stop() {
        watcher?.cancel()
        watcher = nil
        version = nil
        if !entries.isEmpty { entries.removeAll() }
        if tile?.trackingClipboard == true { tile?.trackingClipboard = false }
    }
    func copied() {
        if active { version = source.version() }
    }
    func receive() {
        guard active,tile?.isPreview == false,!clients.isEmpty else { return }
        if source.blocked() {stop();denied=true;return}
        let next = source.version()
        guard next != version else { return }
        version = next
        let types = source.types()
        guard !types.isEmpty, PersonalClipboard.permitted(types:types), source.version() == next,
              let text = source.read(), source.version() == next, !text.isEmpty,
              text.utf8.count <= 65536 else { return }
        entries = [text] + entries.filter { $0 != text }.prefix(1)
    }
    deinit { watcher?.cancel() }
}

/// The sign at the end of a text that a click copies. After a copy a check draws itself in its place for a moment.
struct CopySign: View {
    let done: Bool
    var quiet = InkColor.hex(CardLook.faint)
    var lit = InkColor.hex(CardLook.accent)
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        ZStack {
            Image(systemName: "doc.on.doc").font(.system(size: 13, weight: .medium)).foregroundStyle(quiet).opacity(done ? 0 : 1)
            CheckMark().trim(from: 0, to: done ? 1 : 0).stroke(lit, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .frame(width: 12, height: 10).opacity(done ? 1 : 0)
        }
        .frame(width: 18, height: 18).accessibilityHidden(true)
        .animation(CardLook.motion(done ? .arrive : .change, reduced: still || reduced), value: done)
    }
}

/// The last two copied texts. A new one comes in from above and moves the other down.
struct PersonalClipboard: View {
    @ObservedObject var tile: Tile
    @ObservedObject private var session: ClipboardSession
    @State private var client = UUID()
    @State private var confirm = false
    @State private var copiedIndex: Int?
    @State private var over: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

    private let text = InkColor.hex(CardLook.text), quiet = InkColor.hex(CardLook.quiet), raised = InkColor.hex(CardLook.raised)
    private let accent = InkColor.hex(CardLook.accent)

    private var active: Bool { tile.trackingClipboard && !tile.isPreview }
    private var title: String { orbitText("Pano", "Clipboard") }
    private var lines: [String] {
        if tile.isPreview {
            return OrbitLanguage.english ? PersonalSamples.clipboard : ["Göl kenarında saat 6’da", "example.org"]
        }
        return active ? session.entries : []
    }

    init(tile: Tile) {
        self.tile = tile
        session = tile.clipboardSession
    }

    nonisolated static func permitted(types: [String]) -> Bool {
        let denied = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
                      "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword"]
        return types.allSatisfy { type in
            !denied.contains { type.caseInsensitiveCompare($0) == .orderedSame }
        }
    }

    private func copy(_ index: Int, line: String) {
        guard active, session.active, session.entries.indices.contains(index), session.entries[index] == line else { return }
        guard workCopyConfirmed(line) else {
            copiedIndex = nil
            return
        }
        session.copied()
        copiedIndex = index
    }

    private var idle: some View {
        Arriving(ready: true) { run in
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Button { if !tile.isPreview { confirm = true } } label: { Text(title).cardText(.title) }
                            .help(orbitText("Pano takibini başlat", "Start clipboard tracking"))
                        Text(session.denied ? orbitText("Sistem Ayarları’nda pano erişimini aç", "Allow paste access in System Settings")
                                            : orbitText("Bu oturumda kopyaladığın son iki metin burada durur", "Keeps the last two texts you copy in this session"))
                            .font(CardLook.Role.label.font).foregroundStyle(quiet).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading).fileArrival(run, 0, of: 3)
                    UtilityArtwork(kind: .clipboard, side: 56).fileArrival(run, 1, of: 3)
                }
                Spacer(minLength: 0)
                Button { confirm = true } label: {
                    Text(session.denied ? orbitText("Tekrar dene", "Retry") : orbitText("Takibi başlat", "Start tracking"))
                        .cardText(.title, InkColor.hex(CardLook.onAccent)).frame(maxWidth: .infinity).frame(height: 36)
                        .background(accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                }.fileArrival(run, 2, of: 3)
            }.cardInset()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            // Orbit looks at the clipboard as long as this is lit.
            Circle().fill(accent).frame(width: 6, height: 6).accessibilityHidden(true)
            Text(title).cardText(.title).accessibilityLabel(title + ", " + orbitText("izleniyor", "recording"))
            Spacer(minLength: 0)
            Button {
                session.stop()
                copiedIndex = nil
            } label: {
                Text(orbitText("Durdur ve sil", "Stop and clear")).font(.system(size: 12, weight: .medium)).foregroundStyle(text)
                    .padding(.horizontal, 10).frame(height: 28).background(raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .contentShape(Rectangle())
            }
            .help(orbitText("Takibi durdur ve karttaki metinleri sil", "Stop tracking and clear the card"))
        }.frame(height: 28)
    }

    private func entry(_ line: String, index: Int) -> some View {
        let link = (tile.isPreview && index == 1) || line.hasPrefix("https://") || line.hasPrefix("http://")
        let copied = copiedIndex == index
        let hint = copied ? orbitText("Kopyalandı", "Copied") : orbitText("Kopyala", "Copy")
        return Button { copy(index, line: line) } label: {
            HStack(spacing: 10) {
                Image(systemName: link ? "link" : "text.quote").font(.system(size: 13, weight: .medium)).foregroundStyle(quiet).frame(width: 18)
                Text(verbatim: line).font(CardLook.Role.label.font).foregroundStyle(text)
                    .lineLimit(2).truncationMode(link ? .middle : .tail).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                CopySign(done: copied, lit: differentiate ? text : accent)
            }
            .frame(height: 46)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(raised).padding(.horizontal, -8).opacity(over == index ? 1 : 0)
                    .animation(CardLook.motion(.press, reduced: reduced), value: over)
            }
            .contentShape(Rectangle())
        }
        .onHover { over = $0 ? index : over == index ? nil : over }
        .help(hint)
        .accessibilityLabel(line)
        .accessibilityValue(hint)
        .accessibilityHint(orbitText("Metni panoya kopyalar", "Copies the text to the clipboard"))
    }

    private var history: some View {
        let current = lines
        return VStack(spacing: 8) {
            header
            if current.isEmpty {
                HStack(spacing: 12) {
                    UtilityArtwork(kind: .clipboard, side: 44)
                    Text(orbitText("Yeni kopyalanan metin bekleniyor", "Waiting for newly copied text"))
                        .font(CardLook.Role.label.font).foregroundStyle(quiet).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                }.frame(maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(current.enumerated()), id: \.element) { index, line in
                        entry(line, index: index)
                            .overlay(alignment: .top) {
                                if index > 0 { Rectangle().fill(InkColor.hex(CardLook.track)).frame(height: 1).accessibilityHidden(true) }
                            }
                            // A private text leaves at once. No picture of it stays in a transition.
                            .transition(.asymmetric(insertion: .offset(y: -12).combined(with: .opacity), removal: .identity))
                    }
                }.frame(maxHeight: .infinity, alignment: .top).transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
        }
        // Only here inside. Around both faces it would let the texts fade when the tracking ends.
        .animation(CardLook.travel(reduced: reduced), value: current)
        .padding(CardLook.inset)
    }

    var body: some View {
        Group {
            if active || tile.isPreview { history }
            else { idle }
        }
        .buttonStyle(CardPress())
        // Drawn in the real size of the card. The sheet of the older panels is smaller.
        .frame(width: WidgetSize.width, height: WidgetSize.wide.height).scaleEffect(1 / WidgetSize.sheetZoom)
        .frame(width: WidgetSize.wide.sheet.width, height: WidgetSize.wide.sheet.height)
        .allowsHitTesting(!tile.isPreview)
        .alert(orbitText("Pano takibi açılsın mı?", "Start clipboard tracking?"), isPresented: $confirm) {
            Button(orbitText("İzle", "Start")) {
                guard !tile.isPreview else { return }
                session.confirm()
                copiedIndex = nil
            }
            Button(orbitText("Vazgeç", "Cancel"), role: .cancel) {}
        } message: {
            Text(orbitText("Bundan sonra kopyaladığın son iki metin bellekte tutulur ve ekranda görünür. Gizli bilgiler de görünebilir. Durdurunca silinir.",
                           "The two newest texts copied after you start will be kept in memory and displayed. They may include private information. Stopping clears them."))
        }
        .onAppear { session.attach(client) }
        .onChange(of: session.entries) { _, _ in copiedIndex = nil }
        .task(id: copiedIndex) {
            guard copiedIndex != nil else { return }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            copiedIndex = nil
        }
        .onDisappear { session.detach(client) }
    }
}
