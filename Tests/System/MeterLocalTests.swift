import XCTest
@testable import Desk

final class MeterLocalTests: XCTestCase {
    @MainActor func testLegacyModeCannotKeepPlacedCardsInGalleryMode() {
        for id in [PanelID.devices, .cpu, .network, .system, .activity, .storage, .batteries, .caffeine] {
            for mode: String? in [nil, "0", "1"] {
                var record = id.record()
                record.options["meterLive"] = mode
                let live = Tile(record)
                XCTAssertFalse(live.sample)
                XCTAssertTrue(Tile(record, preview:true).sample)
                XCTAssertEqual(live.record.options, record.options)
            }
        }
    }

    func testRealInventoryNeverBorrowsFictionalPortsOrDisks() {
        let hub = SystemReadings.usbDevice(["bDeviceClass": 9, "USBSpeed": 5, "USB Product Name": "Test Hub"])
        let unknown = SystemReadings.usbDevice(["USBSpeed": 255, "USB Product Name":"   "])
        let main = SystemReadings.Disk(id: URL(fileURLWithPath:"/"), name:"Root", free:3_500_000_000, total:9_000_000_000, readOnly:false)
        let attached = SystemReadings.Disk(id: URL(fileURLWithPath:"/Volumes/Fixture"),name:"External",free:430_000_000,total:8_000_000_000,readOnly:true)
        let unavailable = SystemReadings.Disk(id: URL(fileURLWithPath:"/Volumes/Invalid"),name:"Bad",free:0,total:0,readOnly:false)
        let rows = MeterSource.devices([hub, unknown], volumes:[main,attached,unavailable])
        XCTAssertEqual(rows.map(\.icon),[.hub,.usb,.disk,.disk])
        XCTAssertEqual(rows.map(\.name),["Test Hub","USB","External","Root"])
        XCTAssertEqual(rows[0].details,"USB Hub · 10 Gb/s")
        XCTAssertEqual(rows[1].details,"USB")
        XCTAssertEqual(rows[2].details,"430 MB free")
        XCTAssertTrue(MeterSource.devices([], volumes:[unavailable]).isEmpty)
        XCTAssertNil(MeterReadings().ports)
    }

    /// The numbers of tIOUSBHostConnectionSpeed. A USB 2.0 device answers with 3 and a disk of 5 Gb/s with 4.
    func testUSBSpeedFollowsTheClassThatMacOSReports() {
        func detail(_ speed: Int) -> String { SystemReadings.usbDevice(["USBSpeed": speed, "USB Product Name": "Test"]).detail }
        XCTAssertEqual((1...6).map { detail($0) },
                       ["12 Mb/s", "1.5 Mb/s", "480 Mb/s", "5 Gb/s", "10 Gb/s", "20 Gb/s"].map { "USB · " + $0 })
        for unknown in [-1, 0, 7] { XCTAssertEqual(detail(unknown), "USB") }
    }

    func testUnavailableBatteryAndCPUAreDistinctFromZero() {
        let empty = MeterSource.batteries(.init(level: .nan), accessories: [
            .init(name:"Missing", detail:"Bluetooth",icon:"keyboard")
        ])
        XCTAssertNil(empty.internalBattery)
        XCTAssertFalse(empty.externalPower)
        XCTAssertTrue(MeterSource.batteries(.init(plugged:true),accessories:[]).externalPower)
        XCTAssertTrue(MeterSource.batteries(.init(adapterWatts:90),accessories:[]).externalPower)
        XCTAssertTrue(empty.power.isEmpty)
        let values = MeterSource.batteries(.init(level:0.71, charging:true), accessories: [
            .init(name:"Mouse",detail:"USB · %0",icon:"keyboard"),
            .init(name:"Missing",detail:"USB · %103",icon:"keyboard")
        ])
        XCTAssertEqual(values.power.map(\.level),[0.71,0])
        XCTAssertEqual(values.power.map(\.charging),[true,false])
        var source = MeterSource()
        XCTAssertTrue(source.processor([]).unavailable)
        XCTAssertTrue(source.network(.init(when:1, interfaces:[:])).unavailable)
        let wait = source.processor([.init(user:0,system:0,nice:0,idle:1)])
        XCTAssertNil(wait.cpu)
        XCTAssertFalse(wait.unavailable)
        let zero = source.processor([.init(user:0,system:0,nice:0,idle:2)])
        XCTAssertEqual(zero.cpu,0)
        XCTAssertFalse(zero.unavailable)
    }

    func testTopThreeAreStableAndRejectNonfiniteInputs() {
        let values: [Double] = [.nan,2,1,102,102,102,189,-1,.infinity]
        let rows = MeterSource.busiest(values.enumerated().map { .init(name:String($0.offset),cpu:$0.element,bytes:1) })
        XCTAssertEqual(rows.map(\.name),["6","3","4"])
        XCTAssertEqual(rows.map(\.load),[189,102,102])
        XCTAssertTrue(SystemReadings.programs("13 nan 4 test\n14 -6 7 test").isEmpty)
    }

    @MainActor func testRefreshSharesVisibleSessionAndCannotReviveHiddenWorker() async throws {
        let desktop = UUID(), hub = UUID()
        let session = MeterSession { _, _ in .init() }
        session.request(desktop,kind:.devices,enabled:true,preview:false)
        session.request(hub,kind:.devices,enabled:true,preview:false)
        for _ in 0..<100 where session.snapshot == nil { try await Task.sleep(for:.milliseconds(15)) }
        let first = try XCTUnwrap(session.snapshot?.measuredAt)
        XCTAssertFalse(session.stamp.isEmpty)
        session.refreshDevices()
        for _ in 0..<100 where session.snapshot?.measuredAt == first { try await Task.sleep(for:.milliseconds(15)) }
        XCTAssertNotEqual(first,session.snapshot?.measuredAt)
        session.request(desktop,kind:.devices,enabled:false,preview:false)
        XCTAssertTrue(session.running)
        session.request(hub,kind:.devices,enabled:false,preview:false)
        session.refreshDevices()
        XCTAssertFalse(session.running)
        XCTAssertNil(session.snapshot)
        XCTAssertTrue(session.stamp.isEmpty)
    }

    @MainActor func testCaffeineLiveRequiresAnExplicitStartEvenOnOldLayouts() {
        let wake = MeterWake()
        let host = UUID()
        wake.attach(host,live:true,example:true,preview:false)
        XCTAssertNil(wake.end)
        wake.detach(host)
        XCTAssertNil(wake.end)
    }
}
