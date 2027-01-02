import SwiftUI

/// Where the apps stand. The fewer there are, the larger they become, and a row
/// that is not full stands in the middle.
struct AppGrid: Equatable {
    static let room = CGSize(width: 288, height: 244)
    static let gap: CGFloat = 8
    static let perPage = 9
    let columns: Int
    let rows: Int
    let icon: CGFloat
    /// The size of the name and its distance from the icon.
    let text: CGFloat
    let space: CGFloat
    let pages: Int

    init(_ count: Int) {
        switch count {
        case ...1: (columns, rows, icon, text, space) = (1, 1, 128, 17, 8)
        case 2: (columns, rows, icon, text, space) = (2, 1, 96, 15, 8)
        case 3, 4: (columns, rows, icon, text, space) = (2, 2, 80, 14, 8)
        case 5, 6: (columns, rows, icon, text, space) = (3, 2, 64, 13, 8)
        default: (columns, rows, icon, text, space) = (3, 3, 52, 12, 4)
        }
        pages = max(1, (count + Self.perPage - 1) / Self.perPage)
    }
    var cell: CGSize {
        CGSize(width: (Self.room.width - CGFloat(columns - 1) * Self.gap) / CGFloat(columns),
               height: (Self.room.height - CGFloat(rows - 1) * Self.gap) / CGFloat(rows))
    }
    static func range(_ page: Int, of count: Int) -> Range<Int> {
        let start = min(max(0, page) * perPage, count)
        return start..<min(start + perPage, count)
    }
    /// The place of one app among those that its page shows.
    func frame(_ slot: Int, of shown: Int) -> CGRect {
        let row = slot / columns, column = slot % columns
        let neighbours = CGFloat(min(columns, shown - row * columns))
        let width = neighbours * (cell.width + Self.gap) - Self.gap
        return CGRect(x: (Self.room.width - width) / 2 + CGFloat(column) * (cell.width + Self.gap),
                      y: CGFloat(row) * (cell.height + Self.gap), width: cell.width, height: cell.height)
    }
}

/// A launcher. The icon is what people know an app by, so it gets the room.
struct AppsTile: View {
    @ObservedObject var tile: Tile
    @State private var list: FileList
    @State private var dropping: Bool
    @State private var visible = false
    /// Another page comes from a side. An app that is added or taken away only fades where it stands.
    @State private var way = PageWay()
    @Environment(\.workStill) private var still

    init(tile: Tile, list: FileList? = nil, dropping: Bool = false) {
        self.tile = tile
        _list = State(initialValue: list ?? FileList(tile, room: AppGrid.perPage))
        _dropping = State(initialValue: dropping)
    }

    var body: some View {
        let apps = tile.workItems
        let center = NSWorkspace.shared.notificationCenter
        ZStack(alignment: .top) {
            if apps.isEmpty { empty } else { launcher(apps) }
        }
        .fileDrop(tile, over: $dropping) { list.add($0) }
        .background { if !tile.isPreview { MeterVisibility(visible: $visible) } }
        .onChange(of: visible) { _, now in if now { list.look() } }
        .onChange(of: apps) { _, _ in if visible { list.look() } }
        .onReceive(center.publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in if visible { list.look() } }
        .onReceive(center.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in if visible { list.look() } }
        .task(id: apps) { await list.readNames() }
        .task(id: list.additions) { await list.settle() }
    }

    private var empty: some View {
        WorkIntro(art: .drawing(.apps, active: dropping), title: orbitText("Sık açtıklarını buraya koy", "Keep your go-to apps here"),
                  text: orbitText("Finder’dan sürükle ya da listeden seç.", "Drag from Finder or pick from a list."),
                  primary: (orbitText("Uygulama ekle", "Add apps"), "plus", { list.choose() }))
            .overlay(alignment: .top) { FileMessage(list: list) }
    }

    private func launcher(_ apps: [String]) -> some View {
        let grid = AppGrid(apps.count), page = min(list.page, grid.pages - 1)
        let shown = Array(apps[AppGrid.range(page, of: apps.count)])
        let repeated = WorkFileIndex.repeatedNames(in: apps.map { .init(path: $0) })
        let open = apps.filter { list.running.contains($0) }.count
        return VStack(spacing: 12) {
            WorkHeader(orbitText("Uygulamalar", "Apps"), notice: $list.notice) {
                HStack(spacing: 10) {
                    if grid.pages > 1 {
                        WorkPager(page: turning, count: grid.pages)
                    } else if open > 0 {
                        Text(verbatim: "\(open)" + orbitText(" açık", " running")).workType(12, WorkInk.gray).monospacedDigit().fixedSize()
                    }
                    WorkButton(orbitText("Uygulama ekle", "Add apps"), symbol: "plus", iconOnly: true, size: .regular) { list.choose() }
                }
            }
            Arriving(ready: true) { run in
                ZStack(alignment: .topLeading) {
                    ForEach(Array(shown.enumerated()), id: \.element) { slot, path in
                        let place = grid.frame(slot, of: shown.count)
                        AppCell(path: path, grid: grid, folder: folder(path, repeated), scale: CGFloat(tile.scale), list: list)
                            .frame(width: place.width, height: place.height)
                            .offset(x: place.minX, y: place.minY)
                            .arrives(run, slot, of: shown.count)
                            .transition(PagePassage(way: way))
                    }
                }
            }
            .frame(width: AppGrid.room.width, height: AppGrid.room.height, alignment: .topLeading)
            .animation(CardLook.travel(reduced: still), value: apps)
            .animation(CardLook.travel(reduced: still || NSApp?.currentEvent?.type == .keyDown), value: page)
            .onChange(of: page, initial: true) { way.side = 0 }
        }
    }
    private var turning: Binding<Int> {
        Binding(get: { list.page }, set: { next in
            way.side = next < list.page && next > 0 ? -1 : 1
            list.page = next
        })
    }
    /// Tells two apps with the same name apart, in the help and when spoken.
    private func folder(_ path: String, _ repeated: Set<String>) -> String? {
        let file = path as NSString
        guard repeated.contains(file.lastPathComponent) else { return nil }
        return (file.deletingLastPathComponent as NSString).lastPathComponent
    }
}

private struct AppCell: View {
    let path: String
    let grid: AppGrid
    let folder: String?
    let scale: CGFloat
    let list: FileList
    @State private var over = false
    @State private var picture: CGImage?
    @FocusState private var focused: Bool
    @Environment(\.workStill) private var still

    private var running: Bool { list.running.contains(path) }
    private var missing: Bool { list.missing.contains(path) }
    private var opening: Bool { list.opening.contains(path) }
    private var shown: Bool { over || focused }
    private var spoken: String { folder.map { list.name(path) + " · " + $0 } ?? list.name(path) }
    private var state: String {
        missing ? orbitText("Bulunamadı", "Not found") : running ? orbitText("Açık", "Running") : ""
    }

    var body: some View {
        let commands = list.commands(path)
        Button { list.open(path) } label: {
            VStack(spacing: grid.space) {
                icon
                name
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(CardPress(dims: true)).focused($focused).focusEffectDisabled()
        .onDeleteCommand { list.remove(path) }
        .help(spoken).accessibilityLabel(spoken).accessibilityValue(state)
        .accessibilityHint(orbitText("Uygulamayı açar", "Opens the app"))
        .fileFocus(focused)
        .overlay(alignment: .topLeading) { if !list.tile.isPreview { handle } }
        .overlay(alignment: .topTrailing) {
            WorkMenu(spoken + " · " + orbitText("seçenekler", "options"), size: .small, shown: shown, commands)
        }
        .modifier(FileKeyboard(path: path, list: list))
        .workHover(Binding(get: { over || list.pointed == path }, set: { over = $0 }), inset: 0)
        .workCommands(commands)
        .animation(CardLook.motion(.press, reduced: still), value: shown)
    }

    private var icon: some View {
        FileIcon(path: path, byType: false, app: true, side: grid.icon * scale) { picture = $0 }
            .frame(width: grid.icon, height: grid.icon)
            .opacity(opening ? 0.55 : missing ? 0.42 : 1)
            .overlay { if opening { ProgressView().controlSize(.small) } }
    }
    private var name: some View {
        Text(verbatim: list.name(path)).font(.system(size: grid.text, weight: .medium))
            .foregroundStyle(missing ? WorkInk.ember : WorkInk.white)
            .lineLimit(1).minimumScaleFactor(0.92)
            .overlay(alignment: .leading) {
                Circle().fill(WorkInk.mint).frame(width: 5, height: 5).offset(x: -9)
                    .opacity(running ? 1 : 0).workChange(running)
            }
            // The mark stands before the name and stays inside the cell.
            .frame(maxWidth: grid.cell.width - (running ? 18 : 2))
    }
    /// Only this corner pulls the app out. Everywhere else a drag moves the card.
    /// It stays in place while it is not shown, a drag that leaves the cell needs it.
    private var handle: some View {
        Image(systemName: "line.3.horizontal").font(.system(size: 11, weight: .semibold)).foregroundStyle(WorkInk.white)
            .frame(width: 24, height: 24).background(WorkInk.plate, in: Circle())
            .opacity(shown ? 1 : 0).frame(width: 28, height: 28)
            .overlay {
                ShelfDrag(urls: [URL(fileURLWithPath: path, isDirectory: false)], picture: picture) { list.open(path) }
            }
            .widgetInput().pointerStyle(.grabIdle)
            .help(orbitText("Dışarı sürükle", "Drag out")).accessibilityLabel(orbitText("Dışarı sürükle", "Drag out"))
    }
}
