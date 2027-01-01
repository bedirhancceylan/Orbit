import XCTest
@testable import Desk

/// The places, the lists and the readings behind the cards for files.
final class WorkFilesTests: XCTestCase {
    override func setUp() {
        let previous = OrbitLanguage.snapshot
        addTeardownBlock { OrbitLanguage.snapshot = previous }
    }

    // MARK: Places

    func testEveryAppStandsInsideTheRoomAndOnOnePage() {
        let room = CGRect(origin: .zero, size: AppGrid.room).insetBy(dx: -0.01, dy: -0.01)
        for count in 1...40 {
            let grid = AppGrid(count)
            var seen = [Int]()
            for page in 0..<grid.pages {
                let range = AppGrid.range(page, of: count)
                XCTAssertFalse(range.isEmpty)
                seen += range
                let places = range.indices.map { grid.frame($0 - range.lowerBound, of: range.count) }
                for (index, place) in places.enumerated() {
                    XCTAssertTrue(room.contains(place), "\(count) apps, place \(index)")
                    XCTAssertFalse(places.dropFirst(index + 1).contains { $0.insetBy(dx: 0.01, dy: 0.01).intersects(place) })
                }
            }
            XCTAssertEqual(seen, Array(0..<count))
            // The icon, the gap and one line of text fit into the cell.
            XCTAssertLessThanOrEqual(grid.icon + grid.space + grid.text * 1.3, grid.cell.height)
        }
        XCTAssertEqual(AppGrid(0).pages, 1)
        XCTAssertTrue(AppGrid.range(0, of: 0).isEmpty)
        XCTAssertTrue(AppGrid.range(9, of: 12).isEmpty)
    }
    func testAnIncompleteRowOfAppsStandsInTheMiddle() {
        let grid = AppGrid(3)
        XCTAssertEqual(grid.frame(2, of: 3).midX, AppGrid.room.width / 2, accuracy: 0.01)
        XCTAssertEqual(grid.frame(2, of: 3).minY, grid.cell.height + AppGrid.gap, accuracy: 0.01)
        // The last page keeps the size of the others and starts at the top.
        let paged = AppGrid(10)
        XCTAssertEqual(paged.icon, 52)
        XCTAssertEqual(paged.frame(0, of: 1).minY, 0)
        XCTAssertEqual(paged.frame(0, of: 1).midX, AppGrid.room.width / 2, accuracy: 0.01)
    }
    func testShelfPlacesAndTheNextFreeOne() {
        for count in 0...20 {
            let pages = ShelfBoards.pages(count)
            XCTAssertEqual((0..<pages).flatMap { Array(ShelfBoards.range($0, of: count)) }, Array(0..<count))
            for page in 0..<(pages - 1) { XCTAssertNil(ShelfBoards.free(page, of: count)) }
            let last = ShelfBoards.range(pages - 1, of: count).count
            XCTAssertEqual(ShelfBoards.free(pages - 1, of: count), last < ShelfBoards.perPage ? last : nil)
        }
        let end = ShelfBoards.origin(ShelfBoards.perPage - 1)
        XCTAssertEqual(end.x + ShelfBoards.slot.width, ShelfBoards.room.width)
        // A slot begins two points above its band.
        XCTAssertLessThanOrEqual(end.y - 2 + ShelfBoards.slot.height, ShelfBoards.room.height)
    }
    func testFolderRowsFillTheirRoom() {
        for count in 0...200 {
            let room = FolderRoom(count)
            XCTAssertEqual(CGFloat(room.visible) * room.row + CGFloat(room.visible - 1) * FolderRoom.gap, FolderRoom.height, accuracy: 0.01)
            XCTAssertLessThan(room.icon, room.row)
        }
        XCTAssertEqual([1, 3, 4, 5, 48].map { FolderRoom($0).row }, [76, 76, 56, 44, 44])
    }

    // MARK: Lists

    func testAnEntryComesBackToItsPlace() {
        let list = ["/a", "/b", "/c"]
        XCTAssertEqual(WorkFileIndex.restoring("/b", at: 1, in: ["/a", "/c"]), list)
        XCTAssertEqual(WorkFileIndex.restoring("/b", at: 1, in: ["/a", "/c", "/d"]), ["/a", "/b", "/c", "/d"])
        XCTAssertEqual(WorkFileIndex.restoring("/c", at: 2, in: []), ["/c"])
        XCTAssertEqual(WorkFileIndex.restoring("/b", at: 0, in: list), list)
    }
    @MainActor func testRemovingLeavesAWayBackAndTheStoredList() throws {
        OrbitLanguage.english = false
        let tile = Tile(Record(kind: .dropZone))
        tile.workItems = (1...7).map { "/Ders/\($0).pdf" }
        let stored = try XCTUnwrap(tile.options["workItems"])
        let list = FileList(tile, room: ShelfBoards.perPage)
        list.page = 1
        list.remove("/Ders/7.pdf")
        XCTAssertEqual(tile.workItems.count, 6)
        XCTAssertEqual(list.page, 0)
        let notice = try XCTUnwrap(list.notice)
        XCTAssertEqual(notice.text, "7.pdf raftan çıkarıldı")
        XCTAssertEqual(notice.button, "Geri al")
        notice.action()
        XCTAssertEqual(tile.options["workItems"], stored)
        XCTAssertEqual(list.page, 1)
        // Nothing happens for a path that is not there.
        list.remove("/Ders/8.pdf")
        XCTAssertEqual(tile.options["workItems"], stored)
    }
    @MainActor func testSubmissionRulesLiveWithTheCardAndCanComeBack() throws {
        OrbitLanguage.english = false
        let tile = Tile(Record(kind: .dropZone))
        tile.workItems = ["/Ders/1.pdf", "/Ders/2.pdf"]
        let before = tile.options, rules = ShelfRules(formats: ["pdf"], count: 2, limit: 10_000_000)
        let list = FileList(tile, room: ShelfBoards.perPage)
        // A card from before has no rules and stores nothing about them.
        XCTAssertNil(tile.shelfRules)
        list.setRules(nil)
        XCTAssertEqual(tile.options, before)
        XCTAssertNil(list.notice)
        list.setRules(rules)
        XCTAssertEqual(Tile(tile.record).shelfRules, rules)
        XCTAssertEqual(tile.workItems, ["/Ders/1.pdf", "/Ders/2.pdf"])
        XCTAssertNil(list.notice)
        list.setRules(nil)
        XCTAssertEqual(tile.options, before)
        let notice = try XCTUnwrap(list.notice)
        XCTAssertEqual(notice.button, "Geri al")
        notice.action()
        XCTAssertEqual(tile.shelfRules, rules)
        // The way back never replaces rules that were set after it.
        list.setRules(nil)
        let late = try XCTUnwrap(list.notice), other = ShelfRules(count: 1)
        list.setRules(other)
        late.action()
        XCTAssertEqual(tile.shelfRules, other)
        // A damaged value is a card without rules.
        tile.options[ShelfRules.key] = "{"
        XCTAssertNil(tile.shelfRules)
        let example = Tile(Record(kind: .dropZone), preview: true, example: true)
        FileList(example, room: ShelfBoards.perPage).setRules(rules)
        XCTAssertNil(example.shelfRules)
    }
    @MainActor func testADropTurnsToItsPageAndAKnownFileIsOnlyShown() {
        let tile = Tile(Record(kind: .dropZone))
        tile.workItems = (1...6).map { "/Ders/\($0).pdf" }
        let list = FileList(tile, room: ShelfBoards.perPage)
        XCTAssertTrue(list.given.isEmpty, "Files from before the start are only remembered")
        let new = [URL(fileURLWithPath: "/Ders/9.pdf"), URL(fileURLWithPath: "/Ders/8.pdf")]
        list.add(new)
        XCTAssertEqual(list.given, ["/Ders/9.pdf", "/Ders/8.pdf"])
        XCTAssertEqual(Array(tile.workItems.suffix(2)), ["/Ders/9.pdf", "/Ders/8.pdf"])
        XCTAssertEqual(list.arrived, ["/Ders/9.pdf", "/Ders/8.pdf"])
        XCTAssertEqual(list.page, 1)
        list.add([URL(fileURLWithPath: "/Ders/2.pdf")])
        XCTAssertEqual(tile.workItems.count, 8)
        XCTAssertEqual(list.pointed, "/Ders/2.pdf")
        XCTAssertTrue(list.given.contains("/Ders/2.pdf"), "Dropped again, so it is checked at once")
        XCTAssertEqual(list.page, 0)
        XCTAssertEqual(list.notice?.tone, .bad)
    }
    @MainActor func testChoosingAgainKeepsThePlaceAndRefusesASecondEntry() {
        let tile = Tile(Record(kind: .dropZone))
        tile.workItems = ["/a.pdf", "/b.pdf", "/c.pdf"]
        let list = FileList(tile, room: ShelfBoards.perPage)
        list.lose("/b.pdf")
        XCTAssertEqual(list.missing, ["/b.pdf"])
        XCTAssertNotNil(list.notice?.button)
        list.put(URL(fileURLWithPath: "/c.pdf"), for: "/b.pdf")
        XCTAssertEqual(tile.workItems, ["/a.pdf", "/b.pdf", "/c.pdf"])
        list.put(URL(fileURLWithPath: "/d.pdf"), for: "/b.pdf")
        XCTAssertEqual(tile.workItems, ["/a.pdf", "/d.pdf", "/c.pdf"])
        XCTAssertEqual(list.given, ["/d.pdf"])
        XCTAssertTrue(list.missing.isEmpty)
        XCTAssertNil(list.notice)
    }
    /// The person takes another file off the shelf while a disk is asked. Without the line for it the file could not come back.
    @MainActor func testALateAnswerLeavesTheLineThatBringsAFileBack() async throws {
        let gate = DispatchSemaphore(value: 0)
        defer { gate.signal() }
        let share = "/Volumes/\(UUID().uuidString)/Rapor.pdf", other = "/Ders/Ek.pdf"
        let tile = Tile(Record(kind: .dropZone))
        tile.workItems = [share, other]
        let list = FileList(tile, room: ShelfBoards.perPage, reach: FileReach(patience: 0.2, hint: 0.05) { path in
            if path == share { gate.wait() }
            return true
        })
        list.open(share)
        list.remove(other)
        let line = try XCTUnwrap(list.notice)
        XCTAssertTrue(line.undoes)
        // By now the disk was called slow and given up.
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertEqual(list.notice?.id, line.id)
        line.action()
        XCTAssertEqual(tile.workItems, [share, other])
        // A line that was there before the press does not hide what came of it.
        list.remove(other)
        list.reveal(share)
        for _ in 0..<200 where list.notice?.undoes == true { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(list.notice?.tone, .bad)
    }

    /// The share of the first file is gone, and the second file was moved. Nothing opens in this test.
    @MainActor func testADiskThatDoesNotAnswerIsNotAFileThatMoved() async throws {
        let saved = OrbitLanguage.snapshot, gate = DispatchSemaphore(value: 0)
        defer { OrbitLanguage.snapshot = saved; gate.signal() }
        OrbitLanguage.english = false
        let share = "/Volumes/\(UUID().uuidString)/Rapor.pdf", moved = "/\(UUID().uuidString)/Ek.pdf"
        let tile = Tile(Record(kind: .dropZone))
        tile.workItems = [share, moved]
        // Two seconds lie between both messages. A busy Mac would jump over a shorter one.
        let list = FileList(tile, room: ShelfBoards.perPage, reach: FileReach(patience: 2, hint: 0.05) { path in
            if path == share { gate.wait() }
            return true
        })
        func words(_ found: (String) -> Bool) async -> String? {
            for _ in 0..<500 {
                if let text = list.notice?.text, found(text) { return text }
                try? await Task.sleep(for: .milliseconds(10))
            }
            return list.notice?.text
        }
        list.open(share)
        XCTAssertNil(list.notice, "The press comes back at once")
        let waits = await words { $0.contains("bekleniyor") }, gone = await words { $0.contains("ulaşılamıyor") }
        XCTAssertEqual(waits, "Rapor.pdf için diskin yanıtı bekleniyor")
        XCTAssertEqual(gone, "Rapor.pdf dosyasına ulaşılamıyor")
        XCTAssertTrue(list.missing.isEmpty)
        list.reveal(moved)
        let lost = await words { $0.contains("bulunamadı") }
        XCTAssertEqual(lost, "Ek.pdf bulunamadı")
        XCTAssertEqual(list.missing, [moved])
    }
    /// The folder, files and photos cards and the dock ask this before a late answer opens something.
    @MainActor func testARemovedCardIsNotOnTheDeskAnyMore() throws {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        for everywhere in [false, true] {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let desk = Desktop(file: LayoutFile(url: folder.appendingPathComponent("layout.json"))), tile = Tile(Record(kind: .folder))
            defer {
                desk.hasStarted = false
                try? FileManager.default.removeItem(at: folder)
            }
            desk.restore()
            XCTAssertFalse(tile.isOnDesk)
            desk.track(tile, restoring: true)
            desk.board.current.put(OrbitLocation(tile.record))
            desk.flush()
            XCTAssertTrue(tile.isOnDesk)
            XCTAssertTrue(desk.commitRemoval(tile, everywhere: everywhere, ending: nil))
            XCTAssertFalse(tile.isOnDesk, everywhere ? "Deleted" : "Taken off this profile")
        }
    }
    @MainActor func testSomethingElseThanAnAppIsRefused() {
        let tile = Tile(Record(kind: .apps))
        let list = FileList(tile, room: AppGrid.perPage)
        list.add([URL(fileURLWithPath: "/Ders/Rapor.pdf")])
        XCTAssertTrue(tile.workItems.isEmpty)
        XCTAssertEqual(list.notice?.tone, .bad)
        XCTAssertEqual(list.name("/Applications/Visual Studio Code.app"), "Visual Studio Code")
    }
    @MainActor func testAnExampleNeverChanges() {
        let tile = Tile(Record(kind: .apps), preview: true, example: true)
        let list = FileList(tile, room: AppGrid.perPage), before = tile.workItems
        XCTAssertEqual(before.count, 6)
        XCTAssertTrue(list.running.isSubset(of: before))
        XCTAssertEqual(list.running.count, 2)
        list.remove(before[0])
        list.add([URL(fileURLWithPath: "/a.app")])
        XCTAssertEqual(tile.workItems, before)
        XCTAssertNil(list.notice)
    }
    func testTheSecondClickOfADoubleClickDoesNotCount() {
        var click = SingleClick()
        let now = Date(timeIntervalSince1970: 1_798_714_800)
        XCTAssertTrue(click.counts("/a", at: now))
        XCTAssertFalse(click.counts("/a", at: now + 0.2))
        XCTAssertTrue(click.counts("/b", at: now + 0.3))
        XCTAssertTrue(click.counts("/b", at: now + 1))
    }

    // MARK: Folder

    private func entries(_ names: String...) -> [WorkFileIndex.Entry] { names.map { .init(path: "/Ders/" + $0, size: 10) } }

    func testMarksOfNewFilesStayUntilSomeoneLooked() {
        var reading = FolderReading()
        reading.take(.list(entries("a", "b")), source: "/Ders", last: nil)
        XCTAssertTrue(reading.fresh.isEmpty)
        for _ in 0..<10 { reading.take(.list(entries("a", "b", "c", "d")), source: "/Ders", last: nil) }
        XCTAssertEqual(reading.fresh, ["/Ders/c", "/Ders/d"])
        reading.seen("/Ders/c")
        XCTAssertEqual(reading.fresh, ["/Ders/d"])
        // A file that is gone takes its mark along.
        reading.take(.list(entries("a", "b", "c")), source: "/Ders", last: nil)
        XCTAssertTrue(reading.fresh.isEmpty)
        reading.take(.list(entries("a", "b", "c", "e")), source: "/Ders", last: nil)
        XCTAssertEqual(reading.fresh, ["/Ders/e"])
        reading.seen()
        XCTAssertTrue(reading.fresh.isEmpty)
        reading.take(.list([.init(path: "/Proje/x")]), source: "/Proje", last: nil)
        XCTAssertTrue(reading.fresh.isEmpty)
    }
    func testAFailedReadingKeepsTheListAndItsTime() {
        let time = Date(timeIntervalSince1970: 1_798_714_800)
        var reading = FolderReading()
        reading.take(.gone, source: "/Ders", last: nil)
        XCTAssertNil(reading.entries("/Ders"))
        XCTAssertEqual(reading.trouble(in: "/Ders"), FolderReading.Loss(source: "/Ders", denied: false, listed: nil))
        reading.take(.list(entries("a")), source: "/Ders", last: nil)
        XCTAssertNil(reading.trouble(in: "/Ders"))
        reading.take(.denied, source: "/Ders", last: time)
        XCTAssertEqual(reading.entries("/Ders"), entries("a"))
        XCTAssertEqual(reading.trouble(in: "/Ders"), FolderReading.Loss(source: "/Ders", denied: true, listed: time))
        // Another folder starts without the list and without the trouble of the first.
        XCTAssertNil(reading.entries("/Proje"))
        XCTAssertNil(reading.trouble(in: "/Proje"))
        reading.take(.gone, source: "/Proje", last: time)
        XCTAssertNil(reading.trouble(in: "/Proje")?.listed)
        reading.take(.list(entries("a")), source: "/Ders", last: nil)
        XCTAssertNil(reading.loss)
    }
    func testAMissingFolderIsReportedAsGone() {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).path
        XCTAssertEqual(FolderReading.read(path), .gone)
    }
    func testAVisitAndTheArrowKeys() {
        let now = Date(timeIntervalSince1970: 1_798_714_800), list = entries("a", "b")
        XCTAssertFalse(FolderReading.visited(from: nil, to: now))
        XCTAssertFalse(FolderReading.visited(from: now - 0.3, to: now))
        XCTAssertTrue(FolderReading.visited(from: now - 2, to: now))
        XCTAssertEqual(FolderReading.next(1, from: "/Ders/a", in: list), "/Ders/b")
        XCTAssertNil(FolderReading.next(1, from: "/Ders/b", in: list))
        XCTAssertNil(FolderReading.next(-1, from: "/Ders/a", in: list))
        XCTAssertNil(FolderReading.next(1, from: nil, in: list))
    }
    func testSizesFollowTheLanguage() {
        let turkish = OrbitFormat(choice: .turkish), english = OrbitFormat(choice: .english)
        XCTAssertEqual(WorkFileIndex.size(0, format: turkish), "0 bayt")
        XCTAssertEqual(WorkFileIndex.size(1, format: english), "1 byte")
        XCTAssertEqual(WorkFileIndex.size(812, format: english), "812 bytes")
        XCTAssertEqual(WorkFileIndex.size(3_100, format: turkish), "3 KB")
        XCTAssertEqual(WorkFileIndex.size(999_600, format: turkish), "1 MB")
        XCTAssertEqual(WorkFileIndex.size(1_860_000, format: turkish), "1,9 MB")
        XCTAssertEqual(WorkFileIndex.size(4_000_000, format: turkish), "4 MB")
    }

    // MARK: Trash

    func testAnswersOfFinder() {
        XCTAssertEqual(TrashCount.answer(ok: true, text: "12\n"), .items(12))
        XCTAssertEqual(TrashCount.answer(ok: false, text: "execution error: Not authorized to send Apple events to Finder. (-1743)"), .trouble(.refused))
        XCTAssertEqual(TrashCount.answer(ok: false, text: ""), .trouble(.silent))
        XCTAssertEqual(TrashCount.answer(ok: false, text: "execution error: Finder got an error: AppleEvent timed out. (-1712)"), .trouble(.silent))
        XCTAssertEqual(TrashCount.answer(ok: false, text: "12"), .trouble(.failed))
        XCTAssertEqual(TrashCount.answer(ok: true, text: "missing value"), .trouble(.failed))
    }
    func testAFailedCountKeepsTheNumberAndItsTime() {
        let time = Date(timeIntervalSince1970: 1_798_714_800)
        var count = TrashCount()
        count.take(.trouble(.refused), at: time)
        XCTAssertNil(count.items)
        XCTAssertNil(count.date)
        count.take(.items(12), at: time)
        XCTAssertNil(count.trouble)
        count.take(.trouble(.silent), at: time + 60)
        XCTAssertEqual(count, TrashCount(items: 12, date: time, trouble: .silent))
        count.take(.items(0), at: time + 120)
        XCTAssertEqual(count, TrashCount(items: 0, date: time + 120))
    }
    func testAnUnreadTrashIsNotAnEmptyOne() {
        let time = Date(timeIntervalSince1970: 1_798_714_800)
        var count = TrashCount()
        XCTAssertNil(count.full)
        count.take(.trouble(.refused), at: time)
        XCTAssertNil(count.full)
        count.take(.items(0), at: time)
        XCTAssertEqual(count.full, false)
        count.take(.items(3), at: time)
        count.take(.trouble(.refused), at: time)
        XCTAssertEqual(count.full, true)
    }
    func testTheNumberAndItsUnit() {
        OrbitLanguage.english = false
        XCTAssertEqual(TrashCount(items: 12_480).amount, "12.480")
        XCTAssertEqual(TrashCount(items: 12).spoken, "12 öğe")
        XCTAssertEqual(TrashCount(items: 0).spoken, "Boş")
        XCTAssertNil(TrashCount(items: 0).unit)
        XCTAssertNil(TrashCount(items: 123_456).unit)
        OrbitLanguage.english = true
        XCTAssertEqual(TrashCount(items: 1).spoken, "1 item")
        XCTAssertEqual(TrashCount(items: 12_480).amount, "12,480")
        XCTAssertEqual(TrashCount(items: 123_456).spoken, "123,456 items")
    }
}
