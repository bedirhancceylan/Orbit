import AppKit
import SwiftUI
import XCTest
@testable import Desk

final class ReelTests: XCTestCase {
    private let zero=Date(timeIntervalSince1970:10_000)
    private func t(_ seconds: Double) -> Date {zero.addingTimeInterval(seconds)}
    private func sample(_ elapsed:Double?=76,playing:Bool=false,id:String="one",duration:Double?=200,
                        source:PersonalMusicSource = .apple,at seconds:Double=0) -> PersonalMusicTrack {
        .init(source:source,title:"Sunlit",artist:"Mira West",playing:playing,elapsed:elapsed,
              duration:duration,sampled:t(seconds),id:id)
    }
    private func deck(_ song:PersonalMusicTrack, reduced:Bool=false) -> TapeTransport {
        var deck=TapeTransport()
        deck.observe(song,pending:false,rejected:false,visible:true,reduced:reduced,at:zero)
        return deck
    }

    /// Keep the panel off the user's screen and deliver its occlusion changes synchronously.
    private final class ClockPanel: NSPanel {
        var exposed=false {
            didSet { NotificationCenter.default.post(name:NSWindow.didChangeOcclusionStateNotification,object:self) }
        }
        override var occlusionState:NSWindow.OcclusionState { exposed ? [.visible]:[] }
    }

    @MainActor func testClockStopsWhileMountedAndResumesOnlyWhenExposed() throws {
        _=NSApplication.shared
        let rect=NSRect(x:0,y:0,width:10,height:10)
        let panel=ClockPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed=false
        let host=TapeClock.Host(frame:rect)
        host.tick={_ in}
        defer {TapeClock.dismantleNSView(host,coordinator:());panel.contentView=nil;panel.close()}
        panel.contentView=host
        XCTAssertNil(host.link)
        panel.exposed=true
        let first=try XCTUnwrap(host.link)
        panel.exposed=true
        XCTAssertTrue(host.link === first)
        panel.exposed=false
        XCTAssertNil(host.link)
        panel.exposed=true
        let second=try XCTUnwrap(host.link)
        XCTAssertFalse(second === first)
        TapeClock.dismantleNSView(host,coordinator:())
        panel.exposed=true
        XCTAssertNil(host.link)
    }

    /// A running tape repaints its packs a few times in a second and not with every frame.
    @MainActor func testThePacksWaitUntilTheyLookDifferent() {
        func drawing(_ seconds:Double,flowing:Bool)->TapeFrame {TapeDrawing(frame:TapeFrame(seconds:seconds,duration:200),flowing:flowing).settled}
        let second=(0..<60).map {76+Double($0)/60}
        XCTAssertLessThanOrEqual(Set(second.compactMap {drawing($0,flowing:true).seconds}).count,5)
        for seconds in second+[0,0.3,1,199.9] {
            let shown=drawing(seconds,flowing:true).geometry,exact=TapeGeometry(seconds/200)
            XCTAssertEqual(shown.left.radius,exact.left.radius,accuracy:0.06)
            XCTAssertEqual(shown.right.radius,exact.right.radius,accuracy:0.06)
            XCTAssertEqual(drawing(seconds,flowing:false).seconds,seconds)
        }
    }

    func testAnnularAreaAndTangenciesOverEntirePath() {
        let area=Double.pi*(pow(TapeGeometry.rim,2)-pow(TapeGeometry.hub,2))
        for tick in 0...800 {
            let p=Double(tick)/800
            let pair=TapeGeometry(p)
            XCTAssertEqual(pair.left.area/area,1-p,accuracy:1e-11)
            XCTAssertEqual(pair.right.area/area,p,accuracy:1e-11)
            XCTAssertEqual(pair.left.area+pair.right.area,area,accuracy:1e-8)
            if p==0.5 {XCTAssertEqual(pair.left.radius,pair.right.radius)}
            for g in [pair.left,pair.right] {
                let dx=g.bend.x-g.contact.x, dy=g.bend.y-g.contact.y
                XCTAssertEqual(dx*g.normal.x+dy*g.normal.y,0,accuracy:1e-10)
                XCTAssertGreaterThan(dy,0)
                XCTAssertEqual(hypot(g.normal.x,g.normal.y),1,accuracy:1e-10)
                XCTAssertEqual(hypot(g.contact.x-g.center.x,g.contact.y-g.center.y),g.radius,accuracy:1e-10)
                XCTAssertEqual(hypot(g.bend.x-g.guide.x,g.bend.y-g.guide.y),TapeGeometry.wheel,accuracy:1e-10)
                XCTAssertEqual(g.guide.y+TapeGeometry.wheel,TapeGeometry.rail)
            }
        }
        XCTAssertEqual(TapeGeometry(0).right.radius,TapeGeometry.hub)
        XCTAssertEqual(TapeGeometry(1).left.radius,TapeGeometry.hub)
    }

    /// Pulled it is the exact tangent. Without a pull it hangs towards the reel, by little and only between reel and roller.
    func testTheTapeTightensToItsTangent() {
        for p in stride(from:0.0,through:1,by:0.1) {
            let pair=TapeGeometry(p)
            for g in [pair.left,pair.right] {
                func off(_ slack:Double)->Double {
                    let bow=TapeRoute.bow(g,slack)
                    return (bow.x-g.contact.x)*g.normal.x+(bow.y-g.contact.y)*g.normal.y
                }
                XCTAssertEqual(off(0),0,accuracy:1e-9)
                // The tape itself goes half as far as the point that bends it.
                XCTAssertEqual(off(TapeRoute.rest)/2,-TapeRoute.rest,accuracy:1e-9)
            }
            XCTAssertEqual(TapeRoute(geometry:pair,slack:0).path(in:.zero).boundingRect.maxY,TapeGeometry.rail,accuracy:0.01)
        }
    }

    /// Play and pause are one shape with the same place at both ends and at every moment between them.
    func testPlayTurnsIntoPauseInItsPlace() {
        let place=CGRect(x:3,y:5,width:15,height:18)
        func mark(_ bars:Double)->Path {PlayMark(bars:bars).path(in:place)}
        XCTAssertEqual(mark(0).boundingRect,place)
        XCTAssertTrue(mark(0).contains(CGPoint(x:place.midX,y:place.midY)))
        XCTAssertFalse(mark(0).contains(CGPoint(x:place.maxX-1,y:place.minY+2)))
        XCTAssertFalse(mark(1).contains(CGPoint(x:place.midX,y:place.midY)),"Two bars with room between them")
        XCTAssertTrue(mark(1).contains(CGPoint(x:place.maxX-3,y:place.minY+2)))
        for step in 0...20 {
            let box=mark(Double(step)/20).boundingRect
            XCTAssertEqual(box.midY,place.midY,accuracy:1e-6)
            XCTAssertTrue(place.insetBy(dx:-0.01,dy:-0.01).contains(box))
        }
    }

    /// What begins or ends gets every frame of the display. An even turn has no end and takes the frames of a scene.
    func testOnlyABeginningAndAnEndHurry() {
        var view=deck(sample(76,playing:true))
        XCTAssertTrue(view.needsFrames)
        XCTAssertFalse(view.hurries)
        view.step(at:t(1))
        view.observe(sample(77,at:1),pending:false,rejected:false,visible:true,reduced:false,at:t(1))
        XCTAssertTrue(view.hurries,"The reels run out")
        view.step(at:t(1.6));view.step(at:t(1.7))
        XCTAssertFalse(view.hurries)
        view.observe(sample(77,playing:true,at:3),pending:false,rejected:false,visible:true,reduced:false,at:t(3))
        XCTAssertTrue(view.hurries,"The motor starts")
        view.step(at:t(3.5))
        XCTAssertTrue(view.needsFrames)
        XCTAssertFalse(view.hurries)
        view.input(.press(0.9),identity:sample().identity,at:t(4))
        XCTAssertTrue(view.hurries,"A hand winds")
    }

    func testDragReversesAtFirstNegativeDeltaAndReleasesOnce() throws {
        let track=sample(76,playing:true)
        var view=deck(track)
        let before=view.frame
        XCTAssertNil(view.input(.press(76/200),identity:track.identity,at:zero))
        XCTAssertNil(view.input(.drag(140/200),identity:track.identity,at:t(0.03)))
        let high=view.frame
        XCTAssertEqual(high.seconds,140)
        XCTAssertLessThan(high.leftAngle,before.leftAngle)
        XCTAssertNil(view.input(.drag(120/200),identity:track.identity,at:t(0.05)))
        XCTAssertGreaterThan(view.frame.leftAngle,high.leftAngle)
        XCTAssertGreaterThan(view.frame.rightAngle,high.rightAngle)
        XCTAssertLessThan(view.frame.travel,high.travel)
        XCTAssertGreaterThan(view.frame.geometry.left.area,high.geometry.left.area)
        XCTAssertNil(view.input(.drag(42/200),identity:track.identity,at:t(0.07)))
        let held=view.frame
        XCTAssertFalse(view.needsFrames)
        XCTAssertTrue(held.holding)
        view.observe(sample(81,playing:true,at:5),pending:false,rejected:false,visible:true,reduced:false,at:t(5))
        view.step(at:t(6))
        XCTAssertEqual(view.frame,held)
        let command=try XCTUnwrap(view.input(.release(42/200),identity:track.identity,at:t(6)))
        XCTAssertEqual(command.identity,track.identity)
        XCTAssertEqual(command.fraction,0.21)
        XCTAssertNil(view.input(.release(42/200),identity:track.identity,at:t(6.02)))
        XCTAssertFalse(view.frame.holding)
        XCTAssertEqual(view.awaiting,42)
        for pending in [true,false] {
            view.observe(sample(82,playing:true,at:6),pending:pending,rejected:false,visible:true,reduced:false,at:t(6.2))
            XCTAssertEqual(view.frame.seconds,42)
            XCTAssertFalse(view.needsFrames)
        }
        view.observe(sample(42.2,playing:true,at:6.3),pending:false,rejected:false,visible:true,reduced:false,at:t(6.3))
        XCTAssertNil(view.awaiting)
        view.step(at:t(7))
        XCTAssertGreaterThan(try XCTUnwrap(view.frame.seconds),42)
    }

    func testOnlyTheMatchingVerificationCanReleaseALateSeekInReducedMotion() throws {
        let song=sample(76,playing:true)
        var view=deck(song,reduced:true)
        XCTAssertNotNil(view.input(.skip(-34),identity:song.identity,at:zero))
        let late=sample(45,playing:true,at:3)
        for (pending,goal) in [(false,nil),(false,76.0),(true,42.0)] as [(Bool,Double?)] {
            view.observe(late,pending:pending,rejected:false,verifiedSeek:goal,visible:true,reduced:true,at:t(3))
            XCTAssertEqual(view.awaiting,42)
            XCTAssertEqual(view.frame.seconds,42)
            XCTAssertFalse(view.needsSeconds)
        }
        view.observe(late,pending:false,rejected:false,verifiedSeek:42,visible:true,reduced:true,at:t(3))
        XCTAssertNil(view.awaiting)
        XCTAssertTrue(view.needsSeconds)
        XCTAssertFalse(view.needsFrames)
        view.step(at:t(4))
        XCTAssertEqual(try XCTUnwrap(view.frame.seconds),46,accuracy:0.001)
        XCTAssertEqual(view.frame.travel,0)
    }

    func testFirstSecondSpeedRatioAndSpokePhaseBound() {
        var view=deck(sample(4,playing:true))
        for i in 1...180 {
            let start=view.frame
            view.step(at:t(Double(i)/60))
            let after=view.frame
            let dl=start.leftAngle-after.leftAngle,dr=start.rightAngle-after.rightAngle
            XCTAssertGreaterThan(dl,0)
            XCTAssertGreaterThan(dr,dl)
            XCTAssertLessThan(dr,.pi/8)
            XCTAssertEqual(dl*(start.geometry.left.radius+after.geometry.left.radius),
                           dr*(start.geometry.right.radius+after.geometry.right.radius),accuracy:1e-11)
        }
        let id=sample().identity
        view.input(.press(7/200),identity:id,at:t(3))
        for i in 1...90 {
            let start=view.frame
            let p = i.isMultiple(of:2) ? 0.001:0.999
            view.input(.drag(p),identity:id,at:t(3+Double(i)/60))
            XCTAssertLessThan(abs(view.frame.leftAngle-start.leftAngle),.pi/8)
            XCTAssertLessThan(abs(view.frame.rightAngle-start.rightAngle),.pi/8)
            XCTAssertEqual(view.frame.position ?? -1,min(p,199.75/200),accuracy:1e-9)
        }
    }

    func testOppositeKeysUseTheAcceptedPositionDuringTheGlide() throws {
        let paused=sample(42,duration:209)
        var view=deck(paused)
        let forward=try XCTUnwrap(view.input(.skip(5),identity:paused.identity,at:zero))
        XCTAssertEqual(forward.fraction*209,47,accuracy:1e-8)
        view.observe(sample(47,duration:209,at:0.09),pending:false,rejected:false,visible:true,reduced:false,at:t(0.09))
        XCTAssertLessThan(try XCTUnwrap(view.frame.seconds),47)
        let back=try XCTUnwrap(view.input(.skip(-5),identity:paused.identity,at:t(0.1)))
        XCTAssertEqual(back.fraction*209,42,accuracy:1e-8)
    }

    func testKeyboardAndClickGlidesDoNotResumeAPausedPlayer() throws {
        let paused=sample()
        var view=deck(paused)
        XCTAssertFalse(view.needsFrames)
        let seek=try XCTUnwrap(view.input(.skip(5),identity:paused.identity,at:zero))
        XCTAssertEqual(seek.fraction,81/200)
        var previous=76.0
        for i in 1...12 {
            view.step(at:t(Double(i)/60))
            let current=try XCTUnwrap(view.frame.seconds)
            XCTAssertGreaterThanOrEqual(current,previous)
            XCTAssertLessThanOrEqual(current,81)
            previous=current
        }
        XCTAssertEqual(view.frame.seconds,81)
        let stop=view.frame
        view.observe(sample(81,at:0.4),pending:false,rejected:false,visible:true,reduced:false,at:t(0.4))
        view.step(at:t(10))
        XCTAssertEqual(stop,view.frame)
        XCTAssertFalse(view.needsFrames)
        XCTAssertFalse(try XCTUnwrap(view.track).playing)
        let back=try XCTUnwrap(view.input(.skip(-5),identity:paused.identity,at:t(10)))
        XCTAssertEqual(back.fraction,76/200)
        view.step(at:t(10.1))
        XCTAssertGreaterThan(view.frame.rightAngle,stop.rightAngle)
        view.step(at:t(10.2))
        XCTAssertEqual(view.frame.seconds,76)
        view.observe(sample(76,at:11),pending:false,rejected:false,visible:true,reduced:false,at:t(11))
        let stopped=view.frame
        view.observe(sample(76,playing:true,at:12),pending:false,rejected:false,visible:true,reduced:false,at:t(12))
        XCTAssertEqual(view.frame.leftAngle,stopped.leftAngle)
        view.step(at:t(12.05))
        XCTAssertLessThan(view.frame.leftAngle,stopped.leftAngle)
    }

    func testRejectionLoopAndOldTrackCannotCompleteANewGesture() throws {
        let song=sample()
        var view=deck(song)
        XCTAssertNil(view.input(.press(0.1),identity:song.identity,at:zero))
        XCTAssertNotNil(view.input(.release(0.1),identity:song.identity,at:t(0.07)))
        view.step(at:t(0.2))
        XCTAssertGreaterThan(try XCTUnwrap(view.frame.seconds),20,"A long jump winds through the tape")
        view.step(at:t(0.48))
        XCTAssertEqual(view.frame.seconds,20)
        view.observe(song,pending:false,rejected:true,visible:true,reduced:false,at:t(0.5))
        XCTAssertEqual(view.frame.seconds,76)
        XCTAssertNil(view.awaiting)
        let next=sample(199,id:"two")
        view.input(.press(0.43),identity:song.identity,at:t(1))
        view.observe(next,pending:false,rejected:false,visible:true,reduced:false,at:t(2))
        XCTAssertNil(view.input(.release(0.44),identity:song.identity,at:t(2.1)))
        XCTAssertEqual(view.frame.seconds,199)
        let loop=sample(0.4,id:"two")
        view.observe(loop,pending:false,rejected:false,visible:true,reduced:false,at:t(3))
        XCTAssertFalse(view.needsFrames)
        XCTAssertEqual(view.frame.seconds,0.4)
        XCTAssertEqual(view.frame.leftAngle,0)
    }

    func testReducedMotionSuspensionAndNoFakeTimeForLiveStreams() throws {
        let active=sample(76,playing:true)
        var view=deck(active,reduced:true)
        XCTAssertFalse(view.needsFrames)
        XCTAssertTrue(view.needsSeconds)
        view.step(at:t(1))
        XCTAssertEqual(view.frame.seconds,77)
        view.input(.press(0.9),identity:active.identity,at:t(1.03))
        XCTAssertEqual(view.frame.seconds,180)
        XCTAssertEqual(view.frame.leftAngle,0)
        XCTAssertEqual(view.frame.travel,0)
        XCTAssertFalse(view.needsSeconds)
        view.observe(active,pending:false,rejected:false,visible:false,reduced:false,at:t(2))
        let frozen=view.frame
        view.step(at:t(5))
        XCTAssertEqual(view.frame,frozen)
        XCTAssertFalse(view.needsFrames || view.needsSeconds)
        view.observe(sample(81,playing:true,at:5),pending:false,rejected:false,visible:true,reduced:false,at:t(5))
        XCTAssertEqual(view.frame.seconds,81)
        XCTAssertFalse(view.frame.holding)
        for value in [sample(nil),sample(duration:nil),sample(.infinity),sample(duration:-1)] {
            view.observe(value,pending:false,rejected:false,visible:true,reduced:false,at:t(6))
            XCTAssertNil(view.frame.position)
            XCTAssertFalse(view.needsFrames)
            XCTAssertNil(view.input(.skip(5),identity:value.identity,at:t(6)))
            XCTAssertEqual(view.frame.geometry.left.radius,view.frame.geometry.right.radius)
        }
    }

    func testSourceUnitsEndClampAndCatalogSample() throws {
        let apple=sample(),spotify=sample(duration:200_000,source:.spotify)
        XCTAssertEqual(deck(apple).frame,deck(spotify).frame)
        for value in [apple,spotify] {
            for (requested,expected) in [(-0.1,0.0),(1.2,199.75)] {
                var view=deck(value,reduced:true)
                view.input(.press(requested),identity:value.identity,at:zero)
                let seek=try XCTUnwrap(view.input(.release(requested),identity:value.identity,at:zero))
                XCTAssertEqual(seek.fraction*200,expected,accuracy:1e-8)
                XCTAssertEqual(view.frame.seconds,expected)
            }
        }
        let still=TapeFrame.sample(MusicPresentation.sample)
        let active=TapeFrame.sample(MusicPresentation.sample,turn:0.8)
        XCTAssertEqual(still.seconds,76)
        XCTAssertEqual(still.position ?? 0,76/209,accuracy:1e-9)
        XCTAssertEqual(still.position,active.position)
        XCTAssertLessThan(active.leftAngle,still.leftAngle)
        XCTAssertLessThan(active.rightAngle,still.rightAngle)
    }

    func testOutsideSeekFollowsTheObservedDirectionAndSmallRoundingCannotRewind() throws {
        var view=deck(sample(76,playing:true))
        view.step(at:t(1))
        view.observe(sample(76.6,playing:true,at:1),pending:false,rejected:false,visible:true,reduced:false,at:t(1))
        for i in 1...60 {
            let previous=view.frame.seconds ?? 0
            view.step(at:t(1+Double(i)/60))
            XCTAssertGreaterThanOrEqual(try XCTUnwrap(view.frame.seconds),previous)
        }
        for (i,goal) in [120.0,15.0].enumerated() {
            let date=3+Double(i)
            view.observe(sample(goal,playing:true,at:date),pending:false,rejected:false,visible:true,reduced:false,at:t(date))
            let start=try XCTUnwrap(view.frame.seconds)
            view.step(at:t(date+0.1))
            let progress=try XCTUnwrap(view.frame.seconds)
            XCTAssertTrue((min(start,goal)...max(start,goal)).contains(progress))
            view.step(at:t(date+0.96))
            XCTAssertEqual(try XCTUnwrap(view.frame.seconds),goal+0.96,accuracy:0.001)
            XCTAssertNil(view.awaiting)
        }
    }

    func testReelsRunOutAfterAPauseWhileTheTapeKeepsItsPlace() throws {
        var view=deck(sample(76,playing:true))
        for i in 1...60 {view.step(at:t(Double(i)/60))}
        let playing=view.frame,speed=view.rush
        XCTAssertGreaterThan(speed,0)
        view.observe(sample(77,at:1),pending:false,rejected:false,visible:true,reduced:false,at:t(1))
        XCTAssertTrue(view.needsFrames)
        var last=view.frame,turned=Double.infinity
        for i in 1...26 {
            view.step(at:t(1+Double(i)/60))
            let step=last.leftAngle-view.frame.leftAngle
            XCTAssertGreaterThan(step,0,"Never backwards")
            XCTAssertLessThan(step,turned,"Always slower")
            XCTAssertEqual(view.frame.seconds,77)
            XCTAssertEqual(view.frame.geometry.left.radius,last.geometry.left.radius)
            turned=step
            last=view.frame
        }
        view.step(at:t(1.6))
        view.step(at:t(1.7))
        XCTAssertFalse(view.needsFrames)
        XCTAssertEqual(view.rush,0)
        XCTAssertLessThan(playing.leftAngle-view.frame.leftAngle,0.4)
        // Starting again begins slowly and from the same place.
        let stopped=view.frame
        view.observe(sample(77,playing:true,at:3),pending:false,rejected:false,visible:true,reduced:false,at:t(3))
        XCTAssertEqual(view.frame,stopped)
        view.step(at:t(3+1/60.0))
        let first=stopped.leftAngle-view.frame.leftAngle
        for i in 2...40 {view.step(at:t(3+Double(i)/60))}
        let before=view.frame
        view.step(at:t(3+41/60.0))
        XCTAssertGreaterThan((before.leftAngle-view.frame.leftAngle),first*20)
    }

    func testPausedLongWindClearsBlurOnItsLastFrameInBothDirections() throws {
        for (start,goal) in [(20.0,170.0),(170.0,20.0)] {
            let song=sample(start)
            var view=deck(song)
            view.input(.press(goal/200),identity:song.identity,at:zero)
            XCTAssertNotNil(view.input(.release(goal/200),identity:song.identity,at:zero))
            view.observe(sample(goal,at:0.1),pending:false,rejected:false,visible:true,reduced:false,at:t(0.1))
            XCTAssertNil(view.awaiting)
            var peak=0.0
            // Stop with the display link. An extra tick would hide residual blur.
            for tick in 4...36 {
                guard view.needsFrames else {break}
                view.step(at:t(Double(tick)/30))
                peak=max(peak,view.rush)
            }
            XCTAssertGreaterThan(peak,0.18)
            XCTAssertEqual(try XCTUnwrap(view.frame.seconds),goal,accuracy:0.001)
            XCTAssertFalse(view.needsFrames)
            XCTAssertEqual(view.rush,0)
        }
    }

    func testLongJumpsWindFastAndAFollowingReadDoesNotRestartThem() throws {
        XCTAssertEqual(TapeTransport.winding(5),0.18)
        XCTAssertLessThan(TapeTransport.winding(-60),TapeTransport.winding(120))
        XCTAssertEqual(TapeTransport.winding(4000),0.95)
        var view=deck(sample(20,playing:true))
        view.step(at:t(0.5))
        view.observe(sample(150,playing:true,at:0.5),pending:false,rejected:false,visible:true,reduced:false,at:t(0.5))
        var previous=try XCTUnwrap(view.frame.seconds),fastest=0.0
        for i in 1...60 {
            let date=0.5+Double(i)/60
            if i==20 {view.observe(sample(150+Double(i)/60,playing:true,at:date),pending:false,rejected:false,visible:true,reduced:false,at:t(date))}
            else {view.step(at:t(date))}
            let now=try XCTUnwrap(view.frame.seconds)
            XCTAssertGreaterThan(now,previous)
            fastest=max(fastest,view.rush)
            previous=now
        }
        XCTAssertGreaterThan(fastest,0.9)
        XCTAssertEqual(previous,151,accuracy:0.01)
        let song=sample(20,playing:true)
        var paused=deck(song)
        paused.observe(sample(20),pending:false,rejected:false,visible:true,reduced:true,at:t(0.1))
        XCTAssertFalse(paused.needsFrames,"Reduce Motion has no run-out")
        XCTAssertEqual(paused.frame.leftAngle,0)
    }

    @MainActor func testRealControlCommitsOnceCancelsStaleReleaseAndUsesFiveSecondSteps() throws {
        let track=sample()
        let knob=TapeKnob(frame:CGRect(x:0,y:0,width:210,height:23))
        knob.song=track.identity
        knob.minValue=0
        knob.maxValue=1
        knob.doubleValue=76/200
        var model=deck(track,reduced:true)
        var seeks=[Double]()
        knob.send={ input,id in
            if let seek=model.input(input,identity:id,at:self.zero) {
                let confirmed=seek.fraction*200
                seeks.append(confirmed)
                model.observe(self.sample(confirmed),pending:false,rejected:false,visible:true,reduced:true,at:self.zero)
            }
        }
        func mouse(_ type:NSEvent.EventType,_ time:CGFloat) throws -> NSEvent {
            try XCTUnwrap(NSEvent.mouseEvent(with:type,location:CGPoint(x:time+5,y:11),modifierFlags:[],
                                             timestamp:0,windowNumber:0,context:nil,eventNumber:1,clickCount:1,pressure:1))
        }
        func key(_ code:UInt16) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:0,
                                          context:nil,characters:"",charactersIgnoringModifiers:"",isARepeat:false,keyCode:code))
        }
        knob.keyDown(with:try key(124))
        knob.doubleValue=81/200
        knob.keyDown(with:try key(123))
        XCTAssertEqual(seeks,[81,76])
        XCTAssertEqual(model.track?.playing,false)
        knob.mouseDown(with:try mouse(.leftMouseDown,76))
        for value:CGFloat in [140,120,42] {
            knob.mouseDragged(with:try mouse(.leftMouseDragged,value))
            XCTAssertEqual(model.frame.seconds,Double(value))
            XCTAssertEqual(seeks,[81,76])
        }
        knob.mouseUp(with:try mouse(.leftMouseUp,42))
        XCTAssertEqual(seeks,[81,76,42])
        knob.mouseDown(with:try mouse(.leftMouseDown,42))
        knob.song=sample(id:"different").identity
        knob.mouseUp(with:try mouse(.leftMouseUp,80))
        XCTAssertEqual(seeks,[81,76,42])
        knob.send=nil
    }

    /// A paused tape brings no new second, but another language brings new words.
    @MainActor func testThePausedKnobFollowsTheLanguage() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        let knob=TapeKnob(frame:.zero),paused=TapeFrame(seconds:76,duration:200)
        OrbitLanguage.english=false
        knob.say(paused)
        XCTAssertEqual(knob.accessibilityLabel(),"Parça konumu")
        OrbitLanguage.english=true
        knob.say(paused)
        XCTAssertEqual(knob.accessibilityLabel(),"Playback position")
        XCTAssertEqual(knob.toolTip,"Click or drag · ← / → 5 seconds")
        XCTAssertEqual(knob.doubleValue,0.38,accuracy:1e-9)
    }
}
