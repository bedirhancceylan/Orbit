import XCTest
@testable import Desk

/// What the road of the shuttle card shows and which bus stands on it.
final class InkShuttleTests:XCTestCase {
    func testNumbersStandApartFromTheirUnits() {
        func parts(_ text:String)->[String] {InkShuttleWords.parts(text).map {($0.number ? "#":"")+$0.text}}
        XCTAssertEqual(parts("12 dk"),["#12","dk"])
        XCTAssertEqual(parts("1 h 53 min"),["#1","h","#53","min"])
        XCTAssertEqual(parts("47 saat"),["#47","saat"])
        XCTAssertEqual(parts("Payın azaldı"),["Payın azaldı"],"Words stay one piece")
        XCTAssertEqual(parts(""),[""])
    }

    func testTheEmptyRoadSaysWhatIsWrongAndWhy() {
        let over=InkShuttleWords.pause("Tarife bitti. Son geçerli gün: 30 Aralık 2026.")
        XCTAssertEqual(over.title,"Tarife bitti")
        XCTAssertEqual(over.note,"Son geçerli gün: 30 Aralık 2026")
        let plain=InkShuttleWords.pause("Bugün sefer yok")
        XCTAssertEqual(plain.title,"Bugün sefer yok")
        XCTAssertEqual(plain.note,"")
    }

    /// The date and the language are part of the route text. They must not look like a departure.
    func testOnlyAnotherDepartureBringsAnotherBus() {
        let turn=InkShuttleTurn()
        XCTAssertEqual([0,0,0.4,0.4,0.9,1,1].map {turn.bus(at:$0)},[0,0,0,0,0,0,0])
        XCTAssertEqual(turn.bus(at:0),1,"The next one is further away")
        XCTAssertEqual(turn.bus(at:0),1)
        XCTAssertEqual(turn.bus(at:0.5),1)
        XCTAssertEqual(turn.bus(at:0.2),2)
    }

    @MainActor func testTheRoadStaysWithoutADeparture() {
        XCTAssertEqual(InkDesign.shuttle.sample.busPlace,0.6)
        XCTAssertTrue(InkDesign.shuttle.sample.hasRoad)
        let pause=CampusPlan(favorite:"levent-out").ink(at:CampusClock.date(2026,12,31,12))
        XCTAssertTrue(pause.hasRoad)
        XCTAssertNil(pause.busPlace)
        XCTAssertFalse(InkState.empty(.rain,"",action:nil).hasRoad)
        XCTAssertFalse(InkDesign.battery.sample.hasRoad)
        XCTAssertEqual(InkShuttleRoad.place(0),9)
        XCTAssertEqual(InkShuttleRoad.place(1.1),200,"It stops at the end of the road")
    }
}
