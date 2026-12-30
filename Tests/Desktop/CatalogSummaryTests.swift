import XCTest
import Engine
@testable import Desk

final class CatalogSummaryTests:XCTestCase {
    @MainActor func testRoutingIsExclusiveAndPreservesExistingFaces() {
        let expected:[CatalogSummaryGroup:Set<String>]=[
            .panel:["4","5","10","13","17","19","21","23","26","27","28","tool.calendar"],
            .utility:["tool.home","tool.stopwatch","tool.pomodoro","tool.hourglass","tool.world",
                "tool.reading","tool.system","tool.activity","tool.energy","tool.temperature",
                "tool.cameraMic","tool.breaks","tool.toolbox"],
            .focus:["tool.music","tool.concert","tool.map","tool.moon","tool.sun","ink.tasks","ink.study",
                "ink.timer","ink.music","ink.shelf","ink.gap","ink.lens","ink.overlap"],
            .source:["tool.weather","tool.air","tool.radar","tool.servers","tool.network","tool.pollen",
                "tool.currencies","tool.stocks","tool.crypto","tool.convert","tool.football","tool.quote"],
            .time:["2","3","6","20","tool.countdown","tool.flip","tool.word","tool.clock","tool.year",
                "tool.day","tool.breathe","ink.upcoming","ink.today","ink.rain"],
            .device:["9","15","16","18","22","tool.devices","tool.ports","tool.timeMachine",
                "tool.speedTest","tool.audio","tool.mac","tool.mirror","ink.cpu","ink.network"],
            .data:["1","8","11","tool.web","tool.github","tool.git","tool.uptime","tool.terminal",
                "tool.revenue"],
            .work:["25","tool.reminders","tool.apps","tool.shortcut","tool.clipboard","tool.dropZone",
                "tool.dropTools","tool.photos","tool.landscape"]
        ]
        let entries=PanelID.allCases.map(CatalogEntry.panel)+OrbitTab.allTools.map(CatalogEntry.tool)+InkDesign.allCases.map(CatalogEntry.ink)
        XCTAssertEqual(entries.count,116)
        XCTAssertEqual(Set(entries.map(\.dragKey)).count,entries.count)
        XCTAssertEqual(Set(expected.keys),Set(CatalogSummaryGroup.allCases))
        let kept=entries.filter {CatalogSummaryGroup($0)==nil}
        XCTAssertEqual(Set(kept.map(\.dragKey)),[
            "7","12","14","tool.news","tool.simpleClock","tool.note","tool.folder","tool.trash",
            "tool.pulls","tool.compare","tool.battery","tool.disks","tool.appTime","tool.water",
            "tool.calculator","tool.password","tool.stars","ink.battery","ink.shuttle","ink.limits"
        ])
        for group in CatalogSummaryGroup.allCases {
            let items=entries.filter {group.includes($0)}
            XCTAssertEqual(Set(items.map(\.dragKey)),expected[group])
            for item in items {XCTAssertEqual(CatalogSummaryGroup(item),group)}
        }
    }

    @MainActor func testEveryPreviewHasLocalizedSpeechWithoutStartingOrPlacingAnything() {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        let entries=desk.displayedCatalog("",group:.all)
        XCTAssertEqual(entries.count,116)
        for item in entries {
            OrbitLanguage.english=false
            let tr=CatalogSummaryGroup.spokenResult(item)
            OrbitLanguage.english=true
            let en=CatalogSummaryGroup.spokenResult(item)
            XCTAssertFalse(tr.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,item.dragKey)
            XCTAssertFalse(en.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,item.dragKey)
            XCTAssertNotEqual(tr,en,item.dragKey)
            let draft=item.draft(in:desk)
            XCTAssertTrue(draft.isPreview)
            XCTAssertNil(draft.desktop)
            XCTAssertFalse(draft.timer.running)
        }
        XCTAssertTrue(desk.items.isEmpty)
    }

    @MainActor func testAirPollenAndMoonSpeechMatchesThePreviewSamples() throws {
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        let instant=Date(timeIntervalSince1970:1_798_406_340)
        let phase=ClockMoon(instant).phase
        let illumination=(1-cos(2*Double.pi*phase))*50
        XCTAssertEqual((illumination*10).rounded()/10,80)
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone = .gmt
        for english in [false,true] {
            OrbitLanguage.english=english
            let air=try XCTUnwrap(SourceExamples.reading(.air))
            XCTAssertEqual(air.headline,"34")
            XCTAssertEqual(air.rows.prefix(2).compactMap {$0.split(separator:" ").dropFirst().first.map {String($0)}},["10","16"])
            let pollutants=CatalogSummaryGroup.spokenResult(.tool(.air))
            let airPhrases=english
                ? ["index 34","PM 2.5 is 10 micrograms per cubic meter","PM 10 is 16 micrograms per cubic meter"]
                : ["endeksi 34","PM 2,5 metreküpte 10 mikrogram","PM 10 metreküpte 16 mikrogram"]
            for phrase in airPhrases {
                XCTAssertTrue(pollutants.contains(phrase),pollutants)
            }
            let pollen=try XCTUnwrap(SourceExamples.reading(.pollen))
            XCTAssertEqual(pollen.plantDays.prefix(3).map {calendar.component(.day,from:$0)},[25,26,27])
            XCTAssertEqual(pollen.plants.prefix(3).map {Array($0.amounts.prefix(3))},[[38,34,22],[6,4,8],[0,0,0]])
            let counts=CatalogSummaryGroup.spokenResult(.tool(.pollen))
            let pollenPhrases=english
                ? ["grains per cubic meter","December 25, birch 38, grass 6, alder 0",
                   "December 26, birch 34, grass 4, alder 0","December 27, birch 22, grass 8, alder 0"]
                : ["metreküp başına","25 Aralık’ta huş 38, çimen 6, kızılağaç 0",
                   "26 Aralık’ta huş 34, çimen 4, kızılağaç 0","27 Aralık’ta huş 22, çimen 8, kızılağaç 0"]
            for phrase in pollenPhrases {
                XCTAssertTrue(counts.contains(phrase),counts)
            }
            let moon=CatalogSummaryGroup.spokenResult(.tool(.moon))
            let moonPhrases=english ? ["waning gibbous","80 percent illuminated","January 7","January 22"]
                                 : ["küçülen şişkin ay","yüzde 80 aydınlık","7 Ocak","22 Ocak"]
            for phrase in moonPhrases {
                XCTAssertTrue(moon.contains(phrase),moon)
            }
        }
    }

    @MainActor func testMoonIlluminationAndScanExcerptMatchTheVisibleResult() {
        XCTAssertEqual(CatalogMoonExample.illuminated,80,accuracy:0.049)
        let saved=OrbitLanguage.english
        defer { OrbitLanguage.english=saved }
        for english in [false,true] {
            OrbitLanguage.english=english
            let scan=CatalogSummaryGroup.spokenResult(.ink(.lens))
            let phrases=english ? ["Design draft","page 1","47 words","Tomorrow at 10 AM"]
                                : ["Tasarım taslağı","1. sayfa","47 kelime","Yarın saat 10.00"]
            for phrase in phrases { XCTAssertTrue(scan.contains(phrase),scan) }
        }
    }

    @MainActor func testTimerShuttleAndClockExamplesUseTheDisplayedValues() throws {
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        let trip=CampusPlan.example.window(at:CampusPlan.exampleMoment)
        XCTAssertEqual(try XCTUnwrap(trip.leave).timeIntervalSince(CampusPlan.exampleMoment),12*60)
        XCTAssertEqual(try XCTUnwrap(trip.departures.first).timeIntervalSince(CampusPlan.exampleMoment),25*60)
        let moment=Date(timeIntervalSince1970:1_798_609_140)
        for english in [false,true] {
            OrbitLanguage.english=english
            let timer=CatalogSummaryGroup.spokenResult(.panel(.timer))
            XCTAssertEqual(timer,"\(Countdown().minutes)" + (english ? " minutes.":" dakika."))
            let shuttle=CatalogSummaryGroup.spokenResult(.panel(.shuttle))
            for stamp in english ? ["6:17","6:30","12"]:["18.17","18.30","12"] {
                XCTAssertTrue(shuttle.contains(stamp),shuttle)
            }
            let clock=CatalogSummaryGroup.spokenResult(.tool(.simpleClock),at:moment)
            XCTAssertTrue(clock.contains(OrbitFormat.current.time(moment)))
            XCTAssertNotEqual(clock,CatalogSummaryGroup.spokenResult(.tool(.simpleClock),at:moment.addingTimeInterval(60)))
        }
    }
}
