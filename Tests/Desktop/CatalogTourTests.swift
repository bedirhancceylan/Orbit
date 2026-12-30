import XCTest
@testable import Desk

final class CatalogTourTests:XCTestCase {
    func testStaggerBudgetIdleOrderAndNoCatchup() {
        var group=CatalogTour()
        for i in 0..<8 {group.show("\(i)",true)}
        XCTAssertNil(group.advance(at:0))
        group.allow(true,at:0)
        var seen=Set<String>()
        for n in 0...300 {
            let t=Double(n)/100
            let delay=group.advance(at:t)
            if seen.count < group.visible.count || !group.running.isEmpty {XCTAssertNotNil(delay)}
            XCTAssertLessThanOrEqual(group.running.count,3)
            if n==5 {XCTAssertEqual(group.running.count,1)}
            if n==9 {XCTAssertEqual(group.running.count,2)}
            if n==20 {XCTAssertEqual(group.running.count,3)}
            if n==44 {XCTAssertEqual(group.pulse("0",at:t),1,accuracy:0.0001)}
            seen.formUnion(group.running.keys)
        }
        XCTAssertEqual(seen,Set(group.visible))
        XCTAssertTrue(group.running.isEmpty)
        group.interact(nil,at:7)
        XCTAssertNil(group.advance(at:8))
        XCTAssertNil(group.advance(at:13))
        XCTAssertNil(group.advance(at:2000))
        XCTAssertTrue(group.running.isEmpty)
        group.interact("5",at:2000)
        XCTAssertNotNil(group.advance(at:2000))
        XCTAssertEqual(group.running,["5":2000])
        XCTAssertNil(group.advance(at:2001))
        XCTAssertTrue(group.running.isEmpty)
    }
    func testOneSmoothSweepThenNoAutomaticPlayback() {
        var group=CatalogTour()
        group.show("visible",true)
        group.allow(true,at:0)
        XCTAssertTrue((0.8...1.2).contains(CatalogTour.duration))
        _=group.advance(at:0)
        let values=(0...120).map {group.pulse("visible",at:Double($0)*CatalogTour.duration/120)}
        XCTAssertEqual(values[0],0)
        XCTAssertEqual(values[60],1,accuracy:0.00001)
        XCTAssertEqual(values[120],0,accuracy:0.00001)
        XCTAssertTrue(zip(values,values.dropFirst()).allSatisfy {abs($0-$1)<0.027})
        XCTAssertNil(group.advance(at:CatalogTour.duration))
        XCTAssertNil(group.advance(at:3600))
        XCTAssertTrue(group.running.isEmpty)
    }
    func testClosingDuringScrollDoesNotSuppressTheNextVisit() {
        var group=CatalogTour()
        group.allow(true,at:0)
        group.show("visible",true)
        group.scroll(true,at:0.1)
        group.allow(false,at:0.2)
        XCTAssertNil(group.advance(at:61))
        group.allow(true,at:62)
        _=group.advance(at:62)
        XCTAssertEqual(group.running["visible"],62)
    }
    func testHalfVisibleScrollSelectionAndCancellation() {
        var group=CatalogTour()
        group.allow(true,at:0)
        for i in 0..<5 {group.show("\(i)",true)}
        for time in [0.0,0.08,0.16] {_=group.advance(at:time)}
        group.interact("4",at:0.18)
        XCTAssertEqual(group.running.count,3)
        XCTAssertEqual(group.running["4"],0.18)
        group.show("4",false)
        XCTAssertNil(group.running["4"])
        group.scroll(true,at:0.19)
        XCTAssertNil(group.advance(at:1))
        XCTAssertTrue(group.running.isEmpty)
        for key in group.visible {group.show(key,false)}
        group.show("next",true)
        group.scroll(false,at:2)
        _=group.advance(at:2.119)
        XCTAssertTrue(group.running.isEmpty)
        _=group.advance(at:2.121)
        XCTAssertEqual(Set(group.running.keys),["next"])
        group.allow(false,at:2.15)
        XCTAssertTrue(group.running.isEmpty)
        XCTAssertNil(group.advance(at:62.15))
        group.allow(true,at:63)
        group.show("next",false)
        XCTAssertNil(group.advance(at:63.1))
    }
    @MainActor func testNoVisualTaskWhenCoveredOrReduced() {
        let group=CatalogConductor()
        let lamps=(0..<8).map{_ in CatalogLight()}
        for (n,lamp) in lamps.enumerated() {group.show(String(n),lamp,true)}
        XCTAssertFalse(group.pending)
        group.allow(true)
        XCTAssertTrue(group.pending)
        group.scroll(true)
        XCTAssertFalse(group.pending)
        group.scroll(false)
        XCTAssertTrue(group.pending)
        group.allow(false)
        XCTAssertFalse(group.pending)
        XCTAssertEqual(group.playing,0)
        XCTAssertTrue(lamps.allSatisfy{$0.pulse==0})
    }
}
