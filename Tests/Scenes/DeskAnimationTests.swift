import XCTest
import ScreenCaptureKit
@testable import Desk

final class DeskAnimationTests:XCTestCase {
    func testProjectedVideoFitsPortraitUltrawideAndLandscapeWithoutCropping() {
        for size in [CGSize(width:6016,height:3384),CGSize(width:2560,height:1080),
                     CGSize(width:722,height:1080),CGSize(width:100,height:100)] {
            let fit = DeskProjection.fit(size)
            XCTAssertEqual(fit.midX,50,accuracy:0.001)
            XCTAssertEqual(fit.midY,34,accuracy:0.001)
            XCTAssertTrue(DeskProjection.screen.insetBy(dx:-0.00001,dy:-0.00001).contains(fit))
            XCTAssertEqual(fit.width/fit.height,size.width/size.height,accuracy:0.0001)
        }
        XCTAssertEqual(DeskProjection.fit(.zero),.zero)
        XCTAssertEqual(DeskProjection.fit(.init(width:CGFloat.nan,height:700)),.zero)
        XCTAssertEqual(DeskProjection.fit(.init(width:400,height:CGFloat.infinity)),.zero)
    }

    func testCaptureBudgetAndSilentConfiguration() throws {
        for size in [CGSize(width:6016,height:3384),CGSize(width:5120,height:1440),CGSize(width:720,height:1200)] {
            for light in [false,true] {
                let options = try XCTUnwrap(DeskProjection.configuration(for:size,economize:light))
                XCTAssertFalse(options.capturesAudio)
                XCTAssertFalse(options.captureMicrophone)
                XCTAssertLessThanOrEqual(options.width,376)
                XCTAssertLessThanOrEqual(options.height,248)
                XCTAssertEqual(options.queueDepth,3)
                XCTAssertTrue(options.preservesAspectRatio)
                XCTAssertEqual(options.minimumFrameInterval.timescale, light ? 3 : 8)
            }
        }
        XCTAssertNil(DeskProjection.configuration(for:.zero,economize:false))
    }

    func testDisplayMaskTracksNegativeOriginExternalMonitorAndWidgetScale() throws {
        let video = DeskProjection.fit(.init(width:1440,height:900))
        let secondary = CGRect(x:-1440,y:-200,width:1440,height:900)
        let window = CGRect(x:-1100,y:426,width:504,height:504)
        let mask = try XCTUnwrap(DeskProjection.mask(window:window,display:secondary,primaryTop:900,video:video))
        let lid = DeskProjection.screen.applying(DeskProjection.lid)
        let x = 340 + lid.midX*2
        let y = 170 + lid.midY*2
        XCTAssertEqual(mask.midX,video.minX + x*video.width/1440,accuracy:0.001)
        XCTAssertEqual(mask.midY,video.minY + y*video.height/900,accuracy:0.001)
        XCTAssertGreaterThan(mask.width,lid.width*2*video.width/1440)
        XCTAssertNil(DeskProjection.mask(window:window,display:.init(x:0,y:0,width:1440,height:900),primaryTop:900,video:video))
        XCTAssertNil(DeskProjection.mask(window:window,display:.zero,primaryTop:900,video:video))
    }

    func testCoffeeCurlsUpwardAndBreezeLeavesTheRimStill() {
        for i in 0..<3 {
            for tick in stride(from:0,through:120,by:3) {
                let time = Double(tick)/4
                for breeze in [-8.0,0.0,8.0] {
                    var previousY = 84.0
                    for step in 0...24 {
                        let point = CoffeeVapour.point(height:Double(step)/24,strand:i,time:time,breeze:breeze)
                        XCTAssertTrue((0...64).contains(point.x))
                        XCTAssertTrue((0...84).contains(point.y))
                        XCTAssertLessThan(point.y,previousY)
                        previousY = point.y
                    }
                    let rim = CoffeeVapour.point(height:0,strand:i,time:time,breeze:breeze)
                    XCTAssertEqual(rim,CoffeeVapour.point(height:0,strand:i,time:time,breeze:0))
                }
            }
        }
        XCTAssertNotEqual(CoffeeVapour.point(height:0.5,strand:1,time:3,breeze:0),
                          CoffeeVapour.point(height:0.5,strand:1,time:4,breeze:0))
    }

    @MainActor func testNoHostCannotAcquireOrRetainPixels() async {
        let session = DeskMirrorSession()
        XCTAssertFalse(session.inUse)
        XCTAssertNil(session.lcd.picture)
        session.choose()
        XCTAssertFalse(session.inUse)
        XCTAssertNotNil(session.message)
        XCTAssertNil(DeskMirrorSession.owner)
        session.stop()
        session.stop()
        session.dismissMessage()
        XCTAssertNil(session.message)
        XCTAssertNil(session.lcd.picture)
    }
}
