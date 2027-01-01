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

    func testAResetCanBeTakenBackUntilSomethingElseIsMeasured() throws {
        let start=Date(timeIntervalSince1970:1_800_000_000)
        let paused=["elapsed":"31.42","laps":"11.18,22.41,31.42","12h":"1"]
        var options=paused
        let past=try XCTUnwrap(ClockRun.clear(&options,at:start))
        XCTAssertEqual(options,["12h":"1"])
        XCTAssertNil(ClockRun.clear(&options,at:start),"The second click of a double click must not take the undo away")
        XCTAssertTrue(past.restore(&options,paused:false))
        XCTAssertEqual(options,paused)
        XCTAssertFalse(past.restore(&options,paused:false))

        // A running one goes on, with the seconds that passed until the undo.
        options=["elapsed":"0","anchor":String(start.timeIntervalSince1970),"laps":"4"]
        let running=try XCTUnwrap(ClockRun.clear(&options,at:start+10))
        XCTAssertTrue(running.restore(&options,paused:false))
        XCTAssertEqual(ClockRun(options).elapsed(start+15),15)
        // Another counter runs meanwhile. The time of the reset is kept.
        _=ClockRun.clear(&options,at:start+15)
        XCTAssertTrue(running.restore(&options,paused:true))
        XCTAssertFalse(ClockRun(options).running)
        XCTAssertEqual(ClockRun(options).elapsed(start+90),10)
        XCTAssertEqual(options["laps"],"4")

        // A new run is never overwritten by an old one.
        _=ClockRun.clear(&options,at:start+20)
        ClockRun(options).toggle(start+21,options:&options)
        let fresh=options
        XCTAssertFalse(running.restore(&options,paused:false))
        XCTAssertEqual(options,fresh)
    }

    func testTheSecondClickOfADoubleClickIsNoLap() {
        let first=ClockLaps.adding(12.5,to:"")
        XCTAssertEqual(first,"12.5")
        XCTAssertNil(ClockLaps.adding(12.5,to:"12.5"))
        XCTAssertNil(ClockLaps.adding(12.68,to:"12.5"))
        XCTAssertNil(ClockLaps.adding(4,to:"12.5"))
        XCTAssertEqual(ClockLaps.adding(13.1,to:"12.5"),"12.5,13.1")
    }

    /// Before the start and right after a reset the button for it is not there.
    @MainActor func testResetIsOfferedOnlyWhenThereIsSomethingToTakeBack() {
        func offered(_ options:[String:String])->Bool {ClockTile.canReset(ClockRun(options),ClockLaps(options["laps"] ?? ""))}
        XCTAssertFalse(offered([:]))
        XCTAssertFalse(offered(["elapsed":"0"]))
        XCTAssertTrue(offered(["elapsed":"12.5"]))
        XCTAssertTrue(offered(["anchor":String(Date().timeIntervalSince1970)]))
        XCTAssertTrue(offered(["laps":"12.5"]))
    }
}
