import AppKit
import SwiftUI
import Engine

/// Exercise the real SwiftUI text field without the user's keyboard or mouse.
/// No delegate, restoration, network session, or background services are started.
@main @MainActor
struct FocusQA {
    final class TestPanel: NSPanel {
        override var canBecomeKey: Bool { true }
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }
    static func check(_ valid: Bool, _ message: String) throws {
        guard valid else { throw Failure(message) }
    }

    static func main() {
        do {
            let env = ProcessInfo.processInfo.environment
            guard let root = env["ORBIT_TEST_ROOT"], env["TMPDIR"] == root,
                  root.hasPrefix(FileManager.default.currentDirectoryPath + "/.build/QA/run.") else {
                throw Failure("Scripts/focus.sh ile izole ortamda çalıştır.")
            }
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.prohibited)
            NSApp.finishLaunching()
            try FileManager.default.createDirectory(at: VisualCheck.root, withIntermediateDirectories: true)
            let desktop = Desktop(file: LayoutFile(url: URL(fileURLWithPath: root).appendingPathComponent("qa.json")))
            try editPausedRound(desktop)
            try history()
            try limits()
        } catch {
            fputs("FocusQA · \(error)\n", stderr)
            exit(1)
        }
    }

    // The RPC runner completes on a detached task. Mouse-up is not a completion signal.
    static func waitForResponse(_ session:LimitSession, panel:NSPanel) throws {
        let end=ProcessInfo.processInfo.systemUptime + 5
        while (session.busy || (session.failure == nil && session.reading == nil)) &&
              ProcessInfo.processInfo.systemUptime < end {settle(panel)}
        try check(!session.busy && (session.failure != nil || session.reading != nil),
                  "Limit yanıtı alınamadı · busy=\(session.busy) connected=\(session.connected)")
    }

    static func limits() throws {
        let tile=Tile(PanelID.limits.record(style:.dusk))
        let suite="Orbit.Limits.UI."+UUID().uuidString
        guard let defaults=UserDefaults(suiteName:suite) else {throw Failure("No test suite")}
        defer {defaults.removePersistentDomain(forName:suite)}
        let stamp=Date()
        let mock=LimitReading(windows:[
            LimitWindow(minutes:300,remaining:72,reset:stamp+6000),
            LimitWindow(minutes:10080,remaining:39,reset:stamp+270000)
        ],date:stamp)
        let session=LimitSession(defaults:defaults) { action,_ in
            if action == .logout {return .init()}
            return .init(authenticated:true,reading:mock)
        }
        let panel=try present(WidgetSurface(size:tile.size,style:.dusk,shadow:false) {
            LimitsFace(tile:tile,session:session)
        })
        defer {panel.close()}
        try check(!session.connected && session.reading==nil && !session.busy,"Beklenmedik bağlantı")
        try capture(panel,"LimitsConnect")
        for (index,provider) in LimitProvider.allCases.enumerated().dropFirst() {
            try click(panel,x:62+CGFloat(index)*87,fromTop:72)
            try check(tile.limitProvider == provider && !session.busy && !session.connected,provider.name)
            if provider == .cursor {try capture(panel,"LimitsWeb")}
        }
        try click(panel,x:61,fromTop:72)
        try check(tile.limitProvider == .codex,"Codex")
        try click(panel,x:98,fromTop:210)
        try waitForResponse(session,panel:panel)
        try check(session.connected && session.reading == mock,"Giriş düğmesi ve örnek sağlayıcı")
        try capture(panel,"LimitsReading")
        print("✓ AI Limitleri · Dört sağlayıcı · çevrimdışı test yanıtı · iki limit ve yenileme tarihi")
        panel.orderOut(nil)
        let unavailable=Tile(PanelID.limits.record(style:.dusk))
        let missingSuite="Orbit.Limits.NoTool."+UUID().uuidString
        guard let isolated=UserDefaults(suiteName:missingSuite) else {throw Failure("No test suite")}
        defer {isolated.removePersistentDomain(forName:missingSuite)}
        let noTool=LimitSession(defaults:isolated) {_,_ in .init(failure:.missingCLI)}
        let second=try present(WidgetSurface(size:tile.size,style:.dusk,shadow:false) {
            LimitsFace(tile:unavailable,session:noTool)
        })
        defer {second.close()}
        second.makeKey()
        settle(second)
        try check(!noTool.connected && unavailable.limitProvider == .codex,"Araç testinin başlangıç durumu yanlış")
        try click(second,x:98,fromTop:210)
        try waitForResponse(noTool,panel:second)
        try check(noTool.failure == .missingCLI && !noTool.connected,"Araç olmadan hatalı bağlantı")
        try capture(second,"LimitsUnavailable")
    }

    static func settle(_ panel: NSPanel) {
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        RunLoop.main.run(until: .now + 0.10)
    }

    static func present<V: View>(_ content: V, appearance: NSAppearance.Name = .darkAqua) throws -> NSPanel {
        guard let screen = NSScreen.main else { throw Failure("Etkin bir ekran gerekiyor.") }
        let host = NSHostingView(rootView: content)
        let size = host.fittingSize
        // ScreenCaptureKit rounds odd dimensions for the video surface. Keep
        // both edges integral to avoid resampling the rendered text.
        let width = ceil(size.width / 2) * 2, height = ceil(size.height / 2) * 2
        let frame = CGRect(x: (screen.visibleFrame.midX - width / 2).rounded(),
                           y: (screen.visibleFrame.midY - height / 2).rounded(),
                           width: width, height: height)
        let panel = TestPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.appearance = NSAppearance(named: appearance)
        panel.backgroundColor = .windowBackgroundColor
        host.sizingOptions = []
        panel.contentView = host
        panel.orderFrontRegardless()
        settle(panel)
        return panel
    }

    static func capture(_ panel: NSPanel, _ name: String) throws {
        let file = VisualCheck.root.appendingPathComponent(name + ".png")
        let start = Date.now
        // ScreenCaptureKit may transiently reject a stream during window creation.
        for _ in 0..<3 {
            VisualCheck.ownWindow(panel, name)
            if let attrs = try? file.resourceValues(forKeys: [.contentModificationDateKey]),
               let changed = attrs.contentModificationDate, changed >= start,
               let bytes = try? Data(contentsOf: file),
               let image = NSBitmapImageRep(data: bytes),
               image.pixelsWide == Int(panel.frame.width), image.pixelsHigh == Int(panel.frame.height) {
                return
            }
            settle(panel)
        }
        throw Failure("Yeni görüntü doğrulanamadı · \(name)")
    }

    static func textFields(in view: NSView) -> [NSTextField] {
        if let field = view as? NSTextField { return [field] }
        return view.subviews.flatMap { textFields(in: $0) }
    }

    static func type(_ value: String, into field: NSTextField, in panel: NSPanel) throws {
        guard field.window === panel, field.isEnabled, field.isEditable,
              field.currentEditor() != nil || panel.makeFirstResponder(field)
        else { throw Failure("Yazı alanı düzenlenemiyor · \(value)") }
        settle(panel)
        guard let editor = field.currentEditor() as? NSTextView else { throw Failure("Metin odağı alınamadı.") }
        editor.selectAll(nil)
        for character in value {
            editor.insertText(String(character), replacementRange: editor.selectedRange())
            settle(panel)
        }
        try check(editor.string == value, "Metin girişi yanlış · \(editor.string) / \(value)")
        _ = panel.makeFirstResponder(nil)
        settle(panel)
    }

    /// Send only to the test panel in this process. An AppKit control may
    /// consume mouse-up in its own tracking loop before sendEvent returns.
    static func click(_ panel: NSPanel, x: CGFloat, fromTop y: CGFloat) throws {
        guard panel is TestPanel, panel.isVisible, NSApp.window(withWindowNumber: panel.windowNumber) === panel
        else { throw Failure("Tıklama hedefi yerel test paneli olmalı.") }
        let point = NSPoint(x: x, y: panel.frame.height - y)
        func mouse(_ type: NSEvent.EventType) throws -> NSEvent {
            guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
                eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)
            else { throw Failure("Yerel fare olayı oluşturulamadı.") }
            return event
        }
        let down = try mouse(.leftMouseDown), up = try mouse(.leftMouseUp)
        NSApp.postEvent(up, atStart: true)
        panel.sendEvent(down)
        if let next = NSApp.nextEvent(matching: .leftMouseUp, until: .distantPast, inMode: .default, dequeue: false),
           next.windowNumber == panel.windowNumber, abs(next.timestamp - up.timestamp) < 0.000001 {
            _ = NSApp.nextEvent(matching: .leftMouseUp, until: .distantPast, inMode: .default, dequeue: true)
            panel.sendEvent(up)
        }
        settle(panel)
        settle(panel)
    }

    static func editPausedRound(_ desktop: Desktop) throws {
        let tile = Tile(PanelID.timer.record(style: .dusk))
        desktop.track(tile, restoring: true)
        let store = desktop.focus
        let start = Date.now
        var elapsed = 0.0
        store.reading = { ClockReading(continuous: elapsed, awake: elapsed) }
        store.now = { start + elapsed }
        store.start(tile: tile, label: "", minutes: 25)
        elapsed = 442
        tile.toggle()
        let timer = tile.timer
        guard timer.paused, let id = timer.runID, let before = store.archive.sessions[id],
              before.seconds == 442, timer.remaining(at: store.now()) == 1058
        else { throw Failure("Duraklatılmış 25 dakikalık odak turu hazırlanamadı.") }

        let panel = try present(FocusSettingsPanel(tile: tile))
        defer { panel.orderOut(nil); panel.close() }
        try check(panel.frame.width == 384, "Ayar görünümü 384 pt olmalı · \(panel.frame.size)")
        panel.makeKey()
        guard let host = panel.contentView,
              let field = textFields(in: host).first(where: { $0.isEditable && $0.isEnabled && $0.frame.width > 150 })
        else { throw Failure("Duraklatılmış derste konu alanı düzenlenemiyor.") }
        try type("CS", into: field, in: panel)
        try check(tile.label == "CS" && tile.studyLabel == "CS", "Düzenleme widget etiketine geçmedi.")
        var expected = before
        expected.spanTopics = Dictionary(uniqueKeysWithValues: before.spans.indices.map { ($0, before.topic(at:$0)) })
        expected.label = "CS"
        try check(store.archive.sessions[id] == expected, "Tur etiketi güncellenmedi veya geçmiş değişti.")
        try check(tile.timer == timer && tile.studyWork == 1500 && tile.studyRest == 300, "Tur veya süre değişti.")
        let restored = Tile(tile.record)
        try check(restored.studyLabel == "CS" && restored.timer == timer, "Kayıt dönüşümünde etiket veya sayaç değişti.")
        try capture(panel, "FocusSettings")
        panel.orderOut(nil)
        let card = try present(Card(tile: tile, shadow: false))
        defer { card.orderOut(nil); card.close() }
        try capture(card, "FocusWidget")
        card.orderOut(nil)
        elapsed += 120
        tile.toggle()
        try check(tile.timer.running && tile.timer.runID == id && tile.timer.remaining(at: store.now()) == 1058,
                  "Devam edildiğinde tur ID’si veya kalan süre değişti.")
        elapsed += 10
        tile.toggle()
        try check(store.archive.sessions[id]?.seconds == 452 && tile.studyLabel == "CS",
                  "Duraklama süresi kayda girdi veya konu kayboldu.")
        let session = store.archive.sessions[id]
        try check(session?.spans.count == 2 && session?.topic(at:0) == before.label &&
                  session?.topic(at:1) == "CS" && session?.spans.first?.seconds == 442 &&
                  session?.spans.last?.seconds == 10, "Yeni konu önceki çalışma süresini değiştirdi.")
        print("✓ SwiftUI konu alanı · CS · aynı tur, 17:38 kalan süre, 10 saniye devam")
        tile.reset()
        try check(tile.timer.phase == .ready && tile.timer.remaining(at: store.now()) == 1500 && tile.studyLabel == "CS",
                  "Sıfırlama sonrası süre veya konu yanlış.")
        for (style, name) in [(NSAppearance.Name.aqua, "FocusLight"), (.darkAqua, "FocusReady")] {
            let ready = try present(FocusSettingsPanel(tile: tile), appearance: style)
            defer { ready.orderOut(nil); ready.close() }
            try capture(ready, name)
            if style == .darkAqua { try presets(ready, tile) }
        }
    }

    static func presets(_ panel: NSPanel, _ tile: Tile) throws {
        panel.makeKey()
        for (x, work, rest) in [(192.0, 50, 10), (312.0, 90, 15)] {
            try click(panel, x: x, fromTop: 335)
            try check(tile.timer.phase == .ready && tile.studyWork == work * 60 &&
                      tile.timer.activeDuration == work * 60 && tile.studyRest == rest * 60,
                      "Önayar seçilemedi · \(work) / \(rest)")
        }
        guard let host = panel.contentView, let field = textFields(in: host).first(where: {
            $0.isEnabled && $0.isEditable && DurationText.parse($0.stringValue) == 5400
        }) else { throw Failure("90 dakikalık odak süresi alanı bulunamadı.") }
        let center = field.convert(CGPoint(x: field.bounds.midX, y: field.bounds.midY), to: nil)
        try click(panel, x: center.x, fromTop: panel.frame.height - center.y)
        try check(field.currentEditor() != nil, "Odak süresi tıklama ile düzenlenemedi.")
        try type("26:20", into: field, in: panel)
        try check(tile.timer.phase == .ready && tile.studyWork == 1580 && tile.timer.activeDuration == 1580 &&
                  tile.studyRest == 900 && tile.studyLabel == "CS" && field.stringValue == "26:20",
                  "26:20 özel süresi veya 15 dakikalık mola korunmadı.")
        try capture(panel, "FocusCustom")
        print("✓ 50/10 ve 90/15 önayarları · 26:20 elle giriş · mola 15 dk")
    }

    static func history() throws {
        let store = FocusStore()
        var archive = FocusArchive(timeZone: "Europe/Istanbul")
        let calendar = archive.calendar
        // Fix the fixture's local clock on Sunday so all seven populated days
        // remain in the selected calendar week, regardless of when QA runs.
        guard let day = calendar.date(from: DateComponents(year: 2026, month: 12, day: 27))
        else { throw Failure("Test tarihi oluşturulamadı.") }
        let widget = UUID()
        store.now = { day + 61_200 }
        func add(_ label: String, daysAgo: Int, hour: Int, minutes: Int) throws {
            guard let date = calendar.date(byAdding: .day, value: -daysAgo, to: day)
            else { throw Failure("Takvim günü oluşturulamadı.") }
            let start = date + Double(hour * 3600)
            let row = FocusEntry(id: UUID(), widget: widget, label: label, started: start,
                                 spans: [StudySpan(start: start, end: start + Double(minutes * 60))])
            try check(archive.complete(row), "Örnek tur kaydedilemedi.")
        }
        for offset in 1...6 {
            try add(offset.isMultiple(of: 2) ? "Algoritmalar" : "CS", daysAgo: offset, hour: 10, minutes: 20 + offset * 5)
        }
        try add("CS", daysAgo: 0, hour: 9, minutes: 50)
        try add("Lineer Cebir", daysAgo: 0, hour: 10, minutes: 35)
        try add("CS", daysAgo: 0, hour: 12, minutes: 25)
        try add("Algoritmalar", daysAgo: 0, hour: 14, minutes: 45)
        store.archive = archive
        let totals = store.summary()
        try check(totals.today == ["CS": 4500, "Lineer Cebir": 2100, "Algoritmalar": 2700],
                  "Bugünkü çalışma süreleri yanlış.")
        try check(totals.week == ["CS": 10800, "Lineer Cebir": 2100, "Algoritmalar": 9900],
                  "Haftalık çalışma süreleri yanlış.")
        let week = store.week(containing: day)
        try check(week.today == day && week.dates.last == day && week.ids[day]?.count == 4 &&
                  week.dates.count == 7 && week.dates.allSatisfy { !store.day($0).isEmpty },
                  "Takvimde yedi çalışma günü veya bugünkü dört tur bulunamadı.")
        let panel = try present(FocusHistory(store: store))
        defer { panel.orderOut(nil); panel.close() }
        try check(panel.frame.size == FocusHistory.size, "Geçmiş doğal boyutu beklenenden farklı · \(panel.frame.size)")
        try capture(panel, "FocusHistory")
        print("✓ Haftalık geçmiş · 7 gün · bugün 3 konu, 4 tur, 2 sa 35 dk")

        guard let host = panel.contentView else { throw Failure("Geçmiş denetimleri yok.") }
        panel.makeKey()
        // Previous day, then the Sessions segment, then back to Today.
        try click(panel, x: panel.frame.width - 85, fromTop: 33)
        try capture(panel, "FocusPastDay")
        try click(panel, x: 157, fromTop: 268)
        func inputs() -> [String] {
            textFields(in: host).filter { $0.isEditable && !$0.isHiddenOrHasHiddenAncestor }.map(\.stringValue)
        }
        func openFirstSession(topic: String, seconds: Int) throws {
            try check(inputs().isEmpty, "Oturumlar başlangıçta salt okunur olmalı.")
            try click(panel, x: panel.frame.width - 57, fromTop: 344)
            let fields = inputs()
            let times = fields.filter { $0.split(separator: ":").count == 3 }
            try check(fields.contains(topic) && times.compactMap(DurationText.parse) == [seconds],
                      "Oturum konu veya sa:dk:sn alanı yanlış · \(topic) · \(fields)")
        }
        try openFirstSession(topic: "CS", seconds: 1500)
        try click(panel, x: panel.frame.width - 136, fromTop: 33)
        try capture(panel, "FocusSessions")
        try openFirstSession(topic: "Algoritmalar", seconds: 2700)
        try capture(panel, "FocusSessionEdit")
        print("✓ Önceki gün · CS 25 dk · Oturumlar ve Bugün · Algoritmalar 45 dk · satır düzenleme")
        guard let row = store.entries(on: day).first(where: { $0.label == "Algoritmalar" }),
              let topic = textFields(in: host).first(where: { $0.stringValue == row.label && $0.isEditable })
        else { throw Failure("Düzenlenecek oturum bulunamadı.") }
        let newTopic = "Veri Yapıları"
        try type(newTopic, into: topic, in: panel)
        try check(store.archive == archive, "Taslak, Kaydet tıklanmadan kayda geçti.")
        try click(panel, x: 430, fromTop: 447)
        var expected = archive
        expected.sessions[row.id]?.label = newTopic
        try check(store.archive == expected && inputs().isEmpty, "Kaydet sonrası oturum veya süresi yanlış.")
        let updated = store.day(day)
        try check(updated[newTopic] == row.seconds && updated["Algoritmalar"] == nil &&
                  updated.values.reduce(0, +) == totals.today.values.reduce(0, +),
                  "Konu değişiminden sonra günlük toplam veya konu süresi yanlış.")
        try click(panel, x: 78, fromTop: 268)
        try capture(panel, "FocusRenamed")
        print("✓ Kaydet · Veri Yapıları 45 dk · toplam 2 sa 35 dk ve tüm tur zamanları korundu")
    }
}
