import SwiftUI
import XCTest
@testable import Desk

/// The cards for apps, files, a folder and the Trash in the states that the
/// catalog does not show. All names are made up.
extension CardStateTests {
    @MainActor private func fileCard<V: View>(_ tile: Tile, _ view: V) -> AnyView {
        let room = tile.kind.widgetSize.content
        return AnyView(view.frame(width: room.width, height: room.height).padding(WidgetSize.inset)
            .background { GlassFinish(style: tile.finish, demo: true) }
            .environment(\.colorScheme, tile.finish == .pearl ? .light : .dark)
            .environment(\.workWide, tile.kind.widgetSize == .wide).environment(\.workStill, true))
    }
    /// An example with its own list. Its icons come from the type of a file.
    @MainActor private func fileTile(_ kind: Kind, _ items: [String]? = nil, light: Bool = false) -> Tile {
        let tile = Tile(Record(kind: kind), preview: true, example: items != nil)
        if let items { tile.workItems = items }
        if light { tile.finish = .pearl }
        return tile
    }
    @MainActor private func eachLanguage(_ draw: (String) throws -> Void) throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            try draw(english ? "-en" : "-tr")
        }
    }
    private var bigCell: CGSize { .init(width: 320, height: 320) }

    @MainActor func testAppStates() throws {
        let names = ["Calendar", "Notes", "Music", "Mail", "Maps", "Photos", "System Settings", "Reminders", "Safari", "Calculator"]
        let paths = names.map { "/System/Applications/\($0).app" }
        @MainActor func face(_ items: [String], light: Bool = false, dropping: Bool = false, _ change: (FileList) -> Void = { _ in }) -> AnyView {
            let tile = fileTile(.apps, items, light: light)
            let list = FileList(tile, room: AppGrid.perPage)
            change(list)
            return fileCard(tile, AppsTile(tile: tile, list: list, dropping: dropping))
        }
        @MainActor func first(_ count: Int) -> [String] { Array(paths.prefix(count)) }
        @MainActor func none(_ dropping: Bool) -> AnyView {
            let tile = fileTile(.apps)
            return fileCard(tile, AppsTile(tile: tile, dropping: dropping))
        }
        let long = ["/A/Visual Studio Code.app", "/A/Çok Uzun Adlı Bir Uygulama Örneği.app"] + first(6)
        try eachLanguage { ending in
            try export("files-apps" + ending, columns: 4, cell: bigCell, [
                ("Empty", none(false)), ("Empty, drop", none(true)),
                ("1", face(first(1))), ("2", face(first(2))),
                ("3", face(first(3))), ("4", face(first(4), light: true)),
                ("8", face(first(8))), ("10, page 1", face(paths)),
                ("10, page 2", face(paths) { $0.page = 1 }),
                ("Opening and lost", face(first(5)) { $0.opening = [paths[0]]; $0.lose(paths[3]) }),
                ("Long names", face(long)),
                ("Removed", face(first(5)) { list in
                    list.notice = .undo(orbitText("Calendar çıkarıldı", "Calendar removed")) {}
                })
            ])
        }
    }

    @MainActor func testShelfStates() throws {
        try eachLanguage { ending in
            let names = [orbitText("Taslak.pdf", "Draft.pdf"), orbitText("Deney.csv", "Data.csv"), orbitText("Kıyı.jpg", "Coast.jpg"),
                         orbitText("Notlar.txt", "Notes.txt"), orbitText("Sunum.key", "Slides.key"), orbitText("Yedek.zip", "Backup.zip"), "Atlas.png"]
            let files = names.map { "/Ders/" + $0 }
            let long = "/Ders/" + orbitText("Diferansiyel denklemler dönem sonu proje raporu son hali 2026.pdf", "Differential equations end of term project report final 2026.pdf")
            @MainActor func face(_ items: [String], light: Bool = false, dropping: Bool = false, _ change: (FileList) -> Void = { _ in }) -> AnyView {
                let tile = fileTile(.dropZone, items, light: light)
                let list = FileList(tile, room: ShelfBoards.perPage)
                change(list)
                return fileCard(tile, ShelfTile(tile: tile, list: list, dropping: dropping))
            }
            @MainActor func first(_ count: Int) -> [String] { Array(files.prefix(count)) }
            let empty = fileTile(.dropZone)
            try export("files-shelf" + ending, columns: 4, cell: bigCell, [
                ("Empty", fileCard(empty, ShelfTile(tile: empty))),
                ("1", face(first(1))), ("3", face(first(3))),
                ("3, drop", face(first(3), dropping: true)),
                ("4", face(first(4))), ("6, light", face(first(6), light: true)),
                ("6, drop", face(first(6), dropping: true)), ("7, page 1", face(files)),
                ("7, page 2", face(files) { $0.page = 1 }),
                ("Long and without ending", face([long, "/Ders/Makefile", files[0]])),
                ("Same names", face(["/A/Fizik/Rapor.pdf", "/B/Fizik/Rapor.pdf", "/C/Proje/Rapor.pdf"])),
                ("Lost", face(first(5)) { $0.lose(files[1]) }),
                ("Disk takes long", face([long]) { $0.notice = .waiting($0.name(long)) }),
                ("Disk does not answer", face([long]) { $0.notice = .unreachable($0.name(long)) })
            ])
        }
    }

    @MainActor func testShelfCheckStates() throws {
        try eachLanguage { ending in
            let report = orbitText("Rapor.pdf", "Report.pdf"), annex = orbitText("Ek A.pdf", "Annex A.pdf"), poster = "Poster.pdf"
            let long = orbitText("Diferansiyel denklemler dönem sonu proje raporu son hali 2026.pdf", "Differential equations end of term project report final 2026.pdf")
            func facts(_ name: String, _ state: ShelfFacts.State = .read, size: Int64 = 1_200_000, inside: ShelfInside = .known(["pdf"])) -> ShelfFacts {
                ShelfFacts(state: state, ending: ShelfRules.ending((name as NSString).pathExtension), size: size, inside: inside)
            }
            @MainActor func face(_ files: [(String, ShelfFacts)], _ rules: ShelfRules?, light: Bool = false, narrowed: Bool = false, _ change: (FileList) -> Void = { _ in }) -> AnyView {
                let tile = fileTile(.dropZone, files.map { "/Ders/" + $0.0 }, light: light)
                tile.shelfRules = rules
                let list = FileList(tile, room: ShelfBoards.perPage)
                change(list)
                return fileCard(tile, ShelfTile(tile: tile, list: list, facts: Dictionary(uniqueKeysWithValues: files.map { ("/Ders/" + $0.0, $0.1) }), narrowed: narrowed))
            }
            let three = ShelfRules(formats: ["pdf"], count: 3, limit: 10_000_000)
            let good = [report, annex, poster].map { ($0, facts($0)) }, big = [good[0], good[1], (poster, facts(poster, size: 24_300_000))]
            let mixed = [(long, facts(long, inside: .text)), ("2 " + long, facts(long)), ("Atlas.xlsx", facts("Atlas.xlsx", size: 812_400_000)),
                         (orbitText("Boş.pdf", "Empty.pdf"), facts(report, size: 0, inside: .nothing)), (orbitText("Kapak.pdf", "Cover.pdf"), facts(report, .missing)),
                         (orbitText("Ölçüm.pdf", "Data.pdf"), facts(report, .unreadable))]
            let many = (1...24).map { number -> (String, ShelfFacts) in
                let name = orbitText("Ödev", "Homework") + " \(number)" + (number == 6 ? ".docx" : ".pdf")
                return (name, facts(name, number == 17 ? .missing : .read, size: number == 2 ? 812_400_000 : 1_200_000, inside: number == 11 ? .text : .known(["pdf"])))
            }
            let all = ShelfRules(formats: ["pdf", "docx", "xlsx", "pptx"], count: 22, limit: 250_000_000)
            let empty = fileTile(.dropZone)
            empty.shelfRules = three
            try export("files-shelf-check" + ending, columns: 4, cell: bigCell, [
                ("No rules", face(big, nil)), ("All pass", face(good, three)), ("One too big", face(big, three)), ("One too big, light", face(big, three, light: true)),
                ("Long names, mixed", face(mixed, ShelfRules(formats: ["pdf"], count: 6, limit: 250_000_000))),
                ("24", face(many, ShelfRules(formats: ["pdf"], count: 24, limit: 10_000_000))),
                ("24, only the problems", face(many, ShelfRules(formats: ["pdf"], limit: 10_000_000), narrowed: true)),
                ("24, more remarks", face(many, all)), ("One missing", face(Array(good.prefix(2)), three)),
                ("Not checked", face([good[0], (annex, facts(annex, .away)), (orbitText("Teslim", "Submission"), facts("", .folder))], ShelfRules(count: 3))),
                ("After a start, nobody there", face([report, annex, poster].map { ($0, facts($0, .waiting)) }, three)),
                ("After a start, one too big", face([(report, facts(report, .waiting)), (annex, facts(annex, .waiting)), (poster, facts(poster, .waiting, size: 24_300_000))], three)),
                ("One dropped, two wait", face([(report, facts(report, .waiting)), (annex, facts(annex, .waiting)), good[2]], three)),
                ("A share does not answer", face([good[0], (annex, facts(annex, .unreachable)), (poster, facts(poster, .waiting))], three)),
                ("Rules removed", face(big, nil) { $0.notice = .undo(orbitText("Teslim kuralları kaldırıldı", "Submission rules removed")) {} }),
                ("Empty with rules", fileCard(empty, ShelfTile(tile: empty)))
            ])
            let panel = CGSize(width: 336, height: 280)
            @MainActor func typing(_ text: String) -> AnyView {
                var draft = ShelfRuleDraft(three)
                draft.limit = text
                return AnyView(ShelfRulesPanel(current: three, draft: draft, save: { _ in }, close: {}).background(Color(white: 0.16)))
            }
            try export("files-shelf-rules" + ending, columns: 2, cell: panel, [
                ("First", AnyView(ShelfRulesPanel(current: nil, save: { _ in }, close: {}).background(Color(white: 0.16)))),
                ("Set", AnyView(ShelfRulesPanel(current: three, save: { _ in }, close: {}).background(Color(white: 0.16)))),
                ("Typed 10,125", typing("10,125")), ("Typed 10.125", typing("10.125")), ("Typed 1234,5678", typing("1234,5678")), ("Not a size", typing("on"))
            ])
        }
    }

    @MainActor func testFolderStates() throws {
        let time = Date(timeIntervalSince1970: 1_798_714_800)
        try eachLanguage { ending in
            let source = orbitText("/Ders/Diferansiyel denklemler ve uygulamaları", "/Course/Differential equations and applications")
            @MainActor func entry(_ name: String, _ size: Int64?, folder: Bool = false) -> WorkFileIndex.Entry { .init(path: source + "/" + name, size: size, folder: folder) }
            let rows = [entry(orbitText("Bölüm 1", "Chapter 1"), nil, folder: true), entry("Atlas.png", 1_860_000),
                        entry(orbitText("Dönem sonu proje raporunun son düzeltilmiş hali.pdf", "End of term project report with the last corrections.pdf"), 4_200_000),
                        entry(orbitText("Kısayol", "Alias"), nil), entry(orbitText("Notlar.txt", "Notes.txt"), 812)]
            let many = rows + (6...48).map { entry(orbitText("Ödev", "Homework") + " \($0).pdf", Int64($0) * 31_000) }
            @MainActor func face(_ items: [WorkFileIndex.Entry]?, new: Int = 0, light: Bool = false, slow: Bool = false, notice: WorkNotice? = nil,
                      then: FolderReading.Answer? = nil) -> AnyView {
                let tile = fileTile(.folder, light: light)
                tile.options["source"] = source
                var reading = FolderReading()
                if let items {
                    reading.take(.list(Array(items.dropLast(new))), source: source, last: nil)
                    reading.take(.list(items), source: source, last: nil)
                }
                if let then { reading.take(then, source: source, last: time) }
                return fileCard(tile, FolderTile(tile: tile, reading: reading, slow: slow, notice: notice))
            }
            @MainActor func first(_ count: Int) -> [WorkFileIndex.Entry] { Array(rows.prefix(count)) }
            let unset = fileTile(.folder)
            try export("files-folder" + ending, columns: 4, cell: bigCell, [
                ("Not chosen", fileCard(unset, FolderTile(tile: unset))), ("Reading", face(nil, slow: true)),
                ("Nothing in it", face([])), ("1", face(first(1))),
                ("3, one new", face(first(3), new: 1)), ("4", face(first(4))),
                ("5, two new", face(rows, new: 2)), ("48, light", face(many, light: true)),
                ("Lost with a list", face(rows, then: .gone)), ("Lost without a list", face(nil, then: .gone)),
                ("Not allowed", face(nil, then: .denied)),
                ("Message", face(rows, notice: .failed(orbitText("Atlas.png bulunamadı", "Atlas.png not found"))))
            ])
        }
    }

    @MainActor func testTrashStates() throws {
        let now = Date.now
        let yesterday = now.addingTimeInterval(-86_400), older = now.addingTimeInterval(-518_400)
        @MainActor func face(_ view: WorkTrash, light: Bool = false) -> AnyView { fileCard(fileTile(.trash, light: light), view) }
        try eachLanguage { ending in
            try export("files-trash" + ending, columns: 3, cell: .init(width: 320, height: 168), [
                ("Example", face(.init(example: true))), ("Not counted", face(.init())), ("First count", face(.init(counting: true))),
                ("0", face(.init(count: .init(items: 0, date: now)))), ("1, light", face(.init(count: .init(items: 1, date: now)), light: true)),
                ("12480, yesterday", face(.init(count: .init(items: 12_480, date: yesterday)))),
                ("123456, older", face(.init(count: .init(items: 123_456, date: older)))),
                ("Counting again", face(.init(count: .init(items: 999, date: now), counting: true))),
                ("Refused with a number", face(.init(count: .init(items: 12, date: now, trouble: .refused)))),
                ("Refused", face(.init(count: .init(trouble: .refused)))), ("Silent", face(.init(count: .init(trouble: .silent)))),
                ("Not opened", face(.init(count: .init(items: 12, date: now), closed: true)))
            ])
        }
    }
}
