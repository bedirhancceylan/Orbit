import XCTest
@testable import Desk

final class CampusDepartureTests:XCTestCase {
    @MainActor func testInkAndClassicUseTheSameLeaveInstant() async throws {
        let prior=OrbitLanguage.english
        defer {OrbitLanguage.english=prior}
        let plan=CampusPlan.example
        let date=CampusPlan.exampleMoment
        let trip=plan.window(at:date)
        XCTAssertEqual(trip.leave,date+12*60)
        for english in [false,true] {
            OrbitLanguage.english=english
            guard case let .shuttle(direction,remaining,_,_) = plan.ink(at:date) else {
                return XCTFail("Expected a departure")
            }
            XCTAssertTrue(direction.contains(try XCTUnwrap(plan.current).direction))
            XCTAssertTrue(direction.contains(CampusClock.format(date+12*60,"HH:mm")))
            XCTAssertEqual(remaining,english ? "12 min":"12 dk")
        }
    }

    @MainActor func testLastDayAndMissingScheduleDoNotCreateDeparturesOrAlarms() async {
        let date=CampusClock.date(2026,12,30,23,59)
        for route in CampusRoute.officialRoutes {
            let plan=CampusPlan(favorite:route.id)
            let last=plan.window(at:date)
            XCTAssertTrue(last.departures.isEmpty)
            XCTAssertNil(last.alertDate)
            let expired=plan.window(at:date+60)
            XCTAssertEqual(expired.state,.expired)
            XCTAssertNil(expired.leave)
            XCTAssertNil(expired.alertDate)
            guard case .empty = plan.ink(at:date+60) else { return XCTFail("Expired service") }
        }
        var plan=CampusPlan.example
        plan.custom[0].first=Date(timeIntervalSince1970:.nan)
        XCTAssertEqual(plan.window(at:date).state,.invalid)
    }

    @MainActor func testAnEmptyDayIsNotAProxyForTomorrow() async {
        var plan=CampusPlan.example
        plan.custom[0].byDay=[3:[720]]
        plan.custom[0].last=CampusClock.date(2026,12,29)
        let date=CampusClock.date(2026,12,28)
        let empty=plan.window(at:date)
        XCTAssertEqual(empty.state,.noService)
        XCTAssertNil(empty.alertDate)
        XCTAssertEqual(empty.headline,orbitText("Bugün sefer yok","No service today"))
        plan.overrides["sample"]=["2026-12-28":[600]]
        XCTAssertEqual(plan.window(at:date).departures.first,CampusClock.date(2026,12,28,10))
        plan.overrides["sample"]=["2026-12-28":[]]
        XCTAssertTrue(plan.window(at:date).departures.isEmpty)
    }
}
