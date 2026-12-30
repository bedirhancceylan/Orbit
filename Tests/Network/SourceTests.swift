import XCTest
@testable import Desk

final class SourceTests: XCTestCase {
    func testValidation() throws {
        XCTAssertThrowsError(try Feed.address(.weather, input: "91,42"))
        XCTAssertThrowsError(try Feed.address(.crypto, input: "/invalid?"))
        XCTAssertTrue(try Feed.address(.pollen, input: "41, 29").absoluteString.contains("latitude=41"))
        XCTAssertEqual(try Feed.address(.stocks, input: "ABC").host, "query1.finance.yahoo.com")
    }
    func testWeatherAndUnavailablePollen() throws {
        let bytes = Data(#"{"current":{"weather_code":3,"temperature_2m":12.1},"daily":{"time":["2026-12-23"],"temperature_2m_min":[5],"temperature_2m_max":[16],"precipitation_probability_max":[30]}}"#.utf8)
        let reading = try Feed.parse(.weather, input: "41,29", bytes)
        XCTAssertEqual(reading.weatherCode, 3)
        XCTAssertEqual(reading.rows.count, 1)
        XCTAssertThrowsError(try Feed.parse(.pollen, input: "0,0", Data(#"{"current":{},"hourly":{"grass_pollen":[null,null]}}"#.utf8)))
        let pollen = try Feed.parse(.pollen, input: "41,29", Data(#"{"current":{},"hourly":{"grass_pollen":[1,3,6,null]}}"#.utf8))
        XCTAssertTrue(pollen.rows[0].contains("6"))
    }
    func testRates() throws {
        let bytes = Data(#"<data><Cube time="2025-12-01"><Cube currency="USD" rate="1.25"/><Cube currency="GBP" rate="0.75"/></Cube></data>"#.utf8)
        let reading = try Feed.parse(.currencies, input: "USD", bytes)
        XCTAssertEqual(reading.rates["GBP"], 0.6)
        XCTAssertEqual(reading.rates["USD"], 1)
        XCTAssertThrowsError(try Feed.parse(.currencies, input: "NOT", bytes))
    }
    func testChartsAndGames() throws {
        let body = Data(#"{"chart":{"result":[{"meta":{"chartPreviousClose":20,"currency":"USD"},"indicators":{"quote":[{"close":[22,null,24]}]}}]}}"#.utf8)
        XCTAssertEqual(try Feed.parse(.stocks, input: "EX", body).curve, [22,24])
        let prices = try JSONEncoder().encode((0...24).map { [1000+$0,0,0,0,10+$0] }.reversed().map { $0 })
        XCTAssertEqual(try Feed.parse(.crypto, input: "ABC-USD", prices).curve.first, 10)
        let games = Data(#"[{"team1":{"teamName":"A"},"team2":{"teamName":"B"},"matchResults":[{"resultTypeID":2,"pointsTeam1":2,"pointsTeam2":1}]}]"#.utf8)
        XCTAssertTrue(try Feed.parse(.football, input: "bl1", games).rows[0].contains("2 - 1"))
    }

    @MainActor func testCatalog() throws {
        XCTAssertEqual(Kind.categories.count, 9)
        XCTAssertEqual(Kind.allCases.count, 75)
        for kind in Kind.allCases {
            let tile = Tile(Record(kind: kind), preview: true)
            switch kind {
            case .music: XCTAssertEqual(tile.size, CGSize(width:320, height:168))
            case .timer: XCTAssertEqual(tile.size.width, 252)
            default: XCTAssertEqual(tile.size.width, 352)
            }
            XCTAssertTrue(Kind.categories.contains(kind.category))
        }
    }
}
