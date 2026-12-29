import XCTest
@testable import Desk

final class ClockDayTests:XCTestCase {
    func testElapsedAndRemainingUseSameLocalDay()throws {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=try XCTUnwrap(TimeZone(identifier:"America/New_York"))
        for (month,day,hours,elapsed) in [(2,3,24,12),(3,8,23,11),(11,1,25,13)] {
            let noon=try XCTUnwrap(calendar.date(from:.init(year:2026,month:month,day:day,hour:12)))
            let reading=ClockDayReading(date:noon,calendar:calendar)
            XCTAssertEqual(reading.fraction,Double(elapsed)/Double(hours),accuracy:0.00001)
            XCTAssertEqual(reading.hours,Double(hours))
            XCTAssertEqual(reading.remaining,720)
            let start=calendar.startOfDay(for:noon)
            let half=ClockDayReading(date:start+Double(hours)*1800,calendar:calendar)
            XCTAssertEqual(half.fraction,0.5)
            XCTAssertEqual(half.remaining,hours*30)
        }
    }
    @MainActor func testMidnightAndBothLanguages()throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone = .gmt
        let begin=try XCTUnwrap(calendar.date(from:.init(year:2026,month:12,day:28)))
        let noon=ClockDayReading(date:begin+43200,calendar:calendar)
        let late=ClockDayReading(date:begin+86399,calendar:calendar)
        let midnight=ClockDayReading(date:begin+86400,calendar:calendar)
        OrbitLanguage.english=false
        XCTAssertEqual(noon.percent,"%50")
        XCTAssertEqual(noon.summary,"Günün %50’si geçti")
        let morning=ClockDayReading(date:begin+21600,calendar:calendar)
        let evening=ClockDayReading(date:begin+64800,calendar:calendar)
        XCTAssertEqual(morning.percent,"%25")
        XCTAssertEqual(morning.timeLeft,"18 saat kaldı")
        XCTAssertEqual(noon.timeLeft,"12 saat kaldı")
        XCTAssertEqual(evening.percent,"%75")
        XCTAssertEqual(evening.timeLeft,"6 saat kaldı")
        XCTAssertEqual(late.percent,"%99")
        XCTAssertEqual(late.timeLeft,"1 dk kaldı")
        XCTAssertEqual(midnight.timeLeft,"24 saat kaldı")
        XCTAssertTrue(noon.dateLabel.contains("Aralık"))
        OrbitLanguage.english=true
        XCTAssertEqual(noon.percent,"50%")
        XCTAssertEqual(noon.summary,"50% of the day has passed")
        XCTAssertEqual(late.percent,"99%")
        XCTAssertEqual(late.timeLeft,"1 min left")
        XCTAssertEqual(midnight.percent,"0%")
        XCTAssertTrue(noon.dateLabel.contains("December"))
    }
    @MainActor func testSelectedZoneAndYearBoundary() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.english=false
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone = .gmt
        let instant=try XCTUnwrap(calendar.date(from:.init(year:2026,month:12,day:31,hour:21)))
        let before=ClockDayReading(date:instant-1,zone:"Europe/Istanbul")
        let after=ClockDayReading(date:instant,zone:"Europe/Istanbul")
        XCTAssertTrue(before.dateLabel.contains("Aralık"))
        XCTAssertEqual(before.percent,"%99")
        XCTAssertEqual(before.time,"23:59")
        XCTAssertEqual(before.remaining,1)
        XCTAssertEqual(after.percent,"%0")
        XCTAssertEqual(after.time,"00:00")
        XCTAssertEqual(after.remaining,1440)
        XCTAssertTrue(after.dateLabel.contains("Ocak"))
        let sample=ClockDayReading(date:instant+14*3600+53*60,zone:"Europe/Istanbul")
        XCTAssertEqual(sample.percent,"%62")
        XCTAssertEqual(sample.timeLeft,"9 sa 7 dk kaldı")
        let sameInstant=ClockDayReading(date:instant,zone:"Europe/London")
        XCTAssertEqual(sameInstant.remaining,180)
        XCTAssertEqual(sameInstant.time,"21:00")
        XCTAssertNil(ClockDayReading(date:instant,zone:"not/a/zone").zoneName)
        XCTAssertNil(ClockDayReading(date:instant).zoneName)
        OrbitLanguage.english=true
        XCTAssertEqual(after.percent,"0%")
        XCTAssertEqual(sample.timeLeft,"9 h 7 min left")
        XCTAssertTrue(after.dateLabel.contains("January"))
    }

    func testDaylightIsSeparateAndUsesProfileCoordinates() throws {
        let date=Date(timeIntervalSince1970:1_798_500_000)
        let reading=ClockDayReading(date:date,zone:"Europe/Istanbul")
        let istanbul=ForecastPlace(name:"İstanbul",latitude:41.01,longitude:28.97)
        let sunrise=try XCTUnwrap(reading.daylight(istanbul).rise)
        let sunset=try XCTUnwrap(reading.daylight(istanbul).set)
        XCTAssertGreaterThan(sunset,sunrise)
        XCTAssertTrue(reading.calendar.isDate(date,inSameDayAs:sunrise))
        XCTAssertTrue(reading.calendar.isDate(date,inSameDayAs:sunset))
        let polar=ForecastPlace(name:"North",latitude:90,longitude:0)
        XCTAssertNil(reading.daylight(polar).rise)
        XCTAssertNil(reading.daylight(polar).set)
    }
    @MainActor func testRegionalDisplayAndLanguageSwitchDoNotChangeProgress() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone = .gmt
        let date=try XCTUnwrap(calendar.date(from:.init(year:2026,month:12,day:29,hour:14,minute:5)))
        let reading=ClockDayReading(date:date,calendar:calendar)
        let explicit24=ClockDayReading(date:date,calendar:calendar,twelveHour:"0")
        let explicit12=ClockDayReading(date:date,calendar:calendar,twelveHour:"1")
        let cases:[(OrbitLanguageChoice,[String],String,Bool,Bool)]=[
            (.system,["tr-TR"],"en_US",false,true),
            (.system,["en-US"],"tr_TR",true,false),
            (.system,["de-DE"],"de_DE",true,false),
            (.system,["de-DE","tr-TR"],"de_DE",false,false),
            (.turkish,["en-US"],"en_US",false,false),
            (.english,["tr-TR"],"tr_TR",true,true)
        ]
        for _ in 0..<10 {
            for (choice,languages,region,english,twelveHour) in cases {
                OrbitLanguage.snapshot=OrbitFormat(choice:choice,languages:languages,region:Locale(identifier:region))
                XCTAssertEqual(reading.percent,english ? "59%":"%59")
                XCTAssertEqual(reading.timeLeft,english ? "9 h 55 min left":"9 sa 55 dk kaldı")
                XCTAssertEqual(reading.time,twelveHour ? (english ? "2:05 PM":"ÖS 2:05"):"14:05")
                XCTAssertEqual(explicit24.time,"14:05")
                XCTAssertEqual(explicit12.time,english ? "2:05 PM":"ÖS 2:05")
                XCTAssertTrue(reading.dateLabel.contains(english ? "December":"Aralık"),reading.dateLabel)
                XCTAssertEqual(reading.remaining,595)
            }
        }
    }
}
