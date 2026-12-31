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

/// Files stand on a shelf. An icon is what a person takes out of it.
struct ShelfTile: View {
    @ObservedObject var tile: Tile
    @State private var list: FileList
    @State private var dropping: Bool
    @Environment(\.workStill) private var still
    /// Only a file that was just put there comes down onto its board.
    private static let fall = AnyTransition.asymmetric(insertion: .offset(y: -10).combined(with: .opacity), removal: .opacity)

    init(tile: Tile, list: FileList? = nil, dropping: Bool = false) {
        self.tile = tile
        _list = State(initialValue: list ?? FileList(tile, room: ShelfBoards.perPage))
        _dropping = State(initialValue: dropping)
    }

    var body: some View {
        let files = tile.workItems
        ZStack(alignment: .top) {
            if files.isEmpty { empty } else { shelf(files) }
        }
        .fileDrop(tile, over: $dropping) { list.add($0) }
        .task(id: list.additions) { await list.settle() }
    }

    private var empty: some View {
        WorkIntro(art: .drawing(.dropZone, active: dropping), title: orbitText("Elinin altında kalsın", "Keep files within reach"),
                  text: orbitText("Dosyaları buraya bırak. Raf yalnızca yerlerini hatırlar.", "Drop files here. The shelf only remembers where they are."),
                  primary: (orbitText("Dosya ekle", "Add files"), "plus", { list.choose() }))
            .overlay(alignment: .top) { FileMessage(list: list) }
    }

    private func shelf(_ files: [String]) -> some View {
        let pages = ShelfBoards.pages(files.count), page = min(list.page, pages - 1)
        let range = ShelfBoards.range(page, of: files.count)
        let captions = PersonalFileCaption.captions(for: files)
        return VStack(spacing: 12) {
            WorkHeader(orbitText("Dosya rafı", "File shelf"), notice: $list.notice) {
                HStack(spacing: 10) {
                    if pages > 1 { WorkPager(page: $list.page, count: pages) }
                    WorkButton(orbitText("Dosya ekle", "Add files"), symbol: "plus", iconOnly: true, size: .regular) { list.choose() }
                }
            }
            ZStack(alignment: .topLeading) {
                if range.count <= ShelfBoards.columns { hint }
                ForEach(Array(files[range].enumerated()), id: \.element) { place, path in
                    let origin = ShelfBoards.origin(place)
                    ShelfSlot(path: path, caption: captions[range.lowerBound + place], scale: CGFloat(tile.scale), list: list)
                        .offset(x: origin.x, y: origin.y - 2)
                        .transition(list.arrived.contains(path) ? Self.fall : AnyTransition.opacity)
                }
                if dropping, let free = ShelfBoards.free(page, of: files.count) {
                    let origin = ShelfBoards.origin(free)
                    outline.offset(x: origin.x + 16, y: origin.y + 2).transition(AnyTransition.opacity)
                }
                ForEach(0..<2, id: \.self) { board in
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(WorkInk.track)
                        .frame(width: ShelfBoards.room.width, height: 4)
                        .offset(y: CGFloat(board) * ShelfBoards.band + ShelfBoards.edge)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .frame(width: ShelfBoards.room.width, height: ShelfBoards.room.height, alignment: .topLeading)
            .animation(still ? nil : .smooth(duration: 0.22), value: files)
            .workChange(page).workChange(dropping)
        }
    }
    /// The empty lower board says what the card is for.
    private var hint: some View {
        Text(orbitText("Dosyaları buraya bırak", "Drop files here")).workType(13, WorkInk.gray)
            .frame(width: ShelfBoards.room.width, height: 20).offset(y: ShelfBoards.band + 30)
            .opacity(dropping ? 0 : 1).allowsHitTesting(false)
    }
    /// The place that a file over the card will get.
    private var outline: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(WorkInk.ice, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            .overlay { Image(systemName: "plus").font(.system(size: 20, weight: .semibold)).foregroundStyle(WorkInk.ice) }
            .frame(width: ShelfBoards.icon, height: ShelfBoards.icon)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct ShelfSlot: View {
    let path: String
    let caption: PersonalFileCaption
    let scale: CGFloat
    let list: FileList
    @State private var over = false
    @State private var picture: CGImage?
    @FocusState private var focused: Bool
    @Environment(\.workStill) private var still

    private var missing: Bool { list.missing.contains(path) }
    private var shown: Bool { over || focused }

    var body: some View {
        let commands = list.commands(path)
        ZStack(alignment: .topLeading) {
            icon.offset(x: (ShelfBoards.slot.width - ShelfBoards.icon) / 2, y: 4)
            name.offset(x: 4, y: 77)
        }
        .frame(width: ShelfBoards.slot.width, height: ShelfBoards.slot.height, alignment: .topLeading)
        .contentShape(Rectangle()).fileFocus(focused)
        .overlay(alignment: .topTrailing) {
            WorkMenu(caption.spoken + " · " + orbitText("seçenekler", "options"), size: .small, shown: shown, commands)
        }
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
                    .lineLimit(caption.folder == nil ? 2 : 1)
                if let folder = caption.folder {
                    Text(verbatim: folder).foregroundStyle(WorkInk.gray).lineLimit(1)
                }
            }
            // The ending of a long name stays readable.
            .font(.system(size: 12, weight: .medium)).truncationMode(.middle).multilineTextAlignment(.center)
            .frame(width: ShelfBoards.slot.width - 8, height: 31, alignment: .top).contentShape(Rectangle())
        }
        .buttonStyle(ClockPressure()).focused($focused).focusEffectDisabled()
        .onDeleteCommand { list.remove(path) }
        .help(workPath(path)).accessibilityLabel(caption.spoken)
        .accessibilityValue(missing ? orbitText("Bulunamadı", "Not found") : "")
        .accessibilityHint(orbitText("Dosyayı açar", "Opens the file"))
    }
}
