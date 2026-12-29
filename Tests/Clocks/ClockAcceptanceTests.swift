import XCTest
@testable import Desk

final class ClockAcceptanceTests:XCTestCase {
    @MainActor func testEventCountdownNeedsARealTargetAndStopsAtZero() throws {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=try XCTUnwrap(TimeZone(identifier:"Europe/Berlin"))
        let day=try XCTUnwrap(calendar.date(from:.init(year:2026,month:3,day:29)))
        let tomorrow=try XCTUnwrap(calendar.date(byAdding:.day,value:1,to:day))
        XCTAssertNil(ClockDeadline.target([:],now:day,preview:false))
        XCTAssertNil(ClockDeadline.target(["target":"nan"],now:day,preview:false))
        XCTAssertNotNil(ClockDeadline.target([:],now:day,preview:true))
        let active=ClockDeadline(now:day,target:tomorrow)
        XCTAssertEqual(active.leading,1)
        XCTAssertEqual(active.values,[0,23,0,0])
        XCTAssertFalse(active.finished)
        let split=ClockDeadline(now:day,target:day+90061)
        XCTAssertEqual(split.values,[1,1,1,1])
        let ended=ClockDeadline(now:tomorrow+10,target:tomorrow)
        XCTAssertTrue(ended.finished)
        XCTAssertEqual(ended.values,[0,0,0,0])
    }

    @MainActor func testStylesWorldClockOrderAndRollover() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        var style=ClockTypeChoice.index(nil)
        for _ in 0..<16 {style=ClockTypeChoice.index(String((style+1)%16))}
        XCTAssertEqual(style,0)
        XCTAssertEqual(ClockTypeChoice.index("oops"),11)
        let date=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-12-29T23:55:00Z"))
        let kathmandu=try XCTUnwrap(TimeZone(identifier:"Asia/Kathmandu"))
        XCTAssertEqual(ClockZones.description(kathmandu,at:date,relativeTo:.gmt),"Yarın · +5:45")
        let cities=ClockZones.names("Asia/Kathmandu,invalid,Europe/Istanbul")
        XCTAssertEqual(cities.count,3)
        XCTAssertEqual(ClockZones.updating(cities,with:"UTC",replacing:"invalid"),["Asia/Kathmandu","UTC","Europe/Istanbul"])
        XCTAssertNil(ClockZones.updating(cities,with:"Europe/Istanbul",replacing:nil))
        XCTAssertEqual(ClockZones.names(nil),[])
        let full=Array(TimeZone.knownTimeZoneIdentifiers.prefix(12))
        XCTAssertNil(ClockZones.updating(full,with:"UTC",replacing:nil))
        OrbitLanguage.snapshot=OrbitFormat(choice:.english)
        XCTAssertEqual(ClockZones.description(.gmt,at:date,relativeTo:kathmandu),"Yesterday · −5:45")
    }

    func testDistinctDailyKeysAndLeapMonth() throws {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone = .gmt
        let feb=try XCTUnwrap(cal.date(from:.init(year:2028,month:2,day:1)))
        let month=ClockMonth(date:feb,offset:0,calendar:cal)
        let days=month.days.compactMap{$0}
        XCTAssertEqual(days.count,29)
        let notes=[ClockMath.dayKey(days[1],calendar:cal):"Alpha",ClockMath.dayKey(days[2],calendar:cal):"Beta"]
        XCTAssertEqual(notes.count,2)
        XCTAssertEqual(ClockMath.progress(.month,days[28],calendar:cal),28.0/29.0,accuracy:1e-9)
        let beforeMidnight=days[28]-1
        let key=ClockMath.dayKey(beforeMidnight,calendar:cal)
        let data=[key:3]
        XCTAssertEqual(data[ClockMath.dayKey(days[28],calendar:cal)] ?? 0,0)
        XCTAssertEqual(data[key],3)
        XCTAssertEqual(ClockWater(count:3,goal:nil).label,"3")
        let exceeded=ClockWater(count:3,goal:"2")
        XCTAssertTrue(exceeded.completed)
        XCTAssertEqual(exceeded.level,1)
        XCTAssertEqual(exceeded.label,"3 / 2")
        XCTAssertEqual(ClockWater(count:-1,goal:"0").label,"0")
    }

    func testLapsAndRespiration() {
        let results=ClockLaps("10,22,31")
        XCTAssertEqual(results.splits,[10,12,9])
        XCTAssertTrue(results.csv.hasSuffix("1,10.00,10.00\n2,12.00,22.00\n3,9.00,31.00\n"))
        XCTAssertEqual(ClockBreath(elapsed:19,rhythm:.relaxing).phase,0)
        XCTAssertEqual(ClockBreath(elapsed:10,rhythm:.relaxing).remaining,1)
        XCTAssertEqual(ClockBreath(elapsed:5,rhythm:.even).phase,2)
        XCTAssertEqual(ClockBreath(elapsed:10,rhythm:.even).phase,0)
    }
}
