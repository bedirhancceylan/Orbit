import XCTest
import Engine
@testable import Desk

/// Old identifiers are written only to throwaway JSON fixtures. Keeping the
/// hot-path dates in the original encoder's representation checks exact reloads.
final class RetirementTests: XCTestCase {
    private func store(_ bytes:Data) throws -> LayoutFile {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        addTeardownBlock { try FileManager.default.removeItem(at:root) }
        let url = root.appendingPathComponent("layout.json")
        try bytes.write(to:url)
        return LayoutFile(url:url)
    }

    private func oldBytes(_ archive:LayoutFile.Archive, favorite:Bool = true) throws -> Data {
        var text = String(decoding:try JSONEncoder().encode(archive),as:UTF8.self)
            .replacingOccurrences(of:#""kind":"folder""#,with:#""kind":"folder","panel":24"#)
            .replacingOccurrences(of:#""kind":"news""#,with:#""kind":"ai""#)
        if favorite {
            text = text.replacingOccurrences(of:#""favorites":[5]"#,with:#""favorites":[5,16,24]"#)
        }
        return Data(text.utf8)
    }

    private func legacyDesk() -> Record {
        var row = PanelID.desk.record()
        row.options["orbitMode"] = "living"
        return row
    }

    func testV2MixedProfileStacksAndUndoPreserveStandardDeskTimerAndFocus() throws {
        let start = Date(timeIntervalSinceReferenceDate:802_198_346.1245679)
        var timer = PanelID.timer.record()
        timer.timer.start(minutes:90,at:start)
        timer.label = "CS"
        let desk = PanelID.desk.record(), calendar = PanelID.calendar.record()
        let keep = [timer,desk,calendar,PanelID.three.record(),PanelID.shuttle.record(),PanelID.friends.record(),PanelID.limits.record()]
        var course = Record(kind:.folder)
        course.options["studyLibrary"] = "synthetic-course-bookmark"
        var tokens = Record(kind:.news)
        tokens.options["tokenLog"] = "synthetic-token-log"
        let living = legacyDesk()
        let rows = [course,living] + keep + [tokens]
        let stale = OrbitLocation(PanelID.air.record())
        var board = OrbitBoard(rows)
        board.favorites = [.timer]
        board.pinned = Set(rows.map(\.id))
        board.current.stacks = [OrbitStack(members:[living.id,desk.id,calendar.id],selected:living.id)]
        board.undo = board.current
        board.profiles[1].placements = board.current.placements
        board.orphans = [OrbitLocation(course), stale]
        let session = FocusEntry(id:UUID(),widget:timer.id,label:timer.label,started:start,
                                 spans:[.init(start:start,end:start + 43.87654321)], completed:true)
        let archive = FocusArchive(sessions:[session.id:session],pots:[1],timeZone:"Europe/Istanbul")
        let raw = try oldBytes(.init(items:rows,preferences:Preferences(),board:board,focus:archive))
        let file = try store(raw)
        let loaded = try XCTUnwrap(file.load())
        XCTAssertNil(loaded.quarantine)
        XCTAssertEqual(loaded.focus,archive)
        XCTAssertEqual(loaded.items.first?.timer,timer.timer)
        XCTAssertEqual(loaded.items.map(\.id), keep.map(\.id))
        XCTAssertEqual(loaded.items.map(\.panel), keep.map(\.panel))
        let saved = try XCTUnwrap(loaded.board)
        XCTAssertEqual(saved.favorites,[.timer,.desk])
        XCTAssertEqual(saved.pinned,Set(keep.map(\.id)))
        XCTAssertEqual(saved.orphans,[stale])
        XCTAssertEqual(saved.undo,saved.current)
        XCTAssertEqual(saved.current.stacks.first?.members,[desk.id,calendar.id])
        XCTAssertEqual(saved.current.stacks.first?.selected,desk.id)
        for profile in saved.profiles.prefix(2) {
            XCTAssertEqual(profile.placements.map(\.id),keep.map(\.id))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.beforeRetirement.path))
        try file.commit(loaded)
        XCTAssertEqual(try Data(contentsOf:file.beforeRetirement),raw)
        XCTAssertEqual(try Data(contentsOf:file.backup),raw)
        XCTAssertEqual(try file.inspectBackup().items.map(\.id),keep.map(\.id))
        let clean = try Data(contentsOf:file.url)
        XCTAssertFalse(String(decoding:clean,as:UTF8.self).contains("synthetic-"))
        let reopened = LayoutFile(url:file.url)
        var next = try XCTUnwrap(reopened.load())
        XCTAssertEqual(next.focus,archive)
        XCTAssertEqual(next.items.first?.timer,timer.timer)
        XCTAssertEqual(next.board,saved)
        next.items[0].label = "CS 2"
        try reopened.commit(next)
        XCTAssertEqual(try Data(contentsOf:file.beforeRetirement),raw)
        XCTAssertEqual(try Data(contentsOf:file.backup),clean)
    }

    func testV1RetirementAlsoKeepsExactOriginalMigrationBackup() throws {
        let ordinary = PanelID.desk.record()
        let raw = try oldBytes(.init(version:1,items:[Record(kind:.folder),Record(kind:.news),legacyDesk(),ordinary]))
        let file = try store(raw)
        let loaded = try XCTUnwrap(file.load())
        XCTAssertEqual(loaded.version,1)
        XCTAssertNil(loaded.quarantine)
        XCTAssertEqual(loaded.items.map(\.id),[ordinary.id])
        XCTAssertEqual(loaded.board?.current.exposed,[ordinary.id])
        try file.commit(loaded)
        XCTAssertEqual(try Data(contentsOf:file.legacy),raw)
        XCTAssertEqual(try Data(contentsOf:file.beforeRetirement),raw)
        XCTAssertEqual(try file.load()?.version,2)
    }

    func testLivingModeOnlyCannotBeReintroducedOnImportOrSave() throws {
        let retired = legacyDesk()
        let desk = PanelID.desk.record()
        let rows = [retired,desk]
        let old = LayoutFile.Archive(items:rows,board:OrbitBoard(rows),focus:FocusArchive())
        let raw = try JSONEncoder().encode(old)
        let file = try store(raw)
        let result = try XCTUnwrap(file.load())
        XCTAssertEqual(result.items.map(\.id),[desk.id])
        XCTAssertTrue(result.board?.orphans.isEmpty == true)
        try file.commit(result)
        XCTAssertEqual(try Data(contentsOf:file.beforeRetirement),raw)
        let clean = try Data(contentsOf:file.url)
        XCTAssertThrowsError(try file.commit(old))
        XCTAssertEqual(try Data(contentsOf:file.url),clean)
        XCTAssertEqual(try Data(contentsOf:file.backup),raw)
        XCTAssertEqual(try LayoutFile.decode(raw).items.map(\.id),[desk.id])
    }

    func testCurrentPanelsAndOrdinaryFolderNeverTriggerRetirement() throws {
        XCTAssertNil(PanelID(rawValue:24))
        XCTAssertNil(Kind(rawValue:"ai"))
        XCTAssertEqual(PanelID.limits.rawValue,28)
        XCTAssertEqual(PanelID.limits.kind,.aiLimits)
        let rows = [Record(kind:.folder),PanelID.desk.record(),PanelID.limits.record()]
        let raw = try JSONEncoder().encode(LayoutFile.Archive(items:rows,board:OrbitBoard(rows),focus:FocusArchive()))
        let file = try store(raw)
        var loaded = try XCTUnwrap(file.load())
        XCTAssertEqual(loaded.items.map(\.id),rows.map(\.id))
        loaded.items[0].label = "Local"
        try file.commit(loaded)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.beforeRetirement.path))
    }

    func testOnlyRetiredFavoriteIsRemovedEvenWithoutAPlacedRow() throws {
        let rows = [PanelID.timer.record()]
        var board = OrbitBoard(rows)
        board.favorites = [.timer]
        let raw = try oldBytes(.init(items:rows,board:board,focus:FocusArchive()))
        let file = try store(raw)
        let loaded = try XCTUnwrap(file.load())
        XCTAssertEqual(loaded.board?.favorites,[.timer,.desk])
        try file.commit(loaded)
        XCTAssertEqual(try Data(contentsOf:file.beforeRetirement),raw)
    }

    func testBrokenLegacyRowsAndUnknownIDsStillBlockWrites() throws {
        var broken = Record(kind:.folder)
        broken.scale = 100
        let tokens = Record(kind:.news)
        let ordinary = PanelID.timer.record()
        let rows = [ordinary,broken,tokens,tokens,PanelID.clock.record()]
        let raw = try oldBytes(.init(items:rows,board:OrbitBoard(rows),focus:FocusArchive()))
        let unknown = String(decoding:raw,as:UTF8.self)
            .replacingOccurrences(of:#""panel":3,"#,with:#""panel":999,"#)
            .replacingOccurrences(of:#""panel":3}"#,with:#""panel":999}"#)
        let data = Data(unknown.utf8)
        let file = try store(data)
        let recovered = try XCTUnwrap(file.load())
        XCTAssertEqual(recovered.quarantine?.count,3)
        XCTAssertEqual(recovered.items.map(\.id),[ordinary.id])
        XCTAssertThrowsError(try file.save([]))
        XCTAssertEqual(try Data(contentsOf:file.url),data)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.beforeRetirement.path))
    }

    func testInterruptedSaveAndAnOlderCopyKeepEveryOriginal() throws {
        let raw = try oldBytes(.init(version:1,items:[Record(kind:.news)]))
        let file = try store(raw)
        let current = try XCTUnwrap(file.load())
        XCTAssertTrue(current.items.isEmpty)
        file.inject = { if $0 == .takeover {throw CocoaError(.fileWriteOutOfSpace)} }
        XCTAssertThrowsError(try file.commit(current))
        XCTAssertEqual(try Data(contentsOf:file.url),raw)
        XCTAssertEqual(try Data(contentsOf:file.beforeRetirement),raw)
        file.inject = nil
        try file.commit(current)
        XCTAssertEqual(try file.load()?.version,2)

        // An older copy is no reason to refuse every save. It stays as it is
        // and the original of this layout gets the next free name.
        let second = try store(raw)
        let next = try XCTUnwrap(second.load())
        let existing = Data("existing".utf8)
        for place in [second.beforeRetirement,second.legacy] {try existing.write(to:place)}
        try second.commit(next)
        XCTAssertEqual(try LayoutFile(url:second.url).load()?.version,2)
        for place in [second.beforeRetirement,second.legacy] {
            XCTAssertEqual(try Data(contentsOf:place),existing)
            XCTAssertEqual(try Data(contentsOf:URL(fileURLWithPath:place.path + "-2")),raw)
        }
    }

    func testOldLayoutPutBackAgainOpensAndSavesAtEveryStart() throws {
        let row = PanelID.timer.record()
        func old(_ label:String) throws -> Data {
            var named = row
            named.label = label
            return try oldBytes(.init(version:1,items:[named,Record(kind:.news)]))
        }
        let originals = try ["1","2","3"].map(old)
        let file = try store(originals[0])
        for raw in originals + [originals[1]] {
            try raw.write(to:file.url)
            for start in 1...2 {
                let next = LayoutFile(url:file.url)
                var archive = try XCTUnwrap(next.load())
                XCTAssertEqual(archive.items.map(\.id),[row.id])
                archive.items[0].scale = start == 1 ? 1:1.5
                try next.commit(archive)
            }
        }
        for place in [file.beforeRetirement,file.legacy] {
            XCTAssertEqual(try Data(contentsOf:place),originals[0])
            XCTAssertEqual(try Data(contentsOf:URL(fileURLWithPath:place.path + "-2")),originals[1])
            XCTAssertEqual(try Data(contentsOf:URL(fileURLWithPath:place.path + "-3")),originals[2])
            XCTAssertFalse(FileManager.default.fileExists(atPath:place.path + "-4"))
        }
        try FileManager.default.removeItem(at:file.backup)
        XCTAssertEqual(try file.inspectBackup().items.first?.label,"3")
    }

    func testNewerVersionWithOldEnumsIsNeverImported() throws {
        let raw = try oldBytes(.init(version:99,items:[Record(kind:.folder),Record(kind:.news)]))
        XCTAssertThrowsError(try LayoutFile.decode(raw)) {XCTAssertEqual($0 as? LayoutFile.Problem,.newer)}
    }
}
