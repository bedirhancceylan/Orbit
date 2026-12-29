import XCTest
import SwiftUI
@testable import Desk

/// Opt-in export of synthetic, offline design samples. Never binds a desktop
/// profile, connects a player, opens a file, or requests device access.
final class NightDesignRenderTests: XCTestCase {
    @MainActor func testDesignRenders() throws {
        guard let path = ProcessInfo.processInfo.environment["ORBIT_DESIGN_PROOF"] else {
            throw XCTSkip("Set ORBIT_DESIGN_PROOF to export local reference cards.")
        }
        let home = URL(fileURLWithPath: path, isDirectory: true)
        let language = OrbitLanguage.english
        defer { OrbitLanguage.english = language }
        @MainActor func draw<V: View>(_ view: V, _ name: String, _ size: CGSize) throws {
            let image = ImageRenderer(content: view.frame(width:size.width,height:size.height)
                .environment(\.displayScale, 3).environment(\.colorScheme, .dark))
            image.scale = 3
            let cg = try XCTUnwrap(image.cgImage)
            XCTAssertEqual(cg.width, Int(size.width * 3))
            XCTAssertEqual(cg.height, Int(size.height * 3))
            let bytes = try XCTUnwrap(NSBitmapImageRep(cgImage: cg).representation(using:.png,properties:[:]))
            try bytes.write(to: home.appendingPathComponent(name + ".png"),options:.atomic)
        }
        for english in [false,true] {
            OrbitLanguage.english = english
            let suffix = english ? "-en" : "-tr"
            for panel in [PanelID.day, .clock, .countdown, .calendar, .files, .clipboard, .stock, .currency, .audio, .desk] {
                let tile = Tile(panel.record(style:.dusk), preview:true)
                try draw(Card(tile:tile,shadow:false),String(describing: panel) + suffix,tile.size)
                if panel == .stock {
                    tile.options["pDecline"]="1"
                    try draw(Card(tile:tile,shadow:false),"decline" + suffix,tile.size)
                }
            }
            for (key, time) in [("06","06:00"),("12","12:00"),("18","18:00"),("2359","23:59"),("00","00:00")] {
                let date = time == "00:00" ? "2027-01-01" : "2026-12-31"
                let now = try XCTUnwrap(ISO8601DateFormatter().date(from: date + "T" + time + ":00Z"))
                let model = PersonalDateModel(date:now, preview:false, options:["pZone":"UTC"], english:english)
                let day = WidgetSurface(size:PanelID.day.size,style:.dusk,shadow:false) {
                    PersonalDayFace(date:model,reduced:true)
                }
                try draw(day,"day-" + key + suffix, PanelID.day.size)
            }
        }
    }
}
