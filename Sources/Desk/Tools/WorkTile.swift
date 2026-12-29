import SwiftUI
import UniformTypeIdentifiers

struct WorkTile: View {
    @ObservedObject var tile: Tile
    var body: some View {
        Group {
            switch tile.kind {
            case .note: WorkNote(tile: tile)
            case .quote: WorkQuotes(tile: tile)
            case .photos: WorkPhotos(tile: tile)
            case .apps, .dropZone, .folder: WorkFiles(tile: tile)
            case .shortcut, .home, .reading: WorkLinks(tile: tile)
            case .clipboard: WorkClipboard()
            case .calculator: WorkCalculator()
            case .convert: WorkConverter(tile: tile)
            case .password: WorkSecret()
            case .compare: WorkCompare()
            case .toolbox: WorkAwake()
            case .git: WorkGit(tile: tile)
            case .terminal: WorkPrompt(tile: tile)
            case .trash: WorkTrash()
            case .dropTools: WorkImages()
            case .reminders: WorkReminders()
            case .music: WorkMusic(tile: tile)
            default: EmptyView()
            }
        }
        .tint(tile.tint)
        .buttonStyle(.borderless)
        .disabled(tile.isPreview)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension Tile {
    func workOption(_ key: String, _ fallback: String = "") -> Binding<String> {
        Binding(get: { self.options[key] ?? fallback }, set: { self.options[key] = $0 })
    }

    var workItems: [String] {
        get {
            guard let raw = options["workItems"] else { return [] }
            return (try? JSONDecoder().decode([String].self, from: Data(raw.utf8))) ?? []
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                options["workItems"] = String(decoding: data, as: UTF8.self)
            }
        }
    }
}

struct WorkHeading: View {
    var title: String
    var symbol: String
    init(_ title: String, _ symbol: String) { self.title = title; self.symbol = symbol }
    var body: some View {
        Label(title, systemImage: symbol)
            .labelStyle(.titleAndIcon)
            .font(.headline)
            .lineLimit(1)
    }
}

struct WorkGuide: View {
    var symbol: String
    var text: String
    init(_ symbol: String, _ text: String) { self.symbol = symbol; self.text = text }
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 36, weight: .light)).foregroundStyle(.tint)
            Text(text).multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension View {
    func workCard(_ tint: Color = .primary, _ amount: Double = 0.065) -> some View {
        background(tint.opacity(amount), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

@MainActor
func workChoose(_ types: [UTType], folders: Bool = false, multiple: Bool = false) -> [URL] {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = folders
    panel.canChooseFiles = !types.isEmpty
    if !types.isEmpty { panel.allowedContentTypes = types }
    panel.allowsMultipleSelection = multiple
    panel.canCreateDirectories = false
    return panel.runModal() == .OK ? panel.urls : []
}

func workCopy(_ text: String, privateText: Bool = false) {
    let board = NSPasteboard.general
    board.clearContents()
    if privateText {
        board.declareTypes([.string, .init("org.nspasteboard.ConcealedType"), .init("org.nspasteboard.TransientType")], owner: nil)
        board.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
        board.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
    }
    board.setString(text, forType: .string)
}

private struct WorkNote: View {
    @ObservedObject var tile: Tile
    @State private var current = 0
    @State private var confirm = false
    @FocusState private var editing: Bool
    let fonts: [Font.Design] = [.default, .rounded, .serif, .monospaced]
    let papers: [Color] = [.yellow, .blue, .mint, .pink, .gray]
    var notes: [String] { tile.workItems.isEmpty ? [""] : tile.workItems }
    var selected: Int { min(current, notes.count - 1) }
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                WorkHeading("Notlar", "note.text")
                Spacer()
                Menu {
                    Picker("Yazı tipi", selection: tile.workOption("font","0")) {
                        ForEach(Array(["Sistem","Yuvarlak","Serif","Mono"].enumerated()), id: \.offset) { i, font in
                            Text(font).tag(String(i))
                        }
                    }
                    Picker("Boyut", selection: tile.workOption("size","18")) {
                        ForEach(["14","18","24","32"], id: \.self) { Text($0) }
                    }
                } label: { Image(systemName: "textformat.size") }.fixedSize().menuStyle(.borderlessButton)
                Button("Notu sil", systemImage: "trash") { confirm = true }.labelStyle(.iconOnly)
                Button("Yeni not", systemImage: "plus.circle.fill") {
                    tile.workItems = notes + [""]
                    current = notes.count - 1
                    editing = true
                }.labelStyle(.iconOnly)
            }
            if notes.count > 1 {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(notes.indices, id: \.self) { i in
                                Button {
                                    current = i
                                } label: {
                                    Text(notes[i].isEmpty ? "Not \(i+1)" : String(notes[i].prefix(16)))
                                        .lineLimit(1).padding(6).workCard(i == selected ? tile.tint : .primary, i == selected ? 0.24 : 0.06)
                                }.id(i)
                            }
                        }
                    }.widgetInput(scrollOnly:true).onChange(of: current) { _, i in proxy.scrollTo(i) }
                }.fixedSize(horizontal: false, vertical: true)
            }
            let font = Int(tile.options["font"] ?? "") ?? 0
            let paper = Int(tile.options["paper"] ?? "") ?? 0
            TextEditor(text: Binding(get: { notes[selected] }, set: { text in
                var values = notes
                values[selected] = text
                tile.workItems = values
            }))
            .scrollContentBackground(.hidden)
            .focused($editing)
            .widgetInput()
            .font(.system(size: Double(tile.options["size"] ?? "") ?? 18, design: fonts[fonts.indices.contains(font) ? font : 0]))
            .padding(9).workCard(papers[papers.indices.contains(paper) ? paper : 0], 0.17)
            .onExitCommand { editing = false }
            HStack {
                ForEach(papers.indices, id: \.self) { i in
                    Button { tile.options["paper"] = "\(i)" } label: {
                        Circle().fill(papers[i]).frame(width: 14, height: 14).padding(2)
                            .overlay(Circle().stroke(Color.primary.opacity(paper == i ? 0.6 : 0)))
                    }.accessibilityLabel("Renk \(i+1)")
                }
                Spacer()
                Text("\(notes[selected].count) karakter").font(.caption).foregroundStyle(.secondary)
            }
        }.alert("Bu not silinsin mi?", isPresented: $confirm) {
            Button("Vazgeç", role: .cancel) {}
            Button("Sil", role: .destructive) {
                var values = notes
                values.remove(at: selected)
                tile.workItems = values
                current = max(0,current-1)
            }
        }
    }
}

private struct WorkQuotes: View {
    @ObservedObject var tile: Tile
    @State private var editing = false
    let thoughts = [
        "Bugün neyi biraz daha iyi anlayabilirsin?",
        "Bir işi bitirmenin ilk adımı, ona zaman ayırmak.",
        "En son ne zaman bir şeyi ilk kez denedin?",
        "Kısa bir yürüyüşün ardından aynı soruya tekrar bak.",
        "Bir ayrıntıya yakından bak, sonra uzaklaş.",
        "Bugünün küçük bir keşfini bir cümleyle yaz."
    ]
    var values: [String] {
        let items = (tile.options["quotes"] ?? "").split(whereSeparator: \.isNewline).map(String.init)
        return items.isEmpty ? thoughts : items
    }
    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Image(systemName: "quote.opening").font(.title2).foregroundStyle(tile.tint)
                Spacer()
                Picker("", selection: tile.workOption("period","Günlük")) {
                    ForEach(["Günlük","Saatlik","Elle"],id:\.self) { Text($0) }
                }.labelsHidden().fixedSize()
                Button(editing ? "Bitti" : "Düzenle") { editing.toggle() }
            }
            if editing {
                Text("Her satıra bir söz yaz. Boşsa hazır sorular görünür.").font(.caption)
                TextEditor(text: tile.workOption("quotes")).scrollContentBackground(.hidden).widgetInput().padding(4).workCard()
            } else {
                TimelineView(.everyMinute) { clock in
                    let offset = Int(tile.options["offset"] ?? "") ?? 0
                    let period = tile.options["period"] ?? "Günlük"
                    let day = Calendar.current.ordinality(of: .day, in: .era, for: clock.date) ?? 0
                    let step = period == "Elle" ? 0 : period == "Günlük" ? day : (day * 24 + Calendar.current.component(.hour, from: clock.date))
                    let line = values[(step + max(0,offset)) % values.count]
                    Button { tile.options["offset"] = "\((offset + 1) % values.count)" } label: {
                        Text(line).font(.system(size: 22, weight: .medium, design: .serif))
                            .multilineTextAlignment(.leading).minimumScaleFactor(0.6).lineLimit(4)
                            .frame(maxWidth:.infinity, maxHeight:.infinity, alignment:.leading)
                    }.buttonStyle(.plain).help(line)
                }
            }
        }
    }
}
