import XCTest
import CoreGraphics
import Engine
@testable import Desk

/// Model-only scenarios. All writes, corruption, simulated crashes and locks
/// target disposable test directories. The read-only source fixture is synthetic.
final class OrbitTests:XCTestCase {
    private func store() throws -> LayoutFile {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-test-" + UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        addTeardownBlock { try FileManager.default.removeItem(at:root) }
        return LayoutFile(url:root.appendingPathComponent("layout.json"))
    }
    private func legacy() throws -> Data {
        let repo = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf:repo.appendingPathComponent("Scripts/Fixtures/LegacyLayout.json"))
    }
    private func assertIssue(_ expected:LayoutFile.Problem, _ error:Error, file:StaticString = #filePath, line:UInt = #line) {
        XCTAssertEqual(error as? LayoutFile.Problem,expected,file:file,line:line)
    }
    private func bytes(_ rows:[Record]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(rows)
    }

    @MainActor func testO01CleanLaunchDoesNotCreateLayoutUntilApply() throws {
        let file = try store()
        XCTAssertNil(try file.load())
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.url.path))
        let area = CGRect(x:0,y:44,width:1440,height:810)
        let preview = Desktop.sampleLayout(in:area,scale:1,occupied:[])
        XCTAssertEqual(preview.map { $0.0 }, ProfileType.personal.starters.map { $0.0 })
        var rows = [Record]()
        for (kind,rect,scale) in preview {
            XCTAssertTrue(area.contains(rect))
            var row = kind.record(scale:scale)
            row.origin = rect.origin
            XCTAssertTrue(row.options.isEmpty)
            rows.append(row)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.url.path))
        try file.save(rows)
        let reopened = try XCTUnwrap(LayoutFile(url:file.url).load())
        XCTAssertEqual(reopened.board?.current.exposed,Set(rows.map(\.id)))
    }

    func testO02MigrationKeepsIDsActiveTimerAndExactSettingsTwice() throws {
        let file = try store(), raw = try legacy()
        try raw.write(to:file.url)
        let original = try XCTUnwrap(file.load())
        XCTAssertEqual(original.version,1)
        XCTAssertNil(original.quarantine)
        XCTAssertEqual(original.items.count,24)
        XCTAssertEqual(Set(original.items.compactMap(\.panel).map(\.rawValue)),Set(1...23))
        let timers = original.items.filter { $0.panel == .timer }
        XCTAssertEqual(timers.count,2)
        XCTAssertNotEqual(timers.first?.id,timers.last?.id)
        let running = try XCTUnwrap(timers.first(where:{ $0.timer.running }))
        XCTAssertEqual(running.timer.duration,7200)
        XCTAssertEqual(running.timer.tone,.silent)
        XCTAssertEqual(original.board?.current.exposed,Set(original.items.map(\.id)))
        try file.commit(original)
        XCTAssertEqual(try Data(contentsOf:file.legacy),raw)
        XCTAssertEqual(try Data(contentsOf:file.backup),raw)
        for _ in 0..<2 {
            let next = LayoutFile(url:file.url)
            let reopened = try XCTUnwrap(next.load())
            XCTAssertEqual(reopened.version,2)
            XCTAssertEqual(reopened.preferences,original.preferences)
            XCTAssertEqual(reopened.board,original.board)
            XCTAssertEqual(try bytes(reopened.items),try bytes(original.items))
            XCTAssertNil(reopened.quarantine)
            try next.commit(reopened)
        }
        XCTAssertEqual(PanelID.allCases.count,27)
    }

    func testO03MigrationInterruptedAtStagingOrTakeoverOnlyRestoresCompleteVersion() throws {
        let raw = try legacy()
        for step in [LayoutFile.Step.staging,.takeover] {
            let file = try store()
            try raw.write(to:file.url)
            let original = try XCTUnwrap(file.load())
            var reached = false
            file.inject = { boundary in
                if boundary == step {
                    reached = true
                    throw CocoaError(.fileWriteNoPermission)
                }
            }
            XCTAssertThrowsError(try file.commit(original)) { self.assertIssue(.readOnly,$0) }
            XCTAssertTrue(reached)
            XCTAssertEqual(try Data(contentsOf:file.url),raw)
            XCTAssertEqual(try Data(contentsOf:file.legacy),raw)
            XCTAssertEqual(try file.inspectBackup().version,1)
            XCTAssertFalse(FileManager.default.fileExists(atPath:file.staged.path))
            // Also exercise an abandoned temporary file after a process kill.
            try Data("{".utf8).write(to:file.staged)
            let retry = LayoutFile(url:file.url)
            let consistent = try XCTUnwrap(retry.load())
            XCTAssertEqual(consistent.version,1)
            XCTAssertEqual(try bytes(consistent.items),try bytes(original.items))
            try retry.commit(consistent)
            XCTAssertFalse(FileManager.default.fileExists(atPath:file.staged.path))
            XCTAssertEqual(try retry.load()?.version,2)
        }
    }

    func testO04TwoBrokenRowsAreQuarantinedAndBlockEmptyOverwrite() throws {
        let file = try store()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with:legacy()) as? [String:Any])
        var rows = try XCTUnwrap(object["items"] as? [[String:Any]])
        rows[0]["id"] = rows[1]["id"]
        rows[2]["scale"] = 99
        object["items"] = rows
        let bad = try JSONSerialization.data(withJSONObject:object)
        try bad.write(to:file.url)
        let salvage = try XCTUnwrap(file.load())
        XCTAssertEqual(salvage.items.count,22)
        XCTAssertEqual(salvage.quarantine?.count,2)
        XCTAssertThrowsError(try file.read()) { self.assertIssue(.invalid,$0) }
        XCTAssertThrowsError(try file.save([])) { self.assertIssue(.invalid,$0) }
        XCTAssertEqual(try Data(contentsOf:file.url),bad)
    }

    func testO04NewerMalformedAndDiskFullFailuresPreserveData() throws {
        let badInputs:[(String,LayoutFile.Problem)] = [
            ("{",.corrupt),
            (#"{"version":2,"items":[]}"#,.corrupt),
            (#"{"version":999,"items":[]}"#,.newer)]
        for (json,issue) in badInputs {
            let file = try store()
            let original = Data(json.utf8)
            try original.write(to:file.url)
            XCTAssertThrowsError(try file.load()) { self.assertIssue(issue,$0) }
            XCTAssertThrowsError(try file.save([])) { self.assertIssue(.invalid,$0) }
            XCTAssertEqual(try Data(contentsOf:file.url),original)
        }
        let file = try store()
        var rows = [PanelID.timer.record()]
        try file.save(rows)
        let good = try Data(contentsOf:file.url)
        rows[0].label = "Retry"
        file.inject = { if $0 == .takeover { throw CocoaError(.fileWriteOutOfSpace) } }
        XCTAssertThrowsError(try file.save(rows)) { self.assertIssue(.full,$0) }
        XCTAssertEqual(try Data(contentsOf:file.url),good)
        file.inject = nil
        try file.save(rows)
        XCTAssertEqual(try file.read().first?.label,"Retry")
        XCTAssertEqual(try Data(contentsOf:file.backup),good)
    }

    func testO05StaleIndependentWriterCannotEraseAnotherChange() throws {
        let first = try store(), stale = LayoutFile(url:first.url)
        try first.save([PanelID.limits.record(),PanelID.timer.record()])
        var a = try XCTUnwrap(first.load()), b = try XCTUnwrap(stale.load())
        a.items[0].label = "CS306"
        b.items[1].label = "90"
        try first.commit(a)
        XCTAssertThrowsError(try stale.commit(b)) { self.assertIssue(.conflict,$0) }
        var merged = try XCTUnwrap(stale.load())
        XCTAssertEqual(merged.items[0].label,"CS306")
        merged.items[1] = b.items[1]
        try stale.commit(merged)
        XCTAssertEqual(try first.read().map(\.label),["CS306","90"])
    }

    func testO05QueuedSnapshotsPreserveTheFinalVersion() throws {
        let file = try store()
        try file.save([PanelID.limits.record(),PanelID.timer.record()])
        var latest = try XCTUnwrap(file.load())
        let completed = expectation(description:"Both persistent writes complete in order")
        completed.expectedFulfillmentCount = 2
        for (i,label) in ["CS306","90"].enumerated() {
            latest.items[i].label = label
            file.enqueue(latest) { issue in
                XCTAssertNil(issue)
                completed.fulfill()
            }
        }
        wait(for:[completed],timeout:5)
        XCTAssertEqual(try file.read().map(\.label),["CS306","90"])
    }

    func testO12StackSortSplitAndUndoKeepTimerProgressAndIdentity() throws {
        let file = try store()
        var rows = [PanelID.timer.record(),PanelID.clock.record(),PanelID.system.record(),PanelID.limits.record()]
        let ids = rows.map(\.id)
        let sizes = Dictionary(uniqueKeysWithValues:rows.map { ($0.id,$0.panel!.size) })
        var board = OrbitBoard(rows)
        var profile = board.current
        XCTAssertFalse(profile.merge(ids[3],into:ids[0],sizes:sizes))
        XCTAssertTrue(profile.merge(ids[1],into:ids[0],sizes:sizes))
        XCTAssertTrue(profile.merge(ids[2],into:ids[1],sizes:sizes))
        XCTAssertFalse(profile.merge(ids[2],into:ids[0],sizes:sizes))
        XCTAssertEqual(profile.exposed,[ids[2],ids[3]])
        profile.stacks[0].advance(by:1)
        XCTAssertEqual(profile.stacks[0].selected,ids[0])
        profile.stacks[0].advance(by:-1)
        XCTAssertEqual(profile.stacks[0].selected,ids[2])
        profile.stacks[0].members.swapAt(0,1)
        profile.moveGroup(ids[0],origin:CGPoint(x:22,y:14),spot:nil)
        XCTAssertTrue(profile.placements.prefix(3).allSatisfy { $0.origin == CGPoint(x:22,y:14) })
        board.undo = profile
        profile.unstack(ids[2])
        XCTAssertEqual(profile.exposed.count,3)
        profile.unstack(ids[1])
        XCTAssertEqual(profile.exposed,Set(ids))
        board.current = profile
        rows[0].timer.start(minutes:90,at:Date(timeIntervalSince1970:1_798_449_647))
        try file.commit(.init(items:rows,preferences:nil,board:board,focus:FocusArchive()))
        var saved = try XCTUnwrap(file.load())
        var reopened = try XCTUnwrap(saved.board)
        XCTAssertTrue(reopened.current.stacks.isEmpty)
        reopened.current = try XCTUnwrap(reopened.undo)
        reopened.undo = nil
        saved.board = reopened
        try file.commit(saved)
        let restored = try XCTUnwrap(LayoutFile(url:file.url).load())
        XCTAssertEqual(restored.items.map(\.id),ids)
        XCTAssertEqual(restored.items.first?.timer,rows[0].timer)
        XCTAssertEqual(restored.board?.current.stacks.first?.members,[ids[1],ids[0],ids[2]])
        XCTAssertEqual(restored.board?.current.exposed,[ids[2],ids[3]])
    }

    func testO12SeededNormalizeRejectsUnknownDuplicateAndDifferentSizedMembers() throws {
        let rows = [PanelID.timer, .clock, .system, .cpu, .limits, .calendar, .day, .shuttle].map { $0.record() }
        let unknown = PanelID.three.record()
        let ids = rows.map(\.id), pool = ids + [unknown.id]
        let sizes = Dictionary(uniqueKeysWithValues:rows.map { ($0.id,$0.panel!.size) })
        var seed:UInt64 = 0xCE14_6306
        func choose() -> UUID {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            return pool[Int((seed >> 32) % UInt64(pool.count))]
        }
        for _ in 0..<64 {
            var board = OrbitBoard(rows)
            var profile = board.current
            // Unknown references become retained orphans, invalid stacks do not
            // own or mutate records. Bad local coordinates are discarded.
            profile.placements.append(OrbitLocation(unknown))
            profile.placements.append(profile.placements[0])
            var invalid = profile.placements[1]
            invalid.origin.x = .infinity
            profile.placements.append(invalid)
            profile.scale = 9
            profile.stacks = (0..<6).map { _ in
                OrbitStack(members:(0..<7).map { _ in choose() },selected:choose())
            }
            profile.stacks.append(profile.stacks[0])
            board.current = profile
            board.undo = profile
            board.profiles.append(profile)
            board.pinned = [unknown.id,ids[0]]
            board.active = unknown.id
            board.normalize(rows)
            XCTAssertEqual(board.pinned,[ids[0]])
            XCTAssertEqual(board.profiles.count,ProfileType.allCases.count)
            XCTAssertEqual(board.orphans,[OrbitLocation(unknown)])
            XCTAssertNil(board.current.scale)
            XCTAssertEqual(board.current.placements.map(\.id),ids)
            XCTAssertEqual(board.undo,board.current)
            var used = Set<UUID>()
            for group in board.current.stacks {
                XCTAssertGreaterThanOrEqual(group.members.count,2)
                XCTAssertTrue(group.members.contains(group.selected))
                for member in group.members {
                    XCTAssertTrue(used.insert(member).inserted)
                    XCTAssertEqual(sizes[member],sizes[group.selected])
                }
            }
            let normalized = board
            board.normalize(rows)
            XCTAssertEqual(board,normalized)
        }
    }

    func testO14RelativeSpotSurvivesFallbackDockShiftAndUserCorrection() throws {
        let file = try store()
        let original = CGRect(x:-1728,y:-31,width:1728,height:1060)
        let secondary = CGRect(x:0,y:65,width:1280,height:706)
        let dockLeft = CGRect(x:72,y:0,width:1208,height:771)
        let size = PanelID.timer.size
        let start = CGRect(origin:CGPoint(x:-414,y:128),size:size)
        let spot = ScreenSpot(screen:12,bounds:original,rect:start)
        for area in [secondary,dockLeft] {
            let projected = CGRect(origin:spot.location(in:area,size:size),size:size)
            XCTAssertTrue(area.contains(projected))
        }
        XCTAssertEqual(spot.location(in:original,size:size),start.origin)
        let changed = CGRect(origin:CGPoint(x:411,y:281),size:size)
        var row = PanelID.timer.record()
        row.spot = ScreenSpot(screen:21,bounds:dockLeft,rect:changed)
        try file.save([row])
        let stored = try XCTUnwrap(file.load()?.board?.current.placements.first?.spot)
        XCTAssertEqual(stored.screen,21)
        let result = stored.location(in:dockLeft,size:size)
        XCTAssertEqual(result.x,changed.origin.x,accuracy:0.00001)
        XCTAssertEqual(result.y,changed.origin.y,accuracy:0.00001)
    }

    @MainActor func testO24BilingualSearchAndCourseTerms() {
        let saved = OrbitLanguage.english
        defer { OrbitLanguage.english = saved }
        for english in [true,false] {
            OrbitLanguage.english = english
            for (query,id) in [("codex",PanelID.limits),("SERVİS",.shuttle),("servis",.shuttle),
                               ("SHUTTLE",.shuttle),("timer",.timer),("SAYAÇ",.timer),
                               ("sayac",.timer),("desk",.desk),("sıradaki",.calendar)] {
                XCTAssertTrue(id.matches(query),query)
            }
            XCTAssertEqual(ProfileType.study.title,english ? "Study" : "Ders")
            XCTAssertTrue(PanelID.galleryOrder.allSatisfy { !$0.name.isEmpty && !$0.searchKey.isEmpty })
            let tile = Tile(PanelID.three.record())
            tile.studyBoard.add("Exercise",course:"CS405",now:.now)
            XCTAssertTrue(PanelID.normalized(tile.courseSearchTerms).contains("cs405"))
            XCTAssertFalse(PanelID.normalized(tile.courseSearchTerms).contains("cs306"))
        }
    }

    @MainActor func testO27ModesRoundTripAndAllStylesRemoveThenReinsert() throws {
        var combinations = 0
        for style in Finish.surfaces {
            let rows = PanelID.allCases.map { $0.record(style:style) }
            var board = OrbitBoard(rows)
            for row in rows {
                let tile = Tile(row,preview:true)
                let id = try XCTUnwrap(tile.panel)
                XCTAssertEqual(tile.finish,style)
                XCTAssertEqual(tile.size,id.size)
                XCTAssertTrue(tile.sample)
                board.current.remove(row.id)
                XCTAssertFalse(board.current.contains(row.id))
                board.current.put(OrbitLocation(row))
                XCTAssertEqual(board.current.placements.count,27)
                combinations += 1
                if id == .timer {
                    tile.compact = true
                    tile.timer.configure(seconds:5400)
                    XCTAssertEqual(tile.size,Metrics.grid(1,1))
                }
                if let (mode,_) = tile.availableMode {
                    tile.setMode(mode)
                    XCTAssertEqual(tile.mode,mode)
                    XCTAssertEqual(tile.size,id.size)
                    tile.setMode("")
                    XCTAssertEqual(tile.mode,"")
                    if id == .timer {
                        XCTAssertTrue(tile.compact)
                        XCTAssertEqual(tile.timer.duration,5400)
                    }
                }
                XCTAssertEqual(tile.id,row.id)
                XCTAssertEqual(tile.finish,style)
            }
            let archive = LayoutFile.Archive(items:rows,preferences:nil,board:board,focus:FocusArchive())
            let decoded = try LayoutFile.decode(JSONEncoder().encode(archive))
            XCTAssertEqual(decoded.board,board)
            XCTAssertNil(decoded.quarantine)
        }
        XCTAssertEqual(combinations,81)
    }
}
