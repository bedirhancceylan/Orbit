import AppKit
import SwiftUI
import XCTest
@testable import Desk

/// Private cards are covered while presenting and come back as they were.
final class PrivateCardsTests:XCTestCase {
    private let previous=OrbitLanguage.snapshot
    override func setUp() {OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)}
    override func tearDown() {OrbitLanguage.snapshot=previous}

    @MainActor private func desk(_ rows:[Record]=[]) -> Desktop {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock {try? FileManager.default.removeItem(at:folder)}
        let desk=Desktop(file:LayoutFile(url:folder.appendingPathComponent("layout.json")))
        desk.restore()
        // A new desk takes the language of this Mac. The words below are Turkish.
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        for row in rows {desk.track(Tile(row),restoring:true)}
        return desk
    }
    private func note(_ text:String) -> Record {
        var row=Record(kind:.note)
        row.label="Ayşe"
        let tile=Tile(row)
        tile.workItems=[text]
        return tile.record
    }

    // MARK: Which cards

    @MainActor func testTheFirstChoiceIsSensibleAndTimersStayInView() {
        for panel in [PanelID.clipboard,.calendar,.three,.friends,.limits,.files] {XCTAssertTrue(Tile(panel.record()).isPersonal,panel.name)}
        for panel in [PanelID.timer,.clock,.weather,.music,.countdown,.batteries] {XCTAssertFalse(Tile(panel.record()).isPersonal,panel.name)}
        for kind in [Kind.note,.clipboard,.calendar,.reminders,.password,.photos,.aiLimits] {XCTAssertTrue(Tile(Record(kind:kind)).isPersonal,kind.rawValue)}
        for kind in Kind.allCases where kind.isTimer || kind.isSessionCounter {XCTAssertFalse(kind.isPersonal,kind.rawValue)}
        let desk=desk()
        for design in InkDesign.allCases {XCTAssertEqual(design.draft(desk).isPersonal,design.isPersonal,design.name)}
        // The study list of today lies on the panel of the status card, Text Lens on the one of the files.
        XCTAssertTrue(InkDesign.today.isPersonal && InkDesign.lens.isPersonal)
        XCTAssertFalse(InkDesign.gap.isPersonal || InkDesign.study.isPersonal)
    }

    @MainActor func testOnlyADifferentChoiceIsStoredAndADuplicateKeepsIt() {
        let nova=Tile(PanelID.timer.record()),before=nova.record
        nova.coversWhilePresenting=true
        XCTAssertEqual(nova.options[Tile.coverKey],"1")
        XCTAssertTrue(Tile(nova.duplicateRecord()).coversWhilePresenting)
        nova.coversWhilePresenting=false
        XCTAssertEqual(nova.record,before)
        let note=Tile(Record(kind:.note))
        note.coversWhilePresenting=false
        XCTAssertEqual(note.options[Tile.coverKey],"0")
        note.coversWhilePresenting=true
        XCTAssertNil(note.options[Tile.coverKey])
    }

    // MARK: Covering

    @MainActor func testOneActionCoversAndOneBringsEverythingBack() throws {
        var timer=PanelID.timer.record()
        timer.timer.configure(seconds:900)
        timer.timer.toggle(at:.now)
        let desk=desk([note("Gizli"),PanelID.clipboard.record(),timer,PanelID.weather.record()])
        let records=desk.items.map(\.record),preferences=desk.preferences
        let clipboard=desk.items[1].clipboardSession
        desk.setCovering(true)
        XCTAssertEqual(desk.items.map(\.covered),[true,true,false,false])
        XCTAssertEqual(desk.items.map(\.record),records,"A cover is no change of a card")
        XCTAssertTrue(desk.items[2].timer.running,"Time goes on")
        XCTAssertTrue(desk.items[1].clipboardSession === clipboard)
        // The choice of one card can change under way.
        desk.setCovers(desk.items[2],true)
        desk.setCovers(desk.items[0],false)
        XCTAssertEqual(desk.items.map(\.covered),[false,true,true,false])
        desk.setCovers(desk.items[2],false)
        desk.setCovers(desk.items[0],true)
        desk.setCovering(false)
        XCTAssertFalse(desk.items.contains(where:\.covered))
        XCTAssertEqual(desk.items.map(\.record),records)
        XCTAssertEqual(desk.preferences,preferences)
    }

    @MainActor func testTheSettingsOfACoveredCardSayWhyTheyStayClosed() {
        let desk=desk([note("Gizli")])
        desk.setCovering(true)
        XCTAssertNil(desk.message)
        desk.showCardPanel(desk.items[0])
        XCTAssertNil(desk.cardPanel)
        XCTAssertEqual(desk.message,Desktop.coveredNote)
        XCTAssertFalse(desk.noticeSucceeded)
        desk.message=nil
        desk.setCovering(false)
        // This desk has no windows, so nothing opens. Nothing has to be explained either.
        desk.showCardPanel(desk.items[0])
        XCTAssertNil(desk.message)
    }

    @MainActor func testHidingAllCardsIsAnotherSwitch() {
        let desk=desk([note("Gizli")])
        desk.setCovering(true)
        desk.toggleVisibility()
        desk.toggleVisibility()
        XCTAssertTrue(desk.isCovering && desk.items[0].covered)
        desk.toggleVisibility()
        desk.setCovering(false)
        XCTAssertTrue(desk.preferences.hidden)
    }

    @MainActor func testARestartAndANewReadingStayCovered() throws {
        let desk=desk([note("Gizli"),PanelID.clock.record()])
        let open=desk.snapshot()
        desk.setCovering(true)
        desk.flush()
        XCTAssertNil(desk.failure)
        let next=Desktop(file:LayoutFile(url:desk.file.url))
        next.restore()
        XCTAssertTrue(next.isCovering)
        XCTAssertEqual(next.items.map(\.covered),[true,false])
        // An older file is no command to show what is covered.
        next.loadArchive(open)
        XCTAssertTrue(next.isCovering)
        XCTAssertEqual(next.items.map(\.covered),[true,false])
        // A card that is added or changes its view while presenting follows too.
        next.track(Tile(PanelID.three.record()),restoring:false)
        XCTAssertEqual(next.items.last?.covered,true)
    }

    /// The preferences as version 128 knows them.
    private struct Preferences128:Codable,Equatable {
        var style=Finish.dusk,scale=1.0,hidden=false
        var avoidDesktopIcons:Bool?,reserveColumns:Bool?,autoMoveWidgets:Bool?,alignCards:Bool?
    }
    @MainActor func testVersion128AndThisOneReadEachOther() throws {
        let coder=JSONEncoder(),reader=JSONDecoder()
        coder.outputFormatting = .sortedKeys
        let old=try coder.encode(Preferences128(hidden:true,alignCards:false))
        let read=try reader.decode(Preferences.self,from:old)
        XCTAssertNotEqual(read.coverPrivate,true)
        XCTAssertEqual(try coder.encode(read),old,"Unused, it leaves no trace in the file")
        var new=read
        new.coverPrivate=true
        new.coverShortcut=3
        XCTAssertEqual(try reader.decode(Preferences128.self,from:coder.encode(new)),Preferences128(hidden:true,alignCards:false))
        let desk=desk([note("Gizli")])
        desk.setCovers(desk.items[0],false)
        desk.setCovering(true)
        let archive=try LayoutFile.decode(coder.encode(desk.snapshot()))
        XCTAssertNil(archive.quarantine)
        XCTAssertEqual(archive.version,2)
        XCTAssertEqual(archive.items,desk.items.map(\.record))
    }

    // MARK: What can still be read

    @MainActor private func spoken(_ tile:Tile) throws -> [String] {
        _=NSApplication.shared
        let host=NSHostingView(rootView:Card(tile:tile,shadow:false).environment(\.accessibilityEnabled,true))
        let panel=NSPanel(contentRect:CGRect(origin:.zero,size:tile.size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed=false
        defer {panel.contentView=nil;panel.close()}
        host.sizingOptions=[]
        host.frame=CGRect(origin:.zero,size:tile.size)
        panel.contentView=host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until:.now+0.05)
        _=host.accessibilityHitTest(panel.convertPoint(toScreen:NSPoint(x:tile.size.width/2,y:tile.size.height/2)))
        var words=[String]()
        func read(_ children:[Any]?,_ depth:Int) {
            guard depth<30 else {return}
            for item in (children ?? []).map({$0 as AnyObject}) {
                let label:String?=item.accessibilityLabel?()
                if let label,!label.isEmpty {words.append(label)}
                read(item.accessibilityChildren?(),depth+1)
            }
        }
        read(host.accessibilityChildren(),0)
        return words
    }

    @MainActor func testACoveredCardShowsAndSaysOnlyThatItIsCovered() throws {
        func picture(_ text:String,_ covered:Bool) throws -> Data {
            let tile=Tile(note(text))
            tile.covered=covered
            return try XCTUnwrap(CardSheetTests.image(Card(tile:tile,shadow:false),tile.size,settle:0.2).tiffRepresentation)
        }
        XCTAssertNotEqual(try picture("Birinci metin",false),try picture("Başka bir cümle",false))
        XCTAssertEqual(try picture("Birinci metin",true),try picture("Başka bir cümle",true),"Nothing shines through")
        let tile=Tile(note("Birinci metin"))
        XCTAssertGreaterThan(try spoken(tile).count,1,"The probe hears an open card")
        tile.covered=true
        XCTAssertEqual(try spoken(tile),["Not, örtülü"])
    }

    @MainActor func testTheLivingCardStaysBelowItsCover() throws {
        func text(in view:NSView) -> NSTextView? {
            if let found=view as? NSTextView {return found}
            for child in view.subviews {if let found=text(in:child) {return found}}
            return nil
        }
        _=NSApplication.shared
        let tile=Tile(note("Yarım kalan yazı"))
        let host=NSHostingView(rootView:Card(tile:tile,shadow:false))
        let window=NSWindow(contentRect:CGRect(origin:.zero,size:tile.size),styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        defer {window.contentView=nil;window.close()}
        window.contentView=host
        func settle() {host.layoutSubtreeIfNeeded();RunLoop.main.run(until:.now+0.1)}
        settle()
        let before=try XCTUnwrap(text(in:host))
        tile.covered=true
        settle()
        XCTAssertTrue(text(in:host) === before,"Covered, not built anew")
        XCTAssertFalse(before.isEditable)
        tile.covered=false
        settle()
        XCTAssertTrue(text(in:host) === before)
        XCTAssertEqual(before.string,"Yarım kalan yazı")
        XCTAssertTrue(before.isEditable)
    }

    @MainActor func testMenusNameTheSortOfACoveredCardOnly() throws {
        func titles(_ menu:NSMenu) -> [String] {menu.items.flatMap{[$0.title]+($0.submenu.map(titles) ?? [])}}
        let desk=desk([note("Gizli")]),tile=desk.items[0],menu=NSMenu()
        desk.menuNeedsUpdate(menu)
        XCTAssertTrue(titles(menu).contains("Ayşe"))
        XCTAssertEqual(menu.item(withTitle:"Kişisel kartları ört")?.subtitle,Desktop.coverLimit)
        desk.setCovering(true)
        desk.menuNeedsUpdate(menu)
        XCTAssertFalse(titles(menu).contains{$0.contains("Ayşe")})
        XCTAssertNotNil(menu.item(withTitle:"Kişisel kartları geri getir"))
        XCTAssertEqual(menu.item(withTitle:"Kart ayarları")?.submenu?.items.map(\.isEnabled),[false])
        let panel=DeskPanel(tile,desk:desk,show:false)
        defer {panel.dispose()}
        let own=titles(panel.context())
        XCTAssertTrue(own.contains("Kişisel kartları geri getir") && own.contains("Sunumda ört"))
        XCTAssertFalse(own.contains("Kart ayarları…"))
        // Neither the settings nor the picture for a new place may show it.
        desk.panels[tile.id]=panel
        desk.showCardPanel(tile)
        XCTAssertNil(desk.cardPanel)
        desk.panels[tile.id]=nil
    }

    @MainActor func testTheLineInTheMenuCountsBothSides() {
        XCTAssertEqual(Desktop.coverSummary(covered:5,open:3,displays:2),"5 kart örtülü, 3 açık · 2 ekran")
        OrbitLanguage.snapshot=OrbitFormat(choice:.english)
        XCTAssertEqual(Desktop.coverSummary(covered:1,open:2,displays:1),"1 card covered, 2 in view")
    }

    // MARK: Outside the cards

    @MainActor func testNotificationsKeepNamesForThemselves() throws {
        func peer(_ relation:StudyPeer.Relation,_ state:FriendState) -> StudyPeer {.init(code:"ABCD012300F0",name:"Deniz",relation:relation,state:state,seconds:nil)}
        let request=peer(.received,.away),away=peer(.friend,.away),busy=peer(.friend,.study)
        XCTAssertEqual(Community.alert(request,since:nil,nameless:false)?.0,"Deniz")
        XCTAssertEqual(Community.alert(busy,since:away,nameless:false)?.0,"Deniz")
        let words=try XCTUnwrap(Community.alert(request,since:nil,nameless:true))
        XCTAssertEqual([words.0,words.1],["Orbit","Arkadaşlık isteği"])
        XCTAssertNil(Community.alert(busy,since:away,nameless:true))
        XCTAssertNil(Community.alert(request,since:request,nameless:false))
        XCTAssertNil(Community.alert(away,since:busy,nameless:false))
        let desk=desk()
        XCTAssertFalse(desk.social.hidesNames())
        desk.setCovering(true)
        XCTAssertTrue(desk.social.hidesNames())
    }

    @MainActor func testTheWidgetsOfMacOSFollowTheirCards() throws {
        let s=GapWindowTests.Scenario(),desk=s.desk,tasks=Tile(PanelID.three.record()),exam=Tile(Record(kind:.countdown)),trip=Tile(Record(kind:.countdown))
        var board=StudyBoard()
        board.add("Gizli iş",course:"",now:s.now,minutes:15)
        tasks.studyBoard=board
        for (card,name,hours) in [(exam,"Sınav",2.0),(trip,"Gezi",3)] {
            card.options["title"]=name
            card.options["target"]=String(s.now.timeIntervalSince1970+hours*3600)
        }
        [tasks,exam,trip].forEach(s.register)
        let open=desk.widgetFeed(at:s.now)
        XCTAssertNil(open.covered)
        XCTAssertEqual(open.tasks.map(\.title),["Gizli iş"])
        s.busy(55)
        XCTAssertEqual(desk.gapTasks(for:s.tile,plan:s.plan).map(\.title),["Gizli iş"])
        desk.setCovering(true)
        var feed=desk.widgetFeed(at:s.now)
        XCTAssertEqual(feed.covered,[.study,.tasks,.limits])
        XCTAssertTrue(feed.tasks.isEmpty)
        XCTAssertTrue(desk.gapTasks(for:s.tile,plan:s.plan).isEmpty,"Nova offers no name from below a cover")
        XCTAssertEqual(feed.targets.map(\.title),["Sınav","Gezi"])
        XCTAssertEqual(WidgetOrder.all(feed),[.start(nil)],"Nova goes on, the tasks have no button")
        desk.setCovers(exam,true)
        feed=desk.widgetFeed(at:s.now)
        XCTAssertEqual(feed.targets.map(\.title),["Gezi"])
        XCTAssertFalse(feed.covers(.countdown))
        desk.setCovers(trip,true)
        desk.setCovers(s.tile,true)
        feed=desk.widgetFeed(at:s.now)
        XCTAssertTrue(feed.covers(.countdown) && feed.covers(.nova) && feed.targets.isEmpty)
        XCTAssertTrue(WidgetOrder.all(feed).isEmpty)
        for card in [exam,trip,s.tile] {desk.setCovers(card,false)}
        desk.setCovering(false)
        XCTAssertEqual(desk.widgetFeed(at:s.now),open)
    }

    /// The file itself, because anything on this Mac that may read it could show it.
    func testTheFileHoldsNothingOfACoveredWidget() throws {
        let now=Date(timeIntervalSince1970:1_798_714_800)
        var plain=WidgetFeed(written:now,zone:"Europe/Istanbul",goal:60)
        plain.days=[-1.0,0].map{.init(start:plain.calendar.startOfDay(for:now+$0*86400),pieces:[.init(topic:.init(name:"Gizli",slot:0),seconds:600)])}
        plain.session = .init(topic:.init(name:"Gizli",slot:0),ends:now+600,left:600,total:1500)
        plain.ready = .init(name:"Gizli")
        plain.recent=[.init(name:"Gizli")]
        plain.tasks=[.init(id:UUID(),title:"Gizli",course:"Gizli",done:false,own:true)]
        plain.limits=[.init(name:"Gizli",windows:[],read:now)]
        plain.targets=[.init(title:"Gizli",date:now+9000)]
        var all=plain
        all.cover(SystemWidget.allCases)
        XCTAssertFalse(String(decoding:try XCTUnwrap(all.data()),as:UTF8.self).contains("Gizli"))
        XCTAssertEqual(WidgetFeed.read(all.data()),all)
        XCTAssertEqual(all.at(now+90_000).covered,SystemWidget.allCases,"It stays covered while Orbit is closed")
        XCTAssertTrue(WidgetOrder.all(all).isEmpty)
        for kind in SystemWidget.allCases {
            XCTAssertFalse(kind.same(plain,all));XCTAssertFalse(kind.same(all,plain));XCTAssertTrue(kind.same(all,all))
        }
        all.closed=true
        XCTAssertEqual(SystemWidget.nova.address(all,.small),SystemWidget.nova.link)
        var none=plain
        none.cover([])
        XCTAssertEqual(none.data(),plain.data())
    }

    @MainActor func testTheAlertOfACoveredShuttleNamesNoDeparture() {
        let trip=CampusPlan.example.window(at:CampusPlan.exampleMoment)
        XCTAssertNotNil(trip.alertText)
        XCTAssertEqual(CampusSession.alertBody(trip,covered:false),trip.alertText)
        XCTAssertEqual(CampusSession.alertBody(trip,covered:true),"Çıkış zamanı")
    }
}

extension CardStateTests {
    @MainActor func testCoverFaces() throws {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        for english in [false,true] {
            OrbitLanguage.english=english
            func card(_ kind:Kind,_ finish:Finish) -> (String,AnyView) {
                let tile=Tile(Record(kind:kind,finish:finish),preview:true,example:true)
                tile.covered=true
                return (kind.rawValue+" "+finish.surfaceName,AnyView(Card(tile:tile,shadow:false)))
            }
            try export("cover-"+(english ? "en":"tr"),columns:3,cell:.init(width:320,height:320),[
                card(.note,.dusk),card(.clipboard,.clear),card(.reminders,.liquid),card(.password,.dusk),card(.countdown,.clear),
                ("Widget",AnyView(WidgetCover().padding(16).frame(width:164,height:164).foregroundStyle(.white).background(WidgetInk.card)))
            ])
        }
    }
}
