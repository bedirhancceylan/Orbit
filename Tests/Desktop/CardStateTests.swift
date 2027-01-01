import XCTest
import SwiftUI
import AppKit
import Vision
@testable import Desk

/// States that the catalog does not show, side by side for review. Runs only
/// with ORBIT_CARD_SHEETS. Every value comes from an example.
final class CardStateTests: XCTestCase {
    @MainActor func export(_ name: String, columns: Int, cell: CGSize, _ faces: [(String, AnyView)]) throws {
        guard let path = ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] else {
            throw XCTSkip("Set ORBIT_CARD_SHEETS to export card states.")
        }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let rows = (faces.count + columns - 1) / columns
        let size = CGSize(width: CGFloat(columns) * (cell.width + 16) + 16, height: CGFloat(rows) * (cell.height + 36) + 8)
        let grid = VStack(alignment: .leading, spacing: 8) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 16) {
                    ForEach(row * columns..<min((row + 1) * columns, faces.count), id: \.self) { i in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(faces[i].0).font(.system(size: 13, weight: .semibold)).frame(height: 20)
                            faces[i].1.frame(width: cell.width, height: cell.height)
                                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                        }.foregroundStyle(.white)
                    }
                }
            }
        }.padding(16).frame(width: size.width, height: size.height, alignment: .topLeading).background(Color(white: 0.3))
        let bitmap = try CardSheetTests.image(grid, size, scale: 2, settle: 0.4)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: folder.appendingPathComponent("states-\(name).png"))
    }

    @MainActor func testLimitStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let now = Date(timeIntervalSince1970: 1_798_609_140)
        func ring(_ week: Double, _ session: Double, busy: Bool = false) -> LimitRingData {
            let reading = LimitReading(windows: [.init(minutes: 300, remaining: session, reset: now + 9000),
                                                 .init(minutes: 10080, remaining: week, reset: now + 260_000)], date: now - 20)
            return .init(weekly: reading.weekly(at: now), session: reading.session(at: now), measured: now - 20, busy: busy)
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            func pair(_ chat: LimitRingData, _ claude: LimitRingData, time: Double = 0.65) -> AnyView {
                AnyView(PairedLimits(providers: [.codex, .claude], data: [.codex: chat, .claude: claude], live: false, select: { _ in }, date: now, time: time))
            }
            let week = ring(42, 68).weekly
            let detail = AnyView(ZStack {
                InkColor.black
                QuotaWater(rings: [.init(provider: .claude, fraction: 0.42, slot: 0, name: "", reset: nil)], y: QuotaFace.middle, time: 2, live: false, zoom: QuotaFace.side / 112)
                QuotaFace(title: "Claude", remaining: week?.remaining, lines: QuotaFace.detail(week?.remaining, week?.renewal)).position(x: 160, y: 80)
            })
            try export("limits-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), [
                ("Both", pair(ring(68, 41), ring(42, 88))), ("Later", pair(ring(68, 41), ring(42, 88), time: 7.3)),
                ("Later still", pair(ring(68, 41), ring(42, 88), time: 21.9)), ("Nearly empty, full", pair(ring(4, 0), ring(100, 100))),
                ("Asking again", pair(ring(68, 41, busy: true), ring(42, 88))), ("Pointer on a ring", detail)
            ])
        }
    }

    @MainActor func testNetworkStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        typealias Frame = NetworkTrafficFrame
        func frame(_ rates: [(Double, Double)], link: NetworkLink? = .init(media: [.wifi]), status: Frame.Status = .active) -> Frame {
            let list = rates.enumerated().map { Frame.Reading(end: Double($0.offset + 1), span: 1, down: $0.element.0, up: $0.element.1) }
            let now = Double(rates.count)
            return Frame(samples: list.filter { $0.end > now - 30 }, now: now, status: status, minute: list, link: link)
        }
        // One statement per value keeps the type checker fast.
        func series(_ rate: (Int, Double) -> (Double, Double)) -> [(Double, Double)] {
            var list = [(Double, Double)]()
            for i in 0..<60 { list.append(rate(i, Double(i))) }
            return list
        }
        let page = series { i, _ in
            let step = i % 14
            if step == 3 { return (38, 1.1) }
            return (step == 4 ? 12 : 0.4, 0.05)
        }
        let download = series { i, t in
            if i < 20 { return (0.2, 0.05) }
            let down: Double = 620 + 160 * sin(t / 3), up: Double = 9 + 2 * cos(t / 2)
            return (down, up)
        }
        let upload = series { _, t in
            let down: Double = 1.2 + sin(t / 4), up: Double = 34 + 9 * sin(t / 5)
            return (down, up)
        }
        let spike = series { i, t in
            if i == 40 { return (900, 20) }
            let down: Double = 0.30 + 0.12 * sin(t)
            return (down, 0.08)
        }
        let gigabit = series { _, t in
            let down: Double = 1800 + 300 * sin(t / 4)
            return (down, 220)
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            let faces: [(String, Frame)] = [
                ("Web page", frame(page)), ("Large download", frame(download, link: .init(media: [.ethernet]))),
                ("Upload with VPN", frame(upload, link: .init(media: [.wifi], vpn: true))), ("Old spike, small traffic", frame(spike)),
                ("Quiet", frame(Array(repeating: (0, 0), count: 60), status: .quiet)),
                ("Disconnected", frame(page, link: nil, status: .disconnected)), ("60 s of the page", frame(page).extended),
                ("60 s with the spike", frame(spike).extended), ("Gigabit", frame(gigabit))
            ]
            try export("network-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168),
                       faces.map { ($0.0, AnyView(NetworkTrafficFace(frame: $0.1, style: .ink))) } + [
                        ("First reading", AnyView(NetworkTrafficFace(frame: .warming, style: .ink))),
                        ("Bytes, dark", AnyView(NetworkTrafficFace(frame: frame(page), style: .bytes).background(InkColor.hex(CardLook.ground)).environment(\.colorScheme, .dark))),
                        ("Bytes, light", AnyView(NetworkTrafficFace(frame: frame(page), style: .bytes).background(.white).environment(\.colorScheme, .light)))
                       ])
        }
    }

    @MainActor func testNovaMirrorsOtherCounters() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let colors = GapPalette(dark: true), now = Date(timeIntervalSince1970: 1_798_609_140)
        @MainActor func face(_ kind: Kind, _ options: [String: String], minutes: Double, label: String = "") throws -> AnyView {
            let tile = Tile(Record(kind: kind))
            tile.options = options
            tile.options["anchor"] = String(now.timeIntervalSince1970 - minutes * 60)
            tile.label = label
            let counter = try XCTUnwrap(GapConflict(tile, at: now))
            return AnyView(ZStack(alignment: .topLeading) {
                colors.card
                GapCounterStrip(counter: counter, now: now, colors: colors, visible: false, reduced: true).position(x: 160, y: GapCounterStrip.middle)
                GapHourRow(origin: CounterTimeline(counter, now: now).origin, colors: colors, twelveHour: nil, chosen: now).position(x: 160, y: GapCounterStrip.hours)
            }.frame(width: 320, height: 168).foregroundStyle(colors.text))
        }
        let plan = ["focus": "48", "rest": "5", "long": "15", "rounds": "4"]
        for english in [false, true] {
            OrbitLanguage.english = english
            try export("nova-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), [
                ("Pomodoro, 16 min in", face(.pomodoro, plan, minutes: 16)),
                ("Pomodoro with a topic", face(.pomodoro, plan, minutes: 41, label: "Diferansiyel denklemler")),
                ("Pomodoro on a break", face(.pomodoro, plan, minutes: 50)),
                ("Before the long break", face(.pomodoro, plan, minutes: 48 * 3 + 15 + 30)),
                ("Stopwatch", face(.stopwatch, ["laps": "300,1500"], minutes: 38)),
                ("Long stopwatch", face(.stopwatch, [:], minutes: 200))
            ])
        }
    }

    /// The shuttle while one slips away, at the end of the day and after the term.
    @MainActor func testShuttleStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let example = CampusPlan.example, term = CampusPlan(favorite: "levent-out")
        let moments: [(String, CampusPlan, Date)] = [
            ("In time", example, CampusPlan.exampleMoment), ("Buffer used up", example, CampusClock.date(2026, 12, 28, 18, 20)),
            ("18:30 out of reach", example, CampusClock.date(2026, 12, 28, 18, 24)),
            ("Last one out of reach", example, CampusClock.date(2026, 12, 28, 19, 24)),
            ("Friday, next on Sunday", term, CampusClock.date(2026, 12, 25, 19, 35)),
            ("After the term", term, CampusClock.date(2026, 12, 31, 18, 24))
        ]
        for english in [false, true] {
            OrbitLanguage.english = english
            let classic = moments.map { name, plan, now in (name, AnyView(ShuttleFace(tile: Tile(PanelID.shuttle.record())).face(plan, at: now).background(Color(white: 0.12)))) }
            let ink = moments.map { name, plan, now in (name, AnyView(InkSurface(state: plan.ink(at: now)))) }
            try export("shuttle-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), classic + ink)
        }
    }

    /// Rain that falls now, rain that is still to come, and hours that name none as the calmest.
    @MainActor func testRainStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        func card(_ amounts: [Double?], from hour: Int = 10, selected: Int = 0) -> AnyView {
            let hours = amounts.indices.map { String(format: "%02d:00", (hour + $0) % 24) }
            return AnyView(InkSurface(state: .rain(hours, amounts, selected: selected, calm: RainCalm.hour(amounts))))
        }
        let wet: [Double?] = [1.2, 2.1, 3.2, 1.8, 1.1, 0.5, 0, 0, 0.4, 1.4, 0.2]
        for english in [false, true] {
            OrbitLanguage.snapshot = OrbitFormat(choice: english ? .english : .turkish, region: Locale(identifier: "en_US"))
            try export("rain-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), [
                ("Rain now", card(wet)),
                ("Calmest hour chosen", card(wet, selected: 6)),
                ("No dry hour, over midnight", card([22, 16, 13, 15, 18, 12.25, 18, 13, 12.5, 21, 60], from: 18)),
                ("Dry now", card([0, 0, 0, 0.4, 1.2, 2.1, 3.2, 1.8, 1.1, 0.5, 0.2], selected: 4)),
                ("An hour missing", card([1.2, 2, nil, 0, 0, 1, 2, 0, 0, 0, 0])),
                ("Dry", card(Array(repeating: 0, count: 11)))
            ])
        }
    }

    /// Nova from the first look to the end of a session, with and without a topic.
    @MainActor func testNovaTopicStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        typealias Scenario = GapWindowTests.Scenario
        @MainActor func face(naming: Bool = false, typed: String = "", picking: Bool = false, minutes: Int = 25, _ prepare: @MainActor (Scenario) -> Void = { _ in }) -> AnyView {
            let s = Scenario()
            // What was studied before fills the suggestions and the colours.
            for (days, topic) in [(4.0, "CS 301"), (3, "CS 310"), (2, "Bitirme projesi"), (1, "Lineer cebir")] {
                let id = UUID(), start = s.now - days * 86400
                s.desk.focus.archive.sessions[id] = FocusEntry(id: id, widget: id, label: topic, started: start,
                                                               spans: [.init(start: start, end: start + 3000)], completed: true)
            }
            prepare(s)
            let card = InkGapFace(tile: s.tile, desk: s.desk, plan: s.plan, now: s.now, minutes: minutes, reference: s.now, visible: false,
                                  refresh: {}, naming: naming, topicInput: typed, picking: picking)
            // The model must outlive the picture.
            return AnyView(card.onDisappear { _ = s })
        }
        @MainActor func run(_ s: Scenario, _ topic: String, minutes: Double = 9) {
            s.desk.setGapTopic(s.tile, topic)
            s.start()
            s.advance(minutes * 60)
            s.update()
        }
        let tasks: [(String, String, Int?)] = [("Okuma", "", 15), ("Rapor", "CS 310", 40), ("Diferansiyel denklemler ödevinin son bölümü", "", 120)]
        for english in [false, true] {
            OrbitLanguage.english = english
            try export("nova-tasks-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), [
                ("Tasks fit", face { $0.busy(30); $0.tasks(tasks) }),
                ("Tasks fit, no plan", face { $0.tasks(tasks) }),
                ("Tasks fit, two free hours", face { $0.busy(125); $0.tasks(tasks) }),
                ("Choosing", face(picking: true) { $0.busy(30); $0.tasks(tasks) }),
                ("Choosing in five minutes", face(picking: true, minutes: 5) { $0.busy(7); $0.tasks(tasks) }),
                ("Chosen", face(minutes: 28) { s in
                    s.busy(30)
                    let list = s.tasks(tasks)
                    s.desk.chooseGapTask(s.tile, list.studyBoard.rows[1].id, at: s.now)
                }),
                ("No task fits", face { $0.busy(6); $0.tasks(tasks) })
            ])
            try export("nova-topics-" + (english ? "en" : "tr"), columns: 4, cell: .init(width: 320, height: 168), [
                ("Ready", face()), ("Ready, with a topic", face { $0.desk.setGapTopic($0.tile, "CS 301") }),
                ("Ready, a long topic", face { $0.desk.setGapTopic($0.tile, "Diferansiyel denklemler") }),
                ("Ready, an event ahead", face { $0.busy(55); $0.desk.setGapTopic($0.tile, "CS 310") }),
                ("Naming", face(naming: true)), ("Naming, typing", face(naming: true, typed: "cs")),
                ("Naming, a new topic", face(naming: true, typed: "CS301")),
                ("Naming, one is set", face(naming: true, typed: "CS 301") { $0.desk.setGapTopic($0.tile, "CS 301") }),
                ("Running", face { run($0, "") }), ("Running, with a topic", face { run($0, "CS 301") }),
                ("Running, a long topic", face { run($0, "Diferansiyel denklemler ve uygulamaları") }),
                ("Renaming a session", face(naming: true, typed: "CS 301") { run($0, "CS 301") }),
                ("Paused", face { run($0, ""); _ = $0.desk.pauseGap($0.tile) }),
                ("Paused, with a topic", face { run($0, "Lineer cebir"); _ = $0.desk.pauseGap($0.tile) }),
                ("Ended early, two topics", face { s in
                    run(s, "CS 301")
                    s.desk.setGapTopic(s.tile, "CS 310")
                    s.advance(300)
                    s.update()
                    if let request = s.desk.beginEndingGap(s.tile) { _ = s.desk.confirmEndGap(s.tile, request: request) }
                    s.desk.hasStarted = true
                }),
                ("Finished", face { run($0, "", minutes: 25); $0.tile.acknowledge(); $0.desk.hasStarted = true }),
                ("Finished, with a topic", face { run($0, "Bitirme projesi", minutes: 25); $0.tile.acknowledge(); $0.desk.hasStarted = true }),
                ("Naming a finished session", face(naming: true, typed: "Bi") { run($0, "", minutes: 25); $0.tile.acknowledge(); $0.desk.hasStarted = true }),
                ("Running until noon", face { $0.advance(60 * 60); run($0, "CS 301") })
            ])
        }
    }

    /// Upcoming and Nova with a calendar file that was read twenty days ago.
    @MainActor func testOldCalendarCopyStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        @MainActor func upcoming(_ kind: CampusCategory?, hours: Double = 0.5, allDay: Bool = false, denied: Bool = false, classic: Bool = false) -> AnyView {
            let tile = Tile(PanelID.calendar.record())
            var agenda = CampusAgenda(imported: ["f": Date.now - 20 * 86400])
            if let kind {
                let start = Date.now + hours * 3600
                agenda.saved = (0..<(classic ? 4 : 1)).map { i in
                    let begin = start + Double(i) * 5400
                    return CampusEvent(id: String(i), source: "f", title: orbitText("Fizik proje raporu", "Physics project report"), kind: kind,
                                       start: begin, end: begin + 3600, allDay: allDay)
                }
            }
            if denied { agenda.calendarID = "demo" }
            tile.campusAgenda = agenda
            if classic { return AnyView(UpcomingFace(tile: tile).scaleEffect(168.0 / 252).frame(width: 320, height: 168).background(Color.rgb(0x1a1d24))) }
            return AnyView(InkUpcoming(tile: tile, session: tile.campus, visible: kind == .homework))
        }
        @MainActor func nova(busy: Bool, inspecting: Bool = false) -> AnyView {
            let s = GapWindowTests.Scenario()
            if busy { s.busy(55) }
            s.tile.campusAgenda.imported = ["f": s.now - 20 * 86400]
            let card = InkGapFace(tile: s.tile, desk: s.desk, plan: s.plan, now: s.now, minutes: 25, reference: s.now, visible: false,
                                  refresh: {}, inspecting: inspecting)
            return AnyView(card.onDisappear { _ = s })
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            try export("old-copy-" + (english ? "en" : "tr"), columns: 3, cell: WidgetSize.wide.size, [
                ("Class", upcoming(.lesson)), ("All day", upcoming(.exam, hours: 48, allDay: true)), ("Nothing left", upcoming(nil)),
                ("Assignment", upcoming(.homework, hours: 5)), ("Assignment, no access", upcoming(.homework, hours: 5, denied: true)),
                ("Classic", upcoming(.lesson, classic: true)),
                ("Nova, an event ahead", nova(busy: true)), ("Nova, looking closer", nova(busy: true, inspecting: true)), ("Nova, nothing planned", nova(busy: false))
            ])
        }
    }

    @MainActor func testStudyWeekStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let base = StudyWeekCard.sample
        func card(_ hours: Bool = false, now: Date? = nil, chosen: String? = nil, on day: Date? = nil, _ change: (inout FocusArchive) -> Void = { _ in }) -> AnyView {
            var archive = base.archive
            change(&archive)
            return AnyView(StudyWeekCard(now: now ?? base.now, archive: archive, live: [], desk: nil, chosen: chosen, selection: day, showsHours: hours))
        }
        let today = base.archive.calendar.startOfDay(for: base.now)
        /// Everything the week holds, renamed. Nil keeps the time without a topic.
        func topics(_ archive: inout FocusArchive, _ name: (Int) -> String) {
            for (index, id) in archive.sessions.values.sorted(by: { $0.started < $1.started }).map(\.id).enumerated() {
                archive.sessions[id]?.spanTopics = nil
                archive.sessions[id]?.label = name(index)
            }
        }
        /// A day that is cut again and again.
        func cut(_ archive: inout FocusArchive, into names: [String]) {
            archive.sessions = archive.sessions.filter { !archive.calendar.isDate($0.value.started, inSameDayAs: today) }
            for (index, name) in names.enumerated() {
                let id = UUID(), start = today + 8 * 3600 + Double(index) * 1200
                archive.sessions[id] = FocusEntry(id: id, widget: id, label: name, started: start, spans: [.init(start: start, end: start + 1140)], completed: true)
            }
        }
        func ago(_ days: Int) -> Date { base.archive.calendar.date(byAdding: .day, value: -days, to: today)! }
        /// The week of a new user: one long day, nothing else, and two days to come.
        let friday = base.archive.calendar.date(byAdding: .day, value: -2, to: base.now)!
        func single(_ archive: inout FocusArchive) {
            let id = UUID(), start = ago(4) + 10 * 3600
            archive = FocusArchive(timeZone: "GMT")
            archive.ledger = StudyLedger(since: ago(3))
            archive.sessions[id] = FocusEntry(id: id, widget: id, label: "", started: start, spans: [.init(start: start, end: start + 18480)], completed: true)
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            try export("study-" + (english ? "en" : "tr"), columns: 3, cell: WidgetSize.square.size, [
                ("Week, goal reached", card()), ("Hours of the day", card(true)), ("Goal not reached", card { $0.goal = 240 }),
                ("No goal", card { $0.goal = nil }), ("Day reset", card { $0.ledger?.cutoffs[today] = [base.now] }),
                ("First use", card { $0 = FocusArchive(timeZone: "GMT") }), ("No topics", card { topics(&$0) { _ in "" } }),
                ("One topic chosen", card(chosen: StudyTopic.id("CS 310"))), ("Hours, one topic chosen", card(true, chosen: StudyTopic.id("CS 301"))),
                ("301, 310, 301", card { cut(&$0, into: ["CS 301", "CS 310", "CS 301"]) }),
                ("Long names", card { cut(&$0, into: ["Diferansiyel denklemler ve uygulamaları", "", "Bilgisayar mimarisi laboratuvarı"]) }),
                ("Sixteen topics", card { cut(&$0, into: (1...16).map { "T\($0)" }) }), ("Sixteen topics, hours", card(true) { cut(&$0, into: (1...16).map { "T\($0)" }) }),
                ("Another day", card(on: ago(3))), ("One day of a week", card(now: friday, single)), ("An unknown day", card(now: friday, on: ago(6), single)),
                ("A day to come", card(now: friday, on: today, single)), ("An empty week", card(on: ago(7))), ("Twelve hours", card { cut(&$0, into: (1...36).map { $0 < 20 ? "Diferansiyel" : "Mekanik" }); $0.goal = 600 })
            ])
        }
    }

    @MainActor func testUpdateNoticeStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        func notice(_ subject: ReleaseNoticeModel.Subject, news: ReleaseNoticeModel.News = .closed, state: ReleaseMenuState = .ready,
                    progress: Double? = nil, light: Bool = false) -> AnyView {
            let desk = Desktop(file: LayoutFile(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
            desk.releaseState = state
            desk.releaseProgress = progress
            let model = ReleaseNoticeModel(subject)
            model.news = news
            model.entered = true
            return AnyView(ReleaseNoticeView(desk: desk, model: model) { _ in }.environment(\.colorScheme, light ? .light : .dark))
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            let few = ReleaseNoticeModel.News.shown(Array(ReleaseNews.included.prefix(4)))
            try export("update-" + (english ? "en" : "tr"), columns: 3, cell: CGSize(width: 356, height: 400), [
                ("Offer", notice(.offer("4.4.0 (120)"))), ("Offer, light", notice(.offer("4.4.0 (120)"), light: true)), ("What is new", notice(.offer("4.4.0 (120)"), news: few)),
                ("A long list", notice(.offer("4.4.0 (120)"), news: .shown(ReleaseNews.included))), ("Downloading", notice(.offer("4.4.0 (120)"), state: .downloading, progress: 0.42)), ("Restarting", notice(.offer("4.4.0 (120)"), state: .installing)),
                ("Updated", notice(.updated("4.4.0 (120)"))), ("Waiting", notice(.waiting(orbitText("Çalan alarmı kapat.", "Turn off the alarm.")))), ("Failed", notice(.failed(Desktop.keeps(.offline))))
            ])
        }
    }

    @MainActor func testMusicStates() async throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let square = try XCTUnwrap(CGContext(data: nil, width: 300, height: 300, bitsPerComponent: 8, bytesPerRow: 1200,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for i in 0..<30 {
            square.setFillColor(CGColor(srgbRed: 0.1 + Double(i) / 40, green: 0.35, blue: 0.75 - Double(i) / 60, alpha: 1))
            square.fill(CGRect(x: i * 10, y: 0, width: 10, height: 300 - i * 6))
        }
        let cover = square.makeImage()
        typealias Answer = PersonalMusicEvents.Response
        @MainActor func session(_ tile: Tile, _ title: String, _ artist: String, cover: CGImage?, then: PersonalMusicIssue? = nil) async throws {
            nonisolated(unsafe) var asked = 0
            tile.musicSession = PersonalMusicSession(tile: tile, artwork: { _ in cover }, expiry: .milliseconds(then == .unavailable ? 60 : 8000)) { source, _, _ in
                asked += 1
                if let then, asked > 1 || ![.unavailable, .stale].contains(then) { return .failure(then) }
                return .success(.init(source: source, title: title, artist: artist, playing: true, elapsed: 76, duration: 209, id: "1", album: "Album"))
            }
            let player = tile.musicSession
            player.display(UUID(), visible: true)
            player.connect(.apple)
            for _ in 0..<300 where player.pending || (cover != nil && player.cover == nil && then == nil) { try await Task.sleep(for: .milliseconds(10)) }
            if then == .stale { player.nudge(.apple) }
            for _ in 0..<60 where then != nil && player.link.moving { try await Task.sleep(for: .milliseconds(10)) }
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            var cells: [(String, AnyView)] = []
            for (name, record) in [("Controls", Record(kind: .music)), ("Now playing", PanelID.music.record())] {
                for (state, title, artist, image, issue) in [
                    ("cover", "Sunlit", "Mira West", cover, nil), ("no cover", "Sunlit", "Mira West", nil, nil),
                    ("long names", "Bir Yaz Gecesinin Uzun Hikâyesi", "The Very Long Named Orchestra of Kadıköy", cover, nil),
                    ("reconnecting", "Sunlit", "Mira West", cover, PersonalMusicIssue.unavailable), ("next song", "Sunlit", "Mira West", cover, .stale),
                    ("closed", "", "", nil, .inactive), ("denied", "", "", nil, .denied)
                ] as [(String, String, String, CGImage?, PersonalMusicIssue?)] {
                    let tile = Tile(record)
                    try await session(tile, title, artist, cover: image, then: issue)
                    cells.append((name + ", " + state, AnyView(PersonalPlayer(tile: tile).scaleEffect(record.kind == .music ? 1 : WidgetSize.sheetZoom)
                        .frame(width: 320, height: 168).background(Color.rgb(0x1a1013)))))
                }
            }
            // Covers whose edges are easy to lose: white, black, half transparent, wide, and full of words.
            for (name, size, paint) in [
                ("white", CGSize(width: 300, height: 300), { $0.setFillColor(.white); $0.fill(CGRect(x: 0, y: 0, width: 300, height: 300)) }),
                ("black", CGSize(width: 300, height: 300), { $0.setFillColor(.black); $0.fill(CGRect(x: 0, y: 0, width: 300, height: 300)) }),
                ("transparent", CGSize(width: 300, height: 300), { $0.setFillColor(CGColor(srgbRed: 0.3, green: 0.8, blue: 0.9, alpha: 0.5)); $0.fillEllipse(in: CGRect(x: 30, y: 30, width: 240, height: 240)) }),
                ("wide", CGSize(width: 480, height: 270), { $0.draw(cover!, in: CGRect(x: 0, y: 0, width: 480, height: 270)) }),
                ("words", CGSize(width: 300, height: 300), { c in
                    c.setFillColor(CGColor(srgbRed: 0.95, green: 0.85, blue: 0.3, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 300, height: 300))
                    c.setFillColor(.black); for row in 0..<9 { c.fill(CGRect(x: 14, y: 20 + row * 31, width: row % 2 == 0 ? 272 : 190, height: 12)) }
                })
            ] as [(String, CGSize, (CGContext) -> Void)] {
                let context = try XCTUnwrap(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                paint(context)
                let tile = Tile(Record(kind: .music))
                try await session(tile, "Sunlit", "Mira West", cover: context.makeImage())
                cells.append(("Cover, " + name, AnyView(PersonalPlayer(tile: tile).frame(width: 320, height: 168).background(Color.rgb(0x1a1013)))))
            }
            try export("music-" + (english ? "en" : "tr"), columns: 4, cell: WidgetSize.wide.size, cells)
        }
    }

    @MainActor func testRiverStates() throws {
        func scene(_ hour: Int, minute: Int = 0, at time: Double) -> (String, AnyView) {
            let light = RiverLight(hour: hour, minute: minute)
            return ("\(hour):" + String(format: "%02d", minute) + " \(light.visitor), \(time) s",
                    AnyView(ZStack { RiverScene(light: light, still: true, phase: time); RiverShade() }))
        }
        try export("river", columns: 6, cell: CGSize(width: 252, height: 252), [
            scene(0, at: 55), scene(1, at: 28), scene(2, at: 56), scene(3, at: 4), scene(4, at: 20), scene(5, minute: 40, at: 77),
            scene(6, at: 7), scene(7, at: 3), scene(8, at: 78), scene(9, at: 0), scene(9, at: 52.7), scene(9, at: 79),
            scene(10, at: 77), scene(11, at: 8.6), scene(12, at: 54), scene(13, at: 20), scene(14, at: 78), scene(15, at: 22),
            scene(16, at: 8), scene(17, at: 55), scene(18, at: 29), scene(19, at: 28), scene(20, at: 11), scene(23, at: 8.6)
        ])
    }

    @MainActor func testBatteryStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        func power(_ level: Double, charging: Bool = false, plugged: Bool = false, minutes: Int? = nil) -> SystemReadings.Power {
            var power = SystemReadings.Power()
            power.level = level
            power.charging = charging
            power.plugged = plugged || charging
            power.onBattery = !power.plugged
            power.minutes = minutes
            power.hasBattery = true
            return power
        }
        func ink(_ source: SystemReadings.Power) -> AnyView { AnyView(SensorBattery(source: source, ink: true).environment(\.colorScheme, .dark)) }
        func details(_ source: SystemReadings.Power, _ scheme: ColorScheme) -> AnyView {
            AnyView(SensorBattery(source: source, ink: false).frame(width: 320, height: 168)
                .background(SystemPalette(scheme).background).environment(\.colorScheme, scheme))
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            try export("battery-" + (english ? "en" : "tr"), columns: 4, cell: WidgetSize.wide.size, [
                ("Half", ink(power(0.5, minutes: 260))), ("35%", ink(power(0.35, minutes: 170))), ("28%", ink(power(0.28, minutes: 130))), ("20%", ink(power(0.2, minutes: 95))),
                ("16%", ink(power(0.16, minutes: 74))), ("11%", ink(power(0.11, minutes: 48))), ("10%", ink(power(0.1, minutes: 41))), ("7%, no estimate", ink(power(0.07))),
                ("4%", ink(power(0.04, minutes: 9))), ("1%, no estimate", ink(power(0.01))), ("4%, charging", ink(power(0.04, charging: true, minutes: 96))), ("Full", ink(power(1, plugged: true))),
                ("74%, charging", ink(power(0.74, charging: true, minutes: 48))), ("No battery", ink({ var none = SystemReadings.Power(); none.hasBattery = false; return none }())), ("Not available", ink(.init())),
                ("Details 16%", details(power(0.16, minutes: 74), .dark)), ("Details 9%", details(power(0.09, minutes: 31), .dark)),
                ("Details 3%, light", details(power(0.03, minutes: 7), .light)), ("Details 25%, light", details(power(0.25, minutes: 110), .light))
            ])
        }
    }

    @MainActor func testProcessorCardStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        func face(held: Bool = false, _ change: (inout MeterReadings) -> Void = { _ in }) -> AnyView {
            var data = SystemPreview.sample
            change(&data)
            return AnyView(ProcessorCard(data: data, held: held ? data : nil).environment(\.colorScheme, .dark))
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            try export("processor-card-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), [
                ("Usual", face()), ("Held, with its time", face(held: true)),
                ("Two busy cores", face { $0.cpu = 0.56; $0.cores = [0.97, 0.94, 0.9, 0.62, 0.41, 0.22, 0.08, 0] }),
                ("All busy, 24 cores", face { $0.cpu = 1; $0.cores = .init(repeating: 1, count: 24); $0.memoryUsed = 137_438_953_472; $0.memoryTotal = 137_438_953_472 }),
                ("No first load yet", face { $0.cpu = nil; $0.cores = [] }), ("Not available", face { $0 = .init(); $0.unavailable = true })
            ])
        }
    }

    @MainActor func testTemperatureStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        func face(_ choice: String = "", light: Bool = false, _ change: (inout MeterReadings) -> Void = { _ in }) -> AnyView {
            var data = SystemPreview.sample
            change(&data)
            return AnyView(SensorTool(kind: .temperature, data: data, heat: .constant(choice), refresh: {})
                .padding(WidgetSize.inset).frame(width: 320, height: 168).background(light ? Color.white : Color(red: 0.035, green: 0.043, blue: 0.063))
                .environment(\.colorScheme, light ? .light : .dark))
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            try export("temperature-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), [
                ("Battery", face()), ("CPU", face("cpu")), ("GPU", face("gpu")),
                ("Battery, light", face(light: true)), ("CPU, light", face("cpu", light: true)),
                ("Hot", face("cpu") { $0.powerSource?.thermal = .serious; $0.heat?.cpu = .init(value: 98.7, warmest: 104, count: 12) }),
                ("Critical", face("cpu") { $0.powerSource?.thermal = .critical; $0.heat?.cpu = .init(value: 103.4, warmest: 108, count: 12) }),
                ("GPU asleep", face("gpu") { $0.heat?.gpu = nil }),
                ("Battery only", face { $0.heat = nil }),
                ("Sensors silent", face { $0.heat = nil; $0.powerSource?.celsius = nil }),
                ("No sensor, nominal", face { $0.heat = nil; $0.observations = .init(); $0.powerSource?.celsius = nil }),
                ("No sensor, fair", face { $0.heat = nil; $0.observations = .init(); $0.powerSource?.celsius = nil; $0.powerSource?.thermal = .fair }),
                ("No sensor, serious", face { $0.heat = nil; $0.observations = .init(); $0.powerSource?.celsius = nil; $0.powerSource?.thermal = .serious }),
                ("No sensor, critical", face { $0.heat = nil; $0.observations = .init(); $0.powerSource?.celsius = nil; $0.powerSource?.thermal = .critical })
            ])
        }
        // What the Mac that runs this test really has. A virtual Mac has no controller.
        let start = ContinuousClock.now
        let reading = HeatSensors.shared.read()
        let first = start.duration(to: .now), again = ContinuousClock.now
        _ = HeatSensors.shared.read()
        let line = "SENSORS \(String(describing: reading)) first \(first) next \(again.duration(to: .now))\n"
        let folder = try XCTUnwrap(ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"])
        try line.write(toFile: folder + "/sensors.txt", atomically: true, encoding: .utf8)
    }
}

/// Reads every card of the catalog the way a person does and looks for words
/// of the other language. Names, places and typed examples stay as they are.
final class CardLanguageTests: XCTestCase {
    private static func read(_ image: CGImage) throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["tr-TR", "en-US"]
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first }.filter { $0.confidence > 0.4 }.map(\.string)
    }

    /// Everyday words of each interface that do not exist in the other one.
    private static let turkish: Set<String> = ["ve", "ile", "bugün", "yarın", "dün", "gün", "saat", "dakika", "saniye", "dk", "sn", "sa", "mola", "odak",
        "tur", "başlat", "duraklat", "sürdür", "bitir", "bitiş", "kaldı", "geçti", "ekle", "seç", "kapat", "tamam", "yenile", "bağlan", "giriş", "çıkış",
        "ağ", "pil", "bellek", "işlemci", "grafik", "sistem", "boş", "dolu", "örnek", "veri", "yok", "açık", "kapalı", "hedef", "haftalık",
        "pzt", "sal", "çar", "cum", "cmt", "paz", "ocak", "şubat", "mart", "nisan", "mayıs", "haziran", "temmuz", "ağustos", "eylül", "ekim", "kasım", "aralık",
        "alınan", "gönderilen", "toplam", "ortalama", "tepe", "sıcaklık", "yağış", "bulutlu", "güneşli", "çalışma", "görev", "dosya", "uygulama"]
    private static let english: Set<String> = ["the", "and", "with", "today", "tomorrow", "yesterday", "days", "hour", "hours", "minutes", "min", "seconds", "break", "round",
        "start", "pause", "resume", "finish", "ends", "left", "elapsed", "add", "choose", "close", "refresh", "connect", "sign", "battery", "memory", "graphics",
        "empty", "full", "sample", "weekly", "mon", "tue", "wed", "thu", "fri", "sat", "sun", "january", "february", "march", "april", "june", "july", "august",
        "september", "october", "november", "december", "received", "sent", "total", "average", "peak", "temperature", "cloudy", "sunny", "study", "tasks", "files"]

    @MainActor func testCardsSpeakOneLanguage() throws {
        guard let path = ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] else { throw XCTSkip("Set ORBIT_CARD_SHEETS to read every card.") }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let desk = Desktop(file: LayoutFile(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        // Reading takes seconds per card on a Mac without a neural engine. A
        // workflow reads one language at a time and follows the progress.
        let part = ProcessInfo.processInfo.environment["ORBIT_CARD_PART"], log = folder.appendingPathComponent("cards.log")
        func note(_ line: String) throws {
            if !FileManager.default.fileExists(atPath: log.path) { try Data().write(to: log) }
            let file = try FileHandle(forWritingTo: log)
            defer { try? file.close() }
            try file.seekToEnd()
            try file.write(contentsOf: Data((line + "\n").utf8))
        }
        var rows = ["language\tcard\tsuspicious\tall words"], strange: [String] = [], written = 0
        let scenes: Set<CatalogEntry> = [.tool(.hourglass), .tool(.landscape), .tool(.mac), .tool(.concert)]
        for english in [false, true] where part == nil || part == (english ? "en" : "tr") {
            OrbitLanguage.english = english
            for entry in desk.catalog("", group: .all) where !scenes.contains(entry) {
                try note("READ \(english ? "en" : "tr") \(entry.dragKey)")
                try autoreleasepool {
                    let tile = entry.draft(in: desk), size = CatalogArtwork.footprint(tile.size)
                    let picture = try CardSheetTests.image(CatalogArtwork(tile: tile).background(Color.black), size, scale: 3)
                    let words = try Self.read(try XCTUnwrap(picture.cgImage))
                    let locale = Locale(identifier: english ? "tr" : "en")
                    let other = english ? Self.turkish : Self.english
                    let found = words.flatMap { $0.lowercased(with: locale).split { !$0.isLetter } }.map(String.init).filter { other.contains($0) }
                    let letters = english ? words.filter { $0.contains { "ğışĞİŞ".contains($0) } } : []
                    // Places keep their name, and a terminal repeats what the command said.
                    let foreign = entry.dragKey == "tool.terminal" ? [] : (found + letters).filter { !$0.contains("Kadıköy") }
                    if !foreign.isEmpty { strange.append("\(english ? "en" : "tr") \(entry.dragKey): \(foreign.joined(separator: ", "))") }
                    if !words.isEmpty { written += 1 }
                    rows.append([english ? "en" : "tr", entry.dragKey, foreign.joined(separator: ", "), words.joined(separator: " / ")].joined(separator: "\t"))
                }
            }
        }
        XCTAssertGreaterThan(rows.count, 100, "Every card of the catalog was read")
        XCTAssertGreaterThan(written, 95, "Almost every card has words")
        XCTAssertEqual(strange, [], "Words of the other language")
        let name = part.map { "languages-\($0).tsv" } ?? "languages.tsv"
        try rows.joined(separator: "\n").write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }
}
