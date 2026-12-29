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
}
