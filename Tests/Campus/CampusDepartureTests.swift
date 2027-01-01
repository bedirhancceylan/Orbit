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
            guard case let .shuttle(direction,remaining,_,_,note) = plan.ink(at:date) else {
                return XCTFail("Expected a departure")
            }
            // The bus leaves thirteen minutes after the person has to.
            let departure=CampusClock.format(date+25*60,"HH:mm")
            XCTAssertEqual(note,(english ? "Departs ":"Sefer ")+departure)
            XCTAssertFalse(direction.contains(departure))
            XCTAssertTrue(direction.contains(try XCTUnwrap(plan.current).direction))
            XCTAssertTrue(direction.contains(CampusClock.format(date+12*60,"HH:mm")))
            XCTAssertEqual(remaining,english ? "12 min":"12 dk")
        }
    }

    func testALongWaitIsNotCountedInMinutes() {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        for english in [false,true] {
            OrbitLanguage.english=english
            XCTAssertEqual(CampusPlan.wait(53),english ? "53 min":"53 dk")
            XCTAssertEqual(CampusPlan.wait(113),english ? "1 h 53 min":"1 sa 53 dk")
            XCTAssertEqual(CampusPlan.wait(2872),english ? "47 h":"47 saat")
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

    private func words(_ english:Bool,_ body:() throws -> Void) rethrows {
        let prior=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=prior}
        // The hour format must not depend on the region of the machine.
        OrbitLanguage.snapshot=OrbitFormat(choice:english ? .english:.turkish,region:Locale(identifier:"en_US"))
        try body()
    }

    func testAShuttleOutOfReachGivesWayToTheNextOne() throws {
        let plan=CampusPlan.example
        func at(_ hour:Int,_ minute:Int)->Date {CampusClock.date(2026,12,28,hour,minute)}
        // Eight minutes of walking still fit at 18:22, the buffer is already used up.
        for minute in [18,22] {
            let trip=plan.window(at:at(18,minute))
            XCTAssertEqual(trip.state,.reduced)
            XCTAssertEqual(trip.departures.first,at(18,30))
            XCTAssertNil(trip.missed)
        }
        XCTAssertEqual(plan.window(at:at(18,22)+1).departures,[at(19,30)])
        for minute in [23,24,27,29] {
            let now=at(18,minute),trip=plan.window(at:now)
            XCTAssertEqual(trip.state,.waiting)
            XCTAssertEqual(trip.departures,[at(19,30)])
            XCTAssertEqual(trip.leave,at(19,17))
            XCTAssertEqual(trip.alertDate,at(19,17))
            XCTAssertEqual(trip.missed,at(18,30))
            XCTAssertEqual(GapDeparture(card:UUID(),plan:plan,at:now)?.departure,at(19,30))
        }
        let after=plan.window(at:at(18,30))
        XCTAssertEqual(after.departures,[at(19,30)])
        XCTAssertNil(after.missed)
        for english in [false,true] {
            words(english) {
                let now=at(18,24),trip=plan.window(at:now)
                XCTAssertEqual(trip.headline,english ? "Leave in 53 min":"53 dk sonra çık")
                XCTAssertEqual(trip.notes(plan.current),[english ? "You can’t make the 6:30 PM shuttle anymore":"18:30 servisine artık yetişemezsin"])
                guard case let .shuttle(title,remaining,_,_,note)=plan.ink(at:now) else {return XCTFail("Expected a departure")}
                XCTAssertTrue(title.hasSuffix(english ? "7:17 PM":"19:17"),title)
                XCTAssertEqual(remaining,english ? "53 min":"53 dk")
                XCTAssertEqual(note,english ? "Too late for 6:30 PM":"18:30 için geç")
                guard case let .shuttle(_,_,_,_,due)=plan.ink(at:at(18,5)) else {return XCTFail("Expected a departure")}
                XCTAssertEqual(due,english ? "Departs 6:30 PM":"Sefer 18:30")
                XCTAssertEqual(trip.alertText?.contains(english ? "7:17 PM":"19:17"),false)
                XCTAssertEqual(trip.alertText?.contains(english ? "7:30 PM":"19:30"),true)
            }
        }
    }

    func testTheLastShuttleOfTheTermOutOfReachSaysSo() {
        let plan=CampusPlan.example,ride=CampusClock.date(2026,12,28,19,30)
        let trip=plan.window(at:ride-60)
        XCTAssertEqual(trip.state,.missed)
        XCTAssertEqual(trip.missed,ride)
        XCTAssertTrue(trip.departures.isEmpty)
        XCTAssertNil(trip.leave)
        XCTAssertNil(trip.alertDate)
        XCTAssertEqual(plan.window(at:ride).state,.lastPassed)
        for english in [false,true] {
            words(english) {
                XCTAssertEqual(trip.headline,english ? "No more shuttles today":"Bugün başka sefer yok")
                guard case let .empty(_,message,action)=plan.ink(at:ride-60) else {return XCTFail("No departure is left")}
                XCTAssertEqual(message,english ? "No more shuttles today. You can’t make the 7:30 PM shuttle anymore."
                                               :"Bugün başka sefer yok. 19:30 servisine artık yetişemezsin.")
                XCTAssertEqual(action,english ? "View schedule":"Tarifeyi aç")
            }
        }
    }

    func testWalkOfZeroAndALongWalk() {
        var plan=CampusPlan.example
        let ride=CampusClock.date(2026,12,28,18,30)
        plan.walk=0
        XCTAssertEqual(plan.window(at:ride-60).state,.reduced)
        XCTAssertEqual(plan.window(at:ride-1).departures.first,ride)
        XCTAssertNil(plan.window(at:ride).missed)
        XCTAssertEqual(plan.window(at:ride).departures,[ride+3600])
        plan.buffer=0
        XCTAssertEqual(plan.window(at:ride-60).minutes,1)
        XCTAssertEqual(plan.window(at:ride).departures,[ride+3600])
        plan.walk=8
        XCTAssertEqual(plan.window(at:ride-8*60).state,.go)
        // Both shuttles still leave, none can be reached. The later one is named.
        plan.walk=90
        XCTAssertEqual(plan.window(at:ride-60).state,.missed)
        XCTAssertEqual(plan.window(at:ride-60).missed,ride+3600)
    }

    func testOutOfReachAroundMidnight() {
        var plan=CampusPlan.example
        plan.custom[0].last=CampusClock.date(2026,12,29)
        plan.custom[0].byDay[3]=[5,600]
        let ride=CampusClock.date(2026,12,29,0,5),next=CampusClock.date(2026,12,29,10)
        XCTAssertEqual(plan.window(at:ride-8*60).departures.first,ride)
        let before=plan.window(at:ride-7*60)
        XCTAssertEqual(before.state,.tomorrow)
        XCTAssertEqual(before.missed,ride)
        XCTAssertEqual(before.departures,[next])
        words(false) {
            XCTAssertEqual(before.notes(plan.current),["00:05 servisine artık yetişemezsin","Bugün başka sefer yok"])
        }
        let past=plan.window(at:ride-120)
        XCTAssertEqual(past.state,.waiting)
        XCTAssertEqual(past.missed,ride)
        words(true) {XCTAssertEqual(past.notes(plan.current),["You can’t make the 12:05 AM shuttle anymore"])}
    }

    func testAnEmptyDayOnlyIncludesRidesRequiringAnExitBeforeMidnight() {
        var plan=CampusPlan.example
        let midnight=CampusClock.date(2026,12,29),now=midnight-10*60
        plan.custom[0].last=CampusClock.date(2026,12,30)
        plan.custom[0].byDay=[3:[13,720],4:[5]]
        XCTAssertEqual(plan.window(at:now),CampusPlan.Window(state:.noService))
        plan.overrides["sample"]=["2026-12-28":[]]
        XCTAssertEqual(plan.window(at:now),CampusPlan.Window(state:.holiday,exception:true))
        XCTAssertEqual(plan.window(at:midnight).state,.go)

        plan.overrides["sample"]?["2026-12-29"]=[5,13,720]
        let ride=midnight+5*60,leave=midnight-8*60
        let trip=plan.window(at:now)
        XCTAssertTrue(trip.exception)
        XCTAssertEqual(trip.departures,[ride])
        XCTAssertEqual(trip.alertDate,leave)
        XCTAssertTrue(plan.keeps(alarm:leave))
        XCTAssertEqual(plan.window(at:ride-8*60).departures,[ride])
        let late=plan.window(at:ride-8*60+1)
        XCTAssertEqual(late.state,.missed)
        XCTAssertEqual(late.missed,ride)
        XCTAssertTrue(late.departures.isEmpty)
        XCTAssertNil(late.alertDate)
        XCTAssertEqual(plan.window(at:midnight).departures,[midnight+13*60,midnight+720*60])
        plan.overrides["sample"]?["2026-12-29"]=[5,1440]
        XCTAssertEqual(plan.window(at:now),CampusPlan.Window(state:.invalid))
    }

    func testInkRefreshesAtLeaveAndMidnightEvenWhenTheCardOpensOffCycle() {
        var plan=CampusPlan.example
        let midnight=CampusClock.date(2026,12,29),leave=midnight-8*60
        plan.custom[0].last=midnight
        plan.custom[0].byDay=[3:[5]]
        let before=leave-10,delayed=before+30
        XCTAssertEqual(CampusPlan.inkInterval(at:before).end,leave)
        XCTAssertEqual(CampusPlan.inkInterval(at:delayed).end,leave+30)
        XCTAssertEqual(CampusPlan.inkInterval(at:midnight-10).end,midnight)
        XCTAssertEqual(plan.window(at:leave).state,.go)
        XCTAssertEqual(plan.window(at:delayed).state,.reduced)
        XCTAssertNil(plan.window(at:delayed).alertDate)
        for english in [false,true] {
            words(english) {
                func caption(_ date:Date)->String? {
                    guard case let .shuttle(_,remaining,_,_,_)=plan.ink(at:date) else {return nil}
                    return remaining
                }
                XCTAssertEqual(caption(before),english ? "1 min":"1 dk")
                for tick in [leave,leave+0.1,delayed] {
                    XCTAssertEqual(caption(tick),english ? "Leave now":"Şimdi çık")
                }
                XCTAssertEqual(caption(leave+30),english ? "Leave soon":"Payın azaldı")
            }
        }
        // With no buffer, even a slightly late wake must not resurrect a missed ride.
        plan.buffer=0
        let lastChance=midnight-3*60
        XCTAssertEqual(plan.window(at:lastChance).state,.go)
        guard case .empty=plan.ink(at:lastChance+0.1) else {return XCTFail("Walk no longer fits")}
    }

    func testFridayEveningGoesOnToSundayAndKeepsItsAlert() throws {
        let plan=CampusPlan(favorite:"levent-out")
        let friday=CampusClock.date(2026,12,25,19,35),sunday=CampusClock.date(2026,12,27,19,40)
        let trip=plan.window(at:friday)
        XCTAssertEqual(trip.state,.otherDay)
        XCTAssertEqual(trip.missed,CampusClock.date(2026,12,25,19,40))
        XCTAssertEqual(trip.departures.first,sunday)
        for english in [false,true] {
            words(english) {
                XCTAssertEqual(trip.notes(plan.current).last,english ? "No more shuttles today":"Bugün başka sefer yok")
                guard case let .shuttle(_,_,_,_,note)=plan.ink(at:friday) else {return XCTFail("Expected Sunday")}
                XCTAssertEqual(note,english ? "No more today":"Bugün başka sefer yok")
            }
        }
        // Saturday has no service. That must not take back an alert for Sunday.
        let alarm=try XCTUnwrap(trip.alertDate)
        XCTAssertEqual(plan.window(at:CampusClock.date(2026,12,26,12)).state,.noService)
        XCTAssertTrue(plan.keeps(alarm:alarm))
        XCTAssertFalse(plan.keeps(alarm:alarm+60))
        var changed=plan
        changed.overrides["levent-out"]=["2026-12-27":[]]
        XCTAssertFalse(changed.keeps(alarm:alarm))
        changed=plan
        changed.walk=Int.max
        XCTAssertFalse(changed.keeps(alarm:alarm))
        changed.favorite=nil
        XCTAssertFalse(changed.keeps(alarm:alarm))
    }

    func testAfterTheTermNoRouteShowsATimeAndTheCardLeadsToTheSource() {
        for route in CampusRoute.officialRoutes {
            let plan=CampusPlan(favorite:route.id)
            for now in [CampusClock.date(2026,12,31),CampusClock.date(2026,12,31,18,24),CampusClock.date(2027,3,1,8)] {
                let trip=plan.window(at:now)
                XCTAssertEqual(trip,CampusPlan.Window(state:.expired))
                XCTAssertNil(GapDeparture(card:UUID(),plan:plan,at:now))
                XCTAssertFalse(plan.keeps(alarm:now))
                for english in [false,true] {
                    words(english) {
                        guard case let .empty(_,message,action)=plan.ink(at:now) else {return XCTFail("The term is over")}
                        XCTAssertTrue(message.hasPrefix(english ? "Schedule expired. Last valid day: ":"Tarife bitti. Son geçerli gün: "),message)
                        XCTAssertTrue(message.contains("2026"),message)
                        XCTAssertFalse(message.contains(":0") || message.contains("AM") || message.contains("PM"),message)
                        XCTAssertEqual(action,english ? "Find current times":"Güncel saatleri bul")
                    }
                }
            }
        }
    }
}
