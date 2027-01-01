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
}
