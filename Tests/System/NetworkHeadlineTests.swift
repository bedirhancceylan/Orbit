import XCTest
@testable import Desk

final class NetworkHeadlineTests: XCTestCase {
    private func head(_ status: NetworkTrafficFrame.Status, _ link: NetworkLink?, _ address: String? = nil, _ medium: NetworkLink.Medium? = nil) -> NetworkHeadline {
        .init(status: status, link: link, address: address, medium: medium)
    }

    func testTheLargeTextIsAlwaysExplained() {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        OrbitLanguage.english = true
        let one = head(.active, .init(media: [.wifi]), "192.0.2.18", .wifi)
        XCTAssertEqual(one.symbol, "wifi")
        XCTAssertEqual(one.name, "Wi‑Fi")
        XCTAssertEqual(one.value, "192.0.2.18")
        XCTAssertEqual(one.note, "This Mac’s network address")
        XCTAssertTrue(one.copies)
        // The address belongs to one of several connections.
        XCTAssertEqual(head(.quiet, .init(media: [.ethernet, .wifi]), "192.0.2.18", .wifi).note, "Wi‑Fi address")
        XCTAssertEqual(head(.active, .init(media: [.ethernet], vpn: true), "192.0.2.18", .ethernet).note, "Ethernet address")
        let bare = head(.active, .init(media: [.ethernet]))
        XCTAssertEqual(bare.value, "Ethernet")
        XCTAssertEqual(bare.note, "No IPv4 address")
        XCTAssertFalse(bare.copies)
        let none = head(.disconnected, nil, "192.0.2.18")
        XCTAssertEqual(none.value, "No active network")
        XCTAssertTrue(none.quiet)
        XCTAssertFalse(none.copies)
        XCTAssertEqual(head(.unavailable, nil).value, "Reading unavailable")
        XCTAssertEqual(head(.warming, nil).value, "Measuring…")
        OrbitLanguage.english = false
        XCTAssertEqual(head(.active, .init(media: [.wifi]), "192.0.2.18", .wifi).note, "Bu Mac’in ağ adresi")
        XCTAssertEqual(head(.disconnected, nil).name, "Bağlantı yok")
    }

    func testOnlyTheAddressCardGetsTheAddress() {
        var data = MeterReadings()
        data.localAddress = "192.0.2.18"
        data.addressMedium = .wifi
        XCTAssertEqual(data.filtered(for: .address).addressMedium, .wifi)
        XCTAssertNil(data.filtered(for: .network).addressMedium)
    }
}
