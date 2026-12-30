import XCTest
import Engine
@testable import Desk

final class CatalogSpeechTests:XCTestCase {
    @MainActor func testEveryPreviewHasLocalizedSpeechWithoutStartingOrPlacingAnything() {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        let entries=desk.displayedCatalog("",group:.all)
        XCTAssertEqual(entries.count,116)
        for item in entries {
            OrbitLanguage.english=false
            let tr=CatalogSpeech.result(item)
            OrbitLanguage.english=true
            let en=CatalogSpeech.result(item)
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

    @MainActor func testAirAndPollenSpeechMatchesThePreviewSamples() throws {
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone = .gmt
        for english in [false,true] {
            OrbitLanguage.english=english
            let air=try XCTUnwrap(SourceExamples.reading(.air))
            XCTAssertEqual(air.headline,"34")
            XCTAssertEqual(air.rows.prefix(2).compactMap {$0.split(separator:" ").dropFirst().first.map {String($0)}},["10","16"])
            let pollutants=CatalogSpeech.result(.tool(.air))
            let airPhrases=english
                ? ["index 34","PM 2.5 is 10 micrograms per cubic meter","PM 10 is 16 micrograms per cubic meter"]
                : ["endeksi 34","PM 2,5 metreküpte 10 mikrogram","PM 10 metreküpte 16 mikrogram"]
            for phrase in airPhrases {
                XCTAssertTrue(pollutants.contains(phrase),pollutants)
            }
            let pollen=try XCTUnwrap(SourceExamples.reading(.pollen))
            XCTAssertEqual(pollen.plantDays.prefix(3).map {calendar.component(.day,from:$0)},[25,26,27])
            XCTAssertEqual(pollen.plants.prefix(3).map {Array($0.amounts.prefix(3))},[[38,34,22],[6,4,8],[0,0,0]])
            let counts=CatalogSpeech.result(.tool(.pollen))
            let pollenPhrases=english
                ? ["grains per cubic meter","December 25, birch 38, grass 6, alder 0",
                   "December 26, birch 34, grass 4, alder 0","December 27, birch 22, grass 8, alder 0"]
                : ["metreküp başına","25 Aralık’ta huş 38, çimen 6, kızılağaç 0",
                   "26 Aralık’ta huş 34, çimen 4, kızılağaç 0","27 Aralık’ta huş 22, çimen 8, kızılağaç 0"]
            for phrase in pollenPhrases {
                XCTAssertTrue(counts.contains(phrase),counts)
            }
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
            let timer=CatalogSpeech.result(.panel(.timer))
            XCTAssertEqual(timer,"\(Countdown().minutes)" + (english ? " minutes.":" dakika."))
            let shuttle=CatalogSpeech.result(.panel(.shuttle))
            for stamp in english ? ["6:17","6:30","12"]:["18.17","18.30","12"] {
                XCTAssertTrue(shuttle.contains(stamp),shuttle)
            }
            let clock=CatalogSpeech.result(.tool(.simpleClock),at:moment)
            XCTAssertTrue(clock.contains(OrbitFormat.current.time(moment)))
            XCTAssertNotEqual(clock,CatalogSpeech.result(.tool(.simpleClock),at:moment.addingTimeInterval(60)))
        }
    }
}
