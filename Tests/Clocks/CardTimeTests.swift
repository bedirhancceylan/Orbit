import XCTest
@testable import Desk

/// One moment for each promise that a clock card makes at a boundary.
final class CardTimeTests:XCTestCase {
    private func calendar(_ zone:String)throws->Calendar {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=try XCTUnwrap(TimeZone(identifier:zone))
        calendar.firstWeekday=2
        return calendar
    }

    @MainActor func testNoPeriodReadsAsCompleteBeforeItEnds() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        let cal=try calendar("Europe/Istanbul")
        let last=try XCTUnwrap(cal.date(from:.init(year:2028,month:12,day:31,hour:23,minute:59,second:59)))
        for unit in [Calendar.Component.year,.month,.weekOfYear,.day] {
            XCTAssertEqual(ClockInk.percent(ClockMath.progress(unit,last,calendar:cal)),"%99,9")
            XCTAssertEqual(ClockInk.percent(ClockMath.progress(unit,last+1,calendar:cal)),"%0,0")
        }
        // The last day of February in a leap year, and the year that follows it.
        let leap=try XCTUnwrap(cal.date(from:.init(year:2028,month:2,day:29)))
        XCTAssertEqual(ClockMath.progress(.month,leap,calendar:cal),28.0/29,accuracy:1e-9)
        XCTAssertEqual(ClockMath.progress(.year,leap,calendar:cal),59.0/366,accuracy:1e-9)
        let plain=try XCTUnwrap(cal.date(from:.init(year:2027,month:2,day:28)))
        XCTAssertEqual(ClockMath.progress(.month,plain,calendar:cal),27.0/28,accuracy:1e-9)
        XCTAssertEqual(ClockMath.progress(.year,plain,calendar:cal),58.0/365,accuracy:1e-9)
    }

    @MainActor func testCitiesThatChangeTheirClocksInDifferentWeeks() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        let istanbul=try calendar("Europe/Istanbul")
        let york=try XCTUnwrap(TimeZone(identifier:"America/New_York")),london=try XCTUnwrap(TimeZone(identifier:"Europe/London"))
        let kathmandu=try XCTUnwrap(TimeZone(identifier:"Asia/Kathmandu"))
        func text(_ zone:TimeZone,_ month:Int,_ day:Int,_ hour:Int)throws->String {
            let date=try XCTUnwrap(istanbul.date(from:.init(year:2027,month:month,day:day,hour:hour)))
            return ClockZones.description(zone,at:date,relativeTo:istanbul.timeZone)
        }
        // New York changes on 14 March, London on 28 March, Istanbul not at all.
        XCTAssertEqual(try text(york,3,13,12),"−8:00")
        XCTAssertEqual(try text(york,3,15,12),"−7:00")
        XCTAssertEqual(try text(london,3,15,12),"−3:00")
        XCTAssertEqual(try text(london,3,29,12),"−2:00")
        XCTAssertEqual(try text(york,3,15,3),"Dün · −7:00")
        XCTAssertEqual(try text(kathmandu,3,15,22),"Yarın · +2:45")
    }

    func testAPausedPomodoroReturnsToTheSameSecondOfItsPhase() {
        // Three long rounds, unequal breaks, paused two seconds before the change.
        var options=["anchor":"1000"]
        ClockRun(options).toggle(Date(timeIntervalSince1970:1000+2998),options:&options)
        XCTAssertNil(options["anchor"])
        func cycle(_ now:Double)->ClockCycle {
            ClockCycle(elapsed:ClockRun(options).elapsed(Date(timeIntervalSince1970:now)),focusSeconds:3000,restSeconds:420,longSeconds:1330,rounds:3)
        }
        for now in [4000.0,9000,90_000] {
            XCTAssertTrue(cycle(now).focus)
            XCTAssertEqual(cycle(now).round,0)
            XCTAssertEqual(cycle(now).remaining,2)
        }
        ClockRun(options).toggle(Date(timeIntervalSince1970:90_000),options:&options)
        XCTAssertEqual(cycle(90_001).remaining,1)
        XCTAssertFalse(cycle(90_002).focus)
        XCTAssertEqual(cycle(90_002).remaining,420)
    }

    @MainActor func testTheWordClockNeverNamesTheHourThatHasPassed() throws {
        let cal=try calendar("GMT")
        for minute in 0..<1440 {
            let date=try XCTUnwrap(cal.date(from:.init(year:2026,month:5,day:2,hour:minute/60,minute:minute%60)))
            let english=WordReading(at:date,english:true,calendar:cal),turkish=WordReading(at:date,english:false,calendar:cal)
            let names=["TWELVE","ONE","TWO","THREE","FOUR","FIVE","SIX","SEVEN","EIGHT","NINE","TEN","ELEVEN"]
            let hour=(minute/60+(minute%60>=35 ? 1:0))%12
            XCTAssertTrue(english.phrase.contains(names[hour]),"\(minute): \(english.phrase)")
            XCTAssertEqual(english.phrase.contains(" TO "),minute%60>=35)
            XCTAssertEqual(turkish.phrase.hasSuffix("VAR"),minute%60>=35)
            // What the five minutes leave out stands in the dots below.
            XCTAssertEqual(english.remainder,minute%5)
        }
    }
}
