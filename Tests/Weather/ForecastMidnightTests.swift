import XCTest
@testable import Desk

final class ForecastMidnightTests:XCTestCase {
    private func sample(zone:String,missingTomorrow:Bool=false) throws -> WeatherReading {
        let today="2026-12-31"
        let dates=[today]+(1...7).map{String(format:"2027-01-%02d",$0+(missingTomorrow ? 1:0))}
        let slots=[today+"T23:00"]+(0...10).map {String(format:"2027-01-01T%02d:00",$0)}
        let current:[String:Any]=["time":today+"T23:15","weather_code":3,"temperature_2m":11,
                                  "apparent_temperature":10,"is_day":0]
        let daily:[String:Any]=["time":dates,"sunrise":[today+"T08:00"],"sunset":[today+"T17:00"],
                                "temperature_2m_min":[9,-5,1,2,3,4,5,6],"temperature_2m_max":[17,7,9,8,9,9,11,12],
                                "weather_code":Array(repeating:3,count:8)]
        // The amount reported at 02:00 is the total for the 01:00 column.
        let totals:[Any]=[0,0,0,2.4,NSNull(),0,0,0,0,0,0,0]
        let hourly:[String:Any]=["time":slots,"temperature_2m":[12,5,2,1,-1,-2,-3,-4,-5,-3,-1,0],
                                 "apparent_temperature":[9,4,-1,0,0,0,0,0,0,0,0,0],
                                 "is_day":Array(repeating:0,count:12),"precipitation":totals,
                                 "weather_code":[3,3,61,3,2,2,3,3,3,3,3,3]]
        let body:[String:Any]=["timezone":zone,"current":current,"daily":daily,"hourly":hourly]
        let data=try JSONSerialization.data(withJSONObject:body)
        guard case .weather(let value)=try ForecastWebProvider.parse(.weather,at:"0,0",data)
        else {throw SourceProblem.missing}
        return value
    }

    func testSelectedHourUsesItsOwnLocalDayAndRainColumn() throws {
        let model=try sample(zone:"Pacific/Kiritimati")
        let stamp=try XCTUnwrap(model.measured)
        XCTAssertEqual(stamp.zone.identifier,"Pacific/Kiritimati")
        XCTAssertEqual(stamp.instant,try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-12-31T09:15:00Z")))
        XCTAssertEqual(model.hours.map(\.name),["Now"]+(0...9).map {String(format:"%02d",$0)})
        XCTAssertEqual(model.range(at:0),9...17)
        XCTAssertEqual(model.range(at:1),-5...7)
        XCTAssertEqual(model.range(at:2),-5...7)
        XCTAssertEqual(model.hours[2].cityTime?.day,"2027-01-01")
        XCTAssertEqual(model.hours[2].degrees,2)
        XCTAssertEqual(model.hours[2].feels,-1)
        XCTAssertEqual(model.hours[2].icon,61)
        XCTAssertTrue(model.hours[2].night)
        XCTAssertEqual(model.rain(at:1),0)
        XCTAssertEqual(model.rain(at:2),2.4)
        XCTAssertNil(model.rain(at:3))
        XCTAssertEqual(model.rain(at:10),0)
        XCTAssertNil(model.rain(at:11))
    }

    func testDateAndTimeUseTheCityInBothLanguages() throws {
        let model=try sample(zone:"America/Los_Angeles")
        let stamp=try XCTUnwrap(model.measured)
        XCTAssertEqual(stamp.instant,try XCTUnwrap(ISO8601DateFormatter().date(from:"2027-01-01T07:15:00Z")))
        let tr=OrbitFormat(choice:.turkish,region:Locale(identifier:"tr_TR"))
        let en=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))
        XCTAssertEqual(model.hourLabel(at:0,format:tr),"Şimdi")
        XCTAssertEqual(model.hourLabel(at:0,format:en),"Now")
        XCTAssertEqual(model.hourLabel(at:0,stale:true,format:tr),"31 Ara · 23:15")
        XCTAssertEqual(model.hourLabel(at:0,stale:true,format:en),"Dec 31 · 11:15 PM")
        XCTAssertEqual(model.hourLabel(at:1,format:tr),"1 Oca · 00:00")
        XCTAssertEqual(model.hourLabel(at:2,format:tr),"1 Oca · 01:00")
        XCTAssertEqual(model.hourLabel(at:2,format:en),"Jan 1 · 1:00 AM")
        XCTAssertTrue(stamp.label(year:true,format:tr).contains("2026"))
        XCTAssertTrue(stamp.label(year:true,format:en).contains("2026"))
    }

    func testMissingDayNeverInheritsTodaysLowAndExamplesStayUndated() throws {
        let model=try sample(zone:"Europe/Istanbul",missingTomorrow:true)
        XCTAssertEqual(model.range(at:0),9...17)
        XCTAssertNil(model.range(at:1))
        XCTAssertNil(model.range(at:2))
        XCTAssertNil(model.range(at:-1))
        XCTAssertNil(model.range(at:5))
        XCTAssertNil(ForecastExamples.weather.measured)
        XCTAssertEqual(ForecastExamples.weather.range(at:2),22...31)
    }
}
