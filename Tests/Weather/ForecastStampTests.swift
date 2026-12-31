import XCTest
@testable import Desk

final class ForecastStampTests:XCTestCase {
    func testAReadingOfYesterdayIsNotTakenForOneOfToday() throws {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        let read=try XCTUnwrap(calendar.date(from:.init(year:2026,month:12,day:30,hour:9,minute:12)))
        let format=OrbitFormat(choice:.turkish)
        XCTAssertEqual(ForecastSession.stamp(read,now:read+3600,calendar:calendar,format:format),"09:12")
        XCTAssertEqual(ForecastSession.stamp(read,now:read+86_400,calendar:calendar,format:format),"30 Ara 09:12")
        XCTAssertEqual(ForecastSession.stamp(read,short:true,now:read+86_400,calendar:calendar,format:format),"30 Ara")
        XCTAssertEqual(ForecastSession.stamp(read,short:true,now:read+3600,calendar:calendar,format:format),"09:12")
    }
}
