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
        if panel.runModal() == .OK { parkPersonal(panel.urls) }
    }
}

struct PersonalFileOptions:View {
    @ObservedObject var tile:Tile
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            Button("Dosya ekle…") { tile.choosePersonal() }
            Text("Dosyaları karta sürükleyebilirsin. Kaldırmak yalnızca kayıtlı yolu siler.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            ForEach(tile.personalPaths,id:\.self) { path in
                HStack {
                    Text(URL(fileURLWithPath:path).lastPathComponent).lineLimit(1).truncationMode(.middle).help(path)
                    Spacer()
                    Button("Kaldır") { tile.personalPaths = tile.personalPaths.filter { $0 != path } }
                }
            }
        }
    }
}

struct PersonalFiles: View {
    @ObservedObject var tile:Tile
    @State private var page = 0
    @State private var receiving = false
    @State private var missing = false
    private var paths:[String] { tile.personalPaths }
    private var example:Bool { tile.isPreview }
    private var files:[String] {
        example ? PersonalSamples.files : paths.map { URL(fileURLWithPath:$0).lastPathComponent }
    }

    private func symbol(_ name:String) -> String {
        let ext = URL(fileURLWithPath:name).pathExtension.lowercased()
        if ext == "pdf" { return "doc.richtext" }
        if ["md","txt","rtf"].contains(ext) { return "text.alignleft" }
        if UTType(filenameExtension:ext)?.conforms(to:.image) == true { return "photo" }
        return "doc"
    }

    private func action(_ index:Int) {
        guard !tile.isPreview else { return }
        guard paths.indices.contains(index) else { return }
        let url = URL(fileURLWithPath:paths[index])
        guard FileManager.default.fileExists(atPath:url.path), NSWorkspace.shared.open(url) else { missing = true;return }
    }

    var body:some View {
        let entries = files
        let pages = max(1,(entries.count+2)/3)
        let first = min(pages-1,page)*3
        return ZStack {
            HStack {
                Button { if !tile.isPreview { tile.choosePersonal() } } label: {
                    HStack(spacing:6) {
                        Image(systemName:"tray").font(.system(size:12))
                        Text(example ? "\(entries.count) parked" :
                             (entries.isEmpty ? orbitText("Dosyalar","Files"):orbitText("\(entries.count) dosya","\(entries.count) files")))
                            .font(.system(size:13,weight:.medium))
                        if !example && !entries.isEmpty {Image(systemName:"plus.circle.fill").font(.caption)}
                    }.opacity(0.78).frame(height:24).contentShape(Rectangle())
                }.help("Dosya ekle").accessibilityLabel("Dosya ekle, \(entries.count) kayıt")
                Spacer()
                if pages > 1 {
                    Button { page = (min(page,pages-1)+pages-1)%pages } label: {
                        Image(systemName:"chevron.left").frame(width:22,height:22)
                    }.accessibilityLabel("Önceki dosyalar")
                    Button { page = (min(page,pages-1)+1)%pages } label: {
                        Image(systemName:"chevron.right").frame(width:22,height:22)
                    }.accessibilityLabel("Sonraki dosyalar")
                }
            }.frame(width:210).position(x:126,y:27)
            ForEach(first..<min(first+3,entries.count),id:\.self) { i in
                let name = entries[i]
                Button { action(i) } label: {
                    VStack(spacing:4.5) {
                        Image(systemName:symbol(name)).font(.system(size:17,weight:.medium))
                            .frame(width:39,height:39).background(.white.opacity(0.105),in:RoundedRectangle(cornerRadius:8))
                            .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(.white.opacity(0.21),lineWidth:0.85))
                        Text(name).font(.system(size:11.4)).opacity(0.84)
                            .frame(width:71).lineLimit(1).truncationMode(.middle)
                    }.contentShape(Rectangle())
                }.help(name)
                    .position(x:52+CGFloat(i-first)*74,y:74)
            }
            if entries.isEmpty {
                Button { if !tile.isPreview { tile.choosePersonal() } } label:{
                    HStack(spacing:10) {
                        Image(systemName:"plus.circle.fill").font(.system(size:22,weight:.medium))
                        VStack(alignment:.leading,spacing:3) {
                            Text(orbitText("Dosya seç…","Choose files…")).font(.system(size:13,weight:.semibold))
                            Text(orbitText("veya buraya sürükle","or drag them here")).font(.system(size:11.6)).opacity(0.76)
                        }
                    }.frame(width:214,height:56).contentShape(Rectangle())
                    .background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))
                    .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(.white.opacity(0.32),style:StrokeStyle(lineWidth:1,dash:[4,3])))
                }.position(x:126,y:71)
            }
        }.frame(width:252,height:118)
            .overlay(RoundedRectangle(cornerRadius:19).strokeBorder(.white.opacity(receiving ? 0.7 : 0),lineWidth:2).allowsHitTesting(false))
            .onDrop(of:[.fileURL],isTargeted:$receiving) { providers in
                guard !tile.isPreview else { return false }
                for provider in providers {
                    _ = provider.loadObject(ofClass:URL.self) { url,_ in
                        guard let url, url.isFileURL else { return }
                        DispatchQueue.main.async { tile.parkPersonal([url]) }
                    }
                }
                return true
            }
            .alert("Dosya açılamadı",isPresented:$missing) { Button("Tamam",role:.cancel) {} }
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

struct PersonalClipboard:View {
    @ObservedObject var tile:Tile
    @ObservedObject private var session:ClipboardSession
    @State private var client = UUID()
    @State private var confirm = false
    @State private var copied = false
    private var active:Bool { tile.trackingClipboard }
    init(tile:Tile) {
        self.tile = tile
        session = tile.clipboardSession
    }
    private var lines:[String] {
        if active { return session.entries }
        return tile.isPreview ? PersonalSamples.clipboard : []
    }

    nonisolated static func permitted(types:[String]) -> Bool {
        let denied = ["org.nspasteboard.ConcealedType","org.nspasteboard.TransientType","org.nspasteboard.AutoGeneratedType","com.agilebits.onepassword"]
        return types.allSatisfy { type in !denied.contains { type.caseInsensitiveCompare($0) == .orderedSame } }
    }
    private func stop() {
        session.stop(); copied = false
    }
    private func copy(_ line:String) {
        guard !tile.isPreview else { return }
        workCopy(line)
        session.copied()
        copied = true
    }

    var body:some View {
        ZStack {
            HStack(spacing:7) {
                Button { if !active && !tile.isPreview { confirm = true } } label: {
                    HStack(spacing:6) {
                        Image(systemName:"clipboard").font(.system(size:13))
                        Text(tile.isPreview ? "Clipboard" : orbitText("Pano","Clipboard")).font(.system(size:14.6,weight:.medium))
                    }.frame(height:24).contentShape(Rectangle())
                }.help("Pano takibini başlat").disabled(active)
                Spacer()
                if copied { Image(systemName:"checkmark").foregroundStyle(.mint) }
                if active { Button(orbitText("Durdur ve sil","Stop and clear")) { stop() }.font(.system(size:11.5)) }
            }.frame(width:223).position(x:126,y:26)
            if lines.count > 1 {
                Rectangle().fill(.white.opacity(0.1)).frame(width:223,height:0.85).position(x:126,y:73)
            }
            ForEach(lines.indices,id:\.self) { index in
                let line = lines[index]
                Button { copy(line) } label: {
                    HStack(spacing:5) {
                        if (!active && index == 1) || line.hasPrefix("https://") || line.hasPrefix("http://") {
                            Image(systemName:"link").font(.system(size:11))
                        }
                        Text(line).font(.system(size:13.6)).lineLimit(1)
                        Spacer(minLength:0)
                    }.frame(width:223,height:28).opacity(0.89).contentShape(Rectangle())
                }.position(x:126,y:57+CGFloat(index)*30).help("Kopyala")
            }
            if lines.isEmpty && active {
                Text(orbitText("Yeni kopyalanan metin bekleniyor","Waiting for newly copied text")).font(.system(size:12)).opacity(0.7).position(x:126,y:70)
            } else if !active && !tile.isPreview {
                VStack(alignment:.leading,spacing:9) {
                    Text(session.denied ? orbitText("Pano erişimi kapalı · Sistem Ayarları","Paste access off · System Settings") :
                            orbitText("Son iki metni bu oturumda göster","Show the last two texts this session"))
                        .font(.system(size:12.1)).opacity(0.78).minimumScaleFactor(0.84)
                    Button {confirm=true} label:{
                        Label(session.denied ? orbitText("Yeniden dene","Retry"):orbitText("Takibi başlat","Start tracking"),systemImage:"play.fill")
                            .font(.system(size:11.8,weight:.semibold)).padding(.horizontal,12).frame(height:25)
                            .background(.white.opacity(0.13),in:Capsule())
                    }
                }.frame(width:223,alignment:.leading).position(x:126,y:72)
            }
        }.frame(width:252,height:118)
            .alert(orbitText("Pano takibi açılsın mı?","Start clipboard tracking?"),isPresented:$confirm) {
                Button(orbitText("İzle","Start")) {
                    guard !tile.isPreview else { return }
                    session.confirm()
                    copied = false
                }
                Button(orbitText("İptal","Cancel"),role:.cancel) {}
            } message: {
                Text(orbitText("Bundan sonra kopyaladığın son iki metin bellekte tutulur ve ekranda görünür. Gizli bilgiler de görünebilir. Durdurunca silinir.",
                               "The two newest texts copied after you start will be kept in memory and displayed. They may include private information. Stopping clears them."))
            }
            .onAppear { session.attach(client) }
            .task(id:copied) {
                guard copied else { return }
                do { try await Task.sleep(for:.seconds(1)) } catch { return }
                copied = false
            }
            .onDisappear { session.detach(client) }
    }
}
