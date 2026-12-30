import XCTest
@testable import Desk

final class PreviewLabelTests: XCTestCase {
    @MainActor func testOutputSampleFollowsLanguageWithoutChangingDeviceClassification() {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let tile = Tile(PanelID.audio.record(), preview: true)
        for english in [false, true, false] {
            OrbitLanguage.english = english
            let sample = PersonalSamples.audio
            XCTAssertEqual(sample.0, english ? "Headphones" : "Kulaklık")
            XCTAssertEqual(sample.1, "Bluetooth")
            XCTAssertEqual(sample.2, 62)
            XCTAssertEqual(tile.personalVolume.wrappedValue, 62)
            XCTAssertFalse(tile.outputLive)
            XCTAssertEqual(OutputGauge.Device(name: sample.0, transport: sample.1), .headphones)
            XCTAssertEqual(OutputGauge.Device(name: "AirPods Pro", transport: sample.1), .buds)
        }
    }

    @MainActor func testPreviewDoesNotResolveOrOverwriteASelectedPlayer() {
        for record in [Record(kind: .music), Record(kind: .concert)] {
            for source in [PersonalMusicSource.apple, .spotify] {
                let preview = Tile(record, preview: true)
                let active = Tile(record)
                for tile in [preview, active] {
                    tile.options["pMusicSource"] = source.rawValue
                }
                XCTAssertNil(preview.musicSource)
                XCTAssertEqual(preview.options["pMusicSource"], source.rawValue)
                XCTAssertEqual(active.musicSource, source)
            }
        }
    }
}
