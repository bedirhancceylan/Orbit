import SwiftUI
import UniformTypeIdentifiers
import ImageIO

private func workFolder(_ path: String) throws -> [URL] {
    try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: path),
        includingPropertiesForKeys: [.fileSizeKey, .contentTypeKey], options: [.skipsHiddenFiles])
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
}

private func workThumb(_ path: String) -> NSImage? {
    let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 720]
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else { return nil }
    return NSImage(cgImage: cg, size: .zero)
}

struct WorkPhotos: View {
    @ObservedObject var tile: Tile
    @State private var paths = [String]()
    @State private var current = 0
    @State private var photo: NSImage?
    @State private var error = ""
    var interval: Int { Int(tile.options["period"] ?? "30") ?? 30 }
    var source: String { tile.options["source"] ?? "" }
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                WorkHeading("Fotoğraflar","photo.on.rectangle")
                Spacer()
                Picker("Geçiş", selection: tile.workOption("period","30")) {
                    Text("Elle").tag("0")
                    ForEach(["10","30","120"], id:\.self) { Text("\($0) sn").tag($0) }
                }.fixedSize().labelsHidden()
                Button("Seç") {
                    if let url = workChoose([.image], folders: true).first {
                        tile.options["source"] = url.path
                        if source == url.path { load() }
                    }
                }
            }
            if let photo {
                Image(nsImage: photo).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 14))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                WorkGuide("photo", error.isEmpty ? "Tek bir görsel ya da slayt gösterisi için bir klasör seç." : error)
            }
            if !paths.isEmpty {
                HStack {
                    Button("Önceki", systemImage: "chevron.left") { advance(-1) }.labelStyle(.iconOnly)
                    Spacer()
                    Text("\(current + 1) / \(paths.count)").monospacedDigit().font(.caption)
                    Spacer()
                    Button("Sonraki", systemImage: "chevron.right") { advance(1) }.labelStyle(.iconOnly)
                }
            }
        }
        .onAppear { load() }
        .task(id: interval) {
            guard !tile.isPreview, interval > 0 else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(interval)) } catch { return }
                if paths.count > 1 { advance(1) }
            }
        }
    }

    func load() {
        guard !tile.isPreview, !source.isEmpty else { return }
        let folder = source
        Task {
            let items = await Task.detached {
                var directory: ObjCBool = false
                guard FileManager.default.fileExists(atPath: folder, isDirectory: &directory) else { return [String]() }
                if !directory.boolValue { return [folder] }
                return ((try? workFolder(folder)) ?? []).filter {
                    UTType(filenameExtension: $0.pathExtension)?.conforms(to: .image) == true
                }.map(\.path)
            }.value
            guard source == folder else { return }
            paths = items
            current = 0
            if items.isEmpty {
                photo = nil
                error = "Görsel bulunamadı. Dosya erişimini kontrol et."
            } else { advance(0) }
        }
    }

    func advance(_ delta: Int) {
        guard !paths.isEmpty else { return }
        current = (current + paths.count + delta) % paths.count
        let path = paths[current]
        Task {
            let image = await Task.detached { workThumb(path) }.value
            guard paths.indices.contains(current), paths[current] == path else { return }
            photo = image
            if image == nil { error = "Görüntü okunamadı." }
        }
    }
}

struct WorkFiles: View {
    @ObservedObject var tile: Tile
    @State private var found = [String]()
    @State private var error = ""
    @State private var running = Set<String>()
    @State private var highlighted = false
    var apps: Bool { tile.kind == .apps }
    var folder: Bool { tile.kind == .folder }
    var source: String { tile.options["source"] ?? "" }
    var paths: [String] { folder ? found : tile.workItems }
    var title: String {
        if folder { return source.isEmpty ? "Klasör" : URL(fileURLWithPath: source).lastPathComponent }
        return apps ? "Uygulamalar" : "Dosya rafı"
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                WorkHeading(title, apps ? "square.grid.2x2" : folder ? "folder" : "tray.2")
                Spacer()
                if folder && !source.isEmpty {
                    Button("Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: source)) }
                }
                Button(folder ? "Klasör seç" : "Ekle", systemImage: folder ? "folder.badge.plus" : "plus") {
                    if folder {
                        if let path = workChoose([], folders: true).first?.path {
                            tile.options["source"] = path
                            refresh()
                        }
                    } else {
                        append(workChoose(apps ? [.applicationBundle] : [.item], folders: !apps, multiple: true))
                    }
                }
            }
            if paths.isEmpty {
                WorkGuide(apps ? "app.dashed" : folder ? "folder.badge.questionmark" : "arrow.down.to.line.compact",
                          !error.isEmpty ? error : apps ? "Sık açtığın uygulamaları ekle ya da buraya sürükle."
                            : folder ? (source.isEmpty ? "İçeriğini göstermek istediğin klasörü seç." : "Klasör boş.")
                            : "Dosyaları buraya bırak, sonra başka bir uygulamaya sürükle. Yalnızca yolları saklanır.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(paths, id: \.self) { path in
                            let url = URL(fileURLWithPath: path)
                            HStack {
                                Button {
                                    guard NSWorkspace.shared.open(url) else { error = "Açılamadı. Konum değişmiş olabilir."; return }
                                    error = ""
                                } label: {
                                    HStack {
                                        Image(nsImage: tile.isPreview ? NSImage() : NSWorkspace.shared.icon(forFile: path))
                                            .resizable().frame(width: 28,height: 28)
                                        Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                        Spacer()
                                        if apps && running.contains(path) { Circle().fill(.green).frame(width: 7,height: 7) }
                                        if folder, !tile.isPreview, let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                                            Text(ByteCountFormatter.string(fromByteCount: Int64(size),countStyle: .file)).font(.caption2)
                                        }
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain).help(path)
                                .onDrag { NSItemProvider(object: url as NSURL) }
                                .widgetInput()
                                if !folder {
                                    Button("Listeden çıkar",systemImage:"xmark.circle") {
                                        tile.workItems = paths.filter { $0 != path }
                                        error = ""
                                    }.labelStyle(.iconOnly)
                                }
                            }.padding(6).workCard()
                        }
                    }
                }
                if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.orange) }
                Text("\(paths.count) öğe").font(.caption).foregroundStyle(.secondary)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(tile.tint.opacity(highlighted ? 1 : 0)))
        .onDrop(of: [.fileURL], isTargeted: $highlighted) { providers in
            guard !tile.isPreview, !folder else { return false }
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url, url.isFileURL else { return }
                    DispatchQueue.main.async { append([url]) }
                }
            }
            return true
        }
        .task {
            guard !tile.isPreview, folder || apps else { return }
            while !Task.isCancelled {
                refresh()
                do { try await Task.sleep(for:.seconds(5)) } catch { return }
            }
        }
    }

    func refresh() {
        if apps {
            running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleURL?.path))
        } else if folder, !source.isEmpty {
            let path = source
            Task {
                let result = await Task.detached { try? workFolder(path).map(\.path) }.value
                guard path == source else { return }
                found = result ?? []
                error = result == nil ? "Klasöre erişilemiyor." : ""
            }
        }
    }

    func append(_ urls: [URL]) {
        var values = paths
        for url in urls where url.isFileURL && !values.contains(url.path) {
            guard !apps || url.pathExtension.lowercased() == "app" else { error = "Bir .app seç."; continue }
            values.append(url.path)
            error = ""
        }
        tile.workItems = values
    }
}

struct WorkLinks: View {
    @ObservedObject var tile: Tile
    @State private var draft = ""
    @State private var error = ""
    @State private var pending: String?
    var reading: Bool { tile.kind == .reading }
    var home: Bool { tile.kind == .home }
    var items: [String] { tile.workItems }
    var body: some View {
        VStack {
            HStack {
                WorkHeading(reading ? "Okuma listesi" : home ? "Ev sahneleri" : "Kestirmeler",
                            reading ? "book" : home ? "house" : "command")
                Spacer()
                Text("\(items.count)").font(.caption).monospacedDigit()
            }
            HStack {
                TextField(reading ? "https://…" : "Kestirmenin tam adı", text: $draft).onSubmit { append(draft) }
                    .widgetInput()
                Button("Ekle") { append(draft) }.disabled(draft.isEmpty)
            }
            if items.isEmpty {
                WorkGuide(reading ? "link.badge.plus" : "square.stack.3d.up",
                          reading ? "Bir bağlantı bırak veya adresi yaz. Okuduğunda işaretleyip listeden çıkar."
                          : home ? "Ev uygulamasındaki bir sahneyi çalıştıran kestirmenin adını gir. En çok 6 sahne ekleyebilirsin."
                          : "Kestirmeler uygulamasından bir kestirmenin adını gir. En çok 12 tane ekleyebilirsin.")
            } else {
                ScrollView {
                    LazyVStack {
                        ForEach(items,id:\.self) { item in
                            HStack {
                                Button {
                                    if reading { launch(item) } else { pending = item }
                                } label: {
                                    HStack {
                                        Image(systemName: reading ? "arrow.up.right" : home ? "house" : "play.fill")
                                            .foregroundStyle(tile.tint)
                                        Text(item).lineLimit(2).truncationMode(.middle)
                                        Spacer()
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain).help(item)
                                Button(reading ? "Okudum" : "Kaldır", systemImage: reading ? "checkmark.circle" : "minus.circle") {
                                    tile.workItems = items.filter { $0 != item }
                                }.labelStyle(.iconOnly)
                            }.padding(10).workCard()
                        }
                    }
                }
            }
            if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.orange) }
        }
        .onDrop(of: [.url], isTargeted: nil) { providers in
            guard reading, !tile.isPreview else { return false }
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    DispatchQueue.main.async { append(url.absoluteString) }
                }
            }
            return true
        }
        .alert("Kestirme çalıştırılsın mı?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), presenting: pending) { item in
            Button("Vazgeç", role: .cancel) {}
            Button("Çalıştır") { launch(item) }
        } message: { item in Text("“\(item)” kestirmesindeki işlemler uygulanacak.") }
    }

    func append(_ input: String) {
        let value = input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if reading {
            guard let url = URL(string: value), ["https","http"].contains(url.scheme?.lowercased() ?? ""),
                  url.host?.isEmpty == false, url.user == nil, url.password == nil else {
                error = "Geçerli bir http veya https adresi gir."; return
            }
        } else if items.count >= (home ? 6 : 12) { error = "Liste dolu."; return }
        guard !items.contains(value) else { error = "Zaten listede."; return }
        tile.workItems = items + [value]
        draft = ""
        error = ""
    }

    func launch(_ item: String) {
        if reading, let url = URL(string: item), ["http","https"].contains(url.scheme?.lowercased() ?? "") {
            NSWorkspace.shared.open(url)
        } else if !reading {
            var parts = URLComponents(string: "shortcuts://run-shortcut")
            parts?.queryItems = [URLQueryItem(name:"name",value:item)]
            if let url = parts?.url { NSWorkspace.shared.open(url) }
        }
    }
}
