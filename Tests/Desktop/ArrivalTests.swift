import SwiftUI
import XCTest
@testable import Desk

/// A card arrives once, whatever happens to the face that shows it.
@MainActor final class ArrivalTests: XCTestCase {
    private final class Log { var runs = [Double]() }
    /// Writes down where the arrival stands whenever it is drawn.
    private struct Probe: View {
        let run: Double
        let log: Log
        var body: some View {
            log.runs.append(run)
            return Color.white.frame(width: 4, height: 4)
        }
    }
    private struct Card: View {
        let face: Bool
        let memory: ArrivalMemory?
        let log: Log
        var live = true, still = false
        var body: some View {
            ZStack {
                if face { Arriving(ready: true) { run in Probe(run: run, log: log) } }
            }.environment(\.cardIsLive, live).environment(\.workStill, still).environment(\.arrivalMemory, memory)
        }
    }
    private func show<V: View>(_ host: NSHostingView<V>, _ size: CGSize) -> NSWindow {
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        return window
    }
    private func wait(_ seconds: Double) { RunLoop.main.run(until: .now + seconds) }
    private func needsMotion() throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "Nothing arrives with less motion")
    }

    func testAFaceThatComesBackIsNoSecondArrival() throws {
        try needsMotion()
        for kept in [false, true] {
            let log = Log(), memory = kept ? ArrivalMemory() : nil
            let host = NSHostingView(rootView: Card(face: true, memory: memory, log: log)), window = show(host, CGSize(width: 20, height: 20))
            defer { window.close() }
            wait(0.7)
            XCTAssertEqual([log.runs.first, log.runs.last], [0, 1], "The first face arrives")
            // Another window lies over the card for a while.
            host.rootView = Card(face: false, memory: memory, log: log)
            wait(0.1)
            log.runs = []
            host.rootView = Card(face: true, memory: memory, log: log)
            wait(0.2)
            XCTAssertEqual(log.runs.contains(0), !kept)
            XCTAssertEqual(log.runs.last, 1)
        }
    }

    func testAnExampleAndACardWithPausedMotionShowTheEnd() {
        for (live, still) in [(false, false), (true, true)] {
            let log = Log(), host = NSHostingView(rootView: Card(face: true, memory: nil, log: log, live: live, still: still))
            let window = show(host, CGSize(width: 20, height: 20))
            defer { window.close() }
            wait(0.2)
            XCTAssertFalse(log.runs.isEmpty)
            XCTAssertTrue(log.runs.allSatisfy { $0 == 1 }, "\(live) \(still): \(log.runs)")
        }
    }

    private func traces(_ view: NSView) -> [NetworkTraceHost] {
        if let trace = view as? NetworkTraceHost { return [trace] }
        return view.subviews.flatMap { traces($0) }
    }
    /// The window over the trace opens from left to right.
    private func opens(_ view: NSView) -> Bool {
        traces(view).contains { trace in
            (trace.layer?.sublayers ?? []).contains { $0.animationKeys()?.contains("bounds.size.width") == true }
        }
    }
    func testTheNetworkCardDoesNotArriveAgainWithANewHistory() throws {
        try needsMotion()
        func card(_ frame: NetworkTrafficFrame) -> AnyView {
            AnyView(NetworkTrafficFace(frame: frame, style: .ink, interactive: true).environment(\.cardIsLive, true))
        }
        let host = NSHostingView(rootView: card(.warming)), window = show(host, WidgetSize.wide.size)
        defer { window.close() }
        wait(0.1)
        XCTAssertTrue(traces(host).isEmpty)
        host.rootView = card(.example)
        wait(0.1)
        XCTAssertTrue(opens(host), "The first history arrives")
        wait(0.6)
        // A minute without a network, or behind another window, leaves nothing of the old history.
        host.rootView = card(.init(status: .disconnected))
        wait(0.1)
        XCTAssertTrue(traces(host).isEmpty)
        host.rootView = card(.example)
        wait(0.1)
        XCTAssertFalse(traces(host).isEmpty)
        XCTAssertFalse(opens(host), "The same card never arrives twice")
    }
}
