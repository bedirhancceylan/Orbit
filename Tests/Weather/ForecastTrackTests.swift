import XCTest
@testable import Desk

/// The chart of the hourly card: eleven hours, seven days, and what an hour says.
final class ForecastTrackTests:XCTestCase {
    func testElevenHoursFitWithTheirDegreesAboveAndTheSkyBelow() {
        for degrees in [[28,29,30,30,29,30,31,30,29,27,26],Array(repeating:0,count:11),Array(stride(from:-40,through:40,by:8)),[5]] {
            for wet in [true,false] {
                for point in ForecastTrack.plot(degrees,wet:wet).points {
                    guard let point else {return XCTFail("Every hour has a value")}
                    XCTAssertTrue((10...270).contains(point.x))
                    XCTAssertTrue((28...(wet ? 50:62)).contains(point.y),"The degrees stand 15 above it, the sky begins 7 below the lowest place")
                }
            }
        }
        let plot=ForecastTrack.plot(Array(0...10),wet:true)
        XCTAssertEqual(plot.nearest(-20),0)
        XCTAssertEqual(plot.nearest(plot.x(7)+4),7)
        XCTAssertEqual(plot.nearest(400),10)
        XCTAssertGreaterThan(plot.x(1)-plot.x(0),20,"Two rain columns never touch")
    }

    func testARainColumnKeepsItsScaleAndUnknownIsNotDry() {
        XCTAssertNil(ForecastTrack.column(nil))
        XCTAssertEqual(ForecastTrack.column(0),0)
        let heights=[0.1,2.4,2.5,9.9,10,60,900].compactMap(ForecastTrack.column)
        XCTAssertEqual(heights.count,7)
        XCTAssertEqual(heights,heights.sorted())
        XCTAssertGreaterThan(heights[0],2,"Small rain stays visible")
        XCTAssertEqual(heights[6],ForecastTrack.rain,accuracy:0.001)
    }

    func testTheDaysOfAWeekShareOneScale() {
        func day(_ low:Int,_ high:Int)->ForecastDay {ForecastDay(name:"Mon",icon:3,low:low,high:high)}
        let days=[day(-21,-2),day(-9,-8),day(3,3),day(9,16),day(21,29)]
        let bars=days.map {ForecastWeek.bar($0,-21,29)}
        for bar in bars {
            XCTAssertGreaterThanOrEqual(bar.top,0)
            XCTAssertGreaterThanOrEqual(bar.height,7)
            XCTAssertLessThanOrEqual(bar.top+bar.height,38.001)
        }
        let order=days.indices.sorted {days[$0].high<days[$1].high}
        XCTAssertEqual(order.map {bars[$0].top},bars.map(\.top).sorted(by:>),"A warmer day stands higher")
        XCTAssertEqual(bars[0].top+bars[0].height,38,accuracy:0.001)
    }

    @MainActor func testAPickedHourSaysItsRainInWords() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        XCTAssertEqual(RainWindow.hour(nil),"Yağış bilgisi yok")
        XCTAssertEqual(RainWindow.hour(0),"Bu saatte yağmur yok")
        XCTAssertEqual(RainWindow.hour(2.1),"Hafif yağış · 2,1 mm")
        OrbitLanguage.snapshot=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))
        XCTAssertEqual(RainWindow.hour(nil),"No rain data")
        XCTAssertEqual(RainWindow.hour(0),"No rain this hour")
        XCTAssertEqual(RainWindow.hour(12.5),"Heavy rain · 12.5 mm")
    }

    /// In the night of the change Berlin has no 02:00. The source still lists it.
    func testAnHourThatTheClocksSkipDoesNotEmptyTheCard() throws {
        let dates=["2026-03-28"]+(29...31).map {"2026-03-\($0)"}+(1...4).map {String(format:"2026-04-%02d",$0)}
        let times=(18...23).map {"2026-03-28T\($0):00"}+(0...9).map {String(format:"2026-03-29T%02d:00",$0)}
        let daily:[String:Any]=["time":dates,"sunrise":["2026-03-28T06:00"],"sunset":["2026-03-28T18:30"],
                                "temperature_2m_min":Array(repeating:1,count:8),"temperature_2m_max":Array(repeating:9,count:8),
                                "weather_code":Array(repeating:3,count:8)]
        let body:[String:Any]=["timezone":"Europe/Berlin","daily":daily,
            "current":["time":"2026-03-28T18:15","weather_code":3,"temperature_2m":7,"apparent_temperature":5],
            "hourly":["time":times,"temperature_2m":Array(0..<16),"precipitation":Array(repeating:0,count:16),
                      "weather_code":Array(repeating:3,count:16)]]
        let data=try JSONSerialization.data(withJSONObject:body)
        guard case .weather(let model)=try ForecastWebProvider.parse(.weather,at:"0,0",data) else {return XCTFail("Weather expected")}
        XCTAssertEqual(model.hours.count,11)
        XCTAssertEqual(model.hours[8].name,"02")
        XCTAssertNil(model.hours[8].cityTime)
        XCTAssertEqual(model.hours[9].cityTime?.day,"2026-03-29")
    }
}
