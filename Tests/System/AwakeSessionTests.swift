import AppKit
import IOKit.pwr_mgt
import XCTest
@testable import Desk

/// Isolated power assertions. No system sleep or wake requests are issued.
private final class AwakeFixture {
    var instant = Date(timeIntervalSinceReferenceDate: 700_000_000)
    var deny = false
    var acquired = [(seconds:TimeInterval,display:Bool)]()
    var released = [IOPMAssertionID]()
    var events = [String]()
    let notifications = NotificationCenter()

    func lease() -> IdleSleepLease {
        let driver = IdleSleepDriver(acquire: { [self] seconds, display in
            acquired.append((seconds,display))
            if deny { events.append("denied"); return nil }
            let id = IOPMAssertionID(acquired.count)
            events.append("acquire \(id)")
            return id
        }, release: { [self] id in
            events.append("release \(id)")
            released.append(id)
        })
        return IdleSleepLease(driver:driver,center:notifications)
    }

    func meter(client: UUID = UUID(), preview:Bool = false) -> MeterWake {
        let meter = MeterWake(lease:lease(),now:{ self.instant })
        meter.attach(client,live:true,example:true,preview:preview)
        return meter
    }

    func sleep() {
        notifications.post(name:NSWorkspace.willSleepNotification,object:nil)
    }
}

final class AwakeSessionTests: XCTestCase {
    @MainActor func testEditorBoundariesAndNoSilentClamping() {
        XCTAssertEqual(MeterWake.minutes(" 1 "),1)
        XCTAssertEqual(MeterWake.minutes("720"),720)
        for text in ["","0","721","-3","30.5","4 dk",String(repeating:"9",count:60)] {
            XCTAssertNil(MeterWake.minutes(text),text)
        }
        let fixture=AwakeFixture(), meter=fixture.meter()
        for value in [0,721,Int.min,Int.max] { meter.begin(minutes:value,live:true) }
        XCTAssertTrue(fixture.acquired.isEmpty)
        XCTAssertNil(meter.end)
    }

    @MainActor func testNoRequestForPreviewCancelledConfirmationOrDetachedClient() {
        let fixture=AwakeFixture()
        let preview=fixture.meter(preview:true)
        preview.begin(minutes:30,live:true)
        preview.extend(by:15)
        XCTAssertNil(preview.end)
        let host=UUID(), meter=fixture.meter(client:host)
        XCTAssertNil(meter.end)
        meter.detach(host)
        meter.begin(minutes:30,live:true)
        XCTAssertTrue(fixture.acquired.isEmpty)
        XCTAssertTrue(fixture.released.isEmpty)
    }

    @MainActor func testOneMinuteExpiresOnceAndSharedHostCanLeave() {
        let fixture=AwakeFixture(), host=UUID(), other=UUID()
        let meter=fixture.meter(client:host)
        meter.attach(other,live:true,example:false,preview:false)
        meter.begin(minutes:1,live:true)
        XCTAssertEqual(fixture.acquired.map(\.seconds),[60])
        XCTAssertEqual(fixture.acquired.map(\.display),[false])
        XCTAssertEqual(meter.remaining,"01:00")
        meter.detach(other)
        fixture.instant.addTimeInterval(30)
        meter.refresh()
        XCTAssertEqual(meter.remaining,"00:30")
        XCTAssertEqual(meter.fraction,0.5,accuracy:0.001)
        XCTAssertTrue(fixture.released.isEmpty)
        fixture.instant.addTimeInterval(30)
        meter.refresh()
        XCTAssertNil(meter.end)
        XCTAssertEqual(meter.fraction,0)
        meter.detach(host)
        meter.stop()
        XCTAssertEqual(fixture.released,[1])
    }

    @MainActor func testExtensionIncludesElapsedTimeAndAcquiresBeforeRelease() throws {
        let fixture=AwakeFixture(), meter=fixture.meter()
        meter.begin(minutes:30,live:true)
        let original = try XCTUnwrap(meter.end)
        fixture.instant.addTimeInterval(450)
        meter.refresh()
        XCTAssertEqual(meter.remaining,"22:30")
        XCTAssertEqual(meter.extraMinutes,15)
        meter.extend(by:15)
        XCTAssertEqual(meter.end,original.addingTimeInterval(900))
        XCTAssertEqual(meter.remaining,"37:30")
        XCTAssertEqual(meter.fraction,2250/2700.0,accuracy:0.0001)
        XCTAssertEqual(fixture.acquired.map(\.seconds),[1800,2250])
        XCTAssertEqual(fixture.events,["acquire 1","acquire 2","release 1"])
        meter.stop()
        XCTAssertEqual(fixture.released,[1,2])
    }

    @MainActor func testCapacityCountsFromOriginalStartAndRejectsStaleOffer() {
        let fixture=AwakeFixture(), meter=fixture.meter()
        meter.begin(minutes:719,live:true)
        fixture.instant.addTimeInterval(3600)
        meter.refresh()
        XCTAssertEqual(meter.extraMinutes,1)
        meter.extend(by:15)
        XCTAssertEqual(fixture.acquired.count,1)
        meter.extend(by:1)
        XCTAssertEqual(meter.extraMinutes,0)
        XCTAssertEqual(meter.total,720*60)
        XCTAssertEqual(meter.remaining,"11:00:00")
        meter.extend(by:1)
        XCTAssertEqual(fixture.acquired.count,2)
        meter.stop()
        meter.begin(minutes:720,live:true)
        XCTAssertEqual(meter.extraMinutes,0)
        XCTAssertEqual(meter.remaining,"12:00:00")
    }

    @MainActor func testFailureDoesNotStartAndExtensionFailurePreservesOriginal() throws {
        let fixture=AwakeFixture(), meter=fixture.meter()
        fixture.deny=true
        meter.begin(minutes:30,live:true)
        XCTAssertTrue(meter.failure)
        XCTAssertNil(meter.end)
        XCTAssertEqual(meter.fraction,0)
        fixture.deny=false
        meter.begin(minutes:30,live:true)
        XCTAssertFalse(meter.failure)
        let original=try XCTUnwrap(meter.end)
        let remaining=meter.remaining
        fixture.deny=true
        meter.extend(by:15)
        XCTAssertTrue(meter.failure)
        XCTAssertEqual(meter.end,original)
        XCTAssertEqual(meter.remaining,remaining)
        XCTAssertEqual(meter.total,1800)
        XCTAssertTrue(fixture.released.isEmpty)
        fixture.instant=original
        meter.extend(by:15)
        XCTAssertNil(meter.end)
        XCTAssertEqual(fixture.released,[2])
        XCTAssertEqual(fixture.acquired.count,3)
    }

    @MainActor func testToolSharesNeitherTokenNorDisplayPreferenceAndSleepClearsBoth() {
        let fixture=AwakeFixture(), meter=fixture.meter()
        let tool=WorkAssertion(lease:fixture.lease())
        meter.begin(minutes:15,live:true)
        tool.minutes=0
        tool.display=true
        tool.start()
        XCTAssertTrue(tool.active)
        XCTAssertNil(tool.end)
        XCTAssertEqual(fixture.acquired.map(\.seconds),[900,0])
        XCTAssertEqual(fixture.acquired.map(\.display),[false,true])
        tool.stop()
        XCTAssertNotNil(meter.end)
        XCTAssertEqual(fixture.released,[2])
        tool.minutes=120
        tool.start()
        XCTAssertNotNil(tool.end)
        fixture.sleep()
        XCTAssertNil(meter.end)
        XCTAssertFalse(tool.active)
        XCTAssertNil(tool.end)
        XCTAssertEqual(fixture.released.sorted(),[1,2,3])
        fixture.sleep()
        XCTAssertEqual(fixture.released.count,3)
        XCTAssertEqual(fixture.acquired.count,3)
    }

    @MainActor func testToolChoicesDenialRemovalAndRelaunch() {
        XCTAssertEqual(WorkAssertion.choices,[15,30,60,120,300,0])
        let fixture=AwakeFixture()
        fixture.deny=true
        var tool: WorkAssertion?=WorkAssertion(lease:fixture.lease())
        tool?.start()
        XCTAssertTrue(tool?.failed == true)
        XCTAssertTrue(tool?.active == false)
        XCTAssertNil(tool?.end)
        fixture.deny=false
        tool?.start()
        tool?.start()
        XCTAssertTrue(tool?.active == true)
        XCTAssertEqual(fixture.acquired.count,2)
        tool=nil
        XCTAssertEqual(fixture.released,[2])
        let fresh=WorkAssertion(lease:fixture.lease())
        XCTAssertFalse(fresh.active)
        XCTAssertNil(fresh.end)
        XCTAssertEqual(fixture.acquired.count,2)
    }

    /// The time leads on the card, and a start that macOS refused is said in the line above it.
    @MainActor func testTheSleepCardNamesItsTimeAndState() {
        let saved=OrbitLanguage.snapshot
        defer {OrbitLanguage.snapshot=saved}
        OrbitLanguage.english=false
        XCTAssertEqual(WorkAssertion.choices.map {WorkAwake.label($0)},["15 dk","30 dk","1 saat","2 saat","5 saat","Durdurana kadar"])
        XCTAssertEqual(WorkAwake.state(active:false,failed:false),"Uyanık tut")
        XCTAssertEqual(WorkAwake.state(active:true,failed:false),"Uyanık kalıyor")
        XCTAssertEqual(WorkAwake.state(active:false,failed:true),"Başlatılamadı")
        OrbitLanguage.english=true
        XCTAssertEqual(WorkAssertion.choices.map {WorkAwake.label($0)},["15 min","30 min","1 h","2 h","5 h","Until stopped"])
        XCTAssertEqual(WorkAwake.state(active:true,failed:false),"Staying awake")
    }
}
