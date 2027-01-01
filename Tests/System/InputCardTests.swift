import SwiftUI
import XCTest
@testable import Desk

/// The batteries of the keyboard and the mouse: rows that keep their names, and the distance to the edge.
final class InputCardTests: XCTestCase {
    func testADeviceStaysTheSameRowWhileItsChargeChanges() {
        let mouse = SystemReadings.Accessory(name: "Mouse", detail: "%58", icon: "computermouse", service: 7)
        XCTAssertEqual(SensorInputs.key(mouse), SensorInputs.key(.init(name: "Mouse", detail: "%57", icon: "computermouse", service: 7)))
        XCTAssertNotEqual(SensorInputs.key(mouse), SensorInputs.key(.init(name: "Mouse", detail: "%58", icon: "computermouse", service: 8)))
        XCTAssertNotEqual(SensorInputs.key(mouse), SensorInputs.key(.init(name: "Keyboard", detail: "%58", icon: "keyboard", service: 7)))
    }

    func testADeviceWithoutAChargeSaysWhatIsKnown() {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        OrbitLanguage.english = true
        XCTAssertEqual(["USB", "Bluetooth", "Bluetooth Low Energy", "HID"].map { SensorInputs.silent($0) },
                       ["USB · No battery reading", "Bluetooth · No battery reading", "Bluetooth · No battery reading", "No battery reading"])
        OrbitLanguage.english = false
        XCTAssertEqual(SensorInputs.silent("USB"), "USB · Pil bilgisi yok")
    }

    @MainActor func testInputDevicesKeepTheirDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            // One device has a card of its own, two fill it, and a third one brings the dots of the pages.
            for levels in [["%100"], ["%9"], ["%82", "%58"], ["%82", "USB"], ["%82", "%4", "%15"]] {
                var data = SystemPreview.sample
                data.peripherals = levels.enumerated().map { .init(name: "Mouse \($0.offset)", detail: $0.element, icon: "computermouse") }
                let card = SensorTool(kind: .devices, data: data).padding(WidgetSize.inset).background(InkColor.hex(CardLook.ground))
                CardMotionTests.check(try CardMotionTests.ink(card), "input devices \(levels) \(english)")
            }
        }
    }
}
