import AppKit
import SwiftUI
import XCTest
@testable import Desk

/// The edges of the three tasks, and where the motions of a finished one lead.
@MainActor final class TaskCardLookTests:XCTestCase {
    private func inBothLanguages(_ check:() throws -> Void) rethrows {
        let previous=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=previous}
        for choice in [OrbitLanguageChoice.turkish,.english] {
            OrbitLanguage.snapshot=OrbitFormat(choice:choice)
            try check()
        }
    }

    func testTheListKeepsItsDistanceToTheEdge() throws {
        try inBothLanguages {
            let size=WidgetSize.square.size
            let face=ThreeFace(tile:Tile(PanelID.three.record(),preview:true)).scaleEffect(WidgetSize.sheetZoom).frame(width:size.width,height:size.height)
                .foregroundStyle(Metrics.white).environment(\.colorScheme,.dark).background(InkColor.hex(CardLook.ground))
            let ink=try CardMotionTests.ink(face,size)
            XCTAssertEqual(ink.minX,CardLook.inset,accuracy:1.5)
            XCTAssertEqual(ink.minY,CardLook.inset,accuracy:1.5)
            XCTAssertEqual(size.width-ink.maxX,CardLook.inset,accuracy:1.5)
            // The last row is as high as the others, so a name of one line ends a little earlier.
            XCTAssertTrue((12...28).contains(size.height-ink.maxY),"\(ink.maxY)")
        }
    }

    func testTheBooksKeepTheirDistanceToTheEdge() throws {
        try inBothLanguages {
            // The corners outside of the card are clear, which the measure would take for ink.
            let ink=try CardMotionTests.ink(InkSurface(state:InkDesign.tasks.sample).background(InkColor.hex(CardLook.ground)))
            XCTAssertEqual(ink.minX,CardLook.inset,accuracy:2)
            XCTAssertEqual(WidgetSize.width-ink.maxX,CardLook.inset,accuracy:2)
        }
    }

    /// The first task leaves. The others close the gap with the books they had, and a new one gets the free cover.
    func testABookKeepsItsCover() {
        let three=InkTaskList.tones([:],["a","b","c"])
        XCTAssertEqual(three,["a":0,"b":1,"c":2])
        let two=InkTaskList.tones(three,["b","c"])
        XCTAssertEqual(two,["b":1,"c":2])
        XCTAssertEqual(InkTaskList.tones(two,["b","c","d"]),["b":1,"c":2,"d":0])
        XCTAssertEqual(InkTaskList.tones(two,["b","c"]),two)
        XCTAssertEqual(Set([InkTask(title:"A",course:"",id:"1"),InkTask(title:"A",course:"",id:"2")].map(\.key)).count,2)
    }

    /// The books rise as a wave and nobody waits on the way down. With less motion they stay.
    func testTheBooksHopOnlyWithMotion() {
        for i in 0..<3 {
            XCTAssertNil(InkTaskList.hop(i,-5,reduced:true))
            XCTAssertNotNil(InkTaskList.hop(i,-5,reduced:false))
            XCTAssertEqual(InkTaskList.hop(i,0,reduced:false),CardLook.motion(.change,reduced:false))
        }
    }

    func testEveryFinishedTaskFillsOneStep() {
        let room=CGRect(x:0,y:0,width:280,height:4),width=(room.width-2*TaskSteps.gap)/3
        func end(_ done:Double,_ run:Double=1) -> CGFloat {TaskSteps(done:done,run:run,count:3).path(in:room).boundingRect.maxX}
        XCTAssertEqual(end(1),width,accuracy:0.01)
        XCTAssertEqual(end(2),2*width+TaskSteps.gap,accuracy:0.01)
        XCTAssertEqual(end(3),room.width,accuracy:0.01)
        // A spring may shoot over its goal. The steps never leave the card.
        XCTAssertEqual(end(3.04),room.width,accuracy:0.01)
        XCTAssertTrue(TaskSteps(done:0,count:3).path(in:room).isEmpty)
        XCTAssertTrue(TaskSteps(done:3,run:0,count:3).path(in:room).isEmpty)
        XCTAssertTrue(TaskSteps(done:0,count:0).path(in:room).isEmpty)
        // Half way the step is half full, and a second change can begin there.
        XCTAssertEqual(end(0.5),width/2,accuracy:0.01)
    }

    func testTheLineRunsFromLeftToRight() {
        let room=CGRect(x:10,y:0,width:100,height:20)
        for share in [-0.1,0,0.25,1,1.1] {
            let part=PartShape(share:share).path(in:room).boundingRect,rest=PartShape(share:share,rest:true).path(in:room).boundingRect
            XCTAssertEqual(part.minX,10,accuracy:0.01)
            XCTAssertEqual(rest.maxX,110,accuracy:0.01)
            XCTAssertEqual(part.maxX,rest.minX,accuracy:0.01,"Both halves meet, so no letter is missing or twice there")
        }
    }

    func testAClockKeepsItsZeros() {
        XCTAssertEqual([1500,1499,61,60,9,0,-3].map {StudyTaskActive.clock($0)},["25:00","24:59","1:01","1:00","0:09","0:00","0:00"])
        XCTAssertEqual(StudyTaskActive.clock(5400),"90:00")
    }
}
