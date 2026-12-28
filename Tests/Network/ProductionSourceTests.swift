import XCTest
@testable import Desk

private actor PriceServer {
    var count=0
    var reject=false
    func block(){reject=true}
    func send(_ req:OrbitNetwork.Request) async throws -> OrbitNetwork.Reply {
        count+=1
        if reject {throw URLError(.notConnectedToInternet)}
        if req.url.host=="www.ecb.europa.eu" {
            let xml=#"<data><Cube time="2026-01-01"><Cube currency="TRY" rate="45.2"/><Cube currency="USD" rate="1.25"/><Cube currency="GBP" rate="0.75"/><Cube currency="CHF" rate="0.87"/></Cube></data>"#
            return .init(status:200,mime:"application/xml",body:Data(xml.utf8))
        }
        let json=#"{"chart":{"result":[{"meta":{"symbol":"ABC","currency":"USD","regularMarketTime":1798448100,"regularMarketPrice":35,"chartPreviousClose":20},"indicators":{"quote":[{"close":[20,null,22]}]}}]}}"#
        return .init(status:200,mime:"application/json",body:Data(json.utf8))
    }
    nonisolated func network()->OrbitNetwork {OrbitNetwork(send:{try await self.send($0)})}
}

final class ProductionSourceTests:XCTestCase {
    @MainActor private func finish(_ market:MarketSession) async throws {
        for _ in 0..<100 where market.loading {try await Task.sleep(for:.milliseconds(10))}
        XCTAssertFalse(market.loading)
    }
    @MainActor func testLegacyRecordsNeverActivateSampleFallback() {
        for id in PanelID.allCases {
            var raw=id.record()
            raw.options=["pDecline":"1","meterLive":"0","forecastLocation":"1, 2"]
            let real=Tile(raw)
            XCTAssertFalse(real.sample)
            XCTAssertNotEqual(real.stateLabel,orbitText("Örnek","Sample"))
            XCTAssertTrue(Tile(raw,preview:true).sample)
            XCTAssertNil(real.forecastPlace)
            XCTAssertFalse(real.market.connected)
            XCTAssertFalse(real.trackingClipboard)
        }
    }
    @MainActor func testLocationsRespectProfilesPreviewsAndRevocation() throws {
        let tiles:[Tile]=[PanelID.weather,.air,.radar,.timer].map{Tile($0.record())}
        let desktop=Desktop(file:LayoutFile(url:FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        desktop.board=OrbitBoard(tiles.map(\.record))
        for t in tiles {desktop.track(t,restoring:true)}
        let place=try XCTUnwrap(ForecastPlace.presets.first{$0.name=="Tuzla"})
        desktop.setProfilePlace(place)
        XCTAssertEqual(tiles.compactMap(\.forecastPlace),[place,place,place])
        XCTAssertTrue(tiles.allSatisfy{$0.forecasts.request==nil})
        let restored=try JSONDecoder().decode(OrbitBoard.self,from:JSONEncoder().encode(desktop.board))
        XCTAssertEqual(restored.current.savedPlace,place)
        XCTAssertNil(restored.profiles[1].savedPlace)
        let fresh=Tile(PanelID.air.record())
        desktop.applyConnectionDefaults(fresh)
        XCTAssertEqual(fresh.forecastPlace,place)
        fresh.disconnectForecast()
        desktop.applyConnectionDefaults(fresh)
        XCTAssertNil(fresh.forecastPlace)
        let draft=Tile(PanelID.weather.record(),preview:true)
        desktop.applyConnectionDefaults(draft)
        XCTAssertNil(draft.forecastPlace)
        desktop.setProfilePlace(nil)
        XCTAssertNil(desktop.current.savedPlace)
        XCTAssertTrue(tiles.allSatisfy{$0.forecastPlace==nil})
    }
    @MainActor func testFXExplicitAgreementReloadAndOffline() async throws {
        let server=PriceServer()
        let fx=Tile(PanelID.currency.record())
        let market=MarketSession(tile:fx,network:server.network())
        let client=UUID()
        market.observe(client,visible:true)
        XCTAssertFalse(market.loading)
        market.connect(recurring:true)
        market.observe(UUID(),visible:true)
        try await finish(market)
        XCTAssertTrue(market.connected)
        XCTAssertTrue(market.hasData)
        let rates=try XCTUnwrap(fx.personalData([String:Double].self,"pRates"))
        XCTAssertEqual(PersonalCurrency.conversions(rates,base:"TRY").first?.1 ?? 0,1.25/45.2,accuracy:0.00001)
        let reopened=Tile(fx.record)
        let another=MarketSession(tile:reopened,network:server.network())
        another.observe(client,visible:true)
        let requests=await server.count
        XCTAssertEqual(requests,1)
        XCTAssertTrue(another.connected)
        let stamp=fx.options["pDownload"]
        await server.block()
        market.refresh()
        try await finish(market)
        XCTAssertNotNil(market.issue)
        XCTAssertEqual(fx.options["pDownload"],stamp)
        XCTAssertTrue(market.hasData)
        market.reset()
        XCTAssertFalse(market.connected)
        XCTAssertFalse(market.hasData)
        XCTAssertNil(fx.options["pSync"])
    }
    @MainActor func testSymbolChangeDiscardsLateDataAndRejectsWrongTicker() async throws {
        let server=PriceServer()
        let tile=Tile(PanelID.stock.record())
        let market=MarketSession(tile:tile,network:server.network())
        market.reset(symbol:"ABC")
        market.connect(recurring:true)
        market.reset(symbol:"XYZ")
        market.connect(recurring:false)
        try await finish(market)
        XCTAssertFalse(market.hasData)
        XCTAssertNotNil(market.issue)
        market.reset(symbol:"abc")
        market.connect(recurring:false)
        try await finish(market)
        XCTAssertFalse(market.connected)
        let stock=try XCTUnwrap(tile.personalData(PersonalStock.self,"pQuote"))
        XCTAssertEqual(stock.code,"ABC")
        XCTAssertEqual(stock.price,35)
        XCTAssertEqual(stock.percent,75,accuracy:0.001)
        XCTAssertNotNil(tile.options["pMarketDate"])
        market.reset(symbol:"/invalid?")
        market.connect(recurring:true)
        XCTAssertFalse(market.loading)
        XCTAssertFalse(market.connected)
        XCTAssertFalse(market.hasData)
        XCTAssertNotNil(market.issue)
    }
    func testDayArcDoesNotAssumeSunriseAtSix() throws {
        let day=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-06-21T03:10:00Z"))
        let local=PersonalDateModel(date:day,preview:false,options:[:])
        XCTAssertEqual(local.arcSymbol,"clock.fill")
        XCTAssertEqual(local.sun,local.progress)
        let istanbul=ForecastPlace(name:"İstanbul",latitude:41.008,longitude:28.978)
        let early=PersonalDateModel(date:day,preview:false,options:[:],place:istanbul)
        XCTAssertEqual(early.arcSymbol,"sun.max.fill")
        XCTAssertTrue(early.sun>0 && early.sun<0.2)
        let night=PersonalDateModel(date:day.addingTimeInterval(-3*3600),preview:false,options:[:],place:istanbul)
        XCTAssertEqual(night.arcSymbol,"moon.stars.fill")
    }

    @MainActor func testNoNetworkWhileBrowsing() async {
        let server=PriceServer()
        for id in [PanelID.currency,.stock] {
            let tile=Tile(id.record(),preview:true)
            let session=MarketSession(tile:tile,network:server.network())
            session.observe(UUID(),visible:true)
            session.connect(recurring:true)
            session.refresh()
            XCTAssertFalse(session.connected)
            XCTAssertFalse(session.loading)
            XCTAssertNil(tile.options["pDownload"])
        }
        let calls=await server.count
        XCTAssertEqual(calls,0)
    }
}
