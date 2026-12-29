import XCTest
@testable import Desk

final class NightUtilitiesTests: XCTestCase {
    func testArtworkUsesOnlyNamesAndSupportsLocalizedSuffixes() {
        XCTAssertEqual(UtilityIllustration.document("Fatura.PDF"), .pdf)
        XCTAssertEqual(UtilityIllustration.document("Göl.jpg"), .image)
        XCTAssertEqual(UtilityIllustration.document("Fikirler.md"), .text)
        XCTAssertEqual(UtilityIllustration.document("Ideas.pdf.tmp"), .other)
        XCTAssertEqual(UtilityIllustration.document("No Extension"), .other)
    }

    func testPageFitsThreeItemsAndClampsAfterRemoval() {
        XCTAssertEqual(PersonalFilePage(items: 0, selected: 0).range, 0..<0)
        let end = PersonalFilePage(items: 7, selected: 2)
        XCTAssertEqual(end.range, 6..<7)
        XCTAssertEqual(end.next(1), 0)
        XCTAssertEqual(PersonalFilePage(items: 6, selected: 2).range, 3..<6)
        XCTAssertEqual(PersonalFilePage(items: 6, selected: 0).next(-1), 1)
    }

    func testDeviceIllustrationWithSyntheticDataOnly() {
        typealias Device = OutputGauge.Device
        XCTAssertEqual(Device(name: "AirPods Pro", transport: "Bluetooth"), .buds)
        XCTAssertEqual(Device(name: "AirPods Max", transport: "Bluetooth"), .headphones)
        XCTAssertEqual(Device(name: "Kulaklık", transport: "USB"), .headphones)
        XCTAssertEqual(Device(name: "Ekran", transport: "HDMI"), .display)
        XCTAssertEqual(Device(name: "Speaker", transport: "Built-in"), .speakers)
    }

    func testBannerFitsPersonalGrid() {
        for panel in [PanelID.files, .audio, .clipboard] {
            XCTAssertEqual(panel.size.width, 252)
            XCTAssertEqual(panel.size.height, 118)
        }
    }
}
