import XCTest
@testable import Desk

final class ClockLanguageTests:XCTestCase {
    func testWordClockUsesBothLanguagesAndKeepsRemainder() throws {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone = .gmt
        func reading(_ h:Int,_ m:Int,_ en:Bool=false)throws->WordReading {
            let day=try XCTUnwrap(calendar.date(from:.init(year:2026,month:11,day:21,hour:h,minute:m)))
            return WordReading(at:day,english:en,calendar:calendar)
        }
        XCTAssertEqual(try reading(0,0).phrase,"SAAT ON İKİ")
        XCTAssertEqual(try reading(4,15).phrase,"DÖRDÜ ÇEYREK GEÇİYOR")
        XCTAssertEqual(try reading(23,57).phrase,"ON İKİYE BEŞ VAR")
        XCTAssertEqual(try reading(10,35).phrase,"ON BİRE YİRMİ BEŞ VAR")
        XCTAssertEqual(try reading(12,26).phrase,"ON İKİYİ YİRMİ BEŞ GEÇİYOR")
        XCTAssertEqual(try reading(17,33).phrase,"SAAT BEŞ BUÇUK")
        XCTAssertEqual(try reading(10,35,true).phrase,"IT IS TWENTY FIVE MINUTES TO ELEVEN")
        XCTAssertEqual(try reading(23,0,true).phrase,"IT IS ELEVEN O’CLOCK")
        XCTAssertEqual(try reading(0,55,true).phrase,"IT IS FIVE MINUTES TO ONE")
        for en in [false,true] {
            for m in 0..<60 {
                let result=try reading(7,m,en)
                XCTAssertEqual(result.remainder,m%5)
                XCTAssertFalse(result.phrase.isEmpty)
                XCTAssertEqual(result.rows.count,result.lit.count)
            }
        }
    }

    func testCalendarFullSixRowsAndLeapDay() throws {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone = .gmt
        calendar.firstWeekday=2
        let start=try XCTUnwrap(calendar.date(from:.init(year:2026,month:3,day:31)))
        let month=ClockMonth(date:start,offset:0,calendar:calendar)
        XCTAssertEqual(month.days.count,42)
        XCTAssertEqual(month.days.compactMap{$0}.count,31)
        XCTAssertEqual(calendar.component(.day,from:try XCTUnwrap(month.days[36])),31)
        XCTAssertEqual(ClockMonth(date:start,offset:-25,calendar:calendar).days.compactMap{$0}.count,29)
        calendar.firstWeekday=1
        let sundayFirst=ClockMonth(date:start,offset:0,calendar:calendar)
        XCTAssertEqual(calendar.component(.day,from:try XCTUnwrap(sundayFirst.days[0])),1)
        XCTAssertEqual(calendar.component(.day,from:try XCTUnwrap(sundayFirst.days[30])),31)
    }

    @MainActor func testWorldClockNamesAndFractionalZoneDifferences() throws {
        let names=ClockZones.names("Europe/Istanbul,Asia/Kathmandu,Europe/Istanbul,unknown")
        XCTAssertEqual(names,["Europe/Istanbul","Asia/Kathmandu","unknown"])
        let zone=try XCTUnwrap(TimeZone(identifier:"Asia/Kathmandu"))
        let instant=Date(timeIntervalSince1970:1798500000)
        XCTAssertEqual(ClockZones.delta(zone,at:instant,relativeTo:.gmt),"+5:45")
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.english=false
        XCTAssertEqual(ClockZones.delta(zone,at:instant,relativeTo:zone),"Aynı saat")
        XCTAssertEqual(ClockBreath.Rhythm.even.label,"Dengeli nefes")
        XCTAssertEqual(ClockInk.percent(0.701),"%70,1")
        XCTAssertEqual(ClockInk.percent(0.5),"%50,0","The rows of a card share one form")
        XCTAssertEqual(ClockInk.percent(0.99999),"%99,9")
        OrbitLanguage.snapshot=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))
        XCTAssertEqual(ClockBreath.Rhythm.even.label,"Even breathing")
        XCTAssertEqual(ClockBreath.Rhythm.even.rawValue,"Dengeli")
        XCTAssertEqual(ClockZones.delta(zone,at:instant,relativeTo:zone),"Same time")
        XCTAssertEqual(ClockInk.percent(0.701),"70.1%")
    }

    @MainActor func testLapRestorationAndStableExport() {
        let laps=ClockLaps("invalid,-1,inf,0.25,0.20,1e24,1.75,nan,2.50")
        XCTAssertEqual(laps.totals,[0.25,1.75,2.5])
        XCTAssertEqual(laps.splits,[0.25,1.5,0.75])
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.english=false
        XCTAssertTrue(laps.csv.hasPrefix("Tur,Süre (sn),Toplam (sn)\n"))
        XCTAssertTrue(laps.csv.hasSuffix("3,0.75,2.50\n"))
        OrbitLanguage.snapshot=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))
        XCTAssertTrue(laps.csv.hasPrefix("Lap,Split (s),Total (s)\n"))
        XCTAssertTrue(laps.csv.hasSuffix("3,0.75,2.50\n"))
    }
}
