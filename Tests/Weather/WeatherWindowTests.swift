import XCTest
@testable import Desk

final class WeatherWindowTests:XCTestCase {
    @MainActor func testIncompleteAndDryWindowsAndRegionalAmounts() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        let hours=["11:00","12:00","13:00","14:00"]
        func say(_ amounts:[Double?])->String {RainWindow.summary(hours:hours,amounts:amounts)}
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        XCTAssertEqual(say([0,0,0,0]),"14:00’e kadar yağmur yok")
        XCTAssertEqual(say([0,0,3.2,nil]),"İlk yağış 13:00 · 3,2 mm")
        XCTAssertEqual(say([0.4,0,0,0]),"Bu saatte yağış · 0,4 mm")
        XCTAssertEqual(RainWindow.summary(hours:hours,amounts:[0.4,0,0,0],stale:true),"İlk yağış 11:00 · 0,4 mm","After a failed refresh the first hour is no longer now")
        XCTAssertEqual(say([0,nil,0,1]),"Yağış 14:00 · 1 mm","The hour that is missing may be wet too")
        XCTAssertEqual(say([0,nil,0,0]),"12:00’ye kadar yağmur yok","Nothing is promised beyond the gap")
        XCTAssertEqual(say([nil,0,0,0]),"Yağış bilgisi eksik")
        XCTAssertEqual(say([0,0]),"Yağış bilgisi eksik")
        XCTAssertEqual(RainWindow.summary(hours:["21:00","22:00"],amounts:[0,0]),"22:00’ye kadar yağmur yok")
        XCTAssertEqual(RainWindow.summary(hours:["21:00","2x:00"],amounts:[0,0]),"Yağış bilgisi eksik")
        XCTAssertEqual(RainWindow.amount(nil),"–")
        XCTAssertEqual(RainWindow.amount(0),"0 mm")
        OrbitLanguage.snapshot=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))
        XCTAssertEqual(say([0,0,0,0]),"No rain until 2:00 PM")
        XCTAssertEqual(say([0,0,3.2,nil]),"First rain 1:00 PM · 3.2 mm")
        XCTAssertEqual(say([0.4,0,0,0]),"Rain this hour · 0.4 mm")
        XCTAssertEqual(say([0,nil,0,1]),"Rain 2:00 PM · 1 mm")
        XCTAssertEqual(say([nil,nil,nil,nil]),"Rain data incomplete")
    }

    func testTheChosenHourSurvivesARefreshAtTheNextHour() {
        func list(_ hours:ClosedRange<Int>)->[String] {hours.map {"\($0):00"}}
        let old=list(10...20)
        XCTAssertEqual(RainWindow.follow(6,from:old,to:old),6)
        XCTAssertEqual(RainWindow.follow(6,from:old,to:list(11...21)),5)
        // The first place means now and goes on with the clock.
        XCTAssertEqual(RainWindow.follow(0,from:old,to:list(11...21)),0)
        XCTAssertEqual(RainWindow.follow(1,from:old,to:list(14...24)),0)
        XCTAssertEqual(RainWindow.follow(4,from:old,to:list(9...19)),5)
        XCTAssertEqual(RainWindow.follow(4,from:old,to:[]),0)
        XCTAssertEqual(RainWindow.follow(40,from:old,to:old),0)
        // Both hours of a clock change stay apart.
        let night=["23:00","00:00","01:00","02:00","02:00","03:00"],later=["00:00","01:00","02:00","02:00","03:00","04:00"]
        XCTAssertEqual(RainWindow.follow(3,from:night,to:later),2)
        XCTAssertEqual(RainWindow.follow(4,from:night,to:later),3)
    }

    @MainActor func testAFailedRefreshKeepsHoursThatStillLieAhead() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        let now=Date(timeIntervalSince1970:1_800_000_000)
        XCTAssertTrue(RainWindow.usable(now-900,at:now))
        XCTAssertFalse(RainWindow.usable(now-10*3600,at:now))
        XCTAssertFalse(RainWindow.usable(now+60,at:now))
        XCTAssertFalse(RainWindow.usable(nil,at:now))
        OrbitLanguage.english=false
        XCTAssertEqual(RainWindow.failed("14:05"),"Yenilenemedi · 14:05 verisi")
        OrbitLanguage.english=true
        XCTAssertEqual(RainWindow.failed("2:05 PM"),"Couldn’t refresh · data from 2:05 PM")
    }

    func testForecastUsesTheFollowingHourlyTotalAndPreservesUnknownValues() throws {
        let dates=(1...8).map {String(format:"2026-06-%02d",$0)}
        let times=(0...23).map {String(format:"2026-06-01T%02d:00",$0)}
        var amounts:[Any]=Array(repeating:0,count:24)
        amounts[11]=41
        amounts[13]=NSNull()
        amounts[15]=1
        let daily:[String:Any]=["time":dates,"sunrise":["2026-06-01T06:00"],"sunset":["2026-06-01T18:00"],
                               "temperature_2m_min":[-4,1,4,7,5,4,3,1],"temperature_2m_max":[2,8,9,7,8,9,7,9],
                               "weather_code":Array(repeating:3,count:8)]
        let body:[String:Any]=["daily":daily,
            "current":["time":"2026-06-01T11:15","weather_code":3,"temperature_2m":2,"apparent_temperature":1],
            "hourly":["time":times,"temperature_2m":Array(0...23),"precipitation":amounts,
                      "weather_code":Array(repeating:3,count:24)]]
        let parsed=try ForecastWebProvider.parse(.weather,at:"0,0",JSONSerialization.data(withJSONObject:body))
        guard case .weather(let value)=parsed else {return XCTFail("Weather expected")}
        XCTAssertEqual(value.hourlyRain.prefix(4).map(\.hour),["11:00","12:00","13:00","14:00"])
        XCTAssertEqual(value.hourlyRain.prefix(4).map(\.mm),[0,nil,0,1])
        XCTAssertEqual(value.hourlyRain.count,11)
        XCTAssertEqual(value.minimum,-4)
        XCTAssertEqual(value.days.first?.low,1)
    }

    func testAirHourDoesNotReuseThePreviousPMValue() throws {
        let bytes=Data(#"{"current":{"time":"2026-06-01T13:13","european_aqi":31,"pm2_5":20},"hourly":{"time":["2026-06-01T13:00","2026-06-01T14:00","2026-06-01T15:00"],"european_aqi":[31,32,33],"pm2_5":[15,null,0]}}"#.utf8)
        guard case .air(let value)=try ForecastWebProvider.parse(.air,at:"0,0",bytes) else {return XCTFail("Air expected")}
        XCTAssertEqual(value.hours.map(\.particles),[15,nil,0])
        let url=try ForecastWebProvider.url(.air,coordinates:"0,0")
        let fields=URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.first{$0.name=="hourly"}
        XCTAssertTrue(fields?.value?.contains("pm2_5")==true)
    }

    @MainActor func testCityChangesAndDisconnectWithoutDesktopOrCatalog() async {
        let tile=Tile(PanelID.weather.record())
        XCTAssertNil(tile.desktop)
        tile.forecasts.provider=ForecastSampleProvider()
        tile.forecasts.appear(.weather,place:nil)
        XCTAssertNil(tile.forecasts.request)
        tile.connectForecast(name:"A",latitude:1,longitude:2)
        await tile.forecasts.request?.value
        XCTAssertEqual(tile.forecasts.location,"1.0, 2.0")
        XCTAssertNotNil(tile.forecasts.value)
        tile.connectForecast(name:"B",latitude:3,longitude:4)
        XCTAssertNil(tile.forecasts.value)
        await tile.forecasts.request?.value
        XCTAssertEqual(tile.forecasts.location,"3.0, 4.0")
        XCTAssertEqual(tile.forecastPlace?.name,"B")
        tile.disconnectForecast()
        XCTAssertNil(tile.forecasts.value)
        XCTAssertNil(tile.forecasts.request)
        XCTAssertNil(tile.forecastPlace)
        XCTAssertNil(tile.desktop)
        tile.forecasts.disappear()
    }
}
