import AppKit
import XCTest
import Observation
@testable import Desk

final class OrbitFormatTests:XCTestCase {
    private let date=Date(timeIntervalSince1970:1798542300)
    private let istanbul=TimeZone(identifier:"Europe/Istanbul")!
    private let us=Locale(identifier:"en_US")
    private let tr=Locale(identifier:"tr_TR")

    func testDisplayLanguagePriorityIsIndependentOfRegion() {
        for (list,region,english) in [(["tr-TR"],us,false),(["en-US"],tr,true),
                                      (["de-DE"],tr,true),(["de-DE","tr-CY","en-CA"],us,false)] {
            let format=OrbitFormat(choice:.system,languages:list,region:region)
            XCTAssertEqual(format.english,english)
            XCTAssertEqual(format.number(3.2,digits:1),region==tr ? "3,2":"3.2")
            XCTAssertEqual(format.twelveHour,region==us)
            XCTAssertEqual(format.firstWeekday,region==us ? 1:2)
            XCTAssertEqual(format.date(date,zone:istanbul,template:"EEEE"),english ? "Tuesday":"Salı")
        }
        XCTAssertFalse(OrbitFormat(choice:.system,languages:[],region:us,displayLanguage:"tr").english)
        XCTAssertTrue(OrbitFormat(choice:.system,languages:[],region:tr,displayLanguage:"de").english)
    }

    func testExplicitEnglishUsesSupportedRegionAndSystemRetainsMixedLocale() {
        for (id,expected) in [("tr_TR","en_US"),("en_TR","en_US"),("en_US","en_US"),("en_GB","en_GB"),("en_CA","en_CA")] {
            let region=Locale(identifier:id)
            let explicit=OrbitFormat(choice:.english,region:region)
            XCTAssertEqual(explicit.numberLocale.identifier,expected,id)
            XCTAssertEqual(explicit.number(10.5,digits:1),"10.5",id)
            XCTAssertEqual(explicit.number(1234.5,digits:2,grouping:true),"1,234.50",id)
            let system=OrbitFormat(choice:.system,languages:["en"],region:region)
            XCTAssertEqual(system.numberLocale,region)
            XCTAssertEqual(system.number(10.5,digits:1),id.hasSuffix("_TR") ? "10,5":"10.5")
        }
        let actual=OrbitFormat(choice:.english)
        XCTAssertEqual(actual.number(10.5,digits:1),"10.5",Locale.current.identifier)
        if Locale.current.region?.identifier=="TR" {XCTAssertEqual(actual.numberLocale.identifier,"en_US")}
        XCTAssertEqual(OrbitFormat(choice:.system).numberLocale,Locale.current)
    }

    func testExplicitLanguagesAndCardClockChoice() {
        let a=OrbitFormat(choice:.turkish,languages:["en"],region:us)
        let b=OrbitFormat(choice:.english,languages:["tr"],region:tr)
        XCTAssertEqual(a.date(date,zone:istanbul),"29 Aralık Salı")
        XCTAssertEqual(b.date(date,zone:istanbul),"Tuesday, December 29")
        XCTAssertEqual(a.time(date,zone:istanbul),"14:05")
        XCTAssertEqual(b.time(date,zone:istanbul),"2:05 PM")
        XCTAssertEqual(b.time(date,zone:istanbul,twelveHour:b.usesTwelveHour("0"),seconds:true),"14:05:00")
        XCTAssertEqual(a.time(date,zone:istanbul,twelveHour:a.usesTwelveHour("1")),"ÖS 2:05")
        XCTAssertEqual(OrbitFormat(choice:.english,region:Locale(identifier:"en_GB")).time(date,zone:istanbul),"14:05")
        XCTAssertEqual(a.number(3.2,digits:1),"3,2")
        XCTAssertEqual(b.number(3.2,digits:1),"3.2")
        XCTAssertEqual(a.percent(75),"%75")
        XCTAssertEqual(b.percent(75),"75%")
        XCTAssertEqual(a.duration(minutes:35),"35 dk")
        XCTAssertEqual(b.duration(minutes:35),"35 min")
        XCTAssertEqual(a.minutes(1440),"1440 dk")
        XCTAssertEqual(b.duration(minutes:95),"1 h 35 min")
        XCTAssertEqual(a.duration(minutes:90),"1 sa 30 dk")
        XCTAssertEqual(b.number(.nan),"—")
    }

    /// 14:05 in Istanbul. Both halves of a day need their own mark.
    func testRangesWriteACommonHalfOfTheDayOnce() {
        let tr=OrbitFormat(choice:.turkish,region:tr),en=OrbitFormat(choice:.english,region:us)
        XCTAssertEqual(tr.range(date,date+3000,zone:istanbul),"14:05 – 14:55")
        XCTAssertEqual(en.range(date,date+3000,zone:istanbul),"2:05 – 2:55 PM")
        XCTAssertEqual(en.range(date-3*3600,date,zone:istanbul),"11:05 AM – 2:05 PM")
        XCTAssertEqual(tr.range(date,date+3000,zone:istanbul,twelveHour:true),"ÖS 2:05 – 2:55")
        XCTAssertEqual(tr.range(date-3*3600,date,zone:istanbul,twelveHour:true),"ÖÖ 11:05 – ÖS 2:05")
        XCTAssertEqual(en.range(date,date+3000,zone:istanbul,twelveHour:false),"14:05 – 14:55")
        XCTAssertEqual(en.range(date,date+86400,zone:istanbul),"2:05 PM – 2:05 PM","The same half of another day")
    }

    /// "Masaüstünü düzenle" once stayed Turkish in an English menu. The menu is made anew
    /// each time it opens, also after the language has changed back and forth.
    @MainActor func testTheMenuAndTheNamesOfCardsNeverMixLanguages() {
        _=NSApplication.shared
        let restore=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=restore}
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        desk.items=[PanelID.timer,.weather,.calendar].map{Tile($0.record())}+[Tile(Record(kind:.breaks))]
        func titles(_ menu:NSMenu)->[String] {
            menu.items.filter{!$0.isSeparatorItem}.flatMap{[$0.title]+($0.submenu.map(titles) ?? [])}
        }
        var seen=[Bool:[String]]()
        for round in 0..<6 {
            let english=round%2==1
            OrbitLanguage.english=english
            let menu=NSMenu()
            desk.menuNeedsUpdate(menu)
            let all=titles(menu)+desk.catalog("",group:.all).map{$0.draft(in:desk).modeTitle}
            XCTAssertTrue(all.contains(english ? "Edit desktop":"Masaüstünü düzenle"))
            XCTAssertFalse(all.contains(english ? "Masaüstünü düzenle":"Edit desktop"))
            if english {XCTAssertEqual(all.filter{$0.contains{"ğışĞİŞ".contains($0)}},[])}
            XCTAssertEqual(all,seen[english] ?? all,"The same words each time")
            seen[english]=all
        }
        XCTAssertEqual(seen[false]?.count,seen[true]?.count)
    }

    /// macOS shows these sentences itself, in the language of the Mac.
    func testEveryPermissionIsExplainedInBothLanguages() throws {
        let root=URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources")
        func read(_ name:String) throws -> [String:Any] {
            try XCTUnwrap(PropertyListSerialization.propertyList(from:Data(contentsOf:root.appendingPathComponent(name)),format:nil) as? [String:Any],name)
        }
        // Orbit speaks English on a French Mac. Then macOS has to ask in English as well.
        XCTAssertEqual(try read("Info.plist")["CFBundleDevelopmentRegion"] as? String,"en")
        let asked=try read("Info.plist").filter{$0.key.hasSuffix("UsageDescription")}.mapValues{$0 as? String ?? ""}
        let turkish=try read("tr.lproj/InfoPlist.strings") as? [String:String],english=try read("en.lproj/InfoPlist.strings") as? [String:String]
        XCTAssertGreaterThan(asked.count,3)
        XCTAssertEqual(turkish,asked)
        XCTAssertEqual(english.map{Set($0.keys)},Set(asked.keys))
        XCTAssertTrue(try XCTUnwrap(english).values.allSatisfy{$0.hasPrefix("Orbit") && !$0.contains{"ğışĞİŞ".contains($0)}})
    }

    /// Every minute has its own Turkish ending: altı’ya, dokuz’a, kırk’ta.
    func testTurkishEndingsFollowTheSpokenNumber() {
        let tr=OrbitFormat(choice:.turkish,region:tr),en=OrbitFormat(choice:.english,region:us)
        func at(_ h:Int,_ m:Int)->Date {date+Double((h-14)*3600+(m-5)*60)}
        XCTAssertEqual([(0,46),(14,30),(14,44),(14,2),(14,9),(14,20),(14,50),(14,10)].map{tr.until(at($0.0,$0.1),zone:istanbul)},
                       ["00:46’ya kadar","14:30’a kadar","14:44’e kadar","14:02’ye kadar","14:09’a kadar","14:20’ye kadar","14:50’ye kadar","14:10’a kadar"])
        XCTAssertEqual([(14,0),(20,0),(10,0),(9,0),(16,0),(0,0)].map{tr.until(at($0.0,$0.1),zone:istanbul)},
                       ["14:00’e kadar","20:00’ye kadar","10:00’a kadar","09:00’a kadar","16:00’ya kadar","00:00’a kadar"])
        XCTAssertEqual([(14,40),(14,44),(14,46),(14,7),(14,30)].map{tr.free(at($0.0,$0.1),zone:istanbul)},
                       ["14:40’ta boş","14:44’te boş","14:46’da boş","14:07’de boş","14:30’da boş"])
        XCTAssertEqual(tr.until(at(14,0),zone:istanbul,twelveHour:true),"ÖS 2:00’ye kadar")
        XCTAssertEqual(en.until(at(14,30),zone:istanbul),"Until 2:30 PM")
        XCTAssertEqual(en.free(at(9,0),zone:istanbul),"Free at 9:00 AM")
    }

    @MainActor func testLanguagePersistsWithoutReplacingDraftTimerOrUserText() throws {
        let restore=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=restore}
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:dir)}
        let file=LayoutFile(url:dir.appendingPathComponent("layout.json"))
        XCTAssertEqual(file.initialLanguage(),.system)
        let desk=Desktop(file:file)
        desk.restore()
        XCTAssertEqual(desk.board.languageChoice,.system)
        let timer=Tile(PanelID.timer.record())
        timer.timer.start(minutes:25,at:.now)
        timer.label="TR · benim 12,5"
        timer.options["12h"]="0"
        desk.track(timer,restoring:true)
        let draft=desk.draft(.clock)
        desk.editing=draft
        desk.query="12,"
        let original=timer.record
        let input=OrbitFormat.current
        for i in 0..<10 {
            let choice:OrbitLanguageChoice=i.isMultiple(of:2) ? .english:.turkish
            desk.selectLanguage(choice)
            XCTAssertEqual(OrbitLanguage.snapshot.choice,choice)
            XCTAssertEqual(timer.timer.runID,original.timer.runID)
            XCTAssertTrue(timer.timer.running)
            XCTAssertTrue(desk.editing === draft)
            XCTAssertEqual(timer.options,original.options)
            XCTAssertEqual(timer.label,original.label)
            XCTAssertEqual(desk.query,"12,")
            XCTAssertEqual(input.choice,.system)
            desk.flush()
            XCTAssertEqual(file.initialLanguage(),choice)
            XCTAssertEqual(try LayoutFile(url:file.url).load()?.board?.languageChoice,choice)
        }
        desk.selectLanguage(.system)
        desk.flush()
        XCTAssertEqual(file.initialLanguage(),.system)
        XCTAssertEqual(try LayoutFile(url:file.url).load()?.board?.languageChoice,.system)
    }

    func testPreviousArchivesKeepExplicitChoiceWithoutNewField() throws {
        for english in [true,false] {
            var board=OrbitBoard()
            board.english=english
            let data=try JSONEncoder().encode(board)
            XCTAssertFalse(String(decoding:data,as:UTF8.self).contains("systemLanguage"))
            XCTAssertEqual(try JSONDecoder().decode(OrbitBoard.self,from:data).languageChoice,english ? .english:.turkish)
        }
    }

    @MainActor func testObservationRefreshesWithoutViewIdentityChange() {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        OrbitLanguage.english=false
        let invalidated=expectation(description:"language observed")
        withObservationTracking {
            XCTAssertEqual(orbitText("TR","EN"),"TR")
        } onChange:{invalidated.fulfill()}
        OrbitLanguage.english=true
        wait(for:[invalidated],timeout:1)
        XCTAssertEqual(orbitText("TR","EN"),"EN")
    }
}
