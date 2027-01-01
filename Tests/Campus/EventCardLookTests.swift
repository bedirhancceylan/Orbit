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

    func testTheSquareCardKeepsItsDistanceToTheEdge() throws {
        let size=WidgetSize.square.size
        let face=UpcomingFace(tile:Tile(PanelID.calendar.record(),preview:true)).scaleEffect(WidgetSize.sheetZoom).frame(width:size.width,height:size.height)
            .foregroundStyle(Metrics.white).background(InkColor.hex(CardLook.ground))
        CardMotionTests.check(try CardMotionTests.ink(face,size),"up next",size)
    }

    /// The line holds every entry of today, also one that is over, and six hours at least.
    func testTheLineOfTodayHoldsItsEntries() throws {
        let calendar=CampusClock.istanbul
        func entry(_ id:String,_ hour:Int,_ length:Double=50,day:Int=28,allDay:Bool=false) -> CampusEvent {
            let start=CampusClock.date(2026,12,day,hour,40)
            return CampusEvent(id:id,title:id,start:start,end:start+length*60,allDay:allDay,timeZone:"Europe/Istanbul")
        }
        let line=try XCTUnwrap(CampusDayLine([entry("b",14),entry("a",9),entry("b",14),entry("c",9,day:29),entry("d",8,allDay:true)],at:now,calendar:calendar))
        XCTAssertEqual(line.from,CampusClock.date(2026,12,28,9,0))
        XCTAssertEqual(line.to,CampusClock.date(2026,12,28,16,0))
        XCTAssertEqual(line.parts.map(\.id),["a","b"])
        XCTAssertEqual(line.parts.map(\.over),[true,false])
        XCTAssertEqual(line.place(now),5.0/7,accuracy:1e-9)
        XCTAssertEqual(line.parts[0].start,(40.0/60)/7,accuracy:1e-9)
        XCTAssertEqual(line.parts[0].end,1.5/7,accuracy:1e-9)
        // One late class still gets six hours, which end with the day.
        let late=try XCTUnwrap(CampusDayLine([entry("a",22,120)],at:CampusClock.date(2026,12,28,22,0),calendar:calendar))
        XCTAssertEqual(late.from,CampusClock.date(2026,12,28,18,0))
        XCTAssertEqual(late.to,CampusClock.date(2026,12,29,0,0))
        XCTAssertEqual(late.parts[0].end,1)
        XCTAssertNil(CampusDayLine([entry("c",9,day:29),entry("d",8,allDay:true)],at:now,calendar:calendar))
    }

    func testTheSharedHoursKeepTheirDistanceToTheEdge() throws {
        let ink=try CardMotionTests.ink(InkOverlapFace.sample(active:false).background(InkColor.hex(CardLook.ground)))
        XCTAssertEqual(ink.minX,CardLook.inset,accuracy:2)
        XCTAssertEqual(WidgetSize.width-ink.maxX,CardLook.inset,accuracy:2)
        XCTAssertEqual(WidgetSize.wide.height-ink.maxY,CardLook.inset,accuracy:2)
    }

    /// The mark is one line for a moment and has two edges for a time that was found, so it can travel between both.
    func testTheMarkOfTheSharedHoursStandsWhereItsTimeIs() throws {
        let pair=OverlapPair(["overlap.a":"Europe/Istanbul","overlap.b":"Europe/London"])
        // At 11:30 in Istanbul, London is still half an hour from opening.
        let moment=CampusClock.date(2026,12,29,11,30)
        let day=OverlapDay(pair:pair,at:moment),width=Double(OverlapRibbon.size.width)
        func ribbon(_ slot:DateInterval?) -> OverlapRibbon {
            OverlapRibbon(day:day,date:moment,selection:slot,sample:false,pulse:0,emphasis:false,note:nil,run:1)
        }
        let mark=ribbon(nil)
        XCTAssertEqual(mark.left,mark.right)
        XCTAssertEqual(mark.left,day.fraction(moment)*width,accuracy:0.01)
        let slot=try XCTUnwrap(day.firstSlot(length:60,now:moment)),box=ribbon(slot)
        XCTAssertEqual(slot,DateInterval(start:CampusClock.date(2026,12,29,12,0),duration:3600))
        XCTAssertEqual(box.left,day.fraction(slot.start)*width,accuracy:0.01)
        XCTAssertEqual(box.right-box.left,60/Double(day.minutes.count)*width,accuracy:0.01)

        // At 17:30 in Istanbul only the final half hour fits.
        let late=CampusClock.date(2026,12,29,17,30)
        XCTAssertEqual(day.firstSlot(length:30,now:late),DateInterval(start:late,duration:1800))
        XCTAssertNil(day.firstSlot(length:60,now:late))
    }

    func testTheMarkNeverLeavesItsLine() {
        XCTAssertEqual([-0.1,0,0.5,1,1.05].map {InkLastHour.place($0,in:280)},[0,0,140,280,280])
    }
}
