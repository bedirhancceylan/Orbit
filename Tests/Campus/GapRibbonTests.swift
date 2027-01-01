import SwiftUI
import XCTest
@testable import Desk

final class GapRibbonTests:XCTestCase {
    @MainActor func testCatalogUsesMeasuredGapBetweenNowAndTheNextClass() throws {
        let plan=GapCatalogArtwork.example
        let calendar=Calendar(identifier:.gregorian)
        let slot=try XCTUnwrap(plan.slot),busy=try XCTUnwrap(plan.busy.first)
        XCTAssertEqual(calendar.component(.second,from:plan.now),3)
        XCTAssertEqual(calendar.component(.minute,from:slot.end),12)
        XCTAssertEqual(calendar.component(.hour,from:slot.end),15)
        XCTAssertEqual(busy.start.timeIntervalSince(slot.end),120)
        XCTAssertEqual(plan.fullMinutes,52)
        XCTAssertTrue(plan.needsNowLabel)
        XCTAssertTrue(plan.canStart(25))
        XCTAssertEqual(plan.limits.reasons,[.calendar])
    }

    @MainActor func testNovaKeepsTheInsetOfEveryCard() throws {
        try CardInk.check(GapCatalogArtwork().environment(\.colorScheme,.dark),"Nova")
    }

    /// Only across noon and midnight do two neighbours both name their half of the day. That is the tightest row.
    @MainActor func testTwelveHourLabelsKeepTheInsetAndStayApart() throws {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone = .autoupdatingCurrent
        for english in [false,true] {
            OrbitLanguage.snapshot=OrbitFormat(choice:english ? .english:.turkish,region:Locale(identifier:english ? "en_US":"tr_TR"))
            for hour in [11,14,23] {
                let origin=try XCTUnwrap(calendar.date(from:DateComponents(year:2026,month:12,day:30,hour:hour,minute:48)))
                let row=GapHourRow(origin:origin,colors:GapPalette(dark:true),twelveHour:true).position(x:160,y:84)
                let ink=try CardInk.bounds(row),name="\(english ? "en":"tr") \(hour)"
                XCTAssertEqual(ink.minX,CardLook.inset,accuracy:1.5,name+" left")
                XCTAssertEqual(WidgetSize.width-ink.maxX,CardLook.inset,accuracy:1.5,name+" right")
                // The first label ends before the second one begins, which stands around 90.
                let gap=try Self.gap(row,between:50,and:80)
                XCTAssertGreaterThanOrEqual(gap,3,name+" first two labels")
            }
        }
    }
    /// The widest empty strip between two places of the card, in points.
    @MainActor private static func gap<V:View>(_ view:V,between left:Int,and right:Int) throws->Double {
        let picture=try CardSheetTests.image(view.background(InkColor.hex(CardLook.ground)),WidgetSize.wide.size,scale:2,settle:0.3)
        var widest=0,run=0
        for x in left*2..<right*2 {
            let empty=(0..<picture.pixelsHigh).allSatisfy { y in
                guard let pixel=picture.colorAt(x:x,y:y)?.usingColorSpace(.deviceRGB) else {return true}
                return max(pixel.redComponent,pixel.greenComponent,pixel.blueComponent)<=0.22
            }
            run=empty ? run+1:0
            widest=max(widest,run)
        }
        return Double(widest)/2
    }

    func testB17FloorBeforeSelectionLimitWithoutMovingTheEndpoint() throws {
        let base=Date(timeIntervalSinceReferenceDate:19*60)
        let limit=base+53*60
        let event=CampusEvent(title:"",start:limit+120,end:limit+240)
        for (fraction,full,now) in [(0.0,53,false),(0.001,52,true),(3.0,52,true),(59.0,52,true),(60.0,52,false)] {
            let plan=GapPlan(at:base+fraction,events:[event])
            let slot=try XCTUnwrap(plan.slot)
            XCTAssertEqual(slot.start,base+fraction)
            XCTAssertEqual(slot.end,limit)
            XCTAssertEqual(plan.fullMinutes,full)
            XCTAssertEqual(plan.needsNowLabel,now)
            XCTAssertTrue(plan.canStart(full))
            XCTAssertFalse(plan.canStart(full+1))
        }
        let plan=GapPlan(at:base,events:[])
        XCTAssertEqual(plan.fullMinutes,240)
        XCTAssertEqual(plan.capacity,150)
        let blocked=GapPlan(at:limit+120,events:[event],departure:limit)
        XCTAssertEqual(blocked.fullMinutes,0)
        XCTAssertNil(blocked.slot)
    }

    @MainActor func testB18AxisAndWidthAreAbsoluteAtDisplayScales() async {
        XCTAssertEqual(OrbitGapRibbon.offsets.map(OrbitGapRibbon.x),[0,70,140,210,280])
        for (seconds,expected) in [(300.0,35.0/6),(1500.0,175.0/6),(5400.0,105.0),(9000.0,175.0),(14400.0,280.0)] {
            let width=OrbitGapRibbon.x(seconds)
            XCTAssertEqual(width,expected,accuracy:0.000_001)
            for scale in [1.0,2.0] {
                XCTAssertLessThanOrEqual(abs((width*scale).rounded()-expected*scale),1)
            }
        }
    }

    /// The needle gets a new goal half way. It keeps its place and its speed, so it neither jumps nor stops.
    func testTheNeedleTakesANewGoalOnItsWay() {
        let first=GapTravel.next(nil,from:0.2,to:0.5,at:10)
        XCTAssertEqual(first.value(at:10),0.2,accuracy:1e-9)
        XCTAssertEqual(first.value(at:10.49),0.5,accuracy:0.002)
        XCTAssertEqual(first.value(at:11),0.5)
        // It goes at once and passes its goal by a little.
        XCTAssertGreaterThan(first.value(at:10.1),0.3)
        XCTAssertLessThan((0...50).map {first.value(at:10+Double($0)/100)}.max() ?? 1,0.505)
        for moment in [10.05,10.12,10.3] {
            let second=GapTravel.next(first,from:0.9,to:0.1,at:moment),step=1e-5
            XCTAssertEqual(second.value(at:moment),first.value(at:moment),accuracy:1e-9)
            XCTAssertEqual((second.value(at:moment+step)-second.value(at:moment))/step,
                           (first.value(at:moment)-first.value(at:moment-step))/step,accuracy:0.02)
            XCTAssertEqual(second.value(at:moment+1),0.1)
        }
        XCTAssertEqual(GapTravel.next(first,from:0.5,to:0.7,at:12).from,0.5,"A rested needle starts where it stands")
    }

    /// Every gesture ends in less than half a second, in the picture that the band has at rest.
    func testEveryGestureEndsAtRest() {
        var moving=GapGestures()
        XCTAssertNil(moving.last)
        moving.arrive=5;moving.launch=5.1;moving.close=5.2;moving.sweep=5.3
        XCTAssertEqual(moving.last,5.3)
        let end=moving.moment(at:5.3+GapGestures.length)
        for unit in stride(from:0.0,through:1,by:0.1) {
            XCTAssertEqual(end.height(unit:unit,way:unit),1,accuracy:1e-6)
            XCTAssertEqual(end.opacity(unit:unit),1,accuracy:1e-6)
            XCTAssertEqual(end.closed(unit:unit),1,accuracy:1e-6)
        }
        XCTAssertEqual(end.front(),1,accuracy:1e-6)
        // It grows from the left, never from nothing, and closes from both ends.
        let early=moving.moment(at:5.06)
        XCTAssertGreaterThan(early.height(unit:0,way:0),early.height(unit:0.5,way:0.5))
        XCTAssertGreaterThanOrEqual(early.height(unit:1,way:1),0.2)
        let closing=moving.moment(at:5.28)
        XCTAssertGreaterThan(closing.closed(unit:0),closing.closed(unit:0.5))
        XCTAssertEqual(closing.closed(unit:0),closing.closed(unit:1),accuracy:1e-9)
        moving.settle(at:5.65)
        XCTAssertNil(moving.arrive);XCTAssertNil(moving.launch);XCTAssertNotNil(moving.close);XCTAssertNotNil(moving.sweep)
        moving.settle(at:6)
        XCTAssertNil(moving.last)
    }

    /// One more minute moves no bar. Only the last one grows, and it is whole before the next begins.
    func testBarsKeepTheirPlacesWhileTheTimeChanges() {
        let short=OrbitGapRibbon.bars(from:0,to:OrbitGapRibbon.x(1500)),long=OrbitGapRibbon.bars(from:0,to:OrbitGapRibbon.x(1560))
        for (a,b) in zip(short,long) {XCTAssertEqual(a.center,b.center)}
        for list in [short,long] {
            XCTAssertTrue(list.dropLast().allSatisfy {$0.cover==1})
            XCTAssertTrue(list.allSatisfy {$0.cover>0 && $0.cover<=1 && (0...1).contains($0.unit)})
        }
        XCTAssertEqual(OrbitGapRibbon.bars(from:0,to:280).count,62)
        XCTAssertTrue(OrbitGapRibbon.bars(from:40,to:40).isEmpty)
        XCTAssertNotEqual(OrbitGapRibbon.worked(CardLook.accent),CardLook.accent)
    }

    /// Above an hour the card and VoiceOver say hours and minutes.
    @MainActor func testLongTimesAreSaidInHoursAndMinutes() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        for (minutes,turkish,english) in [(25,"25 dk","25 min"),(60,"60 dk","60 min"),(61,"1 sa 1 dk","1 h 1 min"),(90,"1 sa 30 dk","1 h 30 min"),
                                          (150,"2 sa 30 dk","2 h 30 min"),(240,"4 saat","4 h")] {
            OrbitLanguage.english=false
            XCTAssertEqual(GapLead.length(minutes),turkish)
            XCTAssertEqual(GapLead.free(minutes),turkish+" boş")
            OrbitLanguage.english=true
            XCTAssertEqual(GapLead.length(minutes),english)
            XCTAssertEqual(GapLead.free(minutes),english+" free")
        }
        XCTAssertEqual(GapLead.choices(GapPlan.longest),[5,15,25,50,90,150])
        XCTAssertEqual(GapLead.choices(100),[5,15,25,50,90])
        XCTAssertEqual(GapLead.choices(18),[5,15])
        XCTAssertEqual(GapLead.choices(0),[])
    }

    /// The longest time fits into the band and leaves room to see what comes after it.
    func testTheBandReachesBeyondTheLongestTime() {
        XCTAssertEqual(OrbitGapRibbon.offsets.last,GapPlan.horizon)
        XCTAssertEqual(GapPlan.mark*4,GapPlan.horizon)
        XCTAssertLessThan(Double(GapPlan.longest*60),GapPlan.horizon)
        XCTAssertEqual(OrbitGapRibbon.bars(from:0,to:OrbitGapRibbon.x(GapPlan.horizon)).count,62,"Bars have a width in points and not in minutes")
    }

    func testB19StrokePhaseAndSpeedMeetAcrossCyclesAndFreezeWithoutCatchup() {
        XCTAssertTrue((3.2...4).contains(GapWave.period))
        for u in stride(from:0.05,through:0.95,by:0.10) {
            for ready in [true,false] {
                func h(_ phase:Double)->Double {
                    OrbitGapRibbon.halfHeight(at:u,phase:phase,ready:ready)
                }
                XCTAssertEqual(h(0),h(1),accuracy:0.000_001)
                let eps=0.000_001
                XCTAssertEqual((h(eps)-h(-eps))/(2*eps),(h(1+eps)-h(1-eps))/(2*eps),accuracy:0.000_001)
                for phase in stride(from:0.0,through:1.0,by:0.01) {
                    let delta=2*(h(phase)-8-7*sin(u * .pi))
                    XCTAssertLessThanOrEqual(abs(delta),1.5)
                }
            }
        }
        var clock=GapWave()
        clock.drive(at:2,playing:true)
        clock.drive(at:13,playing:false,brake:true)
        XCTAssertEqual(clock.seconds(at:13),11,accuracy:0.000_001)
        XCTAssertEqual(clock.seconds(at:13.12),11.06,accuracy:0.000_001)
        XCTAssertEqual(clock.seconds(at:50),11.06,accuracy:0.000_001)
        clock.drive(at:50,playing:true)
        XCTAssertEqual(clock.seconds(at:51),12.06,accuracy:0.000_001)
        clock.drive(at:51,playing:false)
        clock.drive(at:3600,playing:true)
        XCTAssertEqual(clock.seconds(at:3600),12.06,accuracy:0.000_001)
    }

    func testB04LocalEditIsIndependentOfClockPreferenceAndRequiresOvernightConsent() throws {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=TimeZone(secondsFromGMT:0)!
        let base=Date(timeIntervalSince1970:23*3600+15*60)
        var draft=GapBusyDraft(at:base,format:OrbitFormat(choice:.english),calendar:calendar)
        XCTAssertEqual(draft.instant(true),base+900)
        XCTAssertEqual(draft.instant(false),base+2700)
        draft.starts="11:50 PM"
        draft.ends="12:20 AM"
        draft.nextDay=false
        XCTAssertNil(draft.interval)
        draft.nextDay=true
        XCTAssertEqual(draft.interval?.duration,1800)
        draft.shift(1,start:true)
        XCTAssertEqual(draft.interval?.duration,1740)
        draft.starts="ÖS 11:50"
        draft.ends="ÖÖ 12:20"
        XCTAssertEqual(draft.interval?.duration,1800)
        for text in ["24:00","12:60","1:3","14:20 PM","00:30 AM","22:40x",""] {
            XCTAssertNil(GapBusyDraft.minute(text))
        }
    }

    func testPresetLengthMovesTheEndToTheRightDay() throws {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone=TimeZone(secondsFromGMT:0)!
        for (minute,first,second) in [(23*60+10,60,15),(22*60+45,30,60)] {
            let base=Date(timeIntervalSince1970:Double(minute*60))
            var draft=GapBusyDraft(at:base,format:OrbitFormat(choice:.english),calendar:calendar)
            for length in [first,second,30] {
                draft.setLength(length)
                XCTAssertEqual(draft.interval?.duration,Double(length*60))
                XCTAssertEqual(draft.length,length)
            }
        }
    }
}
