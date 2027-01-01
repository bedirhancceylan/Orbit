import AppKit
import SwiftUI
import XCTest
@testable import Desk

/// The edges of the study card, its one sentence, and what of it moves.
@MainActor final class StudyCardLookTests: XCTestCase {
    private func picture<V: View>(_ view: V, _ size: CGSize = WidgetSize.square.size) throws -> NSBitmapImageRep {
        try CardSheetTests.image(view, size, scale: 2)
    }
    /// Everything that is clearly brighter than the card, in points from its upper left corner.
    private func ink(_ bitmap: NSBitmapImageRep) throws -> CGRect {
        let bytes = try XCTUnwrap(bitmap.bitmapData)
        var box = (left: Int.max, top: Int.max, right: -1, bottom: -1)
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let i = y * bitmap.bytesPerRow + x * 4
                guard bytes[i] > 96 || bytes[i + 1] > 96 || bytes[i + 2] > 96 else { continue }
                box = (min(box.left, x), min(box.top, y), max(box.right, x), max(box.bottom, y))
            }
        }
        XCTAssertGreaterThanOrEqual(box.right, 0, "An empty picture")
        let scale = Double(bitmap.pixelsWide) / bitmap.size.width
        return CGRect(x: Double(box.left) / scale, y: Double(box.top) / scale,
                      width: Double(box.right + 1 - box.left) / scale, height: Double(box.bottom + 1 - box.top) / scale)
    }
    private func inBothLanguages(_ check: () throws -> Void) rethrows {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for choice in [OrbitLanguageChoice.turkish, .english] {
            OrbitLanguage.snapshot = OrbitFormat(choice: choice)
            try check()
        }
    }

    func testLettersAndShapesStandTwentyPointsFromTheEdge() throws {
        let base = StudyWeekCard.sample
        try inBothLanguages {
            for hours in [false, true] {
                let box = try ink(picture(StudyWeekCard(now: base.now, archive: base.archive, live: [], desk: nil, showsHours: hours)))
                XCTAssertEqual(box.minX, CardLook.inset, accuracy: 1)
                XCTAssertEqual(box.minY, CardLook.inset, accuracy: 1)
                XCTAssertEqual(box.maxX, WidgetSize.width - CardLook.inset, accuracy: 1)
                // The letters of the last line stand there. A g goes three points below them.
                XCTAssertTrue((299...304).contains(box.maxY), "\(box.maxY)")
            }
        }
    }

    func testTheWeekSpeaksInOneSentence() {
        let week = StudyWeekTotal(study: 18480, average: 6120, best: nil)
        func words(_ total: StudyWeekTotal, present: Bool = true, topic: Bool = false) -> [String] {
            let words = StudyWeekCard.sentence(total, present: present, topic: topic)
            return [words.time, words.rest]
        }
        var said = [[String]]()
        inBothLanguages {
            said += [words(week), words(week, present: false), words(week, topic: true), words(.init(study: 60, average: nil, best: nil)), words(.init(study: 0, average: 0, best: nil))]
        }
        XCTAssertEqual(said, [["5 sa 8 dk", " bu hafta · günde 1 sa 42 dk"], ["5 sa 8 dk", " toplam · günde 1 sa 42 dk"], ["5 sa 8 dk", " · günde 1 sa 42 dk"], ["1 dk", " bu hafta"], ["0 dk", " bu hafta"],
                              ["5 h 8 min", " this week · 1 h 42 min a day"], ["5 h 8 min", " in total · 1 h 42 min a day"], ["5 h 8 min", " · 1 h 42 min a day"], ["1 min", " this week"], ["0 min", " this week"]])
    }

    func testThePointerMovesThePageAndAKeyDoesNot() {
        let pointer = PagePassage.change(still: false, after: .leftMouseUp), key = PagePassage.change(still: false, after: .keyDown)
        XCTAssertNotNil(pointer.animation)
        XCTAssertFalse(pointer.disablesAnimations)
        XCTAssertNil(key.animation)
        XCTAssertTrue(key.disablesAnimations, "A digit does not roll for a key either")
        XCTAssertNil(PagePassage.change(still: true, after: .leftMouseUp).animation)
    }

    /// Forwards the next week comes from the right and this one leaves to the left. Backwards it is the other way round.
    func testAPageFollowsTheArrow() {
        XCTAssertEqual([-1.0, 0, 1].map { PagePassage.offset($0, side: 1) }, [18, 0, -18])
        XCTAssertEqual([-1.0, 0, 1].map { PagePassage.offset($0, side: -1) }, [-18, 0, 18])
    }

    /// The bars wait until somebody can see them, rise, and stay when the card is covered.
    func testTheCardArrivesOnce() throws {
        try XCTSkipIf(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "With Reduce Motion everything is there from the start.")
        let base = StudyWeekCard.sample, size = WidgetSize.square.size
        let desk = Desktop(file: LayoutFile(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        func card(_ seen: Bool) -> AnyView {
            AnyView(StudyWeekCard(now: base.now, archive: base.archive, live: [], desk: desk, seen: seen).environment(\.colorScheme, .dark)
                .transaction { $0.disablesAnimations = true })
        }
        let host = NSHostingView(rootView: card(false))
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        /// Bright pixels between the switch and the line under the bars, left of the values.
        func bars(_ seen: Bool) throws -> Int {
            host.rootView = card(seen)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: .now + 0.1)
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let scale = Double(bitmap.pixelsWide) / size.width
            var count = 0
            for y in stride(from: 165.0, to: 222, by: 1) {
                for x in stride(from: 21.0, to: 262, by: 1) {
                    guard let color = bitmap.colorAt(x: Int(x * scale), y: Int(y * scale))?.usingColorSpace(.deviceRGB) else { continue }
                    if max(color.redComponent, color.blueComponent) > 0.65, color.greenComponent < 0.75 { count += 1 }
                }
            }
            return count
        }
        XCTAssertEqual(try bars(false), 0)
        let risen = try bars(true)
        XCTAssertGreaterThan(risen, 500)
        XCTAssertEqual(try bars(false), risen)
    }

    /// Two hues in one bar mean two topics. One topic has one.
    func testABarIsNoGradient() throws {
        for slot in [nil, 0, 1, 7] as [Int?] {
            let bitmap = try picture(StudyStack(parts: [.init(slot: slot, share: 1, chosen: true)]), CGSize(width: 20, height: 60))
            let bytes = try XCTUnwrap(bitmap.bitmapData)
            func color(_ y: Int) -> [UInt8] { (0..<3).map { bytes[y * bitmap.bytesPerRow + bitmap.pixelsWide / 2 * 4 + $0] } }
            XCTAssertEqual(color(6), color(bitmap.pixelsHigh - 7), "\(slot ?? -1)")
        }
    }
}
