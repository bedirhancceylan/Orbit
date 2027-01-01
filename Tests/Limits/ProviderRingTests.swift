import XCTest
@testable import Desk

final class ProviderRingTests:XCTestCase {
    @MainActor func testDistinctProvidersPersistAndChatAlwaysPrecedesClaude() throws {
        let desk=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let tile=InkDesign.limits.draft(desk)
        XCTAssertEqual(tile.ringProviders,[.codex])
        tile.alternateLimit = .codex
        XCTAssertNil(tile.alternateLimit)
        tile.alternateLimit = .claude
        tile.chooseFirstLimit(.claude)
        XCTAssertEqual(tile.limitProvider,.claude)
        XCTAssertEqual(tile.ringProviders,[.codex,.claude])
        XCTAssertEqual(tile.ringProviders.map(\.ringName),["Chat","Claude"])
        let copy=try JSONDecoder().decode(Record.self,from:JSONEncoder().encode(tile.record))
        XCTAssertEqual(Tile(copy).ringProviders,[.codex,.claude])
        tile.chooseFirstLimit(.cursor)
        XCTAssertEqual(tile.ringProviders,[.cursor,.codex])
        tile.alternateLimit=nil
        XCTAssertEqual(tile.ringProviders,[.cursor])
        XCTAssertNil(tile.options["limitsSecond"])
        tile.options["limitsSecond"]="https://invalid.example/"
        XCTAssertEqual(tile.ringProviders,[.cursor])
    }
    func testWeeklyIsNotTheFirstOrMostExhaustedWindowByDefault() {
        let now=Date(timeIntervalSince1970:1800000000)
        let weekly=LimitWindow(minutes:10080,remaining:42,reset:now+40)
        let brief=LimitWindow(minutes:300,remaining:0,reset:now+60)
        for windows in [[brief,weekly],[weekly,brief]] {
            let sample=LimitReading(windows:windows,date:now)
            XCTAssertEqual(sample.weekly(at:now)?.remaining,42)
            XCTAssertNil(sample.weekly(at:now+40)?.remaining)
            XCTAssertTrue(sample.weekly(at:now+40)?.refreshing==true)
            XCTAssertNil(sample.weekly(at:now+900))
        }
        XCTAssertNil(LimitReading(windows:[brief],date:now).weekly(at:now))
        XCTAssertFalse(QuotaWater.flows(0,live:true))
        XCTAssertFalse(QuotaWater.flows(1,live:true))
        XCTAssertFalse(QuotaWater.flows(0.42,live:false))
        XCTAssertTrue(QuotaWater.flows(0.42,live:true))
    }
}
