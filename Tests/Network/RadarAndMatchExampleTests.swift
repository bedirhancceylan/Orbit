import XCTest
@testable import Desk

final class RadarAndMatchExampleTests:XCTestCase {
    private let tr=OrbitFormat(choice:.turkish,region:Locale(identifier:"en_US"))
    private let en=OrbitFormat(choice:.english,region:Locale(identifier:"en_GB"))

    func testFootballExamplesHaveTwoResultsAndOneUpcomingMatch() throws {
        let matches=try XCTUnwrap(SourceExamples.reading(.football)).matches
        XCTAssertEqual(matches.map(\.home),["Atlas","Mira","Nova"])
        XCTAssertEqual(matches.map(\.away),["Bora","Deniz","Arda"])
        XCTAssertEqual(matches.map(\.finished),[true,true,false])
        XCTAssertFalse(matches.contains(where:\.postponed))
        XCTAssertEqual(matches[0].result(tr),"2 – 1")
        XCTAssertEqual(matches[0].result(en),"2 – 1")
        let next=try XCTUnwrap(matches.last?.time)
        XCTAssertNil(matches.last?.score)
        XCTAssertEqual(next,ISO8601DateFormatter().date(from:"2026-12-25T19:30:00Z"))
        XCTAssertEqual(MatchExamples.clock(tr).time(next),"19:30")
        XCTAssertEqual(MatchExamples.clock(en).time(next),"7:30 PM")
        XCTAssertEqual(MatchExamples.clock(tr).short(next),"Cum 19:30")
        XCTAssertEqual(MatchExamples.clock(en).short(next),"Fri 7:30 PM")
        XCTAssertEqual(FootballTable.main(matches,chosen:nil,now:MatchExamples.now,read:nil),0)
        XCTAssertEqual(FootballTable.matchday(matches),15)
        XCTAssertEqual(Feed.hint(.football).example,"bl1")
    }

    func testExamplesRefreshWhenLanguageChangesWithoutUsingLivePlaces() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        for format in [tr,en,tr] {
            OrbitLanguage.snapshot=format
            let panel=ForecastExamples.radar
            XCTAssertEqual(panel.place,format.english ? "Example city":"Örnek şehir")
            XCTAssertFalse(ForecastPlace.presets.contains{$0.displayName==panel.place},"Drawn rain never carries a real name")
            XCTAssertEqual(RadarExamples.newest,format.english ? "Latest":"Son kare")
            XCTAssertEqual(panel.place,RadarExamples.panelCity)
            XCTAssertTrue(panel.frames.isEmpty)
            XCTAssertTrue(panel.dates.isEmpty)
            XCTAssertEqual(panel.captions.count,13)
        }
    }

    func testRadarHistorySelectionIsIndependentOfHostTimeZone() throws {
        let history=try XCTUnwrap(SourceExamples.reading(.radar))
        XCTAssertTrue(history.images.allSatisfy{$0.1.isEmpty})
        let dates=history.radarSlots.map(\.time)
        XCTAssertEqual(dates,RadarExamples.historyFrames)
        XCTAssertEqual(dates.count,6)
        XCTAssertTrue(zip(dates,dates.dropFirst()).allSatisfy { $1.timeIntervalSince($0)==600 })
        let selected=try XCTUnwrap(dates.enumerated().first{$0.offset==RadarExamples.selected}?.element)
        let last=try XCTUnwrap(dates.last)
        XCTAssertEqual(RadarExamples.clock(selected,format:tr),"09:40")
        XCTAssertEqual(RadarExamples.clock(selected,format:en),"9:40 AM")
        XCTAssertEqual(RadarExamples.clock(last,format:tr),"10:00")
        XCTAssertEqual(RadarExamples.clock(last,format:en),"10:00 AM")
    }
}
