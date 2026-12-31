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

    /// 1,234 is a thousand times more or less, depending on who wrote it.
    func testAnUnclearSeparatorIsReportedAndNeverGuessed()throws {
        let comma=try LocalRevenue.read("currency,amount,notes\nTRY,100,\"rent, \"\"May\"\"\"\nTRY,\"1,234\",a\nTRY,-25,refund\nTRY,\"1,234.56\",b")
        XCTAssertEqual(comma.group("TRY").net,75)
        XCTAssertEqual(comma.skipped,2)
        XCTAssertEqual(comma.firstIssue,3)
        let point=try LocalRevenue.read("tutar;para birimi\n1.234;TRY\n12,5;TRY\n1,125;TRY")
        XCTAssertEqual(point.entries.map(\.amount),[12.5,1.125])
        XCTAssertEqual(point.firstIssue,2)
        // Another amount of the file or the currency itself settles it.
        let proven=try LocalRevenue.read("currency,amount\nTRY,\"1,234\"\nTRY,\"12,50\"")
        XCTAssertEqual(proven.group("TRY").net,Decimal(string:"13.734"))
        let dinar=try LocalRevenue.read("currency,amount\nKWD,\"1,234\"\nKWD,\"0,125\"")
        XCTAssertEqual(dinar.group("KWD").net,Decimal(string:"1.359"))
        XCTAssertThrowsError(try LocalRevenue.read("amount\n\"1,234\""))
        XCTAssertEqual(try LocalRevenue.read("amount\n1.234").group("—").net,Decimal(string:"1.234"))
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

    // MARK: Columns

    private func istanbul()throws->Calendar {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        return cal
    }
    func testColumnsAddUpToTheGroupWithoutHoles()throws {
        let cal=try istanbul()
        let data=try LocalRevenue.read("""
            date,currency,amount
            2026-12-03,TRY,40
            2026-12-03,TRY,-5
            2026-12-09,TRY,35
            2026-12-17,TRY,-25
            2026-12-10,EUR,900
            ,TRY,7
            """,calendar:cal)
        let now=try XCTUnwrap(cal.date(from:.init(year:2026,month:12,day:30)))
        let columns=try XCTUnwrap(data.columns("TRY",now:now,calendar:cal)),sum=data.group("TRY",period:.month,now:now,calendar:cal)
        XCTAssertEqual(columns.unit,.day)
        XCTAssertEqual(columns.slots.count,15)
        XCTAssertEqual(columns.slots.reduce(Decimal(0)){$0+$1.sales},sum.sales)
        XCTAssertEqual(columns.slots.reduce(Decimal(0)){$0+$1.refunds},sum.refunds)
        for (a,b) in zip(columns.slots,columns.slots.dropFirst()) {XCTAssertEqual(cal.dateComponents([.day],from:a.start,to:b.start).day,1)}
        XCTAssertEqual(columns.highest,40)
        XCTAssertEqual(columns.lowest,25)
        XCTAssertEqual(columns.step(nil,1),14)
        XCTAssertEqual(columns.step(14,-1),6)
        XCTAssertEqual(columns.step(0,-1),0)
        XCTAssertNil(data.columns("TRY",period:.day,now:now,calendar:cal))
        XCTAssertNil(try LocalRevenue.read("amount\n5").columns("—"))
    }
    func testTheStepFollowsTheLengthOfTime()throws {
        let cal=try istanbul()
        func unit(_ first:String,_ last:String)throws->(Calendar.Component?,Int?) {
            let columns=try LocalRevenue.read("date,amount\n\(first),1\n\(last),1",calendar:cal).columns("—",calendar:cal)
            return (columns?.unit,columns?.slots.count)
        }
        XCTAssertTrue(try unit("2026-01-01","2026-01-31") == (.day,31))
        XCTAssertTrue(try unit("2026-01-01","2026-02-01") == (.month,2))
        XCTAssertTrue(try unit("2025-01-15","2026-12-15") == (.month,24))
        XCTAssertTrue(try unit("2025-01-15","2027-01-15") == (.year,3))
    }
    func testADayWithAClockChangeHasOneColumn()throws {
        var cal=Calendar(identifier:.gregorian)
        // The clocks change at midnight there, so that day begins at one.
        cal.timeZone=try XCTUnwrap(TimeZone(identifier:"America/Santiago"))
        let data=try LocalRevenue.read("date,amount\n2026-09-04,1\n2026-09-06 12:00:00,2\n2026-09-08,3",calendar:cal)
        XCTAssertEqual(data.columns("—",calendar:cal)?.slots.map(\.sales),[1,0,2,0,3])
    }
    func testAColumnThatIsNotZeroCanBeSeen()throws {
        let day=Date(timeIntervalSince1970:0)
        let columns=LocalRevenue.Columns(unit:.day,slots:[.init(start:day,sales:300_000),.init(start:day+86400,sales:1),.init(start:day+172800,refunds:100_000)])
        let plot=RevenuePlot(columns,size:CGSize(width:288,height:96))
        XCTAssertEqual(plot.zero,72)
        XCTAssertEqual(plot.height(300_000),72)
        XCTAssertEqual(plot.height(1),2)
        XCTAssertEqual(plot.height(0),0)
        XCTAssertEqual(plot.width,24)
        XCTAssertEqual(plot.index(at:0,count:3),0)
        XCTAssertEqual(plot.index(at:287,count:3),2)
        XCTAssertNil(plot.index(at:288,count:3))
    }

    // MARK: File

    @MainActor func testAFailedSecondReadingKeepsTheNumbersAndTheFile()async throws {
        let session=RevenueSession(),url=URL(fileURLWithPath:"/tmp/Sales.csv")
        func rest()async throws {
            for _ in 0..<200 where session.busy {try await Task.sleep(for:.milliseconds(10))}
            XCTAssertFalse(session.busy)
        }
        session.open(url) {_ in throw LocalReadError.values}
        XCTAssertTrue(session.busy)
        try await rest()
        XCTAssertTrue(session.failed)
        XCTAssertNil(session.data)
        session.open(url) {_ in try LocalRevenue.read("currency,amount\nTRY,100\nTRY,-25\nEUR,3")}
        try await rest()
        session.show(currency:"TRY")
        XCTAssertEqual(session.summary.net,75)
        XCTAssertEqual(session.undated,2)
        let loaded=session.loaded
        session.load {_ in throw LocalReadError.badRow(2)}
        XCTAssertEqual(session.summary.net,75)
        try await rest()
        XCTAssertTrue(session.failed)
        XCTAssertEqual(session.summary.net,75)
        XCTAssertEqual(session.loaded,loaded)
        XCTAssertEqual(session.name,"Sales.csv")
        XCTAssertEqual(session.currency,"TRY")
        session.close()
        XCTAssertNil(session.data)
        XCTAssertNil(session.source)
        XCTAssertNil(session.loaded)
        XCTAssertEqual(session.summary,.init())
        XCTAssertEqual(session.period,0)
        XCTAssertFalse(session.failed)
    }
    @MainActor func testAClosedFileNeverComesBack()async throws {
        let session=RevenueSession()
        session.open(URL(fileURLWithPath:"/tmp/Sales.csv")) {_ in try LocalRevenue.read("amount\n5")}
        session.close()
        try await Task.sleep(for:.milliseconds(80))
        XCTAssertNil(session.data)
        XCTAssertFalse(session.busy)
    }
    func testTheMostImportantNoteWins() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        func note(failed:Bool=false,skipped:Int=0,undated:Int=0,example:Bool=false)->RevenueNote {
            RevenueNote(failed:failed,loaded:failed ? nil:.now,skipped:skipped,first:skipped>0 ? 6:nil,undated:undated,example:example)
        }
        XCTAssertEqual(note(failed:true,skipped:3).text,"Dosya okunamadı")
        XCTAssertEqual(note(skipped:3,undated:2).text,"3 satır atlandı · ilki satır 6")
        XCTAssertTrue(note(skipped:3).caution)
        XCTAssertEqual(note(undated:2).text,"2 tarihsiz kayıt yalnızca Tümü’nde")
        XCTAssertTrue(note().named)
        XCTAssertEqual(note(example:true).text,"Örnek veri")
        OrbitLanguage.snapshot=OrbitFormat(choice:.english,region:Locale(identifier:"en_US"))
        XCTAssertEqual(note(skipped:1).text,"1 row skipped · first on line 6")
    }
}
