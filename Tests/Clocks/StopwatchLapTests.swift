import XCTest
@testable import Desk

final class StopwatchLapTests:XCTestCase {
    @MainActor func testLapsOnBothSidesOfAMinuteAddUpAsTheyAreShown() {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        OrbitLanguage.english=true
        let laps=ClockLaps("59.996,60.004,119.999")
        XCTAssertEqual(laps.totals.map(ClockMath.stopwatch),["00:59.99","01:00.00","01:59.99"])
        XCTAssertEqual(laps.splits.map(ClockMath.stopwatch),["00:59.99","00:00.01","00:59.99"])
        // The file says what the card says.
        XCTAssertTrue(laps.csv.hasSuffix("1,59.99,59.99\n2,0.01,60.00\n3,59.99,119.99\n"))
        XCTAssertEqual(laps.splits.filter{$0==laps.splits.max()}.count,2,"Equal laps are equally long")
    }

    func testEveryStoredHundredthIsShownAgain() {
        for hundredth in 0..<12_000 {
            XCTAssertEqual(ClockMath.hundredths(Double(hundredth)/100),hundredth)
        }
        XCTAssertEqual(ClockMath.stopwatch(0.29),"00:00.29")
        XCTAssertEqual(ClockMath.stopwatch(59.999),"00:59.99")
    }

    func testTheSecondClickOfADoubleClickIsNoLap() {
        let first=ClockLaps.adding(12.5,to:"")
        XCTAssertEqual(first,"12.5")
        XCTAssertNil(ClockLaps.adding(12.5,to:"12.5"))
        XCTAssertNil(ClockLaps.adding(12.68,to:"12.5"))
        XCTAssertNil(ClockLaps.adding(4,to:"12.5"))
        XCTAssertEqual(ClockLaps.adding(13.1,to:"12.5"),"12.5,13.1")
    }
}
