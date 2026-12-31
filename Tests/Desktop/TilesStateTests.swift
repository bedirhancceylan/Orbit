import SwiftUI
import XCTest
@testable import Desk

/// Shortcuts, home shortcuts, the reading list and the web page in their
/// states, for review. Nothing here runs, opens or loads anything.
extension CardStateTests {
    /// The card as LegacyFace draws it, around a face that already has a state.
    @MainActor private func tileCard<V: View>(_ tile: Tile, @ViewBuilder _ face: (Tile) -> V) -> AnyView {
        let shape = RoundedRectangle(cornerRadius: tile.cardRadius, style: .continuous)
        return AnyView(face(tile).frame(width: 288, height: 288).padding(WidgetSize.inset)
            .background { GlassFinish(style: tile.finish, demo: true) }.clipShape(shape)
            .buttonStyle(.borderless).tint(tile.tint).workMotion(tile)
            .environment(\.colorScheme, tile.finish == .pearl ? .light : .dark).environment(\.locale, OrbitFormat.current.locale))
    }
    @MainActor private func tileRecord(_ kind: Kind, _ options: [String: String], light: Bool = false) -> Tile {
        Tile(Record(kind: kind, finish: light ? .pearl : .dusk, options: options), preview: true, example: true)
    }
    @MainActor private func tileList(_ kind: Kind, _ items: [String], light: Bool = false) -> Tile {
        let tile = tileRecord(kind, ["workItems": "[]"], light: light)
        tile.workItems = items
        return tile
    }

    @MainActor func testTilesShortcutStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            let names = english ? ["Focus", "Evening", "Note", "Present", "Resize and share photos", "Take a screenshot", "Create meeting notes", "Send message", "Coffee", "Morning", "Lock the door", "Playlist"]
                : ["Odak", "Akşam", "Not al", "Sunum", "Toplantı notu oluştur", "Ekran görüntüsü al", "Fotoğrafları küçült ve paylaş", "Mesaj gönder", "Kahve", "Günaydın", "Kapıyı kilitle", "Çalma listesi"]
            let rooms = english ? ["Night", "Desk lamp", "Curtains", "Movie", "Living room heating", "Leave home"]
                : ["Gece", "Masa lambası", "Perdeler", "Film", "Salondaki klimayı kapat", "Evden çıkıyorum"]
            let four = Array(rooms.prefix(4)), taken = Array(names.prefix(4))
            let long = english ? "Prepare everything for the presentation on Thursday morning" : "Perşembe sabahındaki sunum için gereken her şeyi hazırla"
            @MainActor func shortcuts(_ count: Int, light: Bool = false) -> AnyView { tileCard(tileList(.shortcut, Array(names.prefix(count)), light: light)) { ShortcutTile(tile: $0) } }
            @MainActor func home(_ items: [String], _ change: (inout WorkShortcutRun) -> Void = { _ in }, notice: WorkNotice? = nil) -> AnyView {
                var run = WorkShortcutRun()
                change(&run)
                return tileCard(tileList(.home, items)) { ShortcutTile(tile: $0, run: run, notice: notice) }
            }
            @MainActor func after(_ good: Bool) -> (inout WorkShortcutRun) -> Void {
                { $0.ask(rooms[1]); $0.confirm(); $0.finish(rooms[1], good: good) }
            }
            let language = english ? "en" : "tr"
            try export("tiles-shortcuts-" + language, columns: 4, cell: .init(width: 320, height: 320), [
                ("One", shortcuts(1)), ("Three", shortcuts(3)), ("Four, light", shortcuts(4, light: true)), ("Six", shortcuts(6)),
                ("Seven", shortcuts(7)), ("Nine", shortcuts(9)), ("Twelve", shortcuts(12)), ("Twelve, light", shortcuts(12, light: true)),
                ("None", tileCard(tileList(.shortcut, [])) { ShortcutTile(tile: $0) }),
                ("First name", tileCard(tileList(.home, [])) { ShortcutTile(tile: $0, typing: true, draft: rooms[1]) }),
                ("Typing", tileCard(tileList(.shortcut, taken)) { ShortcutTile(tile: $0, typing: true, draft: names[4]) }),
                ("Refused", tileCard(tileList(.shortcut, taken)) {
                    ShortcutTile(tile: $0, typing: true, draft: names[4], refused: orbitText("Liste dolu.", "List is full."))
                })
            ])
            try export("tiles-home-" + language, columns: 4, cell: .init(width: 320, height: 320), [
                ("Example", home(four)), ("Two, long name", home([long, rooms[0]])), ("Six", home(rooms)),
                ("Asked", home(four, { $0.ask(rooms[1]) })), ("Asked, long name", home([long, rooms[0]], { $0.ask(long) })),
                ("Running", home(four, { $0.ask(rooms[1]); $0.confirm() })),
                ("Ran", home(four, after(true), notice: .done(orbitText("Kestirme çalıştırıldı.", "Shortcut ran.")))),
                ("Failed", home(four, after(false), notice: .failed(orbitText("Kestirme çalışmadı. Yeniden dene.", "Shortcut didn’t run. Try again.")))),
                ("Removed", home(Array(rooms.prefix(3)), notice: .undo(orbitText("“\(long)” kaldırıldı", "“\(long)” removed")) {}))
            ])
        }
    }

    @MainActor func testTilesReadingStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            let links = ["https://example.org/" + orbitText("g%C3%BCn-%C4%B1%C5%9F%C4%B1%C4%9F%C4%B1nda-renk", "color-in-daylight"),
                         "https://example.com/" + orbitText("kent-%C3%A7izimleri", "city-sketches"),
                         "https://long-host-name.studio.example.org/" + orbitText("diferansiyel-denklemlerin-k%C4%B1sa-tarihi-ve-uygulamalar%C4%B1", "a-short-history-of-differential-equations-and-their-uses"),
                         "https://example.org/watch?v=1", "https://example.net/", "https://example.org/notes/2026/12/31/"]
            @MainActor func reading(_ items: [String], light: Bool = false, turn: WorkReadingQueue.Turn = .init(), typing: Bool = false, draft: String = "", refused: String? = nil,
                         notice: WorkNotice? = nil, over: Bool = false) -> AnyView {
                tileCard(tileList(.reading, items, light: light)) { ReadingTile(tile: $0, turn: turn, typing: typing, draft: draft, refused: refused, notice: notice, over: over) }
            }
            let two = Array(links.prefix(2))
            var opened = WorkReadingQueue.Turn()
            opened.open(links[2])
            try export("tiles-reading-" + (english ? "en" : "tr"), columns: 4, cell: .init(width: 320, height: 320), [
                ("Example", reading(two)), ("Example, light", reading(two, light: true)),
                ("One", reading([links[0]])), ("Three", reading(Array(links.prefix(3)))),
                ("Six, long title opened", reading(links, turn: opened)), ("No address", reading(["not an address", links[3]])),
                ("None", reading([])), ("Dropping on none", reading([], over: true)),
                ("Typing", reading(two, typing: true, draft: "https://example.org/")),
                ("Refused", reading(two, typing: true, draft: "example", refused: orbitText("Geçerli bir web adresi gir.", "Enter a valid web address."))),
                ("Dropping", reading(links, over: true)),
                ("Read", reading(links, notice: .undo(orbitText("Okundu", "Marked as read")) {}))
            ])
        }
    }

    @MainActor func testTilesWebStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let page = "https://example.org/", long = "https://a-very-long-name-for-a-small-site.department.example.org/archive/2026/december/index.html"
        @MainActor func visit(_ change: (inout DevWebVisit, UUID) -> Void) -> DevWebVisit {
            var visit = DevWebVisit()
            let id = visit.load()
            change(&visit, id)
            return visit
        }
        @MainActor func failed(_ problem: DevWebProblem) -> DevWebVisit { visit { $0.failed($1, problem) } }
        @MainActor func stale(_ problem: DevWebProblem) -> DevWebVisit {
            visit { visit, id in
                visit.finished(id, at: .now - 60)
                let next = visit.load()
                visit.failed(next, problem)
            }
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            @MainActor func web(_ address: String, _ state: DevWebVisit? = DevWebVisit(), light: Bool = false, typing: Bool = false, draft: String = "", refused: String? = nil, notice: WorkNotice? = nil) -> AnyView {
                tileCard(tileRecord(.web, ["publicSource": address], light: light)) { DevWebTile(tile: $0, visit: state, typing: typing, draft: draft, refused: refused, notice: notice) }
            }
            try export("tiles-web-" + (english ? "en" : "tr"), columns: 4, cell: .init(width: 320, height: 320), [
                ("Example", web(page, nil)), ("Example, light", web(page, nil, light: true)),
                ("First use", web("")), ("Refused", web("", draft: "http://example.org", refused: DevWebAddress.problem("http://example.org"))),
                ("Change, forgotten", web(page, typing: true, draft: page, notice: .undo(orbitText("Adres unutuldu", "Address forgotten")) {})),
                ("Ready", web(page)), ("Ready, long address", web(long)), ("Loading", web(page, visit { _, _ in })),
                ("Refresh failed", web(page, stale(.server))), ("Offline, long host", web(long, stale(.network(.offline)))),
                ("Offline, no page", web(page, failed(.network(.offline)))), ("Redirect, no page", web(long, failed(.redirect)))
            ])
        }
    }
}
