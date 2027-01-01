import SwiftUI
import XCTest
@testable import Desk

/// Drives and devices: rows that keep their names, and the distance to the edge.
final class DeviceCardTests: XCTestCase {
    /// A panel as it lies on its card.
    @MainActor private func panel<V: View>(_ face: V, _ size: WidgetSize) -> some View {
        face.frame(width: size.sheet.width, height: size.sheet.height).scaleEffect(WidgetSize.sheetZoom)
            .frame(width: size.size.width, height: size.size.height).background(InkColor.hex(CardLook.ground))
    }
    @MainActor private func tool(_ kind: Kind, _ data: MeterReadings) -> some View {
        SensorTool(kind: kind, data: data, refresh: {}).padding(WidgetSize.inset).background(InkColor.hex(CardLook.ground))
    }

    func testRowsOfTheSameKindKeepNamesOfTheirOwn() {
        XCTAssertEqual(RowKeys.unique([]), [])
        XCTAssertEqual(RowKeys.unique(["a", "b"]), ["a", "b"])
        let twins = RowKeys.unique(["disk", "disk", "b", "disk"])
        XCTAssertEqual(twins.first, "disk")
        XCTAssertEqual(Set(twins).count, 4)
        // The one in the middle leaves and the others keep their rows.
        XCTAssertEqual(RowKeys.unique(["disk", "b"]), ["disk", "b"])
    }

    func testOnlyADriveThatIsNearlyFullIsAmber() {
        XCTAssertTrue(SensorStorage.scarce(0.099) && SensorStorage.scarce(0))
        XCTAssertFalse(SensorStorage.scarce(0.1) || SensorStorage.scarce(1) || SensorStorage.scarce(nil))
    }

    @MainActor func testStorageAndVolumesHaveDistinctLayoutsForTheSameDrives() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let size = WidgetSize.wide.size
        for english in [false, true] {
            OrbitLanguage.english = english
            for count in [1, 2] {
                var data = SystemPreview.sample
                data.disks = Array(data.disks.prefix(count))
                let storage = try CardSheetTests.image(panel(SensorPanel(id: .storage, data: data), .wide), size)
                let volumes = try CardSheetTests.image(tool(.disks, data), size)
                let difference = PictureDifference(try XCTUnwrap(storage.bitmapData), try XCTUnwrap(volumes.bitmapData),
                    wide: storage.pixelsWide, high: storage.pixelsHigh, firstRow: storage.bytesPerRow, secondRow: volumes.bytesPerRow)
                XCTAssertFalse(difference.same, "Storage and Volumes, \(count) drives, english \(english)")
            }
        }
    }

    @MainActor func testDrivesKeepTheirDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            for count in [1, 2] {
                var data = SystemPreview.sample
                data.disks = Array(data.disks.prefix(count))
                CardMotionTests.check(try CardMotionTests.ink(tool(.disks, data)), "drives tool \(count) \(english)")
                CardMotionTests.check(try CardMotionTests.ink(panel(SensorStorage(data: data, compact: true), .wide)), "drives panel \(count) \(english)")
            }
        }
    }

    func testADeviceStaysTheSameRowWhileItsValuesChange() {
        let mouse = MeterReadings.Device(name: "Mouse", details: "USB", icon: .usb, service: 7)
        var other = mouse
        other.details = "USB · 480 Mb/s"
        other.fresh = true
        XCTAssertEqual(SensorDevices.key(mouse), SensorDevices.key(other))
        other.service = 8
        XCTAssertNotEqual(SensorDevices.key(mouse), SensorDevices.key(other))
        XCTAssertNotEqual(SensorDevices.key(mouse), SensorDevices.key(.init(name: "Mouse", details: "USB", icon: .hub, service: 7)))
    }

    @MainActor func testDevicesKeepTheirDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            let data = SystemPreview.sample
            CardMotionTests.check(try CardMotionTests.ink(tool(.ports, data)), "ports \(english)")
            CardMotionTests.check(try CardMotionTests.ink(tool(.timeMachine, data)), "backup \(english)")
            let size = WidgetSize.square
            CardMotionTests.check(try CardMotionTests.ink(panel(SensorDevices(data: data, compact: true), size), size.size), "devices \(english)", size.size)
        }
    }

    @MainActor func testCompactDeviceReadingsAlignWithoutHelpFromTheRefreshButton() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let devices: [MeterReadings.Device] = [
            .init(name: "Hub", details: "USB Hub · 1.5 Mb/s", icon: .hub),
            .init(name: "Harici ekran", details: "3840 × 2160", icon: .display),
            .init(name: "Keyboard", details: "USB", icon: .usb),
            .init(name: "External SSD Archive with a very long volume name", details: "", icon: .disk,
                  fresh: true, free: 1_340_000_000_000)
        ]
        let size = WidgetSize.square
        // Exclude the header and render one row at a time so no other row can supply the right edge.
        let body = CGSize(width: size.size.width, height: size.height - 48)
        for english in [false, true] {
            OrbitLanguage.english = english
            for device in devices {
                var data = MeterReadings()
                data.devices = [device]
                let card = panel(SensorPanel(id: .devices, data: data, refresh: {}), size)
                let ink = try CardMotionTests.ink(card.frame(height: body.height, alignment: .bottom).clipped(), body)
                XCTAssertEqual(ink.minX, CardLook.inset, accuracy: 2, "\(device.name) left \(english)")
                XCTAssertEqual(body.width - ink.maxX, CardLook.inset, accuracy: 2, "\(device.name) right \(english)")
            }
        }
    }

    /// Only the name of the card has an edge here. The two inputs stand in the middle of their halves.
    @MainActor func testTheInputsKeepTheirDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            let ink = try CardMotionTests.ink(tool(.cameraMic, SystemPreview.sample))
            XCTAssertEqual(ink.minX, CardLook.inset, accuracy: 2)
            XCTAssertEqual(ink.minY, CardLook.inset, accuracy: 2)
            XCTAssertGreaterThanOrEqual(WidgetSize.wide.height - ink.maxY, CardLook.inset - 2)
        }
    }
}
