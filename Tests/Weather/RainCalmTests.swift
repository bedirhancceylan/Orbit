import XCTest
@testable import Desk

final class RainCalmTests:XCTestCase {
    func testWhileItRainsTheCalmestComingHourIsNamed() {
        for (amounts,hour) in [([1.2,2.1,3.2,1.8,1.1,0.5,0,0,0.4,1.4,0.2],6),
                               ([1,0,0,0],1),
                               ([0.1,0.3,0.1,0.2],2),
                               ([5,4,3,2,1],4),
                               // As wet as now, but another hour is wetter.
                               ([1.2,1.2,3],1),
                               ([2.5,2.4],1)] as [([Double],Int)] {
            XCTAssertEqual(RainCalm.hour(amounts),hour,"\(amounts)")
        }
    }

    func testOtherwiseTheLineKeepsItsWords() {
        for (amounts,why) in [([],"No hours"),([1],"No coming hour"),
                              ([0,0,0,0],"Every hour is dry"),
                              ([0,0,1,0,2],"Dry now, so the first rain says how long"),
                              ([0,1,0,0],"Rain begins with the next hour"),
                              ([1.2,1.2,1.2],"All hours are alike"),
                              ([0.2,0.5,2,0.5],"No coming hour is as calm as this one"),
                              ([nil,0,1,0],"This hour is missing"),([1,nil,0,0],"A missing hour might be dry"),
                              ([1,0,0,nil],"The last hour is missing"),([nil,nil],"Nothing is known"),
                              ([1,-1,0],"Not an amount"),([1,.nan,0],"Not a number")] as [([Double?],String)] {
            XCTAssertNil(RainCalm.hour(amounts),why)
        }
    }

    func testEveryDayFollowsTheSameRule() {
        var seed:UInt64=7
        func next(_ count:Int)->Int {
            seed=seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int(seed>>33)%count
        }
        let some:[Double?]=[0,0,0,0.1,0.2,0.4,1.2,2.5,9.9,10,62]
        var named=0
        for day in 0..<40_000 {
            var amounts=(0..<(day%4 == 0 ? next(13):11)).map {_ in some[next(day%3 == 0 ? 4:some.count)]}
            if !amounts.isEmpty,day%5 == 0 {amounts[next(amounts.count)]=nil}
            let known=amounts.compactMap {$0}
            guard let hour=RainCalm.hour(amounts) else {
                let coming=known.dropFirst().min() ?? .infinity
                XCTAssertTrue(known.count<amounts.count || (known.first ?? 0)==0 || coming>known[0] || Set(known).count==1,"\(amounts)")
                continue
            }
            named+=1
            XCTAssertEqual(known.count,amounts.count)
            XCTAssertGreaterThan(hour,0,"This hour has begun")
            XCTAssertEqual(known[hour],known.min())
            XCTAssertFalse(known[1..<hour].contains(known[hour]),"The earliest of equal hours")
            XCTAssertGreaterThan(known.max() ?? 0,known[hour])
        }
        XCTAssertGreaterThan(named,10_000)
    }

    private func line(_ hour:String,_ mm:Double,_ format:OrbitFormat)->(text:String,spoken:String)? {
        OrbitLanguage.snapshot=format
        return RainCalm.line(hour,mm)
    }

    func testTheLineInBothLanguagesAndClocks() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        let tr=OrbitFormat(choice:.turkish),en=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))
        let gb=OrbitFormat(choice:.english,region:Locale(identifier:"en_GB"))
        let twelve=OrbitFormat(choice:.system,languages:["tr-TR"],region:Locale(identifier:"en_US"))
        XCTAssertEqual(line("16:00",0,tr)?.text,"16:00 – 17:00 en sakin, 0 mm")
        XCTAssertEqual(line("16:00",0,tr)?.spoken,"En sakin saat 16:00 ile 17:00 arası, 0 mm")
        XCTAssertEqual(line("16:00",0.4,gb)?.text,"16:00 – 17:00 is calmest, 0.4 mm")
        XCTAssertEqual(line("16:00",0,en)?.text,"4:00 – 5:00 PM is calmest, 0 mm")
        XCTAssertEqual(line("16:00",0.4,en)?.spoken,"The calmest hour is 4:00 PM to 5:00 PM, 0.4 mm")
        XCTAssertEqual(line("16:00",0.25,twelve)?.text,"ÖS 4:00 – 5:00 en sakin, 0.25 mm")
        // The day ends within the hour, and both halves of a day have their sign.
        XCTAssertEqual(line("23:00",0,tr)?.text,"23:00 – 00:00 en sakin, 0 mm")
        XCTAssertEqual(line("23:00",0,en)?.text,"11:00 PM – 12:00 AM is calmest, 0 mm")
        XCTAssertEqual(line("11:00",0,en)?.text,"11:00 AM – 12:00 PM is calmest, 0 mm")
        XCTAssertEqual(line("00:00",0,en)?.text,"12:00 – 1:00 AM is calmest, 0 mm")
        XCTAssertEqual(line("09:30",0,tr)?.text,"09:30 – 10:30 en sakin, 0 mm")
        for hour in ["","–","Now","24:00","16","16:60","-1:00","16:00:00"] {XCTAssertNil(line(hour,0,tr),hour)}
    }

    /// Two ways to name the hours of a night with a clock change: with the wall time of each hour, or on with the offset of the first one.
    private func reading(_ zone:String,from start:String,_ amounts:[Any],wall:Bool) throws -> WeatherReading {
        let place=try XCTUnwrap(TimeZone(identifier:zone)),label=DateFormatter()
        label.locale=Locale(identifier:"en_US_POSIX")
        label.dateFormat="yyyy-MM-dd'T'HH:mm"
        label.timeZone=place
        let first=try XCTUnwrap(label.date(from:start))
        if !wall {label.timeZone=TimeZone(secondsFromGMT:place.secondsFromGMT(for:first))}
        let times=(0...11).map {label.string(from:first+Double($0)*3600)}
        label.timeZone = .gmt
        let noon=try XCTUnwrap(label.date(from:String(start.prefix(10))+"T12:00"))
        let dates=(0...7).map {String(label.string(from:noon+Double($0)*86_400).prefix(10))}
        let daily:[String:Any]=["time":dates,"sunrise":[dates[0]+"T06:00"],"sunset":[dates[0]+"T18:00"],
                                "temperature_2m_min":Array(repeating:1,count:8),"temperature_2m_max":Array(repeating:9,count:8),
                                "weather_code":Array(repeating:3,count:8)]
        let body:[String:Any]=["timezone":zone,"daily":daily,
            "current":["time":String(start.dropLast(2))+"15","weather_code":61,"temperature_2m":5,"apparent_temperature":4],
            "hourly":["time":times,"temperature_2m":Array(repeating:5,count:12),"weather_code":Array(repeating:61,count:12),
                      // Each amount is the total of the hour before.
                      "precipitation":[0]+amounts]]
        guard case .weather(let value)=try ForecastWebProvider.parse(.weather,at:"0,0",JSONSerialization.data(withJSONObject:body))
        else {throw SourceProblem.missing}
        return value
    }

    func testTheNamedHourIsAWallTimeOfThePlace() throws {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        OrbitLanguage.english=false
        let amounts:[Any]=[1.2,2,3,1,0.5,0.3,0.4,0,0,1,2]
        for zone in ["Europe/Istanbul","Pacific/Kiritimati","America/Los_Angeles","Asia/Kolkata","Europe/London"] {
            for wall in [true,false] {
                // The first dry hour stands behind midnight.
                let value=try reading(zone,from:"2026-12-31T18:00",amounts,wall:wall)
                let hour=try XCTUnwrap(value.calmHour,zone)
                XCTAssertEqual(hour,7)
                XCTAssertEqual(RainCalm.line(value.hourlyRain[hour].hour,value.hourlyRain[hour].mm)?.text,"01:00 – 02:00 en sakin, 0 mm",zone)
            }
        }
        var gap=amounts
        gap[4]=NSNull()
        XCTAssertNil(try reading("Europe/Istanbul",from:"2026-12-31T18:00",gap,wall:true).calmHour)
    }

    func testANightWithAClockChangeNamesNoHour() throws {
        let amounts:[Any]=[1.2,2,3,1,0.5,0.3,0.4,0,0,1,2]
        for (zone,night,after) in [("Europe/London","2027-03-27T19:00","2027-03-28T03:00"),
                                   ("Europe/London","2027-10-30T19:00","2027-10-31T03:00"),
                                   ("America/New_York","2027-03-13T20:00","2027-03-14T04:00"),
                                   ("Australia/Lord_Howe","2027-04-03T19:00","2027-04-04T04:00")] {
            for wall in [true,false] {
                XCTAssertNil(try reading(zone,from:night,amounts,wall:wall).calmHour,"\(zone) \(night)")
                XCTAssertEqual(try reading(zone,from:after,amounts,wall:wall).calmHour,7,"\(zone) \(after)")
            }
        }
        // Istanbul keeps its clock in the same night.
        XCTAssertEqual(try reading("Europe/Istanbul",from:"2027-03-27T19:00",amounts,wall:true).calmHour,7)
    }

    func testAnOlderListNamesNoHour() {
        let now=Date(timeIntervalSince1970:1_800_000_000)
        XCTAssertTrue(RainCalm.fresh(now-900,at:now))
        XCTAssertFalse(RainCalm.fresh(now-3600,at:now))
        XCTAssertFalse(RainCalm.fresh(now+60,at:now))
        XCTAssertFalse(RainCalm.fresh(nil,at:now))
    }

    func testTheCatalogExampleIsDryAtFirst() {
        XCTAssertNil(ForecastExamples.weather.calmHour)
    }

    func testTheOutlineHoldsTheWholeColumn() {
        for hour in 0..<11 {
            let place=RainScale.place(hour,of:11)
            let low=RainScale.block(0,column:hour,of:11),high=RainScale.block(8,column:hour,of:11)
            XCTAssertLessThan(place.minX,low.minX)
            XCTAssertGreaterThan(place.maxX,low.maxX)
            XCTAssertLessThan(place.minY,high.minY)
            XCTAssertGreaterThan(place.maxY,low.maxY)
            XCTAssertGreaterThanOrEqual(place.minX,RainScale.left)
            if hour>0 {XCTAssertGreaterThan(place.minX,RainScale.place(hour-1,of:11).maxX)}
        }
    }
}
