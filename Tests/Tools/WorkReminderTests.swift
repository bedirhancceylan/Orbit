import XCTest
@testable import Desk

final class WorkReminderTests:XCTestCase {
    func testMidnightRequiresAnotherReviewWithoutChangingTheTime() throws {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone = .gmt
        let now=try XCTUnwrap(cal.date(from:.init(year:2026,month:12,day:31,hour:23,minute:59)))
        let original=DateComponents(hour:15,minute:11)
        let first=try XCTUnwrap(WorkReminderPlan(now:now,original:original,local:cal))
        let same=try XCTUnwrap(WorkReminderPlan(now:now+30,original:original,local:cal))
        let later=try XCTUnwrap(WorkReminderPlan(now:now+61,original:original,local:cal))
        XCTAssertEqual(first,same)
        XCTAssertNotEqual(first,later)
        XCTAssertEqual(first.target.day,1)
        XCTAssertEqual(later.target.day,2)
        XCTAssertEqual(later.target.hour,15)
        XCTAssertEqual(later.target.minute,11)
        XCTAssertEqual(later.target.year,2027)
        let untimed=try XCTUnwrap(WorkReminderPlan(now:now,original:nil,local:cal))
        XCTAssertNil(untimed.target.hour)
        XCTAssertEqual(untimed.target.day,1)
    }

    func testSkippedHourDoesNotMoveToAnUnconfirmedTime() throws {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=try XCTUnwrap(TimeZone(identifier:"America/New_York"))
        let now=try XCTUnwrap(cal.date(from:.init(year:2026,month:3,day:7,hour:15)))
        XCTAssertNil(WorkReminderPlan(now:now,original:.init(hour:2,minute:30),local:cal))
        let due=DateComponents(year:2026,month:3,day:7)
        XCTAssertFalse(WorkReminderPlan.late(due,at:now,local:cal))
        XCTAssertTrue(WorkReminderPlan.late(due,at:now+86400,local:cal))
        XCTAssertTrue(WorkReminderPlan.late(.init(year:2026,month:3,day:7,hour:13),at:now,local:cal))
    }
}
