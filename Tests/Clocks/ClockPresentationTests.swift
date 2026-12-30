import XCTest
@testable import Desk

final class ClockPresentationTests:XCTestCase {
    @MainActor func testNextPhaseAlwaysUsesEditedSecondsIncludingFourthRound() {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        let focus=1565,rest=301,long=907
        for english in [false,true] {
            OrbitLanguage.snapshot=OrbitFormat(choice:english ? .english:.turkish)
            let cycleLength=4*focus+3*rest+long
            for cycle in [0,1,50] {
                for round in 0..<4 {
                    let origin=cycle*cycleLength+round*(focus+rest)
                    let pause=round==3 ? long:rest
                    for offset in [0.0,Double(focus)-0.01,Double(focus),Double(focus+pause)-0.25] {
                        let state=ClockCycle(elapsed:Double(origin)+offset,focusSeconds:focus,restSeconds:rest,longSeconds:long)
                        let hint=ClockPhaseHint(state,focus:focus,rest:rest,long:long)
                        XCTAssertEqual(hint.round,round+1)
                        if offset<Double(focus) {
                            XCTAssertEqual(hint.seconds,pause)
                            XCTAssertEqual(hint.duration,round==3 ? "15:07":"05:01")
                            XCTAssertEqual(hint.name,round==3 ? (english ? "Long break":"Uzun mola"):(english ? "Break":"Mola"))
                        } else {
                            XCTAssertEqual(hint.seconds,focus)
                            XCTAssertEqual(hint.duration,"26:05")
                            XCTAssertEqual(hint.name,english ? "Focus":"Odak")
                        }
                    }
                }
            }
            let first=ClockCycle(elapsed:0,focusMinutes:25,restMinutes:5,longMinutes:15)
            XCTAssertEqual(ClockPhaseHint(first,focus:1500,rest:300,long:900).duration,english ? "5 min":"5 dk")
        }
    }

    @MainActor func testRowsUseTheInstantAndZoneShownByTheHeader() throws {
        let old=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=old}
        let instant=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-12-30T02:39:00Z"))
        let istanbul=try XCTUnwrap(TimeZone(identifier:"Europe/Istanbul"))
        let newYork=try XCTUnwrap(TimeZone(identifier:"America/New_York"))
        let kathmandu=try XCTUnwrap(TimeZone(identifier:"Asia/Kathmandu"))
        let tr=ClockReference(instant:instant,zone:istanbul)
        let us=ClockReference(instant:instant,zone:newYork)
        OrbitLanguage.snapshot=OrbitFormat(choice:.turkish)
        XCTAssertEqual(tr.label(twelveHour:false),"Yerel saat · 05:39")
        XCTAssertEqual(tr.difference(to:newYork),"Dün · −8:00")
        XCTAssertEqual(tr.difference(to:kathmandu),"+2:45")
        OrbitLanguage.snapshot=OrbitFormat(choice:.english)
        XCTAssertEqual(us.label(twelveHour:false),"Local time · 21:39")
        XCTAssertEqual(us.difference(to:istanbul),"Tomorrow · +8:00")
        XCTAssertEqual(us.difference(to:newYork),"Same time")
        let summer=try XCTUnwrap(ISO8601DateFormatter().date(from:"2026-07-30T02:39:00Z"))
        XCTAssertEqual(ClockReference(instant:summer,zone:istanbul).difference(to:newYork),"Yesterday · −7:00")
    }
}
