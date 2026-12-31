import XCTest
@testable import Desk

final class WorkRevenueTests:XCTestCase {
    func testMixedCurrenciesPhysicalLineAndRefresh()throws {
        let source="date,currency,amount,notes\n2026-12-01,TRY,100,\"line\nnext\"\n2026-12-02,TRY,-25,b\n2026-12-03,EUR,3,c\n2026-12-05,TRY,bad,x"
        for _ in 0..<2 {
            let data=try LocalRevenue.read(source)
            XCTAssertEqual(data.group("TRY").net,75)
            XCTAssertEqual(data.group("EUR").net,3)
            XCTAssertEqual(data.skipped,1)
            XCTAssertEqual(data.firstIssue,6)
            XCTAssertEqual(data.currencies,["EUR","TRY"])
        }
    }
    func testNextMidnightAndInvalidDate()throws {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone = .gmt
        let data=try LocalRevenue.read("amount,date\n5,2026-12-29\n7,2026-12-30\n8,bad\n3,",calendar:cal)
        let now=try XCTUnwrap(cal.date(from:.init(year:2026,month:12,day:29,hour:11)))
        XCTAssertEqual(data.group("—",period:.day,now:now,calendar:cal).net,5)
        XCTAssertEqual(data.group("—").undated,1)
        XCTAssertEqual(data.firstIssue,4)
        XCTAssertThrowsError(try LocalRevenue.read("amount\n\"invalid"))
        XCTAssertThrowsError(try LocalRevenue.read("amount\nbad"))
    }

    func testS51S52OnlyTheChosenDateColumnSuppliesTheTimeZone() throws {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        let reference=try XCTUnwrap(cal.date(from:.init(year:2026,month:12,day:31,hour:22,minute:15)))
        let january=try XCTUnwrap(cal.date(from:.init(year:2027,month:1,day:1)))
        for (keys,values) in [
            ("date,created (utc)","2026-12-31 22:15:00,2026-12-31 19:15:00"),
            ("created (utc),date","2026-12-31 19:15:00,2026-12-31 22:15:00"),
            ("created (utc)","2026-12-31T22:15:00+03:00"),
            ("date","2026-12-31T19:15:00Z"),
            ("date,created (utc)","2026-12-31T20:15:00.000+01:00,2026-12-31 19:15:00")
        ] {
            let data=try LocalRevenue.read("\(keys),currency,amount\n\(values),TRY,90",calendar:cal)
            XCTAssertEqual(data.entries.first?.date,reference,keys)
            for period in [Calendar.Component.day,.month] {
                XCTAssertEqual(data.group("TRY",period:period,now:reference,calendar:cal).net,90,keys)
                XCTAssertEqual(data.group("TRY",period:period,now:january,calendar:cal).net,0,keys)
            }
        }
    }

    func testS48ToS50TotalsUseTheImportDateAndCurrency() throws {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        let loaded=try XCTUnwrap(cal.date(from:.init(year:2026,month:12,day:31,hour:23,minute:59)))
        let refreshed=loaded+70
        let data=try LocalRevenue.read("""
            date,currency,amount
            2026-12-30,TRY,100
            2026-12-31,TRY,-25
            2027-01-01,TRY,7
            ,TRY,3
            2027-01-01,EUR,8
            """,calendar:cal)
        func totals(_ code:String,_ date:Date)->[Decimal] {
            let periods:[Calendar.Component?]=[.day,.month,nil]
            return periods.map{data.group(code,period:$0,now:date,calendar:cal).net}
        }
        XCTAssertEqual(totals("TRY",loaded),[-25,75,85])
        XCTAssertEqual(totals("EUR",loaded),[0,0,8])
        XCTAssertEqual(data.group("TRY").undated,1)
        XCTAssertEqual(totals("TRY",refreshed),[7,7,85])
        XCTAssertEqual(totals("EUR",refreshed),[8,8,8])
        XCTAssertEqual(totals("TRY",loaded),[-25,75,85])
    }
}
