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
        for (seconds,expected) in [(300.0,35.0/6),(1500.0,175.0/6),(5400.0,105.0),(9000.0,175.0)] {
            let width=OrbitGapRibbon.x(seconds)
            XCTAssertEqual(OrbitGapRibbon.minutes(forTranslation:width),seconds/60,accuracy:0.000_001)
            XCTAssertEqual(width,expected,accuracy:0.000_001)
            for scale in [1.0,2.0] {
                XCTAssertLessThanOrEqual(abs((width*scale).rounded()-expected*scale),1)
            }
        }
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
