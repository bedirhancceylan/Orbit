import AppKit
import SwiftUI
import XCTest
@testable import Desk

/// The two cards of sound: where the knob stands, what lets it travel, and the distance to the edge.
final class SoundCardTests: XCTestCase {
    func testTheKnobNeverLeavesItsBarAndComesBackToItsValue() {
        for width: CGFloat in [60, 144, 224] {
            XCTAssertEqual(VolumeWay.place(0, in: width), VolumeWay.knob / 2)
            XCTAssertEqual(VolumeWay.place(100, in: width), width - VolumeWay.knob / 2)
            // A spring shoots over its goal.
            XCTAssertEqual(VolumeWay.place(104, in: width), VolumeWay.place(100, in: width))
            XCTAssertEqual(VolumeWay.place(-4, in: width), VolumeWay.place(0, in: width))
            XCTAssertEqual(VolumeWay.end(104, in: width), width)
            for percent in stride(from: 0.0, through: 100, by: 5) {
                XCTAssertEqual(VolumeWay.percent(at: VolumeWay.place(percent, in: width), in: width), percent, accuracy: 1e-6)
            }
        }
        XCTAssertEqual(VolumeWay.percent(at: -40, in: 144), 0)
        XCTAssertEqual(VolumeWay.percent(at: 400, in: 144), 100)
        XCTAssertEqual(VolumeWay.place(.nan, in: 144), VolumeWay.knob / 2)
    }

    func testTheBarTravelsOnlyWhereNobodyMovesIt() {
        let direct: [NSEvent.EventType] = [.keyDown, .leftMouseDragged, .scrollWheel]
        for event in direct { XCTAssertNil(VolumeWay.pace(after: event, reduced: false)) }
        let others: [NSEvent.EventType?] = [nil, .leftMouseDown, .leftMouseUp, .mouseMoved]
        for event in others {
            XCTAssertNotNil(VolumeWay.pace(after: event, reduced: false))
            XCTAssertNil(VolumeWay.pace(after: event, reduced: true), "Less motion puts it there at once")
        }
    }

    @MainActor func testOnlyAKnobThatMayMoveWritesWholePercents() {
        var written = [Double]()
        let knob = VolumeKnob(frame: .init(x: 0, y: 0, width: 144, height: 24))
        knob.minValue = 0
        knob.maxValue = 100
        knob.binding = Binding(get: { written.last ?? 0 }, set: { written.append($0) })
        knob.move(41.6)
        knob.move(140)
        knob.move(-3)
        knob.move(.nan)
        XCTAssertEqual(written, [42, 100, 0])
        knob.isEnabled = false
        knob.move(30)
        XCTAssertEqual(written.count, 3)
        XCTAssertFalse(knob.acceptsFirstResponder)
    }

    func testTheMarksLightUpOnceAndStayWithTheLevel() {
        XCTAssertEqual([0, 50, 62, 100].map { OutputGauge.lit($0) }, [0, 23, 28, 45])
        XCTAssertEqual(OutputGauge.lit(104), 45)
        XCTAssertEqual(OutputGauge.lit(.nan), 0)
        XCTAssertEqual(OutputGauge.lit(100, run: 0), 0)
        let steps = stride(from: 0.0, through: 1, by: 0.1).map { OutputGauge.lit(62, run: $0) }
        XCTAssertEqual(steps, steps.sorted())
        XCTAssertEqual(steps.last, 28)
    }

    func testAMutedOutputHasTheCrossedSpeakerAtEveryLevel() {
        XCTAssertEqual([0, 20, 62].map { OutputGauge.symbol($0, muted: false) }, ["speaker.slash.fill", "speaker.wave.1.fill", "speaker.wave.2.fill"])
        XCTAssertEqual(Set([0, 20, 62, 100].map { OutputGauge.symbol($0, muted: true) }), ["speaker.slash.fill"])
    }

    @MainActor func testTheSignTellsHowLoudItIs() {
        func sign(_ percent: Double?, input: Bool = false) -> String { SensorAudioChannel.symbol(input: input, percent: percent) }
        XCTAssertEqual([0, 12, 50, 90].map { sign($0) }, ["speaker.slash", "speaker.wave.1", "speaker.wave.2", "speaker.wave.3"])
        XCTAssertEqual([0, 45].map { sign($0, input: true) }, ["mic.slash", "mic"])
        // A muted device keeps its level, and only the sign and the words say that nothing is heard.
        for percent in [nil, 0, 50, 100] as [Double?] {
            XCTAssertEqual(SensorAudioChannel.symbol(input: false, percent: percent, muted: true), "speaker.slash")
            XCTAssertEqual(SensorAudioChannel.symbol(input: true, percent: percent, muted: true), "mic.slash")
        }
        for name in ["speaker.slash", "speaker.wave.1", "speaker.wave.2", "speaker.wave.3", "mic", "mic.slash"] {
            XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
        }
    }

    func testAMacWithoutACameraUsesNone() {
        XCTAssertEqual(DeskAudio.inUse([]), false)
        XCTAssertEqual(DeskAudio.inUse([0, 0]), false)
        XCTAssertEqual(DeskAudio.inUse([0, 1]), true)
        XCTAssertEqual(DeskAudio.inUse([nil, 1]), true)
        for unclear in [[nil], [0, nil], [0, 2]] as [[UInt32?]] { XCTAssertNil(DeskAudio.inUse(unclear)) }
    }

    /// Some devices have one switch for everything, some one for each channel and some none.
    func testADeviceIsMutedOnlyWhenNoChannelIsHeard() {
        XCTAssertNil(DeskAudio.muted([]))
        XCTAssertNil(DeskAudio.muted([nil, nil]))
        let heard: [[UInt32?]] = [[0], [1, 0], [0, 1], [nil, 0]], silent: [[UInt32?]] = [[1], [1, 1], [nil, 1]]
        for positions in heard { XCTAssertEqual(DeskAudio.muted(positions), false) }
        for positions in silent { XCTAssertEqual(DeskAudio.muted(positions), true) }
    }

    func testALevelSetByHandIsHeardAndAMutedMicrophoneStaysOff() throws {
        let device = DeskAudio.Endpoint(id: 1, name: "Twin", identity: "one")
        var channel = DeskAudio.Channel(input: false, devices: [device], id: 1, volume: 0.3, volumeKey: 1, muted: true)
        XCTAssertTrue(channel.unmutes(0.4))
        XCTAssertFalse(channel.unmutes(0), "Zero is silent anyway")
        let target = try XCTUnwrap(AudioEdit.Target(channel))
        var edit = AudioEdit()
        XCTAssertFalse(edit.leads(target))
        XCTAssertFalse(edit.write(0.5, for: target) { _ in false })
        XCTAssertFalse(edit.leads(target), "A refused change says nothing about the sound")
        edit.begin(target)
        XCTAssertFalse(edit.leads(target))
        XCTAssertTrue(edit.write(0.5, for: target) { _ in true })
        XCTAssertTrue(edit.leads(target))
        edit.end()
        XCTAssertTrue(edit.leads(target))
        edit.receivedReading()
        XCTAssertFalse(edit.leads(target), "The next reading counts again")
        channel.input = true
        XCTAssertFalse(channel.unmutes(0.4))
    }

    @MainActor func testBothSoundCardsKeepTheirDistanceToTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            let tool = SensorTool(kind: .audio, data: SystemPreview.sample).padding(WidgetSize.inset).background(InkColor.hex(CardLook.ground))
            CardMotionTests.check(try CardMotionTests.ink(tool), "sound tool \(english)")
            let room = WidgetSize.wide.size, tile = Tile(PanelID.audio.record(), preview: true)
            let panel = PersonalFace(tile: tile, id: .audio).scaleEffect(WidgetSize.sheetZoom).frame(width: room.width, height: room.height)
                .background(InkColor.hex(CardLook.ground))
            CardMotionTests.check(try CardMotionTests.ink(panel), "sound panel \(english)")
        }
    }
}
