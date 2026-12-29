// Standalone AppKit probe. Compiling this outside the fixture build would show desktop windows.
#if !ORBIT_BENCH
#error("Use Scripts/bench.sh, which builds a separate offscreen executable.")
#endif
import AppKit
import SwiftUI
import Engine
import Darwin

private struct BenchProblem: Error {
    let check: String
    init(_ check: String) { self.check = check }
}

private struct BenchReading {
    let uptime: TimeInterval
    let cpu: TimeInterval
    let residentMiB: Double
    let highWaterMiB: Double
    let threads: Int

    init() throws {
        var task = proc_taskinfo()
        var usage = rusage()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(getpid(), PROC_PIDTASKINFO, 0, &task, size) == size,
              getrusage(RUSAGE_SELF, &usage) == 0 else { throw BenchProblem("process stats") }
        func seconds(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec)/1e6 }
        uptime = ProcessInfo.processInfo.systemUptime
        cpu = seconds(usage.ru_utime) + seconds(usage.ru_stime)
        residentMiB = Double(task.pti_resident_size)/1048576
        highWaterMiB = Double(usage.ru_maxrss)/1048576
        threads = Int(task.pti_threadnum)
    }
}

private final class WeakReference {
    weak var object: AnyObject?
    let category: String
    init(_ value: AnyObject?, kind:String) { object = value; category = kind }
}

@MainActor private final class Probe {
    let desk: Desktop
    let offscreenX: CGFloat
    var retiredWindows = [WeakReference]()
    var retiredHosts = [WeakReference]()
    let tests: [(String,PanelID)] = [
        ("sayaç",.timer),("timer",.timer),("Codex",.limits),("servis",.shuttle),("SIRADAKİ",.calendar)
    ]

    init(file: LayoutFile) throws {
        guard let left = NSScreen.screens.map({ $0.frame.minX }).min() else { throw BenchProblem("display") }
        offscreenX = left - 8192
        desk = Desktop(file:file)
    }

    func wait(_ seconds: Double) {
        let until = ProcessInfo.processInfo.systemUptime + seconds
        repeat {
            autoreleasepool {
                for _ in 0..<128 {
                    guard let event = NSApp.nextEvent(matching:.any,until:.distantPast,inMode:.default,dequeue:true) else { break }
                    NSApp.sendEvent(event)
                }
                NSApp.updateWindows()
                let left = until - ProcessInfo.processInfo.systemUptime
                if left > 0 { RunLoop.main.run(until:Date(timeIntervalSinceNow:min(0.04,left))) }
            }
        } while ProcessInfo.processInfo.systemUptime < until
    }

    func verify(_ ok: Bool,_ check: String) throws {
        guard ok else { throw BenchProblem(check) }
    }

    func checkWindows() throws {
        let frames = NSScreen.screens.map(\.frame)
        let unsafe = NSApp.windows.contains { window in
            window.isVisible && frames.contains { $0.intersects(window.frame) }
        }
        try verify(!unsafe, "all windows stay offscreen")
        try verify(Set(desk.panels.keys) == desk.current.exposed, "only the selected profile has panels")
        try verify(desk.itemsByID.count == desk.items.count && desk.changes.count == desk.items.count, "one subscription per record")
        try verify(desk.failure == nil, "layout write succeeded")
    }

    func openHub() throws {
        let panel = OrbitHubPanel(contentRect:CGRect(x:offscreenX,y:0,width:692,height:582),
                                  styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.owner = desk
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.level = .popUpMenu
        let host = NSHostingView(rootView:OrbitHub(desk:desk))
        host.sizingOptions = []
        panel.contentView = host
        desk.hub = panel
        panel.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        try verify(desk.hubIsVisible, "Hub visible")
        try checkWindows()
    }

    func retire(_ panel: NSWindow) {
        let role = (panel as? DeskPanel)?.tile.panel?.name ?? (panel is OrbitHubPanel ? "Hub":"Catalog")
        retiredWindows.append(WeakReference(panel,kind:role))
        retiredHosts.append(WeakReference(panel.contentView,kind:role))
        for child in panel.childWindows ?? [] {
            retiredWindows.append(WeakReference(child,kind:role+" shadow"))
            retiredHosts.append(WeakReference(child.contentView,kind:role+" shadow"))
        }
    }

    func closeHub() {
        if let hub = desk.hub { retire(hub) }
        desk.closeHub()
    }

    func hide() {
        for panel in desk.panels.values {
            retiredHosts.append(WeakReference(panel.contentView,kind:"hidden"))
        }
        desk.toggleVisibility()
    }

    func switchTo(_ profile: UUID) throws {
        guard let target = desk.board.profiles.first(where:{ $0.id == profile }) else {
            throw BenchProblem("known profile")
        }
        // Shared placements keep their panel and shadow. Check identity, not deallocation.
        let ids = target.exposed
        let reused = desk.panels.filter { ids.contains($0.key) }
        for (key,panel) in desk.panels where !ids.contains(key) { retire(panel) }
        desk.selectProfile(profile)
        try verify(reused.count == 2 && reused.allSatisfy { desk.panels[$0.key] === $0.value }, "shared panels reused")
        try verify(desk.current.id == profile, "last selected profile")
        try checkWindows()
    }

    func openCatalog() throws {
        let panel = NSPanel(contentRect:CGRect(x:offscreenX,y:0,width:1120,height:720),
                            styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        let host = NSHostingView(rootView:Library(desk:desk))
        host.sizingOptions = []
        panel.contentView = host
        desk.window = panel
        panel.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        try checkWindows()
    }

    func closeCatalog() {
        if let win = desk.window { retire(win) }
        desk.closeLibrary()
    }

    struct Counts: Equatable {
        let visible, panels, hosted, subscriptions, listeners, requests, timers, ticker, pending: Int
        var values: [Int] { [visible, panels, hosted, subscriptions, listeners, requests, timers, ticker, pending] }
    }
    func count() -> Counts {
        let forecasts = desk.items.filter { $0.panel == .weather }
        let requests = forecasts.filter { $0.forecasts.loading }.count +
            desk.items.filter { $0.panel == .calendar && $0.campus.reading }.count
        let workerCount = desk.items.filter { ($0.panel == .cpu || $0.panel == .network) && $0.meterSession.running }.count
        return Counts(visible:NSApp.windows.filter(\.isVisible).count,
                      panels:desk.panels.count,hosted:desk.panels.values.filter { $0.contentView != nil }.count,
                      subscriptions:desk.changes.count,
                      listeners:forecasts.reduce(0) { $0+$1.forecasts.listeners },requests:requests + workerCount,
                      timers:desk.activeTimers.count,ticker:desk.benchTicker ? 1:0,pending:desk.benchPending ? 1:0)
    }

    // Peak CPU uses contiguous windows of at least 250 ms. One saturated CPU core is 100%.
    @discardableResult
    func phase(_ name:String, iterations:Int = 30, delay:Double = 0.1,
               action:(Int)throws->Void = {_ in}) throws -> Counts {
        let initial = try BenchReading()
        var previous = initial, final = initial, peakCPU = 0.0, peakRSS = initial.residentMiB
        func ratio(_ before: BenchReading,_ after: BenchReading) -> Double {
            100 * (after.cpu-before.cpu)/max(after.uptime-before.uptime,0.000001)
        }
        for index in 0..<iterations {
            try autoreleasepool {
                try action(index)
                wait(delay)
                final = try BenchReading()
                if final.uptime-previous.uptime >= 0.25 {
                    peakCPU = max(peakCPU,ratio(previous,final))
                    previous = final
                }
                peakRSS = max(peakRSS,final.residentMiB)
            }
        }
        let counts = try autoreleasepool {
            try checkWindows()
            return count()
        }
        let values = [final.uptime-initial.uptime,ratio(initial,final),peakCPU,final.residentMiB,peakRSS,final.highWaterMiB]
        let decimal = values.map { String(format:"%.2f",locale:Locale(identifier:"en_US_POSIX"),$0) }
        let retained = [retiredWindows.filter { $0.object != nil }.count,retiredHosts.filter { $0.object != nil }.count]
        let totals = [final.threads] + counts.values + retained
        print(([name]+decimal+totals.map(String.init)).joined(separator:"\t"))
        fflush(stdout)
        return counts
    }

    func run() throws {
        desk.restore()
        try verify(desk.items.isEmpty && desk.hasStarted && desk.writable, "isolated empty layout")
        desk.firstRun = false
        let kinds: [PanelID] = [.timer,.weather,.calendar,.clock,.shuttle,.desk,.cpu,.network]
        let tiles = kinds.enumerated().map { index, kind -> Tile in
            var record = kind.record(style:.liquid)
            record.timer.tone = .silent
            record.origin = CGPoint(x:20+index*30,y:40+index*20)
            if kind == .calendar { record.options["orbitMode"] = "upcoming" }
            return Tile(record,preview:kind != .timer)
        }
        let timer = tiles[0]
        for tile in tiles { desk.track(tile,restoring:false) }
        let first = [0,1,2,3,4], second = [0,1,5,6,7]
        for (i,indices) in [first,second].enumerated() {
            desk.board.profiles[i].initialized = true
            desk.board.profiles[i].placements = indices.map { OrbitLocation(tiles[$0].record) }
        }
        let a = desk.board.profiles[0].id, b = desk.board.profiles[1].id
        desk.board.pinned = [timer.id,tiles[1].id]
        desk.board.favorites = [.timer,.weather]
        autoreleasepool { desk.applyProfile() }
        defer {
            closeHub()
            closeCatalog()
            timer.reset()
            desk.applicationWillTerminate(Notification(name:NSApplication.willTerminateNotification))
        }
        // Prime each SwiftUI view, font and formatter before taking an idle baseline.
        try autoreleasepool {
            try switchTo(b); wait(0.3)
            try switchTo(a); wait(0.3)
            try openHub(); wait(0.3); closeHub()
            try openCatalog()
            for (query,expected) in tests {
                try verify(desk.lookup(query,group:.all).contains(expected), "catalog search")
                desk.query = query
                wait(0.1)
            }
            closeCatalog()
            desk.query = ""
        }
        wait(1)
        print("phase\tsec\tcpuPct\tcpuPeakPct\tMiB\tpeakMiB\thighMiB\tthreads\tvisible\tpanels\thosted\tsubscriptions\tlisteners\trequests\ttimers\tticker\tpending\tretainedWindows\tretainedHosts")
        let start = try phase("idle")
        try verify(start.panels == 5 && start.hosted == 5 && start.requests == 0 && start.ticker == 0, "idle before")
        try autoreleasepool {
            try openHub()
            wait(0.35)
            try phase("hub")
            closeHub()
        }
        timer.timer.start(minutes:90,at:.now)
        desk.tick()
        let runID = timer.timer.runID
        try verify(runID != nil && desk.benchTicker, "active timer")
        try autoreleasepool {
            try openCatalog()
            wait(0.4)
            try phase("updates",iterations:50,delay:0.06) { i in
                desk.query = self.tests[i % self.tests.count].0
                timer.label = "CS306 · \(i)"
                self.desk.window?.contentView?.layoutSubtreeIfNeeded()
                self.desk.window?.displayIfNeeded()
            }
            closeCatalog()
            desk.query = ""
        }
        try phase("hub50",iterations:50,delay:0.025) { _ in
            try openHub()
            wait(0.04)
            closeHub()
            try verify(!desk.hubIsVisible && timer.timer.runID == runID, "one timer across Hub")
        }
        try phase("profiles50",iterations:50,delay:0.055) { i in
            try switchTo(i.isMultiple(of:2) ? b:a)
            try verify(desk.item(timer.id) === timer && timer.timer.runID == runID, "one timer across profile change")
        }
        try verify(desk.current.id == a && timer.timer.running && desk.activeTimers.count == 1, "A restored")
        let beforeHiding = timer.timer.remaining(at:.now)
        autoreleasepool { hide() }
        wait(0.5)
        let hiddenTimer = try phase("hiddenTimer")
        try verify(hiddenTimer.visible == 0 && hiddenTimer.hosted == 0 && hiddenTimer.ticker == 1 &&
                   hiddenTimer.timers == 1 && timer.timer.runID == runID &&
                   timer.timer.remaining(at:.now) < beforeHiding - 2, "hidden timer keeps counting")
        autoreleasepool { desk.toggleVisibility() }
        timer.reset()
        timer.label = ""
        desk.tick()
        wait(1.5)
        let steady = try phase("recovered")
        autoreleasepool { hide() }
        wait(1)
        let hidden = try phase("hidden")
        autoreleasepool { desk.toggleVisibility() }
        wait(1)
        let final = try phase("shown")
        desk.flush()
        let restored = try desk.file.load()
        let expectedIDs = Set(tiles.map(\.id))
        try verify(Set(restored?.items.map(\.id) ?? []) == expectedIDs &&
                   restored?.board?.active == a && restored?.quarantine == nil, "reopen")
        try verify(hidden.visible == 0 && hidden.hosted == 0 && hidden.ticker == 0, "hidden controls detached")
        try verify(steady == start && final == start, "resource counters returned to baseline")
        for bucket in [retiredWindows,retiredHosts] {
            let remaining = Dictionary(grouping:bucket.filter { $0.object != nil },by:{ $0.category })
            if !remaining.isEmpty {
                print("# outstanding " + remaining.keys.sorted().map { $0 + "=" + String(remaining[$0]?.count ?? 0) }.joined(separator:", "))
            }
        }
        try verify(!retiredWindows.contains { $0.object != nil }, "retired windows released")
        try verify(!retiredHosts.contains { $0.object != nil }, "retired hosts released")
        print("# PASS · 50 Hub cycles, 50 profile switches, 50 updates, 5 search checks, layout reload")
        print("# released \(retiredWindows.count) windows and \(retiredHosts.count) hosting views, including warm-up")
    }
}

@main @MainActor private enum OrbitBench {
    static func main() {
        do {
            let env = ProcessInfo.processInfo.environment
            guard let directory = env["ORBIT_BENCH_DIR"],env["HOME"] == directory+"/home",
                  env["CFFIXED_USER_HOME"] == env["HOME"],env["TMPDIR"] == directory+"/tmp",
                  directory.contains("/.build/Benchmark/test.") else { throw BenchProblem("isolated home") }
            let layout = URL(fileURLWithPath:directory,isDirectory:true).appendingPathComponent("fixture.json")
            guard !FileManager.default.fileExists(atPath:layout.path) else { throw BenchProblem("empty fixture") }
            _ = NSApplication.shared
            NSApp.setActivationPolicy(.prohibited)
            try Probe(file:LayoutFile(url:layout)).run()
        } catch {
            let name = (error as? BenchProblem)?.check ?? "fixture I/O"
            FileHandle.standardError.write(Data(("Benchmark failed · "+name+"\n").utf8))
            exit(1)
        }
    }
}
