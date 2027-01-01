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
            case .shortcut, .home: ShortcutTile(tile: tile)
            case .reading: ReadingTile(tile: tile)
            case .clipboard: WorkClipboard(example: tile.showsExample)
            case .calculator: WorkCalculator(example: tile.showsExample)
            case .convert: WorkConverter(tile: tile)
            case .password: WorkSecret(example: tile.showsExample)
            case .compare: WorkCompare(example: tile.showsExample)
            case .toolbox: WorkAwake()
            case .git: WorkGit(tile: tile)
            case .terminal: WorkPrompt(tile: tile)
            case .trash: WorkTrash(example: tile.showsExample)
            case .dropTools: WorkImages(example: tile.showsExample)
            case .reminders: WorkReminders(example: tile.showsExample)
            case .music: WorkMusic(tile: tile)
            default: EmptyView()
            }
        }
        .tint(tile.tint)
        .buttonStyle(.borderless)
        .inert(tile)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension Tile {
    func workOption(_ key: String, _ fallback: String = "") -> Binding<String> {
        Binding(get: { self.options[key] ?? fallback }, set: { self.options[key] = $0 })
    }

    /// Not removed, neither from this profile nor from all of them. A late answer asks this, because the
    /// closures of a card outlive it.
    var isOnDesk: Bool { desktop.map { $0.item(id) === self && $0.current.contains(id) } ?? false }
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

@MainActor
func workChoose(_ types: [UTType], folders: Bool = false, multiple: Bool = false) -> [URL] {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = folders
    panel.canChooseFiles = !types.isEmpty
    if !types.isEmpty { panel.allowedContentTypes = types }
    panel.allowsMultipleSelection = multiple
    panel.canCreateDirectories = false
    DeskPanel.askForKeys()
    return panel.runModal() == .OK ? panel.urls : []
}

func workCopy(_ text: String, privateText: Bool = false) {
    _ = workCopyConfirmed(text, privateText: privateText)
}

func workCopyConfirmed(_ text: String, privateText: Bool = false) -> Bool {
    let board = NSPasteboard.general
    board.clearContents()
    if privateText {
        board.declareTypes([.string, .init("org.nspasteboard.ConcealedType"), .init("org.nspasteboard.TransientType")], owner: nil)
        guard board.setData(Data(), forType: .init("org.nspasteboard.ConcealedType")),
              board.setData(Data(), forType: .init("org.nspasteboard.TransientType")) else { return false }
    }
    return board.setString(text, forType: .string)
}
