import Foundation
import XCTest
@testable import Desk

final class GlobalPlaceTests: XCTestCase {
    func testNamesPostcodesAndQueryEscaping() throws {
        for name in ["São Paulo", "東京", "الصويرة", "İzmir", "Paris, France", "90210", "City + A&count=3#A"] {
            let url = try PlaceSearch.url(" \(name) ", english: false)
            XCTAssertEqual(url.scheme, "https")
            XCTAssertEqual(url.host, "geocoding-api.open-meteo.com")
            XCTAssertEqual(url.path, "/v1/search")
            XCTAssertNil(url.fragment)
            let params = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
            XCTAssertEqual(params.count, 4)
            XCTAssertEqual(params.first { $0.name == "name" }?.value, name)
            XCTAssertEqual(params.first { $0.name == "language" }?.value, "tr")
            XCTAssertEqual(params.first { $0.name == "count" }?.value, String(PlaceSearch.limit))
        }
        XCTAssertTrue(try PlaceSearch.url("Paris", english: true).absoluteString.contains("language=en"))
        for invalid in ["", " ", " x ", ", US", "a, Germany", "city\nname", String(repeating:"x", count: 101)] {
            XCTAssertThrowsError(try PlaceSearch.url(invalid, english: false))
        }
    }

    func testDisambiguationTimezoneFilteringAndCoordinateValidation() throws {
        let sample = Data("""
        {"results":[
            {"name":"Paris","latitude":48.85,"longitude":2.35,"admin1":"Île-de-France","country":"France","timezone":"Europe/Paris"},
            {"name":"Paris","latitude":33.66,"longitude":-95.55,"country_code":"US","admin2":"Lamar","admin1":"Texas","timezone":"Bad/Zone"},
            {"name":"duplicate","latitude":33.66,"longitude":-95.55},
            {"name":"invalid","latitude":91,"longitude":5},
            {"name":"invalid","latitude":0,"longitude":true},
            {"name":"  ","latitude":0,"longitude":0},
            null
        ]}
        """.utf8)
        let rows = try PlaceSearch.parse(sample)
        XCTAssertEqual(rows.map(\.region), ["Île-de-France · France", "Lamar · Texas · US"])
        XCTAssertEqual(rows.first?.zone, "Europe/Paris")
        XCTAssertNil(rows.last?.zone)
        XCTAssertEqual(rows.last?.place, ForecastPlace(name: "Paris", latitude: 33.66, longitude: -95.55))
        XCTAssertEqual(try PlaceSearch.parse(Data(#"{"generationtime_ms":0.45}"#.utf8)), [])
        XCTAssertEqual(try PlaceSearch.parse(Data(#"{"results":[]}"#.utf8)), [])
        for data in ["invalid", "[]", #"{"results":[false]}"#, #"{"error":true}"#, #"{"results":"bad"}"#] {
            XCTAssertThrowsError(try PlaceSearch.parse(Data(data.utf8)))
        }
        XCTAssertThrowsError(try PlaceSearch.parse(Data(repeating: 0, count: 256*1024+1)))
    }

    @MainActor func testOnlySubmitContactsProviderAndChangingQueryCancels() async throws {
        let network = OrbitNetwork(send: { request in
            guard request.url.absoluteString.contains("name=Tokyo") else {
                XCTFail("Query sent while editing")
                throw OrbitNetworkError.denied
            }
            return .init(status: 200, mime: "application/json", body: Data(#"{"results":[{"name":"東京","latitude":35.68,"longitude":139.69,"country":"日本","timezone":"Asia/Tokyo"}]}"#.utf8))
        })
        let session = PlaceSearchSession(service: .init(network: network))
        session.query = "T"
        session.submit()
        XCTAssertNil(session.request)
        session.query = "Tokyo"
        XCTAssertNil(session.request)
        session.submit()
        let old = try XCTUnwrap(session.request)
        session.query = "Kyoto"
        await old.value
        XCTAssertFalse(session.loading)
        XCTAssertNil(session.problem)
        XCTAssertNil(session.results)
        session.query = "Tokyo"
        session.submit()
        await session.request?.value
        let match = try XCTUnwrap(session.results?.first)
        XCTAssertEqual(match.zone, "Asia/Tokyo")
        let tile = Tile(PanelID.weather.record(), preview:true)
        tile.connectForecast(name: match.place.name, latitude: match.place.latitude, longitude: match.place.longitude)
        XCTAssertEqual(Tile(tile.record).forecastPlace, match.place)
        XCTAssertNil(tile.forecasts.request)
    }

    @MainActor func testSearchFailureAndOfflineQuickPicks() async throws {
        let network = OrbitNetwork(send: { _ in throw URLError(.notConnectedToInternet) })
        let session = PlaceSearchSession(service: .init(network: network))
        session.query = "London"
        session.submit()
        await session.request?.value
        XCTAssertEqual(session.problem, OrbitNetworkError.offline.localizedDescription)
        XCTAssertFalse(session.loading)
        session.query = ""
        XCTAssertNil(session.problem)
        let option = try XCTUnwrap(PlaceMatch.shortcuts.first)
        let tile = Tile(PanelID.air.record())
        tile.chooseSourcePlace(option.place)
        XCTAssertEqual(Tile(tile.record).sourcePlace, option.place)
        XCTAssertNil(tile.forecastPlace)
    }
}
