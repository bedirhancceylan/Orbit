import XCTest
@testable import Desk

final class RadarAndMatchExampleTests:XCTestCase {
    private let tr=OrbitFormat(choice:.turkish,region:Locale(identifier:"en_US"))
    private let en=OrbitFormat(choice:.english,region:Locale(identifier:"en_GB"))

    func testFootballExamplesHaveOneFinalAndOneUpcomingMatch() throws {
        let matches=try XCTUnwrap(SourceExamples.reading(.football)).matches
        XCTAssertEqual(matches.map(\.home),["Atlas","Nova"])
        XCTAssertEqual(matches.map(\.away),["Bora","Arda"])
        let final=try XCTUnwrap(matches.first)
        XCTAssertTrue(final.finished)
        XCTAssertFalse(final.postponed)
        XCTAssertEqual(MatchExamples.result(final,format:tr),"2 – 1")
        XCTAssertEqual(MatchExamples.result(final,format:en),"2 – 1")
        let next=try XCTUnwrap(matches.last)
        XCTAssertFalse(next.finished)
        XCTAssertFalse(next.postponed)
        XCTAssertNil(next.score)
        XCTAssertEqual(next.time,ISO8601DateFormatter().date(from:"2026-12-25T19:30:00Z"))
        XCTAssertEqual(MatchExamples.result(next,format:tr),"19:30")
        XCTAssertEqual(MatchExamples.result(next,format:en),"7:30 PM")
        XCTAssertEqual(Feed.hint(.football).example,"bl1")
    }

    func testExamplesRefreshWhenLanguageChangesWithoutUsingLivePlaces() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        for format in [tr,en,tr] {
            OrbitLanguage.snapshot=format
            let panel=ForecastExamples.radar
            XCTAssertEqual(panel.place,format.english ? "Istanbul":"İstanbul")
            XCTAssertEqual(panel.place,RadarExamples.panelCity)
            XCTAssertEqual(RadarExamples.historyCity,format.english ? "Munich":"München")
            XCTAssertEqual(MatchExamples.day,format.english ? "Dec 25":"25 Ara")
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
