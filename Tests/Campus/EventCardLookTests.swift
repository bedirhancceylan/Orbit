import SwiftUI
import XCTest
@testable import Desk

/// The card of the next entry: its edges, the time that it counts down, and its mark of now.
@MainActor final class EventCardLookTests:XCTestCase {
    private let now=CampusClock.date(2026,12,28,14,0)
    private func event(_ minutes:Double,kind:CampusCategory = .lesson,allDay:Bool=false) -> CampusEvent {
        let start=now+minutes*60
        return CampusEvent(id:"a",title:"Physics",kind:kind,start:start,end:start+(allDay ? 86400:3000),allDay:allDay,timeZone:"Europe/Istanbul")
    }
    private func ink(_ entry:CampusEvent) -> InkEvent? {
        guard case .upcoming(let event)=CampusAgenda(saved:[entry]).ink(at:now,live:[],permitted:false,index:0) else {return nil}
        return event
    }

    func testTheCardKeepsItsDistanceToTheEdge() throws {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        for english in [false,true] {
            OrbitLanguage.english=english
            // The corners outside of the card are clear, which the measure would take for ink.
            let card=InkSurface(state:InkDesign.upcoming.sample).background(InkColor.hex(CardLook.ground))
            CardMotionTests.check(try CardMotionTests.ink(card),"upcoming \(english)")
        }
    }

    func testTheCardCountsTheMinutesOfADay() {
        XCTAssertEqual(ink(event(30))?.minutes,30)
        XCTAssertEqual(ink(event(29.2))?.minutes,30,"A minute that has begun is still there")
        XCTAssertEqual(ink(event(320))?.minutes,320)
        XCTAssertEqual(ink(event(95,kind:.homework))?.minutes,95)
        // A day away nobody counts minutes, and what has begun has none left.
        XCTAssertNil(ink(event(1440))?.minutes)
        XCTAssertNil(ink(event(0))?.minutes)
        XCTAssertEqual(ink(event(0))?.position,1)
        XCTAssertNil(ink(event(600,allDay:true))?.minutes)
        // The example knows only its place in the last hour.
        let sample=InkEvent(title:"A",stamp:"14:30",detail:"",position:0.5,page:1,count:3)
        XCTAssertEqual(sample.minutes,30)
        XCTAssertNil(InkEvent(title:"A",stamp:"",detail:"",position:0,page:1,count:1).minutes)
    }

    /// Another entry takes the place of the words. The same one keeps them while an earlier entry ends.
    func testAnEntryIsKnownByItselfAndNotByItsPage() {
        let first=event(10),second=CampusEvent(id:"b",title:"Physics",start:now+7*86400,end:now+7*86400+60,timeZone:"Europe/Istanbul")
        func key(_ rows:[CampusEvent],_ index:Int) -> String? {
            guard case .upcoming(let event)=CampusAgenda(saved:rows).ink(at:now,live:[],permitted:false,index:index) else {return nil}
            return event.key
        }
        XCTAssertNotEqual(key([first,second],0),key([first,second],1))
        XCTAssertEqual(key([first,second],1),key([second],0))
    }

    func testTheMarkNeverLeavesItsLine() {
        XCTAssertEqual([-0.1,0,0.5,1,1.05].map {InkLastHour.place($0,in:280)},[0,0,140,280,280])
    }
}
