import XCTest
@testable import Desk

final class ClockSolarTests:XCTestCase {
    @MainActor func testISOWeekDoesNotFollowLocaleOrCalendarYear() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        let start=try XCTUnwrap(calendar.date(from:.init(year:2026,month:12,day:27,hour:12)))
        for region in ["tr_TR","en_US","en_GB"] {
            OrbitLanguage.snapshot=OrbitFormat(choice:region=="tr_TR" ? .turkish:.english,region:Locale(identifier:region))
            for i in 0...8 {
                let date=try XCTUnwrap(calendar.date(byAdding:.day,value:i,to:start))
                let reading=ClockISOWeek(date,zone:calendar.timeZone)
                XCTAssertEqual(reading.week,i==0 ? 52:i<8 ? 53:1)
                XCTAssertEqual(reading.year,i<8 ? 2026:2027)
                if i==6 {
                    XCTAssertEqual(reading.detail,region=="tr_TR" ? "2026 · ISO 53. hafta":"ISO week 53 of 2026")
                }
            }
        }
    }

    @MainActor func testAMainMoonPhaseLastsOneDayAndTheNameFitsTheLight() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.english=true
        XCTAssertEqual([0,0.016,0.03,0.25,0.3,0.5,0.6,0.75,0.8,0.99,1].map(ClockMath.moonName),
                       ["New moon","New moon","Waxing crescent","First quarter","Waxing gibbous","Full moon","Waning gibbous",
                        "Last quarter","Waning crescent","New moon","New moon"])
        // Two years, hour by hour. The share of light stands next to the name.
        let start=Date(timeIntervalSince1970:1_798_700_000)
        for hour in 0..<(24*730) {
            let phase=ClockMoon(start+Double(hour)*3600).phase
            let light=0.5*(1-cos(2 * .pi*phase)),name=ClockMath.moonName(phase)
            switch name {
            case "New moon":XCTAssertLessThan(light,0.01)
            case "Full moon":XCTAssertGreaterThan(light,0.99)
            case "First quarter","Last quarter":XCTAssertEqual(light,0.5,accuracy:0.06)
            case "Waxing crescent","Waning crescent":XCTAssertLessThan(light,0.5,name)
            default:XCTAssertGreaterThan(light,0.5,name)
            }
            if name.hasPrefix("Wax") || name=="First quarter" {XCTAssertLessThan(phase,0.5)}
            if name.hasPrefix("Wan") || name=="Last quarter" {XCTAssertGreaterThan(phase,0.5)}
        }
    }

    @MainActor func testSolarEventsAndDurationShareRoundedEndpoints() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        let city=ForecastPlace(name:"İstanbul",latitude:41.01,longitude:28.98)
        let expected=[
            (2026,12,28,"08:28","17:42",554),
            (2026,12,29,"08:28","17:43",555),
            (2026,12,31,"08:29","17:44",555),
            (2027,1,1,"08:29","17:45",556)
        ]
        for (year,month,day,rise,set,minutes) in expected {
            let now=try XCTUnwrap(cal.date(from:.init(year:year,month:month,day:day,hour:12)))
            let sun=ClockSun(now+city.longitude*240)
            let raw=try XCTUnwrap(sun.interval(city.latitude,city.longitude))
            let shown=ClockSolarDisplay(raw)
            XCTAssertEqual(shown.minutes,minutes)
            XCTAssertEqual(ClockSolarDisplay.label(raw.start,relativeTo:now,zone:cal.timeZone),rise)
            XCTAssertEqual(ClockSolarDisplay.label(raw.end,relativeTo:now,zone:cal.timeZone),set)
            let reading=ClockDayReading(date:now,calendar:cal)
            let events=reading.daylight(city)
            XCTAssertEqual(try XCTUnwrap(events.rise),raw.start)
            XCTAssertEqual(try XCTUnwrap(events.set),raw.end)
            XCTAssertEqual(reading.fraction,0.5)
        }
    }

    @MainActor func testSolarRoundingBoundaryAndOffsetChanges() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        let epoch=Date(timeIntervalSinceReferenceDate:0)
        XCTAssertEqual(ClockSolarDisplay.rounded(epoch+29.999),epoch)
        XCTAssertEqual(ClockSolarDisplay.rounded(epoch+30),epoch+60)
        XCTAssertEqual(ClockSolarDisplay.rounded(epoch-30),epoch)
        XCTAssertEqual(ClockSolarDisplay.label(epoch+86_375,relativeTo:epoch,zone:.gmt),"00:00 +1")
        let berlin=try XCTUnwrap(TimeZone(identifier:"Europe/Berlin"))
        let begin=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-03-29T00:30:00Z"))
        let end=begin+3600
        let interval=ClockSolarDisplay(DateInterval(start:begin,end:end))
        XCTAssertEqual(interval.minutes,60)
        XCTAssertEqual(ClockSolarDisplay.offsets(begin,end,zone:berlin),"UTC+01:00 → UTC+02:00")
        XCTAssertEqual(interval.change(from:interval),"Aynı")
        let shorter=ClockSolarDisplay(DateInterval(start:begin,end:end-59))
        XCTAssertEqual(interval.change(from:shorter),"+1 dk")
        OrbitLanguage.snapshot=OrbitFormat(choice:.english)
        XCTAssertEqual(interval.change(from:interval),"Unchanged")
        XCTAssertEqual(shorter.change(from:interval),"−1 min")
    }

    /// The sentence counts between the two times that stand on the card.
    @MainActor func testTheSentenceNamesWhatComesNext() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        func moment(_ text:String) throws->Date {try XCTUnwrap(ISO8601DateFormatter().date(from:text+"Z"))}
        let rise=try moment("2026-12-29T05:28:10"),set=try moment("2026-12-29T14:42:50")
        let today=DateInterval(start:rise,end:set)
        let before=DateInterval(start:rise-86_350,end:set-86_450),after=DateInterval(start:rise+86_420,end:set+86_450)
        func next(_ now:Date)->ClockNextSun? {ClockNextSun(now,yesterday:before,today:today,tomorrow:after)}
        XCTAssertEqual(next(try moment("2026-12-29T14:05:40"))?.words(from:try moment("2026-12-29T14:05:40")),"Gün batımına 38 dk")
        XCTAssertEqual(next(set-5)?.words(from:set-5),"Gün batımına 1 dk")
        XCTAssertEqual(next(rise-3600)?.rises,true)
        XCTAssertEqual(next(rise)?.rises,false)
        XCTAssertEqual(next(set)?.date,after.start,"After the sunset the next morning counts")
        XCTAssertNil(ClockNextSun(set,yesterday:before,today:today,tomorrow:nil))
        // In the north the Sun of yesterday sets after midnight.
        let late=DateInterval(start:rise-86_400,end:rise-3600)
        XCTAssertEqual(ClockNextSun(rise-7200,yesterday:late,today:today,tomorrow:after)?.date,late.end)
        OrbitLanguage.snapshot=OrbitFormat(choice:.english)
        XCTAssertEqual(next(rise-3670)?.words(from:rise-3670),"Sunrise in 1 h 1 min")
    }

    /// Shortly after midnight the Sun of yesterday is still up in Fairbanks, and in Vorkuta that of tomorrow rises before midnight.
    func testTheDaylightAroundMidnightIsTheOneThatHoldsTheMoment() throws {
        func days(_ noon:String,_ lat:Double,_ lon:Double) throws->[DateInterval] {
            let noon=try XCTUnwrap(ISO8601DateFormatter().date(from:noon)).addingTimeInterval(lon*240)
            return try [-86_400.0,0,86_400].map {try XCTUnwrap(ClockSun(noon.addingTimeInterval($0)).interval(lat,lon))}
        }
        func next(_ now:Date,_ days:[DateInterval])->ClockNextSun? {ClockNextSun(now,yesterday:days[0],today:days[1],tomorrow:days[2])}
        // 00:10 on 20 June. The Sun sets at about 00:45 and rises again before 03:00.
        let north=try days("2026-06-20T12:00:00-08:00",64.84,-147.72),late=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-06-20T00:10:00-08:00"))
        XCTAssertEqual(next(late,north)?.light,north[0])
        XCTAssertEqual(next(late,north)?.date,north[0].end)
        XCTAssertNil(next(north[0].end,north)?.light)
        XCTAssertEqual(next(north[1].start,north)?.light,north[1])
        let east=try days("2026-05-28T12:00:00+03:00",67.5,64.04),early=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-05-28T23:50:00+03:00"))
        XCTAssertEqual(next(early,east)?.light,east[2])
        XCTAssertEqual(next(early,east)?.rises,false,"The Sun is up, so its next event is the sunset")
    }

    func testDaylightAndGoldenHoursFollowTheSolarDayOnTheArc() throws {
        func check(_ city:ClockPlace,at time:String,solarDayOffset:Int) throws->ClockSolarReading {
            let now=try XCTUnwrap(ISO8601DateFormatter().date(from:time))
            let noon=try XCTUnwrap(city.calendar.date(bySettingHour:12,minute:0,second:0,of:now))
            let sky=ClockSun(noon+city.lon*240)
            let reading=try XCTUnwrap(ClockSolarReading(now,sky:sky,city:city))
            let expected=ClockSun(sky.date+Double(solarDayOffset)*86_400)
            let span=try XCTUnwrap(expected.interval(city.lat,city.lon))
            XCTAssertEqual(reading.span,span,city.name)
            XCTAssertEqual(reading.shown.minutes,ClockSolarDisplay(span).minutes,city.name)
            XCTAssertEqual(reading.previous,ClockSun(expected.date-86_400).interval(city.lat,city.lon),city.name)
            XCTAssertEqual(reading.day,expected.interval(city.lat,city.lon,altitude:6),city.name)
            XCTAssertEqual(reading.twilight,expected.interval(city.lat,city.lon,altitude:-4),city.name)
            return reading
        }

        let fairbanks=ClockPlace("Fairbanks","America/Anchorage",64.84,-147.72)
        let late=try check(fairbanks,at:"2026-06-20T00:10:00-08:00",solarDayOffset:-1)
        XCTAssertNil(late.twilight)
        let vorkuta=ClockPlace("Vorkuta","Europe/Moscow",67.5,64.04)
        let early=try check(vorkuta,at:"2026-05-28T23:50:00+03:00",solarDayOffset:1)
        XCTAssertNotEqual(early.shown.minutes,ClockSolarDisplay(try XCTUnwrap(early.previous)).minutes)
        XCTAssertNil(early.twilight)

        // In Nome the Sun sets after midnight and still crosses both golden-hour thresholds.
        let nome=ClockPlace("Nome","America/Nome",64.50,-165.41)
        let evening=try check(nome,at:"2026-05-20T00:05:00-08:00",solarDayOffset:-1)
        XCTAssertNotNil(evening.day)
        XCTAssertNotNil(evening.twilight)
        let night=try check(nome,at:"2026-05-20T01:00:00-08:00",solarDayOffset:0)
        XCTAssertEqual(night.next?.rises,true)
        XCTAssertNil(night.next?.light)
    }

    @MainActor func testADayWithoutMoonriseIsSaidInWords() {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        XCTAssertEqual(ClockTile.crossing("11:57"),"11:57")
        XCTAssertEqual(ClockTile.crossing(nil),"Bugün yok")
        OrbitLanguage.snapshot=OrbitFormat(choice:.english)
        XCTAssertEqual(ClockTile.crossing(nil),"None today")
    }
}
