import SwiftUI
import XCTest
@testable import Desk

/// The scenes, the sky, the simple clock and the study status in the states that
/// the catalog does not show.
extension CardStateTests {
    @MainActor private func eachSceneLanguage(_ run: @MainActor (String) throws -> Void) throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.english = english
            try run(english ? "en" : "tr")
        }
    }
    @MainActor private func card(light: Bool = false, _ content: some View) -> AnyView {
        AnyView(content.buttonStyle(CardPress(dims: true)).padding(16).background(light ? Color(white: 0.98) : Color.rgb(0x090B10))
            .environment(\.colorScheme, light ? .light : .dark))
    }

    @MainActor func testHourglassStates() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        try eachSceneLanguage { language in
            @MainActor func face(_ label: String = "", seconds: Int = 300, after: Double? = nil, paused: Bool = false, silenced: Bool = false, light: Bool = false, over: Bool = false, metal: Bool = true) -> AnyView {
                let tile = Tile(Record(kind: .hourglass))
                tile.label = label
                tile.timer.configure(seconds: seconds)
                let now = start + (after ?? 0)
                if after != nil { tile.timer.toggle(at: start) }
                if paused { tile.timer.toggle(at: now) }
                tile.timer.update(at: now)
                if silenced { tile.timer.silence() }
                let stage = IslandPresentation(kind: .hourglass, supports3D: metal && SceneMotion.supports3D)
                return card(light: light, HourglassCard(tile: tile, stage: stage, now: now, over: over))
            }
            try export("scenes-hourglass-" + language, columns: 4, cell: .init(width: 320, height: 320), [
                ("Ready", face()), ("Running", face(seconds: 1500, after: 624)), ("Nearly over", face(after: 290)), ("Over", face(after: 300)), ("Finished", face(after: 300, silenced: true)),
                ("Paused", face(after: 100, paused: true)), ("24 hours", face(seconds: 86_400, after: 1)),
                ("Long name", face("Akşam yemeği için fırındaki sebzeleri çevir", after: 60)), ("Slider", face(over: true)),
                ("Pearl", face(after: 150, light: true)), ("No Metal", face(after: 150, metal: false))
            ])
        }
    }

    @MainActor func testMacStates() throws {
        try eachSceneLanguage { language in
            @MainActor func face(_ power: SystemReadings.Power, light: Bool = false, over: Bool = false, metal: Bool = true) -> AnyView {
                let stage = IslandPresentation(kind: .mac, supports3D: metal && SceneMotion.supports3D)
                return card(light: light, MacCard(tile: Tile(Record(kind: .mac)), stage: stage, live: false, fixed: power, over: over))
            }
            let charging = SystemReadings.Power(level: 0.74, charging: true, plugged: true, minutes: 48, hasBattery: true)
            let battery = SystemReadings.Power(level: 0.58, minutes: 250, hasBattery: true, onBattery: true)
            let early = SystemReadings.Power(level: 0.58, hasBattery: true, onBattery: true)
            let low = SystemReadings.Power(level: 0.09, minutes: 22, hasBattery: true, onBattery: true)
            let adapter = SystemReadings.Power(level: 0.8, plugged: true, adapterWatts: 70, hasBattery: true)
            let full = SystemReadings.Power(level: 1, plugged: true, adapterWatts: 140, hasBattery: true)
            try export("scenes-mac-" + language, columns: 4, cell: .init(width: 320, height: 320), [
                ("Charging", face(charging)), ("On battery", face(battery)), ("No time yet", face(early)), ("Low", face(low)),
                ("On the adapter", face(adapter)), ("Full", face(full)), ("No battery", face(.init(hasBattery: false))), ("Not readable", face(.init(hasBattery: true))),
                ("Sliders", face(battery, over: true)), ("Pearl", face(battery, light: true)), ("No Metal", face(charging, metal: false))
            ])
        }
    }

    @MainActor func testCottageStates() throws {
        let now = Date.now
        try eachSceneLanguage { language in
            @MainActor func face(_ model: CottageModel, light: Bool = false, over: Bool = false) -> AnyView {
                let stage = IslandPresentation(kind: .landscape, supports3D: SceneMotion.supports3D)
                return card(light: light, CottageCard(tile: Tile(Record(kind: .landscape)), stage: stage, now: now, fixed: model, over: over))
            }
            let fresh = WorkAge(date: now - 300, limit: 3600), old = WorkAge(date: now - 10_800, limit: 3600)
            let failed = WorkAge(date: now - 1200, limit: 3600, failed: true, reason: "–")
            let long = "Llanfairpwllgwyngyllgogerychwyrndrobwllll"
            try export("scenes-cottage-" + language, columns: 4, cell: .init(width: 320, height: 320), [
                ("No city", face(.init())), ("No city, night", face(.init(night: true))), ("City chosen", face(.init(city: "San Francisco"))),
                ("Loading", face(.init(city: "San Francisco", busy: true))),
                ("No reading", face(.init(city: "San Francisco", issue: orbitText("Hizmete ulaşılamadı.", "The service did not respond.")))),
                ("Partly cloudy", face(.init(city: "San Francisco", degrees: orbitText("21,4°", "21.4°"), code: 2, age: fresh))),
                ("Overcast", face(.init(city: "Oslo", degrees: "4°", code: 3, age: fresh))),
                ("Rain at night", face(.init(night: true, city: "Bergen", degrees: "9°", code: 61, age: fresh))),
                ("Old", face(.init(city: long, degrees: orbitText("-12,5°", "-12.5°"), code: 95, age: old))),
                ("Refresh failed", face(.init(night: true, city: "Oslo", degrees: "-3°", code: 0, age: failed, issue: "–"))),
                ("Slider", face(.example, over: true)), ("Pearl", face(.example, light: true))
            ])
        }
    }

    @MainActor func testSkyAndClockStates() throws {
        try eachSceneLanguage { language in
            @MainActor func sky(over: Bool = false, paused: Bool = false) -> AnyView {
                let tile = Tile(Record(kind: .stars))
                tile.motionPaused = paused
                return card(StarCard(tile: tile, live: false, visible: false, over: over))
            }
            @MainActor func clock(_ design: Int, _ text: String, twelve: Bool = false, over: Bool = false, light: Bool = false) -> AnyView {
                let tile = Tile(Record(kind: .simpleClock))
                tile.options["design"] = String(design)
                return card(light: light, SimpleClock(tile: tile, text: text, twelveHour: twelve, moving: false, choosing: .constant(false), over: over)
                    .frame(width: 288, height: 136))
            }
            let late = orbitText("ÖS 12:48", "12:48 PM"), early = orbitText("ÖÖ 9:59", "9:59 AM")
            try export("scenes-sky-clock-" + language, columns: 3, cell: .init(width: 320, height: 168), [
                ("Sky", sky()), ("Pointer", sky(over: true)), ("Paused", sky(over: true, paused: true)),
                ("Default", clock(0, "20:08", over: true)), ("9:59", clock(0, early, twelve: true)), ("12:48", clock(0, late, twelve: true)),
                ("Serif", clock(1, "11:11")), ("Heavy", clock(12, late, twelve: true)), ("Heavy mono", clock(14, late, twelve: true)),
                ("Mono", clock(10, "20:08")), ("Heavy, 24 hours", clock(12, "20:08")), ("Pearl", clock(3, "20:08", over: true, light: true))
            ])
            let all = (0..<16).map { index in clock(index, late, twelve: true) }
            let names = (0..<16).map(ClockTypeChoice.title)
            try export("scenes-typefaces-a-" + language, columns: 4, cell: .init(width: 320, height: 168), Array(zip(names, all).prefix(8)))
            try export("scenes-typefaces-b-" + language, columns: 4, cell: .init(width: 320, height: 168), Array(zip(names, all).suffix(8)))
            let tile = Tile(Record(kind: .simpleClock))
            tile.options["design"] = "6"
            try export("scenes-typeface-panel-" + language, columns: 1, cell: .init(width: 272, height: 330), [
                ("Panel", AnyView(TypefacePanel(tile: tile, close: {}).background(Color(white: 0.16))))
            ])
        }
    }

    @MainActor func testStudyStatusStates() throws {
        let today = Calendar.current.startOfDay(for: .now)
        @MainActor func week(_ minutes: [Int]) -> [StudyStatus.Day] {
            minutes.enumerated().map { entry in
                .init(date: Calendar.current.date(byAdding: .day, value: entry.offset - 6, to: today) ?? today, seconds: entry.element * 60, today: entry.offset == 6)
            }
        }
        let days = week([95, 0, 140, 210, 12, 60, 95]), empty = week([0, 0, 0, 0, 0, 0, 0])
        typealias Person = StudyStatus.Person
        let deniz = Person(id: "1", name: "Deniz", state: .study), mira = Person(id: "2", name: "Mira", state: .rest)
        let long = Person(id: "3", name: "Maximilian Alexander Hohenst")
        let hosted = [Person(id: "4", name: "Ada", state: .study, seconds: 6120, hosted: true), Person(id: "5", name: "Can", state: .rest, seconds: 2400, hosted: true),
                      Person(id: "6", name: "Ece", state: .away, hosted: true), Person(id: "7", name: "Kerem", state: .idle, seconds: 900, hosted: true)]
        let everyone = [deniz, mira, long] + hosted
        var stale = Array(hosted.prefix(3))
        for i in stale.indices { stale[i].stale = true }
        try eachSceneLanguage { language in
            @MainActor func face(page: Int = 0, _ status: StudyStatus) -> AnyView { card(StudyStatusFace(status: status, page: page)) }
            try export("scenes-status-" + language, columns: 4, cell: .init(width: 320, height: 320), [
                ("No friends", face(.init(own: .study, total: 5700, days: days))), ("No timer, empty week", face(.init(days: empty))),
                ("One friend", face(.init(own: .rest, total: 5700, days: days, people: [deniz], allowed: 1))),
                ("Two friends", face(.init(own: .paused, total: 48, days: days, people: [deniz, long]))),
                ("Three friends", face(.init(own: .study, total: 90_000, people: [deniz, mira, long], allowed: 3))),
                ("Both sources", face(.init(total: 5700, people: everyone, allowed: 2, server: .init(sharing: true)))),
                ("Next page", face(page: 1, .init(total: 5700, people: everyone, allowed: 2, server: .init(sharing: true)))),
                ("Server only", face(.init(own: .study, total: 5700, people: Array(hosted.prefix(3)), server: .init()))),
                ("Server offline", face(.init(own: .study, total: 5700, people: stale, server: .init(sharing: true, offline: true)))),
                ("Friends offline", face(.init(own: .study, total: 5700, days: days, people: [Person(id: "1", name: "Deniz")], allowed: 1, offline: true))),
                ("Requests", face(.init(total: 5700, days: days, people: [deniz], server: .init(sharing: true), requests: 2))),
                ("First request", face(.init(total: 5700, days: days, server: .init(), requests: 1)))
            ])
        }
    }
}
