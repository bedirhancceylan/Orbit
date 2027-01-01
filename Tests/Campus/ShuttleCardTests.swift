import XCTest
@testable import Desk

/// What the wide shuttle card puts in front, and how its line runs.
final class ShuttleCardTests:XCTestCase {
    private func at(_ hour:Int,_ minute:Int,day:Int=28) -> Date { CampusClock.date(2026,12,day,hour,minute) }
    private func words(_ english:Bool,_ body:() throws -> Void) rethrows {
        let prior = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = prior }
        OrbitLanguage.snapshot = OrbitFormat(choice:english ? .english:.turkish,region:Locale(identifier:"en_US"))
        try body()
    }

    func testTheLastHourCountsMinutesAndEarlierTheTimeStandsInFront() {
        let plan = CampusPlan.example
        XCTAssertEqual(plan.window(at:at(18,5)).lead,.minutes(12))
        XCTAssertEqual(plan.window(at:at(17,18)).lead,.minutes(59))
        XCTAssertEqual(plan.window(at:at(17,17)).lead,.time(at(18,17),day:nil))
        XCTAssertEqual(plan.window(at:at(18,17)).lead,.words(plan.window(at:at(18,17)).headline))
        XCTAssertEqual(plan.window(at:at(18,20)).lead,.words(plan.window(at:at(18,20)).headline))
    }

    /// The time to leave stood twice on the card when it was more than an hour away.
    func testTheTimeToLeaveIsSaidOnce() {
        let plan = CampusPlan.example
        for english in [false,true] {
            words(english) {
                XCTAssertEqual(plan.window(at:at(18,5)).beside,english ? "At 6:17 PM":"Saat 18:17")
                XCTAssertEqual(plan.window(at:at(18,20)).beside,english ? "Leave 6:17 PM":"Çıkış 18:17")
                XCTAssertEqual(plan.window(at:at(16,24)).beside,english ? "Leave in 1 h 53 min":"1 sa 53 dk sonra çık")
            }
        }
        XCTAssertNil(plan.window(at:at(19,24)).beside)
    }

    func testACardWithoutADepartureSaysWhyAndShowsNoTime() {
        let over = CampusPlan(favorite:"levent-out"), end = over.window(at:at(18,24,day:31))
        XCTAssertEqual(end.lead,.words(end.headline))
        XCTAssertNil(end.beside)
        XCTAssertTrue(end.departures.isEmpty)
        XCTAssertTrue(end.needsTimes && CampusPlan().window(at:at(18,5)).needsTimes)
        XCTAssertFalse(CampusPlan.example.window(at:at(19,24)).needsTimes)
        for english in [false,true] {
            words(english) {
                XCTAssertEqual(end.hint(over.current),english ? "Last valid day: December 30, 2026":"Son geçerli gün: 30 Aralık 2026")
                XCTAssertNotNil(CampusPlan().window(at:at(18,5)).hint(nil))
                let early = over.window(at:CampusClock.date(2026,10,1))
                XCTAssertEqual(early.state,.later)
                XCTAssertEqual(early.hint(over.current),english ? "First day: October 30, 2026":"İlk gün: 30 Ekim 2026")
            }
        }
    }

    func testTheDotStaysOnItsLineAndArrivesOnce() {
        XCTAssertEqual(DepartureLine.place(0,run:1,width:280),4)
        XCTAssertEqual(DepartureLine.place(0.5,run:1,width:280),140)
        XCTAssertEqual(DepartureLine.place(1,run:1,width:280),276)
        XCTAssertEqual(DepartureLine.place(1.04,run:1,width:280),276,"A spring may go too far")
        XCTAssertEqual(DepartureLine.place(0.8,run:0,width:280),4,"It starts at the left")
        let way = stride(from:0.0,through:1,by:0.1).map { DepartureLine.place(0.8,run:$0,width:280) }
        XCTAssertEqual(way,way.sorted())
    }

    @MainActor func testTheCardUsesItsOwnPoints() {
        XCTAssertEqual(PanelID.shuttle.room,PanelID.shuttle.size)
    }
}
