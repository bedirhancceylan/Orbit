import XCTest
import Engine
@testable import Desk

/// One value that cannot be read costs itself. Everything around it opens and
/// the original bytes stay beside the layout.
final class LayoutRepairTests:XCTestCase {
    private let day=Date(timeIntervalSinceReferenceDate:820_454_400)

    private func store(_ bytes:Data) throws -> LayoutFile {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        addTeardownBlock {try FileManager.default.removeItem(at:dir)}
        let url=dir.appendingPathComponent("layout.json")
        try bytes.write(to:url)
        return LayoutFile(url:url)
    }

    private func sample() -> LayoutFile.Archive {
        var timer=PanelID.timer.record()
        timer.label="CS";timer.origin=CGPoint(x:40,y:80)
        timer.timer.start(minutes:90,at:day+0.1245679)
        let rows=[timer,PanelID.clock.record(),Record(kind:.stopwatch)]
        var board=OrbitBoard(rows)
        board.favorites=[.timer]
        board.toolFavorites=[.stopwatch]
        board.profiles[2].name="Lab"
        board.profiles[2].placements=[OrbitLocation(rows[1])]
        let session=FocusEntry(id:UUID(),widget:timer.id,label:"C",started:day,
                               spans:[.init(start:day,end:day+60),.init(start:day+100,end:day+200),.init(start:day+300,end:day+443.87654321)],
                               completed:true,spanTopics:[0:"A",1:"B"])
        let ledger=StudyLedger(since:day,other:[day:[.init(start:day+500,end:day+600),.init(start:day+700,end:day+800)]],cutoffs:[day:[day+10]])
        let focus=FocusArchive(sessions:[session.id:session],timeZone:"UTC",ledger:ledger,goal:120)
        return .init(items:rows,preferences:Preferences(),board:board,focus:focus,counterDay:[.init(start:day+900,end:day+950)])
    }

    /// Changes the encoded text at exactly the places that contain `old`.
    private func changed(_ archive:LayoutFile.Archive,_ old:String,_ new:String,line:UInt=#line) throws -> Data {
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys]
        let text=String(decoding:try encoder.encode(archive),as:UTF8.self)
        XCTAssertTrue(text.contains(old),"\(old) is not in the sample",line:line)
        return Data(text.replacingOccurrences(of:old,with:new).utf8)
    }

    /// Opens, saves and opens again. The caller compares what is left.
    private func recover(_ raw:Data,_ part:LayoutPart,line:UInt=#line) throws -> LayoutFile.Archive {
        let file=try store(raw)
        XCTAssertThrowsError(try LayoutFile.decode(raw),line:line)
        let opened=try XCTUnwrap(file.load(),line:line)
        XCTAssertEqual(file.leftOut,[part],line:line)
        XCTAssertNil(opened.quarantine,line:line)
        XCTAssertEqual(try Data(contentsOf:file.url),raw,"Opening writes nothing",line:line)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.unread.path),line:line)
        try file.commit(opened)
        XCTAssertEqual(try Data(contentsOf:file.unread),raw,line:line)
        let next=LayoutFile(url:file.url),again=try XCTUnwrap(next.load(),line:line)
        XCTAssertTrue(next.leftOut.isEmpty,line:line)
        XCTAssertEqual(again.items,opened.items,line:line)
        XCTAssertEqual(again.board,opened.board,line:line)
        XCTAssertEqual(again.focus,opened.focus,line:line)
        XCTAssertEqual(again.counterDay,opened.counterDay,line:line)
        return again
    }

    private func assertSame(_ a:LayoutFile.Archive,_ b:LayoutFile.Archive,line:UInt=#line) {
        XCTAssertEqual(a.items,b.items,line:line)
        XCTAssertEqual(a.board,b.board,line:line)
        XCTAssertEqual(a.focus,b.focus,line:line)
        XCTAssertEqual(a.counterDay,b.counterDay,line:line)
        XCTAssertEqual(a.preferences,b.preferences,line:line)
    }

    func testUnknownFavoritesLeaveOneByOne() throws {
        let archive=sample()
        assertSame(try recover(changed(archive,#""favorites":[5]"#,#""favorites":[77,5,"x"]"#),.favorite),archive)
        assertSame(try recover(changed(archive,#""toolFavorites":["stopwatch"]"#,#""toolFavorites":["teleport","stopwatch"]"#),.favorite),archive)
    }

    func testUnknownProfileTypeKeepsItsCardsAndName() throws {
        let archive=sample()
        var expected=archive
        expected.board?.profiles[2].type = .personal
        assertSame(try recover(changed(archive,#""type":"code""#,#""type":"travel""#),.profile),expected)
        var unnamed=archive
        unnamed.board?.profiles[2].name=""
        expected.board?.profiles[2].name="travel"
        assertSame(try recover(changed(unnamed,#""type":"code""#,#""type":"travel""#),.profile),expected)
    }

    func testUnknownStyleKeepsTheCardAndItsPlace() throws {
        var archive=sample()
        archive.items[0].finish = .frost
        var board=OrbitBoard(archive.items)
        board.undo=board.current
        archive.board=board
        var expected=archive
        expected.items[0].finish = .liquid
        expected.board?.current.placements[0].finish = .liquid
        expected.board?.undo?.placements[0].finish = .liquid
        assertSame(try recover(changed(archive,"Buzlu","Neon"),.style),expected)
        var plain=sample()
        plain.preferences?.style = .frost
        var glass=plain
        glass.preferences?.style = .liquid
        assertSame(try recover(changed(plain,"Buzlu","Neon"),.style),glass)
    }

    func testUnreadablePlaceFallsBackToTheCardItself() throws {
        let archive=sample()
        let id=archive.items[1].id.uuidString
        var json=try XCTUnwrap(JSONSerialization.jsonObject(with:JSONEncoder().encode(archive)) as? [String:Any])
        var board=try XCTUnwrap(json["board"] as? [String:Any]),profiles=try XCTUnwrap(board["profiles"] as? [[String:Any]])
        var places=try XCTUnwrap(profiles[0]["placements"] as? [[String:Any]])
        XCTAssertEqual(places[1]["id"] as? String,id)
        places[1]["origin"]="left"
        profiles[0]["placements"]=places;board["profiles"]=profiles;json["board"]=board
        let result=try recover(JSONSerialization.data(withJSONObject:json),.place)
        XCTAssertEqual(result.board,archive.board)
    }

    func testOneBadStudyIntervalLeavesAloneAndTopicsFollowTheirTime() throws {
        let archive=sample()
        let id=try XCTUnwrap(archive.focus?.sessions.keys.first)
        var expected=archive
        expected.focus?.sessions[id]?.spans.remove(at:0)
        expected.focus?.sessions[id]?.spanTopics=[0:"B"]
        let start=Int(day.timeIntervalSinceReferenceDate)
        // Without length, backwards and without an end.
        for bad in [#""end":\#(start),"start":\#(start)"#,#""end":\#(start-60),"start":\#(start)"#,#""start":\#(start)"#] {
            assertSame(try recover(changed(archive,#""end":\#(start+60),"start":\#(start)"#,bad),.study),expected)
        }
    }

    /// The last good copy can be the only whole one. A damaged or foreign file never takes its place.
    func testOnlyAFileThatWasReadInFullBecomesTheLastGoodCopy() throws {
        let archive=sample(),good=try JSONEncoder().encode(archive)
        let start=Int(day.timeIntervalSinceReferenceDate)
        let damaged=try changed(archive,#""end":\#(start+60),"start":\#(start)"#,#""end":\#(start),"start":\#(start)"#)
        let file=try store(damaged)
        try good.write(to:file.backup)
        var open=try XCTUnwrap(file.load())
        try file.commit(open)
        XCTAssertEqual(try Data(contentsOf:file.unread),damaged)
        XCTAssertEqual(try Data(contentsOf:file.backup),good)
        // From now on the file is whole, and the copy follows one save behind.
        let repaired=try Data(contentsOf:file.url)
        open.items[0].label="next"
        try file.commit(open)
        XCTAssertEqual(try Data(contentsOf:file.backup),repaired)

        let mine=try Data(contentsOf:file.url),foreign=Data("{".utf8)
        try foreign.write(to:file.url)
        open.items[0].label="mine"
        try file.overrule(open)
        XCTAssertEqual(try Data(contentsOf:file.contested),foreign)
        XCTAssertEqual(try Data(contentsOf:file.backup),mine)
    }

    func testAFinishedSessionWithoutAnyTimeLeavesAlone() throws {
        var archive=sample()
        let empty=FocusEntry(id:UUID(),widget:UUID(),label:"D",started:day,spans:[.init(start:day,end:day)],completed:true)
        let expected=archive
        archive.focus?.sessions[empty.id]=empty
        assertSame(try recover(JSONEncoder().encode(archive),.study),expected)
    }

    func testCountersOfTheDayKeepEveryReadableInterval() throws {
        let archive=sample()
        var expected=archive,broken=archive
        expected.focus?.ledger?.other[day]?.remove(at:0)
        broken.focus?.ledger?.other[day]?[0].end=day+500
        assertSame(try recover(JSONEncoder().encode(broken),.study),expected)
        // The day key is wrong, the time itself is right.
        broken=archive
        let spans=broken.focus?.ledger?.other.removeValue(forKey:day)
        broken.focus?.ledger?.other[day+3600]=spans
        assertSame(try recover(JSONEncoder().encode(broken),.study),archive)
        broken=archive
        broken.counterDay=[.init(start:day+900,end:day+950),.init(start:day+940,end:day+940)]
        assertSame(try recover(JSONEncoder().encode(broken),.study),archive)
    }

    func testGoalAndScaleOutsideTheirRangeLeaveAlone() throws {
        var archive=sample(),expected=archive
        archive.focus?.goal=2000
        expected.focus?.goal=nil
        assertSame(try recover(JSONEncoder().encode(archive),.goal),expected)
        archive=sample();expected=archive
        archive.preferences?.scale=9
        assertSame(try recover(JSONEncoder().encode(archive),.setting),expected)
    }

    func testADamagedLayoutStillSpeaksTheLanguageOfThePerson() throws {
        var archive=sample()
        archive.board?.english=true
        let good=try JSONEncoder().encode(archive),file=try store(good)
        XCTAssertEqual(file.initialLanguage(),.english)
        for broken in [Data(),Data(good.dropLast(20))] {
            try broken.write(to:file.url)
            try? FileManager.default.removeItem(at:file.backup)
            XCTAssertEqual(file.initialLanguage(),.system,"Nobody chose Turkish")
            try good.write(to:file.backup)
            XCTAssertEqual(file.initialLanguage(),.english)
        }
        // A deleted layout starts a new desk. An old copy has no say in it.
        try FileManager.default.removeItem(at:file.url)
        XCTAssertEqual(file.initialLanguage(),.system)
        try Data(#"{"version":1,"items":[]}"#.utf8).write(to:file.url)
        XCTAssertEqual(file.initialLanguage(),.turkish,"Layouts without a board come from the time with one language")
    }

    @MainActor func testDeskStaysWritableAndNamesWhatIsMissing() throws {
        let file=try store(changed(sample(),#""favorites":[5]"#,#""favorites":[5,77]"#))
        let raw=try Data(contentsOf:file.url),desk=Desktop(file:file)
        desk.restore()
        XCTAssertTrue(desk.writable)
        XCTAssertNil(desk.failure)
        XCTAssertEqual(desk.items.count,3)
        XCTAssertTrue(desk.message?.contains(LayoutPart.favorite.name) == true)
        desk.flush()
        XCTAssertNil(desk.saveIssue)
        XCTAssertEqual(try Data(contentsOf:file.unread),raw)
        XCTAssertNil(try LayoutFile(url:file.url).load()?.quarantine)
    }

    @MainActor func testBackupReplacesAnUnreadableLayoutOnlyWhenAskedAndKeepsIt() throws {
        let broken=Data("{\"version\":2".utf8),file=try store(broken)
        let good=try JSONEncoder().encode(sample())
        try good.write(to:file.backup)
        let older=Data("older".utf8)
        try older.write(to:file.unread)
        let desk=Desktop(file:file)
        desk.restore()
        XCTAssertTrue(desk.isReadOnly)
        let backup=try file.findBackup()
        XCTAssertNotNil(backup.date)
        XCTAssertEqual(try Data(contentsOf:file.url),broken)
        file.inject={_ in throw LayoutFile.Problem.full}
        XCTAssertEqual(desk.useBackup(backup),.full)
        XCTAssertTrue(desk.isReadOnly)
        XCTAssertEqual(try Data(contentsOf:file.url),broken)
        file.inject=nil
        XCTAssertNil(desk.hotkeys.call)
        XCTAssertNil(desk.useBackup(backup))
        XCTAssertNotNil(desk.hotkeys.call,"The shortcuts of the backup work without a new start")
        XCTAssertNotNil(desk.coverKeys.call)
        XCTAssertTrue(desk.writable)
        XCTAssertNil(desk.failure)
        XCTAssertEqual(desk.items.map(\.id),backup.archive.items.map(\.id))
        XCTAssertEqual(try Data(contentsOf:file.unread),older)
        XCTAssertEqual(try Data(contentsOf:URL(fileURLWithPath:file.unread.path+"-2")),broken)
        XCTAssertEqual(try Data(contentsOf:file.backup),good)
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.staged.path))
        desk.items[0].label="next"
        desk.flush()
        XCTAssertEqual(try LayoutFile(url:file.url).load()?.items.first?.label,"next")
        // A desk that works is never replaced.
        let now=try Data(contentsOf:file.url)
        XCTAssertNil(desk.useBackup(backup))
        XCTAssertEqual(try Data(contentsOf:file.url),now)
    }

    func testAnOlderBuildKeepsOneCopyOfWhatANewerBuildSaved() throws {
        let file=try store(changed(sample(),#""goal":120"#,#""goal":120,"novelty":7"#))
        file.build=140
        var archive=try XCTUnwrap(file.load())
        XCTAssertFalse(file.savedByNewerBuild,"A layout without a build number is older")
        archive.items[0].label="new"
        try file.commit(archive)
        let text=String(decoding:try Data(contentsOf:file.url),as:UTF8.self)
        XCTAssertTrue(text.contains(#""build":140"#))
        let raw=Data(text.replacingOccurrences(of:#""goal":120"#,with:#""goal":120,"novelty":7"#).utf8)
        try raw.write(to:file.url)

        let old=LayoutFile(url:file.url)
        old.build=130
        archive=try XCTUnwrap(old.load())
        XCTAssertTrue(old.savedByNewerBuild)
        for label in ["1","2","3"] {
            archive.items[0].label=label
            try old.commit(archive)
        }
        XCTAssertEqual(try Data(contentsOf:old.newer),raw)
        XCTAssertFalse(FileManager.default.fileExists(atPath:old.newer.path+"-2"))
        XCTAssertFalse(FileManager.default.fileExists(atPath:old.unread.path))
        _=try old.load()
        XCTAssertFalse(old.savedByNewerBuild)

        let same=LayoutFile(url:file.url)
        same.build=130
        _=try same.load()
        XCTAssertFalse(same.savedByNewerBuild)
        same.build=140
        _=try same.load()
        XCTAssertFalse(same.savedByNewerBuild)
    }
}
