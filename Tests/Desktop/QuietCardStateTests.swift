import SwiftUI
import XCTest
@testable import Desk

/// Cards with one large number, one row for each question and the rare actions in a menu.
/// Their examples show one state, the hard ones stand here. Runs only with ORBIT_CARD_SHEETS.
extension CardStateTests {
    @MainActor private func sheet(_ name: String, columns: Int = 4, _ size: WidgetSize, _ cells: @MainActor (Bool) throws -> [(String, AnyView)]) throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.snapshot = OrbitFormat(choice: english ? .english : .turkish, region: Locale(identifier: english ? "en_US" : "tr_TR"))
            let list = try cells(english).map { cell in
                (cell.0, AnyView(cell.1.background { GlassFinish(style: .dusk, demo: true) }.environment(\.colorScheme, .dark)))
            }
            try export(name + (english ? "-en" : "-tr"), columns: columns, cell: size.size, list)
        }
    }

    @MainActor func testHourlyWeatherStates() throws {
        try sheet("weather-hourly", .square) { _ in
            let model = ForecastExamples.weather, fresh = WorkAge(date: .now), old = WorkAge(date: .now - 9000, limit: 1800, failed: true)
            func face(_ place: String, _ model: WeatherReading, _ age: WorkAge, _ page: ForecastPage = .hours, _ hour: Int = 0) -> AnyView {
                AnyView(ForecastFrame(place: place, age: age, credit: PlaceSource.credit(.weather, short: false)) {
                    ForecastWeather(model: model, live: true, stale: age.failed, page: .constant(page), selection: hour)
                })
            }
            let cold = WeatherReading(place: "", condition: "Thunderstorms", now: -12, currentCode: 95, feels: -19, minimum: -21, maximum: -11,
                hours: model.hours.enumerated().map { ForecastHour(name: $0.element.name, icon: 71, degrees: -12 - $0.offset, feels: -19, night: true) },
                days: zip(model.days, [(-21, -2), (-9, -8), (3, 3), (0, 7), (9, 16), (21, 29), (-3, 12)]).map { ForecastDay(name: $0.name, icon: $0.icon, low: $1.0, high: $1.1) },
                rise: "08:25", set: "17:40", sun: nil, hourlyRain: zip(model.hourlyRain, [0, 0.2, nil, 1, 4, 9, 22, 60, 12, 3, nil]).map { ($0.hour, $1) })
            return [("Hours", face("İzmir", model, fresh)), ("15:00 picked", face("İzmir", model, fresh, .hours, 5)),
                    ("7 days", face("İzmir", model, fresh, .week)), ("Sun", face("İzmir", model, fresh, .sun)),
                    ("Long city, cold, old", face("Llanfairpwllgwyngyllgogerychwyrndrobwll", cold, old)), ("Last hour picked", face("İzmir", cold, fresh, .hours, 10)),
                    ("7 days apart", face("İzmir", cold, fresh, .week)), ("Night", face("İzmir", cold, fresh, .sun))]
        }
    }

    @MainActor func testAirHoursStates() throws {
        try sheet("weather-air-hours", .square) { english in
            let model = ForecastExamples.air, fresh = WorkAge(date: .now), old = WorkAge(date: .now - 86400, limit: 7200)
            func face(_ place: String, _ model: AtmosphereReading, _ age: WorkAge, _ page: AirPage = .hours, _ hour: Int? = nil) -> AnyView {
                AnyView(ForecastFrame(place: place, age: age, credit: PlaceSource.credit(.air, short: age.caution(.now))) {
                    ForecastAtmosphere(model: model, live: true, page: .constant(page), selected: hour)
                })
            }
            let worst = AtmosphereReading(index: 180, descriptors: ["140", "1234", "–", "0"], history: [], ultraviolet: "", pollen: ["1234", "–", "0"], uvValue: nil,
                hours: model.hours.enumerated().map { ($0.element.hour, (5...8).contains($0.offset) ? nil : ($0.element.particles ?? 0) * 14) })
            let empty = AtmosphereReading(index: 12, descriptors: ["–", "–", "–", "–"], history: [], ultraviolet: "", pollen: ["–", "–", "–"])
            return [("Hours", face("İzmir", model, fresh)), ("19:00 picked", face("İzmir", model, fresh, .hours, 9)),
                    ("Pollutants", face("İzmir", model, fresh, .substances)), ("Season", face("İzmir", model, fresh, .season)),
                    ("Long city, worst, old", face("Llanfairpwllgwyngyllgogerychwyrndrobwll", worst, old)), ("Pollutants, one unknown", face("İzmir", worst, old, .substances)),
                    ("Season, unknown sun", face("İzmir", worst, old, .season)), ("No hours", face("İzmir", empty, fresh))]
        }
    }

    @MainActor func testLimitBarsStates() throws {
        try sheet("limits-bars", .square) { _ in
            let now = Date(timeIntervalSince1970: 1_798_609_140)
            func face(_ provider: LimitProvider, _ windows: [LimitWindow]) -> AnyView {
                let reading = LimitReading(windows: windows, date: now - 20)
                return AnyView(LimitBars(windows: reading.featured(at: now), provider: provider, fresh: true, now: now).padding(.top, 48).padding(WidgetSize.inset))
            }
            func period(_ minutes: Int, _ left: Double, _ reset: Double?, _ scope: LimitWindow.Scope? = nil) -> LimitWindow {
                LimitWindow(minutes: minutes, remaining: left, reset: reset.map { now + $0 }, scope: scope)
            }
            return [("Two periods", face(.codex, [period(300, 68, 10_800), period(10_080, 42, 172_800)])),
                    ("First one over", face(.codex, [period(300, 0, 10_800), period(10_080, 42, 172_800)])),
                    ("Three, little left", face(.claude, [period(300, 4, 2_350, .session), period(10_080, 94.5, 604_799), period(10_080, 12, 172_800, .named("Sonnet"))])),
                    ("Refreshing, full, no time", face(.codex, [period(300, 68, -5), period(10_080, 100, nil)])),
                    ("Only the week", face(.codex, [period(10_080, 0.0004, 604_799)]))]
        }
    }

    @MainActor func testProcessorStates() throws {
        try sheet("processor", .square) { _ in
            func face(_ data: MeterReadings, memory: Bool = false, selected: ProcessSample? = nil) -> AnyView {
                AnyView(SensorActivity(data: data, compact: true, memory: memory, selected: selected))
            }
            let usual = SystemPreview.sample
            var full = usual
            full.cpu = 1
            full.cores = (0..<24).map { (core: Int) -> Double in Double(4 + core * 37 % 7) / 10 }
            full.memoryUsed = 108_770_000_000
            full.memoryTotal = 137_438_953_472
            full.top = [.init(name: "com.apple.WebKit.WebContent", load: 1240, bytes: 13_314_000_000),
                        .init(name: "Adobe Photoshop 2027", load: 318, bytes: 3_328_000_000), .init(name: "Read", load: 19, bytes: 410_000_000)]
            full.topMemory = full.top
            func chosen(_ data: MeterReadings, memory: Bool = false) -> ProcessSample { ProcessSample(program: data.top[0], memory: memory, time: data.measuredAt ?? .distantPast) }
            return [("Usual", face(usual)), ("Memory", face(usual, memory: true)), ("One process", face(usual, selected: chosen(usual))),
                    ("All cores, long names", face(full)), ("One process, long", face(full, selected: chosen(full))),
                    ("One process, memory", face(full, memory: true, selected: chosen(full, memory: true))), ("Nothing measured", face(MeterReadings()))]
        }
    }

    @MainActor func testSharedHoursStates() throws {
        try sheet("shared-hours", .wide) { _ in
            func moment(_ stamp: String) -> Date { ISO8601DateFormatter().date(from: stamp + "Z") ?? .distantPast }
            func face(_ left: String, _ right: String, _ stamp: String, live: Bool = false, find: Bool = false, none: Bool = false, copied: Bool = false) -> AnyView {
                let pair = OverlapPair(["overlap.a": left, "overlap.b": right]), date = moment(stamp), day = OverlapDay(pair: pair, at: date)
                let slot = find ? day.firstSlot(length: 30, now: date) : nil
                return AnyView(InkOverlapFace(day: day, date: slot?.start ?? date, interactive: true, live: live, copied: copied, selected: slot, noSlot: none))
            }
            var cells = [(String, AnyView)]()
            cells.append(("Now", face("Europe/Istanbul", "Europe/London", "2026-12-29T11:05:00", live: true)))
            cells.append(("A time found", face("Europe/Istanbul", "Europe/London", "2026-12-29T11:05:00", find: true)))
            cells.append(("Other day, long names", face("America/Los_Angeles", "Asia/Kamchatka", "2026-12-30T03:30:00")))
            cells.append(("No room today", face("Europe/Istanbul", "Europe/London", "2026-12-29T14:50:00", none: true)))
            cells.append(("Never together", face("Europe/Istanbul", "Pacific/Honolulu", "2026-12-29T11:05:00", live: true)))
            cells.append(("An hour comes twice, copied", face("Europe/Berlin", "America/New_York", "2026-10-25T00:30:00", copied: true)))
            cells.append(("An hour comes twice on another day", face("Pacific/Honolulu", "America/New_York", "2026-11-01T05:30:00")))
            return cells
        }
    }

    @MainActor func testGitStates() throws {
        try sheet("git", .square) { _ in
            func face(_ text: String, partial: Bool = false, _ commits: [String] = CardSamples.commits) -> AnyView {
                AnyView(WorkGitSummary(status: WorkStatus(text, truncated: partial), commits: commits).padding(.top, 32).padding(WidgetSize.inset))
            }
            let long = "feature/very-long-branch-name-for-the-timetable"
            let many = String(repeating: "1 M. a\n", count: 128) + String(repeating: "? b\n", count: 1204) + "u UU c\nu UU d"
            var cells = [(String, AnyView)]()
            cells.append(("Clean, in sync", face("# branch.head main\n# branch.upstream origin/main\n# branch.ab +0 -0")))
            cells.append(("Clean, no remote", face("# branch.head main")))
            cells.append(("Conflicts, long names", face("# branch.head \(long)\n# branch.upstream origin/\(long)\n# branch.ab +12 -148\n" + many,
                ["4f2a91c Move the start of the spring term registration one week ahead for every faculty", "9be07d1 Week view", "17c3e5a Time zone", "0aa91fe First drawing"])))
            cells.append(("Partial result", face("# branch.head main\n# branch.upstream origin/main\n# branch.ab +0 -3\n1 M. a\nu UU c", partial: true)))
            func lost(_ trouble: WorkGitTrouble) -> AnyView {
                let tile = Tile(Record(kind: .git), preview: true)
                tile.options["source"] = "/Volumes/Okul/orbit"
                return AnyView(WorkGit(tile: tile, trouble: trouble).padding(WidgetSize.inset))
            }
            cells.append(("Share does not answer", lost(.unreachable)))
            cells.append(("Not a repository", lost(.unreadable)))
            cells.append(("No commits", face("# branch.oid (initial)\n# branch.head main\n? a", [])))
            return cells
        }
    }

    @MainActor func testBreakStates() throws {
        try sheet("breaks", columns: 3, .wide) { _ in
            let buttons = WorkMenu(orbitText("Seçenekler", "Options"), [])
            func face(_ elapsed: Int, running: Bool = true, eyes: Int = 20, stand: Int = 50, back: Int? = nil) -> AnyView {
                AnyView(BreakFace(eye: ClockBreakWait(elapsed: elapsed, period: eyes * 60, back: back), stand: ClockBreakWait(elapsed: elapsed, period: stand * 60, back: nil),
                                  every: (eyes, stand), elapsed: elapsed, running: running) { buttons }.padding(WidgetSize.inset))
            }
            func prompt(_ reminder: ClockBreakReminder) -> AnyView {
                AnyView(BreakPrompt(title: reminder.title, take: {}, postpone: {}) { buttons }.padding(WidgetSize.inset).buttonStyle(ClockPressure()))
            }
            var cells = [(String, AnyView)]()
            cells.append(("Before the start", face(0, running: false)))
            cells.append(("12:40 in", face(760)))
            cells.append(("Stand up next", face(2875)))
            cells.append(("Put off", face(1500, back: 1752)))
            cells.append(("Long intervals, paused", face(48_056, running: false, eyes: 120, stand: 119)))
            cells.append(("Both are due", prompt(.both)))
            return cells
        }
    }

    @MainActor func testFileToolStates() throws {
        try sheet("file-tools", columns: 2, .square) { _ in
            func face(_ view: WorkImages) -> AnyView { AnyView(view.padding(WidgetSize.inset)) }
            return [("A smaller picture", face(WorkImages(example: true))), ("No file yet", face(WorkImages()))]
        }
    }

    @MainActor func testUsageStates() throws {
        try sheet("usage", columns: 3, .wide) { _ in
            func face(_ values: [String: Double], tracking: Bool = true, idle: Bool = false, stopped: Bool = false) -> AnyView {
                var day = UsageDay(now: .now)
                day.values = values
                return AnyView(SensorUsageFace(day: day, tracking: tracking, idle: idle, stopped: stopped).padding(WidgetSize.inset))
            }
            let usual: [String: Double] = ["Draft": 4320, "Sketch": 2700, "Read": 1080]
            var cells = [(String, AnyView)]()
            cells.append(("Counting", face(usual)))
            cells.append(("Idle", face(["Draft": 2700], idle: true)))
            cells.append(("Stopped, long names", face(["Adobe Photoshop 2027": 38_700, "Visual Studio Code - Insiders": 3720, "Diferansiyel Denklemler": 60], tracking: false, stopped: true)))
            cells.append(("First seconds", face([:])))
            cells.append(("Half a minute", face(["Draft": 31])))
            cells.append(("Before the start", face([:], tracking: false)))
            return cells
        }
    }

    @MainActor func testUnitConverterStates() throws {
        try sheet("units", .square) { _ in
            func face(_ options: [String: String], _ text: String) -> AnyView {
                let tile = Tile(Record(kind: .convert), preview: true)
                tile.options = options
                return AnyView(WorkConverter(tile: tile, text: text).padding(WidgetSize.inset))
            }
            return [("Length", face([:], "12")), ("Temperature", face(["group": "2"], "-20")), ("Long unit and number", face(["group": "5", "5from": "m³", "5to": "gal (ABD)"], "1234567")),
                    ("Very small", face(["group": "6", "6to": "hafta"], "1")), ("Not a number", face([:], "12a"))]
        }
    }

    /// A card of the clock family at one moment, in one city.
    @MainActor private func clock(_ kind: Kind, _ stamp: String, _ options: [String: String] = [:]) -> AnyView {
        let tile = Tile(Record(kind: kind), preview: true)
        tile.options = options
        return AnyView(ClockTile(tile: tile, instant: ISO8601DateFormatter().date(from: stamp + "Z") ?? .distantPast).padding(WidgetSize.inset))
    }
    @MainActor private func city(_ name: String, _ zone: String, _ place: String) -> [String: String] { ["city": name, "skyZone": zone, "skyCoordinates": place] }

    @MainActor func testSunStates() throws {
        try sheet("sun", .square) { _ in
            let berlin = self.city("Petropavlovsk-Kamchatski", "Europe/Berlin", "52.5, 13.4"), north = self.city("Tromsø", "Europe/Oslo", "69.65, 18.96")
            var cells = [(String, AnyView)]()
            cells.append(("Afternoon", self.clock(.sun, "2026-12-29T14:05:00")))
            cells.append(("Evening", self.clock(.sun, "2026-12-29T20:05:00")))
            cells.append(("Before the sunrise, long name, clocks change", self.clock(.sun, "2026-03-29T01:12:00", berlin)))
            cells.append(("Midsummer in the north", self.clock(.sun, "2026-06-21T10:00:00", north)))
            cells.append(("Short day in the north", self.clock(.sun, "2026-11-24T10:00:00", north)))
            return cells
        }
    }

    @MainActor func testClipboardStates() throws {
        try sheet("clipboard", .square) { _ in
            func face(_ texts: [String], stopped: Bool = false, copied: String? = nil) -> AnyView {
                var history = WorkClipboardHistory()
                history.start(at: 0)
                for (n, text) in texts.reversed().enumerated() { _ = history.receive(text, at: n + 1, blocked: false) }
                if stopped { history.stop() }
                return AnyView(WorkClipboard(example: true, history: history, copied: copied).padding(WidgetSize.inset))
            }
            let long = "Öğrenci işleri bahar dönemi ders kayıtlarının başlangıç gününü bir hafta öne aldı, ayrıntılar bölüm sayfasında"
            return [("Three texts", face(["Tasarım taslağı", "https://example.org", "Yarın saat 10.00, atölye"])),
                    ("One copied, a long one", face(["Design draft", long, "https://example.org/a/very/long/address/without/any/space/2026/12/29", "One", "Two", "Three", "Four"], copied: long)),
                    ("Stopped", face(["Tasarım taslağı"], stopped: true)), ("Waiting", face([]))]
        }
    }

    @MainActor func testPasswordStates() throws {
        try sheet("password", columns: 2, .wide) { _ in
            func face(_ secret: String, _ length: Int = 20, shown: Bool = false) -> AnyView {
                AnyView(WorkSecret(secret: secret, length: length, shown: shown).padding(WidgetSize.inset))
            }
            // A made up row of letters, never one that the card could hand out.
            return [("Nothing yet", face("")), ("Hidden", face(String(repeating: "x", count: 20))),
                    ("Longest, hidden", face(String(repeating: "x", count: 32), 32)), ("Longest, shown", face(String(repeating: "example-", count: 4), 32, shown: true))]
        }
    }

    /// The lease of these cards answers by itself. No Mac is kept awake.
    @MainActor func testSleepControlStates() throws {
        try sheet("sleep", columns: 2, .wide) { _ in
            func face(_ minutes: Int, display: Bool = false, start: Bool = false, denied: Bool = false) -> AnyView {
                let driver = IdleSleepDriver(acquire: { _, _ in denied ? nil : 1 }, release: { _ in })
                let assertion = WorkAssertion(lease: IdleSleepLease(driver: driver, center: NotificationCenter()))
                assertion.minutes = minutes
                assertion.display = display
                if start { assertion.start() }
                return AnyView(WorkAwake(assertion: assertion).padding(WidgetSize.inset))
            }
            return [("Ready", face(30)), ("Until stopped, display on", face(0, display: true)), ("Running", face(300, start: true)),
                    ("Running until stopped", face(0, display: true, start: true)), ("Refused", face(120, start: true, denied: true))]
        }
    }

    @MainActor func testWorldMapStates() throws {
        try sheet("map", .square) { _ in
            var cells = [(String, AnyView)]()
            cells.append(("Day", self.clock(.map, "2026-12-29T14:05:00")))
            cells.append(("Another day, long name", self.clock(.map, "2026-12-29T22:05:00", self.city("Petropavlovsk-Kamchatski", "Asia/Kamchatka", "53.02, 158.65"))))
            cells.append(("Yesterday", self.clock(.map, "2026-06-21T02:05:00", self.city("Honolulu", "Pacific/Honolulu", "21.3, -157.86"))))
            return cells
        }
    }

    @MainActor func testMoonStates() throws {
        try sheet("moon", .square) { _ in
            var cells = [(String, AnyView)]()
            cells.append(("Longest name", self.clock(.moon, "2026-12-29T14:05:00")))
            cells.append(("Full", self.clock(.moon, "2026-12-24T02:00:00")))
            cells.append(("New, south", self.clock(.moon, "2026-12-09T02:00:00", self.city("Petropavlovsk-Kamchatski", "Australia/Sydney", "-33.87, 151.21"))))
            return cells
        }
    }

    /// The time and the buttons have to stand in the same place in all four.
    @MainActor func testStopwatchStates() throws {
        try sheet("stopwatch", .square) { _ in
            let stamp = "2026-12-29T14:05:00", running = String((ISO8601DateFormatter().date(from: stamp + "Z") ?? .distantPast).timeIntervalSince1970)
            let laps = "34.24,78.95,117.85,150.87,192.07"
            var cells = [(String, AnyView)]()
            cells.append(("Before the start", self.clock(.stopwatch, stamp)))
            cells.append(("Running", self.clock(.stopwatch, stamp, ["elapsed": "83.46", "anchor": running])))
            cells.append(("Running with laps", self.clock(.stopwatch, stamp, ["elapsed": "200.51", "anchor": running, "laps": laps])))
            cells.append(("Stopped after hours", self.clock(.stopwatch, stamp, ["elapsed": "36200.51", "laps": "34.24,78.95"])))
            return cells
        }
    }
}
