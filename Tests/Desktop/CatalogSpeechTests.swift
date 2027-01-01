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
            XCTAssertEqual(pollen.plants.prefix(3).map {Array($0.amounts.prefix(3))},[[38,34,22],[6,4,8],[0,0,0]])
            let counts=CatalogSpeech.result(.tool(.pollen))
            let pollenPhrases=english
                ? ["grains per cubic meter","Today, birch 38, grass 6, alder 0",
                   "Tomorrow, birch 34, grass 4, alder 0","Thursday, birch 22, grass 8, alder 0"]
                : ["metreküp başına","Bugün huş 38, çimen 6, kızılağaç 0",
                   "Yarın huş 34, çimen 4, kızılağaç 0","Perşembe huş 22, çimen 8, kızılağaç 0"]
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

    /// The sentences about rain, study, Nova and the limits follow the examples on the cards.
    @MainActor func testDescriptionsCountWhatTheCardsShow() {
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        let weather=ForecastExamples.weather,study=StudyWeekCard.sample,plan=GapCatalogArtwork.example
        let first=weather.hourlyRain.first {($0.mm ?? 0)>0}
        XCTAssertEqual(first?.hour,"13:00")
        XCTAssertEqual([weather.now,weather.feels],[28,26])
        let page=StudyPage(study.now,at:study.now,archive:study.archive,live:[])
        XCTAssertEqual(page.week.study,Double((9*60+20)*60))
        XCTAssertEqual(plan.minutes(25),25)
        for english in [false,true] {
            OrbitLanguage.english=english
            func check(_ entry:CatalogEntry,_ parts:[String]) {
                let words=CatalogSpeech.result(entry)
                for part in parts {XCTAssertTrue(words.contains(part),words)}
            }
            check(.panel(.weather),english ? ["28","26","First rain at 1 PM, 0.4"]:["28","26","İlk yağış 13.00’te, 0,4"])
            check(.ink(.rain),english ? ["1.2 millimeters of rain at 2 PM","First rain at 1 PM, 0.4"]:["14.00’te 1,2","İlk yağış 13.00’te, 0,4"])
            check(.ink(.today),english ? ["1 hour and 35","goal reached","9 hours and 20"]:["1 saat 35","hedef tamam","9 saat 20"])
            check(.ink(.gap),["25",String(plan.fullMinutes),"CS 310",english ? "2:44":"14.44"])
            check(.ink(.limits),["68","42"])
        }
    }

    /// The week of a day card belongs to the day on the card. The card is made
    /// at another time than the one it shows.
    @MainActor func testWaterAndBreathingSayWhatTheCardShows() {
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        let moment=Date(timeIntervalSince1970:1_798_542_320)
        @MainActor func card(_ kind:Kind)->ClockTile {.init(tile:Tile(Record(kind:kind),preview:true,example:true),instant:moment)}
        XCTAssertEqual(card(.water).logged(moment,moment),5)
        XCTAssertEqual(ClockMath.week(moment).map{card(.breathe).logged($0,moment)},[120,60,0,180,120,60,120])
        for english in [false,true] {
            OrbitLanguage.english=english
            XCTAssertTrue(CatalogSpeech.result(.tool(.water),at:moment).contains(english ? "5 glasses":"5 bardak"))
            XCTAssertTrue(CatalogSpeech.result(.tool(.breathe),at:moment).contains(english ? "11 minutes":"11 dakika"))
        }
    }

    /// Nothing in the examples has happened after the moment they stand at.
    @MainActor func testNoExampleLiesInTheFuture() throws {
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        let moment=try XCTUnwrap(Calendar(identifier:.gregorian).date(from:.init(year:2026,month:12,day:29,hour:14,minute:5)))
        XCTAssertLessThan(try XCTUnwrap(SystemPreview.sample.backup?.last),moment)
        XCTAssertLessThanOrEqual(try XCTUnwrap(SystemPreview.sample.measuredAt),moment)
        XCTAssertLessThanOrEqual(CardSamples.revenueRead,moment)
        XCTAssertLessThan(StudyWeekCard.sample.now,moment)
        XCTAssertLessThan(FinanceExamples.stock.close,moment)
        XCTAssertTrue(CardSamples.calendar.contains("December 2026"))
        for english in [false,true] {
            OrbitLanguage.english=english
            for shown in [moment,moment+86_400*40] {
                let last=try XCTUnwrap(SystemPreview.sample(at:shown).backup?.last),words=CatalogSpeech.result(.tool(.timeMachine),at:shown)
                XCTAssertLessThan(last,shown)
                XCTAssertTrue(words.contains(OrbitFormat.current.time(last)),words)
                XCTAssertTrue(words.contains(OrbitFormat.current.date(last,template:"d MMMM")),words)
            }
            XCTAssertTrue(CatalogSpeech.result(.tool(.terminal)).contains(english ? "December 2026":"Aralık 2026"))
        }
    }

    @MainActor func testNovaCaptionNamesTheHoursOfTheCard() throws {
        let saved=OrbitLanguage.english
        defer {OrbitLanguage.english=saved}
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let slot=try XCTUnwrap(GapCatalogArtwork.example.slot)
        for english in [false,true] {
            OrbitLanguage.english=english
            let preview=CatalogPreview(desk:desk,tile:CatalogEntry.ink(.gap).draft(in:desk),available:CGSize(width:640,height:680))
            let caption=try XCTUnwrap(preview.caption),format=OrbitFormat.current
            XCTAssertTrue(caption.contains(format.time(slot.end)),caption)
            XCTAssertTrue(caption.contains(format.time(slot.end+120)),caption)
        }
    }
}
