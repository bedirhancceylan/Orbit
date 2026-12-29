import XCTest
@testable import Desk

final class WorkTests: XCTestCase {
    func testExpressionParser() throws {
        XCTAssertEqual(try WorkMath.evaluate("3,5 + 4 × (2 − 1)",format:OrbitFormat(choice:.turkish)),7.5)
        XCTAssertEqual(try WorkMath.evaluate("200 + 10%"),220)
        XCTAssertEqual(try WorkMath.evaluate("100 + 2 × 50%"),101)
        XCTAssertEqual(try WorkMath.evaluate("1\n2.5\n-1",format:OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))),2.5)
        XCTAssertEqual(try WorkMath.evaluate("2e2 / 10"),20)
        XCTAssertThrowsError(try WorkMath.evaluate("1/0"))
        XCTAssertThrowsError(try WorkMath.evaluate("1..0"))
        XCTAssertThrowsError(try WorkMath.evaluate("2+("))
        XCTAssertThrowsError(try WorkMath.evaluate(String(repeating:"(",count:50)))
    }

    func testConversionAndDiff() throws {
        let temperature = WorkUnit.sets[2].1
        XCTAssertEqual(temperature[0].convert(100,to:temperature[1]),212,accuracy:0.00001)
        XCTAssertEqual(temperature[1].convert(32,to:temperature[2]),273.15,accuracy:0.00001)
        let old = "a\nb\na\nc\n"
        let new = "c\nb\nx\n"
        let diff = try XCTUnwrap(WorkDiff.compare(old,new,words:false))
        XCTAssertEqual(diff.filter { $0.change >= 0 }.map(\.token).joined(separator:"\n"),new)
        XCTAssertEqual(diff.filter { $0.change <= 0 }.map(\.token).joined(separator:"\n"),old)
        XCTAssertEqual(WorkDiff.compare("a \t b","a b",words:true)?.filter { $0.change != 0 }.count,0)
        XCTAssertNil(WorkDiff.compare(String(repeating:"x ",count:3000),"",words:true))
    }

    func testGitSummaryAndPrompt() {
        let data = WorkStatus("""
        # branch.oid abc123456789
        # branch.head main
        # branch.upstream origin/main
        # branch.ab +3 -5
        1 M. fileA
        2 .M fileB
        1 MM fileC
        ? note
        u UU fileD
        """)
        XCTAssertEqual(data.branch,"main")
        XCTAssertEqual(data.upstream,"origin/main")
        XCTAssertEqual(data.ahead,3)
        XCTAssertEqual(data.behind,5)
        XCTAssertEqual(data.staged,2)
        XCTAssertEqual(data.unstaged,2)
        XCTAssertEqual(data.untracked,1)
        XCTAssertEqual(data.conflicts,1)
        XCTAssertEqual(data.oid,"abc12345")
        XCTAssertNil(WorkLocalCommand(rawValue:"uptime; date"))
        XCTAssertEqual(WorkLocalCommand(rawValue:"date"),.date)
    }

    func testRevenueImport() throws {
        let csv = """
        date,currency,amount,label
        2026-03-21,try,100.25,"a,b"
        2026-03-21,TRY,-15.50,"two
        lines"
        2026-03-20,usd,5,sample
        ,TRY,1,test
        ,TRY,invalid,test
        """
        let summary = try LocalRevenue.read(csv)
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-03-21T12:30:00Z"))
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT:0))
        let value = try LocalRevenue.read(csv,calendar:calendar).group("TRY",period:.day,now:now,calendar:calendar)
        XCTAssertEqual(value.net,84.75)
        XCTAssertEqual(summary.skipped,1)
        XCTAssertEqual(summary.group("USD").net,5)
        XCTAssertEqual(summary.group("TRY").net,85.75)
        XCTAssertEqual(try LocalRevenue.read("Tutar;Para Birimi\n10,35;TRY").group("TRY").net,10.35)
        XCTAssertThrowsError(try LocalRevenue.read("date,balance\n2026-01-01,1"))
        XCTAssertThrowsError(try LocalRevenue.read("amount\n" + String(repeating:",",count:256)))
    }

    func testQRIsEncodedAsPNG() throws {
        let data = try WorkImageEngine.generate("yerel test")
        XCTAssertEqual(Array(data.prefix(8)),[137,80,78,71,13,10,26,10])
        XCTAssertThrowsError(try WorkImageEngine.generate(""))
    }
}
