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
        DeskPanel.askForKeys()
        if panel.runModal() == .OK { parkPersonal(panel.urls) }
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

    // Drops append. An earlier page or a full row must never suggest replacement.
    func layout(receiving: Bool, reduced: Bool) -> (width: CGFloat, slot: Bool) {
        let slot = receiving && !reduced && index == count - 1 && (1...2).contains(range.count)
        return (222 / CGFloat(max(1, range.count + (slot ? 1 : 0))), slot)
    }

    func next(_ offset: Int) -> Int {
        (index + count + offset % count) % count
    }
}

struct PersonalFiles: View {
    @ObservedObject var tile: Tile
    @State private var page = 0
    @State private var receiving = false
    @State private var missing = false
    /// The disk of the file gave no answer, which is not the same as a file that moved.
    @State private var silent = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    private func open(_ path: String) {
        guard !tile.isPreview, tile.personalPaths.contains(path) else { return }
        FileReach.shared.press(path, on: tile.id, shown: { [weak tile] in tile?.isOnDesk == true }) { answer in
            guard tile.personalPaths.contains(path) else { return }
            silent = answer == .silent
            missing = answer != .yes || !NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
    }

    private func paging(_ files: PersonalFilePage, offset: Int) -> some View {
        let title = offset < 0 ? orbitText("Önceki dosyalar", "Previous files") : orbitText("Sonraki dosyalar", "Next files")
        return Button { page = files.next(offset) } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: 11, weight: .bold)).frame(width: 23, height: 25)
        }
        .accessibilityLabel(title).help(title)
    }

    private func header(_ files: PersonalFilePage, count: Int) -> some View {
        HStack(spacing: 3) {
            Button { if !tile.isPreview { tile.choosePersonal() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "tray.fill").font(.system(size: 14)).foregroundStyle(Color.rgb(0x9adfff))
                    Text(orbitText("Dosyalar", "Files")).font(.system(size: 15, weight: .semibold))
                    if count > 0 {
                        Text(verbatim: String(count))
                            .font(.system(size: 11.5, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(Color.rgb(0x9adfff))
                            .padding(.horizontal, 6).frame(height: 18)
                            .background(.black.opacity(0.24), in: Capsule())
                        Spacer(minLength: 0)
                        Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                            .frame(width: 25, height: 25)
                            .background(.white.opacity(0.14), in: Circle())
                    }
                }
                .frame(height: 26)
            }
            .accessibilityLabel(orbitText("Dosya ekle", "Add files"))
            .accessibilityValue(String(count))
            .help(orbitText("Dosya ekle", "Add files"))
            if count == 0 { Spacer(minLength: 0) }
            if files.count > 1 {
                paging(files, offset: -1)
                Text(verbatim: "\(files.index + 1)/\(files.count)")
                    .font(.system(size: 11.5, weight: .medium)).monospacedDigit()
                    .accessibilityLabel(orbitText("Sayfa", "Page") + " \(files.index + 1) / \(files.count)")
                paging(files, offset: 1)
            }
        }.frame(height: 26)
    }

    private func file(_ path: String, caption: PersonalFileCaption, width: CGFloat) -> some View {
        return Button { open(path) } label: {
            VStack(spacing: caption.folder == nil ? 2 : 1) {
                UtilityArtwork(kind: .document(caption.name), side: caption.folder == nil ? 48 : 34)
                Text(verbatim: caption.name).font(.system(size: 12, weight: .medium))
                if let folder = caption.folder {
                    Text(verbatim: folder).font(.system(size: 12)).opacity(0.86)
                }
            }
            .lineLimit(1).truncationMode(.middle)
            .padding(.horizontal, 2)
            .frame(width: width, height: 67)
        }
        .help(tile.isPreview ? caption.spoken : path)
        .accessibilityLabel(Text(verbatim: caption.spoken))
        .accessibilityHint(orbitText("Dosyayı açar", "Opens the file"))
    }

    private var empty: some View {
        Button { if !tile.isPreview { tile.choosePersonal() } } label: {
            HStack(spacing: 10) {
                UtilityArtwork(kind: .folder, side: 58)
                VStack(alignment: .leading, spacing: 2) {
                    Text(orbitText("Dosya seç…", "Choose files…")).font(.system(size: 14, weight: .semibold))
                    Text(orbitText("veya buraya sürükle", "or drag them here"))
                        .font(.system(size: 12)).opacity(0.82)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 13))
            .overlay {
                RoundedRectangle(cornerRadius: 13)
                    .strokeBorder(.white.opacity(0.32), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
    }

    private func content(_ paths: [String]) -> some View {
        let files = PersonalFilePage(items: paths.count, selected: page)
        let captions = PersonalFileCaption.captions(for: paths)
        let layout = files.layout(receiving: receiving, reduced: reduced)
        return VStack(spacing: 4) {
            header(files, count: paths.count)
            if paths.isEmpty { empty }
            else {
                HStack(spacing: 0) {
                    ForEach(files.range, id: \.self) { index in
                        file(paths[index], caption: captions[index], width: layout.width)
                    }
                    if layout.slot {
                        Image(systemName: "arrow.down")
                            .frame(width: layout.width - 8, height: 61)
                            .overlay {
                                RoundedRectangle(cornerRadius: 11)
                                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            }
                            .frame(width: layout.width, height: 67)
                            .allowsHitTesting(false).accessibilityHidden(true)
                            .transition(.opacity)
                    }
                }.id(files.index).transition(.opacity)
            }
        }
        .frame(width: 222, height: 106)
        .frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
        .buttonStyle(UtilityButtonStyle())
        .overlay {
            if receiving {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.cyan.opacity(0.12))
                    .strokeBorder(Color.rgb(0x96eaff), lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .animation(reduced ? nil : .easeOut(duration: 0.17), value: files.index)
        .animation(reduced ? nil : .easeOut(duration: 0.17), value: receiving)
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

struct PersonalClipboard: View {
    @ObservedObject var tile: Tile
    @ObservedObject private var session: ClipboardSession
    @State private var client = UUID()
    @State private var confirm = false
    @State private var copiedIndex: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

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
        HStack(spacing: 11) {
            UtilityArtwork(kind: .clipboard, side: 70)
                .background(Circle().fill(.purple.opacity(0.16)).blur(radius: 10))
            VStack(alignment: .leading, spacing: 5) {
                Button { if !tile.isPreview { confirm = true } } label: {
                    Text(title).font(.system(size: 16, weight: .semibold))
                }.help(orbitText("Pano takibini başlat", "Start clipboard tracking"))
                Text(session.denied ? orbitText("Sistem Ayarları’nda pano erişimini aç.", "Allow paste access in System Settings.")
                                    : orbitText("Son iki metni bu oturumda göster.", "Show the last two texts this session."))
                    .font(.system(size: 12.5, weight: .medium)).opacity(0.83)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Button { confirm = true } label: {
                    Label(session.denied ? orbitText("Yeniden dene", "Retry") : orbitText("Takibi başlat", "Start tracking"),
                          systemImage: session.denied ? "arrow.clockwise" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 11).frame(height: 27)
                        .foregroundStyle(Color.rgb(0x18152b))
                        .background(Color.rgb(0xd4c0ff), in: Capsule())
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var header: some View {
        HStack(spacing: 5) {
            Image(systemName: "clipboard.fill").foregroundStyle(Color.rgb(0xd4c0ff))
            Text(title).font(.system(size: 15, weight: .semibold))
            Spacer(minLength: 3)
            Button {
                session.stop()
                copiedIndex = nil
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "stop.fill").font(.system(size: 8))
                    Text(orbitText("Durdur ve sil", "Stop and clear"))
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .padding(.horizontal, 9).frame(height: 25)
                .background(.white.opacity(0.12), in: Capsule())
            }
            .help(orbitText("Takibi durdur ve karttaki metinleri sil", "Stop tracking and clear the card"))
        }
    }

    private func entry(_ line: String, index: Int) -> some View {
        let link = (tile.isPreview && index == 1) || line.hasPrefix("https://") || line.hasPrefix("http://")
        let copied = copiedIndex == index
        let tint = link ? Color.rgb(0x80e5ff) : Color.rgb(0xd6bcff)
        let hint = copied ? orbitText("Kopyalandı", "Copied") : orbitText("Kopyala", "Copy")
        return Button { copy(index, line: line) } label: {
            HStack(spacing: 7) {
                Image(systemName: link ? "link" : "text.quote")
                    .font(.system(size: 12.5, weight: .semibold))
                    .frame(width: 25, height: 25)
                    .foregroundStyle(tint)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                Text(verbatim: line).font(.system(size: 13, weight: .medium))
                    .lineLimit(1).truncationMode(link ? .middle : .tail)
                Spacer(minLength: 0)
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(copied && !differentiate ? .mint : .white.opacity(0.79))
                    .frame(width: 21, height: 25)
                    .contentTransition(reduced ? .identity : .opacity)
            }.frame(height: 30)
        }
        .help(hint)
        .accessibilityLabel(line)
        .accessibilityValue(hint)
        .accessibilityHint(orbitText("Metni panoya kopyalar", "Copies the text to the clipboard"))
    }

    private var history: some View {
        let current = lines
        return VStack(spacing: 4) {
            header
            if current.isEmpty {
                HStack(spacing: 10) {
                    UtilityArtwork(kind: .clipboard, side: 43)
                    Text(orbitText("Yeni kopyalanan metin bekleniyor", "Waiting for newly copied text"))
                        .font(.system(size: 13, weight: .medium)).lineLimit(2)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ForEach(current.indices, id: \.self) { index in
                    entry(current[index], index: index)
                }
                Spacer(minLength: 0)
            }
        }
    }

    var body: some View {
        Group {
            if active || tile.isPreview { history }
            else { idle }
        }
        .buttonStyle(UtilityButtonStyle())
        .frame(width: 222, height: 106)
        .frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
        .allowsHitTesting(!tile.isPreview)
        .alert(orbitText("Pano takibi açılsın mı?", "Start clipboard tracking?"), isPresented: $confirm) {
            Button(orbitText("İzle", "Start")) {
                guard !tile.isPreview else { return }
                session.confirm()
                copiedIndex = nil
            }
            Button(orbitText("İptal", "Cancel"), role: .cancel) {}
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
        .animation(reduced ? nil : .easeOut(duration: 0.17), value: copiedIndex)
        .onDisappear { session.detach(client) }
    }
}
