import AppKit
import SwiftUI
import XCTest
@testable import Desk

/// Direct calls on native controls only. No events enter the application queue,
/// and none of the bindings communicate with a player or an audio device.
final class ControlTests: XCTestCase {
    @MainActor private func mouse(_ type: NSEvent.EventType, _ x: CGFloat, in view: NSView) throws -> NSEvent {
        let point = view.convert(CGPoint(x: x, y: view.bounds.midY), to: nil)
        return try XCTUnwrap(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1,
            pressure: type == .leftMouseUp ? 0 : 1))
    }

    @MainActor private func key(_ code: UInt16) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, characters: "",
            charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
    }

    @MainActor func testWebZoomAndRadarFrameNormalization() {
        let zoom = 0.4...1.4
        for (input, expected) in [(-1.0, 0.4), (0.44, 0.4), (0.46, 0.5), (1.36, 1.4), (2, 1.4)] {
            XCTAssertEqual(WidgetKnob.normalized(input, in: zoom, step: 0.1), expected, accuracy: 1e-10)
        }
        for last in [1, 2, 11, 24] {
            let frames = 0...Double(last)
            for index in 0...last {
                let raw = Double(index) + 0.49
                XCTAssertEqual(WidgetKnob.normalized(raw, in: frames, step: 1), Double(index))
                XCTAssertEqual(WidgetKnob.normalized(raw + 0.02, in: frames, step: 1), Double(min(last, index + 1)))
            }
        }
        XCTAssertEqual(WidgetKnob.normalized(7, in: 0...0, step: 1), 0)
        XCTAssertEqual(WidgetKnob.normalized(-0.25, in: -0.5...1.53, step: nil), -0.25)
        for invalid in [Double.nan, .infinity, -.infinity] {
            XCTAssertEqual(WidgetKnob.normalized(invalid, in: zoom, step: 0.1), zoom.lowerBound)
        }
        for step in [Double.nan, .infinity, 0, -1] {
            XCTAssertEqual(WidgetKnob.normalized(0.631, in: zoom, step: step), 0.631)
        }
    }

    @MainActor func testGestureOwnsDragBeyondBoundsAndEndsExactlyOnce() throws {
        let slider = WidgetKnob(frame: CGRect(x: 12, y: 7, width: 160, height: 22))
        slider.minValue = 0
        slider.maxValue = 10
        slider.step = 1
        slider.doubleValue = 0
        var writes = [Double]()
        var edits = [Bool]()
        slider.binding = Binding(get: { writes.last ?? 0 }, set: { writes.append($0) })
        slider.editing = { edits.append($0) }
        XCTAssertTrue(slider.acceptsFirstMouse(for: nil))
        XCTAssertFalse(slider.mouseDownCanMoveWindow)
        try slider.mouseDragged(with: mouse(.leftMouseDragged, 160, in: slider))
        XCTAssertTrue(writes.isEmpty)
        try slider.mouseDown(with: mouse(.leftMouseDown, 80, in: slider))
        XCTAssertTrue(slider.isSliding)
        XCTAssertEqual(edits, [true])
        XCTAssertEqual(writes, [5])
        try slider.mouseDragged(with: mouse(.leftMouseDragged, 400, in: slider))
        try slider.mouseDragged(with: mouse(.leftMouseDragged, 500, in: slider))
        XCTAssertEqual(writes, [5, 10])
        try slider.mouseUp(with: mouse(.leftMouseUp, -50, in: slider))
        try slider.mouseUp(with: mouse(.leftMouseUp, 80, in: slider))
        XCTAssertFalse(slider.isSliding)
        XCTAssertEqual(writes, [5, 10, 0])
        XCTAssertEqual(edits, [true, false])
    }

    @MainActor func testDismantleEndsEditingAndIgnoresLateRelease() throws {
        let slider = WidgetKnob(frame: CGRect(x: 0, y: 0, width: 110, height: 22))
        slider.minValue = 0
        slider.maxValue = 1
        var volume = 0.0
        var edits = [Bool]()
        slider.binding = Binding(get: { volume }, set: { volume = $0 })
        slider.editing = { edits.append($0) }
        try slider.mouseDown(with: mouse(.leftMouseDown, 55, in: slider))
        XCTAssertEqual(volume, 0.5, accuracy: 1e-8)
        WidgetSlider.dismantleNSView(slider, coordinator: ())
        try slider.mouseUp(with: mouse(.leftMouseUp, 110, in: slider))
        XCTAssertFalse(slider.isSliding)
        XCTAssertNil(slider.binding)
        XCTAssertNil(slider.editing)
        XCTAssertEqual(volume, 0.5, accuracy: 1e-8)
        XCTAssertEqual(edits, [true, false])
    }

    @MainActor func testKeyboardAndNativeActionsUseSameStepAndRespectDisabledState() throws {
        let slider = WidgetKnob(frame: CGRect(x: 0, y: 0, width: 110, height: 22))
        slider.minValue = 0.4
        slider.maxValue = 1.4
        slider.step = 0.1
        var zoom = 0.4
        slider.binding = Binding(get: { zoom }, set: { zoom = $0 })
        slider.doubleValue = 0.86
        slider.change()
        XCTAssertEqual(zoom, 0.9, accuracy: 1e-8)
        try slider.keyDown(with: key(124)) // Right
        XCTAssertEqual(zoom, 1, accuracy: 1e-8)
        try slider.keyDown(with: key(119)) // End
        XCTAssertEqual(zoom, 1.4, accuracy: 1e-8)
        try slider.keyDown(with: key(115)) // Home
        try slider.keyDown(with: key(123)) // Left at lower bound
        XCTAssertEqual(zoom, 0.4, accuracy: 1e-8)
        slider.isEnabled = false
        slider.editing = { _ in XCTFail("Disabled control began tracking") }
        try slider.keyDown(with: key(124))
        try slider.mouseDown(with: mouse(.leftMouseDown, 110, in: slider))
        XCTAssertFalse(slider.isSliding)
        XCTAssertEqual(zoom, 0.4, accuracy: 1e-8)
    }

    @MainActor func testPlaybackPreviewAndCommitStayScopedToThePressedTrack() throws {
        let slider = PlaybackKnob(frame: CGRect(x: 0, y: 0, width: 110, height: 18))
        slider.minValue = 0
        slider.maxValue = 1
        let track = PlaybackIdentity(source: .apple, id: "a", title: "A", artist: "", album: "", duration: 100)
        let other = PlaybackIdentity(source: .apple, id: "b", title: "B", artist: "", album: "", duration: 100)
        slider.identity = track
        var preview: Double?
        var seeks = [(Double, PlaybackIdentity)]()
        slider.valuePreview = Binding(get: { preview }, set: { preview = $0 })
        slider.commit = { value, identity in
            XCTAssertNil(preview)
            XCTAssertFalse(slider.scrubbing)
            seeks.append((value, identity))
        }
        try slider.mouseDown(with: mouse(.leftMouseDown, 15, in: slider))
        XCTAssertEqual(try XCTUnwrap(preview), 0.1, accuracy: 1e-8)
        slider.identity = track // A progress refresh must preserve the gesture.
        try slider.mouseDragged(with: mouse(.leftMouseDragged, 55, in: slider))
        XCTAssertEqual(preview, 0.5)
        XCTAssertTrue(slider.scrubbing)
        XCTAssertTrue(seeks.isEmpty)
        try slider.mouseUp(with: mouse(.leftMouseUp, 95, in: slider))
        try slider.mouseUp(with: mouse(.leftMouseUp, 105, in: slider))
        XCTAssertEqual(seeks.count, 1)
        XCTAssertEqual(try XCTUnwrap(seeks.first).0, 0.9, accuracy: 1e-8)
        XCTAssertEqual(seeks.first?.1, track)
        try slider.mouseDown(with: mouse(.leftMouseDown, 75, in: slider))
        slider.identity = other
        slider.identity = track // Even a quick switch back must cancel the old drag.
        XCTAssertFalse(slider.scrubbing)
        try slider.mouseUp(with: mouse(.leftMouseUp, 50, in: slider))
        try slider.mouseDown(with: mouse(.leftMouseDown, 65, in: slider))
        slider.isEnabled = false
        try slider.mouseUp(with: mouse(.leftMouseUp, 45, in: slider))
        XCTAssertFalse(slider.scrubbing)
        XCTAssertNil(preview)
        XCTAssertEqual(seeks.count, 1)
    }
}
