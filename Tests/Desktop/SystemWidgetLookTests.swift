import SwiftUI
import XCTest
@testable import Desk

/// The widgets of macOS are a program of their own with a copy of the shared look.
final class SystemWidgetLookTests: XCTestCase {
    @MainActor func testTheWidgetsKeepTheValuesOfTheCards() {
        XCTAssertEqual(WidgetInk.inset, CardLook.inset)
        let roles: [(WidgetInk.Role, CardLook.Role)] = [(.hero, .hero), (.figure, .figure), (.title, .title), (.label, .label), (.note, .note)]
        for (widget, card) in roles {
            XCTAssertEqual(widget.font, card.font, "\(card)")
            XCTAssertEqual(widget.tracking, card.tracking, "\(card)")
            XCTAssertEqual(widget.tone.hex, card.color, "\(card)")
        }
        let tones: [(WidgetTone, Int)] = [(.ground, CardLook.ground), (.raised, CardLook.raised), (.active, CardLook.active), (.track, CardLook.track),
                                          (.text, CardLook.text), (.quiet, CardLook.quiet), (.faint, CardLook.faint), (.accent, CardLook.accent), (.onAccent, CardLook.onAccent),
                                          (.caution, CardLook.caution), (.critical, CardLook.critical)]
        for (tone, hex) in tones { XCTAssertEqual(tone.hex, hex) }
        XCTAssertEqual(WidgetInk.pace, CardLook.Pace.arrive.rawValue)
        XCTAssertNil(WidgetInk.motion(reduced: true))
        for index in 0..<7 { XCTAssertEqual(WidgetInk.wave(index, of: 7), CardLook.wave(index, of: 7)) }
    }

    /// The clear and tinted looks of macOS keep only how solid a colour is.
    @MainActor func testTheRampKeepsItsOrderInOneColour() {
        let ramp: [WidgetTone] = [.text, .data, .quiet, .faint, .active, .track]
        XCTAssertEqual(ramp.map(\.strength), ramp.map(\.strength).sorted(by: >))
        XCTAssertGreaterThanOrEqual(WidgetTone.faint.strength, 0.5, "Words stay readable")
        XCTAssertLessThanOrEqual(WidgetTone.track.strength, 0.2, "An empty bar stays darker than a full one")
    }

    @MainActor func testOnlyDigitsAreLarge() {
        func large(_ words: String) -> [String] { WidgetFigure.split(words).filter(\.number).map(\.words) }
        XCTAssertEqual(WidgetFigure.split("2 h 20 min").map(\.words), ["2", " h ", "20", " min"])
        XCTAssertEqual(large("%68"), ["68"])
        XCTAssertEqual(large("68%"), ["68"])
        XCTAssertEqual(large("1,5 saat"), ["1,5"])
        XCTAssertEqual(large("—"), [])
    }

    /// Compare to unclipped system digits at the intended point size on this OS and display.
    @MainActor func testALargeNumberKeepsItsSize() throws {
        let sizes: [(WidgetInk.Role, CGFloat)] = [(.hero, 44), (.figure, 28)]
        for (role, size) in sizes {
            let ink = try CardInk.bounds(WidgetFigure("88", role: role), CGSize(width: 164, height: 80))
            let bare = Text(verbatim: "88").font(.system(size: size, weight: .medium))
                .tracking(role.tracking).monospacedDigit().fixedSize()
            let reference = try CardInk.bounds(bare, CGSize(width: 164, height: 80))
            XCTAssertGreaterThan(reference.height, size * 0.68)
            XCTAssertEqual(ink.height, reference.height, accuracy: 1)
        }
    }

    /// Letters and shapes begin 20 points from the edge and come no closer to any side.
    @MainActor func testEveryFaceKeepsTheInset() throws {
        let saved = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = saved }
        // Thursday, 31 December 2026 in Istanbul.
        let noon = Date(timeIntervalSince1970: 1_798_714_800)
        for english in [false, true] {
            OrbitLanguage.english = english
            let feed = WidgetFeed.sample(noon)
            for space in WidgetSpace.allCases {
                let size = CGSize(width: space == .small ? 164 : 344, height: space == .large ? 344 : 164)
                for (name, face) in faces(feed, noon, space) {
                    let ink = try CardInk.bounds(face, size), place = "\(name) \(space) \(english ? "en" : "tr")"
                    XCTAssertEqual(ink.minX, WidgetInk.inset, accuracy: 2.5, place + " left")
                    XCTAssertEqual(ink.minY, WidgetInk.inset, accuracy: 2.5, place + " top")
                    XCTAssertGreaterThan(size.width - ink.maxX, WidgetInk.inset - 2.5, place + " right")
                    // A letter like g reaches below its line.
                    XCTAssertGreaterThan(size.height - ink.maxY, WidgetInk.inset - 4.5, place + " bottom")
                }
            }
        }
    }
    @MainActor private func faces(_ feed: WidgetFeed, _ now: Date, _ space: WidgetSpace) -> [(String, AnyView)] {
        var all = [("study", AnyView(StudyWidgetFace(feed: feed, now: now, space: space))),
                   ("day", AnyView(DayWidgetFace(now: now, zone: TimeZone(identifier: "Europe/Istanbul") ?? .current, space: space)))]
        guard space != .large else { return all }
        var paused = feed
        paused.session = .init(topic: feed.recent[0], ends: nil, left: 960, total: 1500)
        var over = paused
        over.session?.left = 0
        all += [("nova", AnyView(NovaWidgetFace(feed: feed, now: now, space: space))),
                ("nova paused", AnyView(NovaWidgetFace(feed: paused, now: now, space: space))),
                ("nova finished", AnyView(NovaWidgetFace(feed: over, now: now, space: space))),
                ("tasks", AnyView(TasksWidgetFace(feed: feed, space: space))),
                ("limits", AnyView(LimitsWidgetFace(feed: feed, now: now, space: space))),
                ("countdown", AnyView(CountdownWidgetFace(feed: feed, now: now, space: space)))]
        return all
    }
}
