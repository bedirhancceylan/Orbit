import XCTest
@testable import Desk

final class ForecastTests: XCTestCase {
    func testDeterministicFixtures() {
        let weather = ForecastExamples.weather
        XCTAssertEqual(weather.hours.map(\.degrees), [28,29,30,30,29,30,31,30,29,27,26])
        XCTAssertEqual(weather.hours.count,weather.hourlyRain.count,"Every hour on the curve has its rain")
        XCTAssertEqual(weather.days.map(\.name), ["Tue","Wed","Thu","Fri","Sat","Sun","Mon"])
        XCTAssertEqual(weather.days.map(\.low).min(), 19)
        XCTAssertEqual(weather.days.map(\.high).max(), 32)
        XCTAssertEqual(ForecastExamples.air.history.count,24)
        XCTAssertEqual(ForecastExamples.air.index,34)
        XCTAssertEqual(ForecastExamples.air.description,"Fair")
        XCTAssertEqual(ForecastExamples.radar.captions.count,13)
        XCTAssertEqual(ForecastExamples.radar.captions.last,"Now")
        XCTAssertEqual(RadarTerrain.noise(10,3,scale:5),RadarTerrain.noise(10,3,scale:5))
        let phases = (0..<13).map { frame in
            RadarTerrain.pixel(115-Double(frame)*3,140+Double(frame)*2.5,rain:true).3
        }
        XCTAssertGreaterThan(Set(phases).count,1)
    }

    @MainActor func testWeeklyRangeUsesSharedBounds() {
        let tuesday = ForecastRange.bounds(low:22,high:31,min:19,max:32)
        XCTAssertEqual(tuesday.lowerBound,3.0/13,accuracy:0.00001)
        XCTAssertEqual(tuesday.upperBound,12.0/13,accuracy:0.00001)
        XCTAssertEqual(ForecastRange.bounds(low:19,high:26,min:19,max:32).lowerBound,0)
        XCTAssertEqual(ForecastRange.bounds(low:23,high:32,min:19,max:32).upperBound,1)
        XCTAssertEqual(ForecastRange.bounds(low:15,high:15,min:15,max:15),0...1)
    }

    func testWeatherPayload() throws {
        let dates = (1...8).map { "2026-06-0\($0)" }
        let hours = (0...23).map { String(format:"2026-06-01T%02d:00",$0) }
        let values: [String:Any] = [
            "time":dates, "temperature_2m_max":Array(repeating:26,count:8),
            "temperature_2m_min":Array(repeating:16,count:8),
            "weather_code":Array(repeating:2,count:8),
            "sunrise":["2026-06-01T06:00"],"sunset":["2026-06-01T18:00"]
        ]
        let sample: [String:Any] = [
            "current":["time":"2026-06-01T09:15","weather_code":3,"temperature_2m":20,"apparent_temperature":19],
            "daily":values,
            "hourly":["time":hours,"temperature_2m":Array(0...23), "precipitation":Array(repeating:0,count:24),
                      "weather_code":Array(repeating:3,count:24)]
        ]
        let bytes = try JSONSerialization.data(withJSONObject: sample)
        let reading = try ForecastWebProvider.parse(.weather,at:"41,29",bytes)
        guard case .weather(let value) = reading else { return XCTFail("Hava yanıtı bekleniyor") }
        XCTAssertEqual(value.hours.map(\.degrees),[20]+Array(10...19))
        XCTAssertEqual(value.days.first?.name,"Tue")
        XCTAssertEqual(value.days.count,7)
        XCTAssertEqual(value.rise,"06:00")
        XCTAssertEqual(value.set,"18:00")
        XCTAssertEqual(value.sun ?? -1,3.25/12,accuracy:0.0001)
        XCTAssertEqual(value.condition,"Overcast")
        XCTAssertThrowsError(try ForecastWebProvider.parse(.air,at:"41,29",bytes))
        XCTAssertThrowsError(try ForecastWebProvider.url(.air,coordinates:"-270,0"))
        XCTAssertEqual(try ForecastWebProvider.url(.weather,coordinates:"41, 29").host,"api.open-meteo.com")
    }

    func testMissingFieldsAreNotFixtures() throws {
        let body = Data(#"{"current":{"time":"2026-04-23T13:00","european_aqi":65,"pm10":18},"hourly":{"time":["2026-04-23T13:00"],"european_aqi":[null]}}"#.utf8)
        let response = try ForecastWebProvider.parse(.air,at:"41,29",body)
        guard case .air(let reading) = response else { return XCTFail("Hava kalitesi yanıtı bekleniyor") }
        XCTAssertEqual(reading.descriptors,["–","18","–","–"])
        XCTAssertEqual(reading.ultraviolet,"–")
        XCTAssertEqual(reading.pollen,["–","–","–"])
        XCTAssertEqual(reading.description,"Poor")
        XCTAssertNil(reading.history[0])
        XCTAssertThrowsError(try ForecastWebProvider.parse(.weather,at:"41,29",body))
    }
}
