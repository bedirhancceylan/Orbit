import XCTest
import QuartzCore
@testable import Desk

final class InkReadingTests:XCTestCase {
    @MainActor func testVinylKeepsItsPhaseWhilePausedAndResumesWithoutCatchingUp() {
        let disc=CALayer()
        let start=CACurrentMediaTime()
        let atPause=disc.convertTime(start+0.7,from:nil)
        InkRecordTransport.setPlaying(false,on:disc,now:start+0.7)
        InkRecordTransport.setPlaying(false,on:disc,now:start+1.9)
        XCTAssertEqual(disc.convertTime(start+120,from:nil),atPause,accuracy:0.00001)
        InkRecordTransport.setPlaying(true,on:disc,now:start+120)
        InkRecordTransport.setPlaying(true,on:disc,now:start+121)
        XCTAssertEqual(disc.convertTime(start+122,from:nil),atPause+2,accuracy:0.00001)
    }

    @MainActor func testDiscreteSamplesNeverRequestPerpetualAnimation() {
        XCTAssertFalse(InkDesign.shuttle.sample.moves)
        XCTAssertFalse(InkDesign.limits.sample.moves)
        var reading=InkQuota(label:"5h",remaining:46.5,renewal:nil)
        XCTAssertEqual(reading.readableFraction,0.465)
        reading.refreshing=true
        XCTAssertNil(reading.readableFraction)
        reading.refreshing=false
        for x:Double? in [nil,Double.nan,Double.infinity,-1,101] {
            reading.remaining=x
            XCTAssertNil(reading.readableFraction)
        }
        reading.remaining=0
        XCTAssertEqual(reading.readableFraction,0)
        reading.remaining=100
        XCTAssertEqual(reading.readableFraction,1)
    }
}
