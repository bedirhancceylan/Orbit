import Foundation
import CoreGraphics
import Darwin

// Read-only gate for the macOS updater. No labels, paths, timestamps, or
// diagnostics from the user's archive are printed. Unknown state means defer.
private let deferred: Int32 = 75
private let maxBytes = 64 * 1024 * 1024

private struct Layout: Decodable {
    let version: Int
    let items: [Item]
    let board: Board?
    let preferences: Preferences?
    let focus: Focus?
    let counterDay: [Span]?
    let quarantine: [Data]?

    struct Preferences: Decodable {
        let style: String, scale: Double, hidden: Bool
        let avoidDesktopIcons: Bool?, reserveColumns: Bool?, autoMoveWidgets: Bool?
    }
    struct Board: Decodable {
        let active: UUID, profiles: [Profile], pinned: [UUID], favorites: [Int]
        let english: Bool, orphans: [Location], undo: Profile?
        struct Profile: Decodable {
            let id: UUID, name: String, type: String, initialized: Bool
            let placements: [Location], stacks: [Stack]
        }
        struct Stack: Decodable { let id: UUID, selected: UUID, members: [UUID] }
        struct Location: Decodable {
            let id: UUID, origin: CGPoint, scale: Double, finish: String
            let compact: Bool, locked: Bool, followsScale: Bool, followsStyle: Bool
        }
    }
    struct Span: Decodable {
        let start: Date, end: Date
        var seconds: Double { end.timeIntervalSince(start) }
    }
    struct Focus: Decodable {
        // UUID-keyed dictionaries are encoded as alternating key/value pairs.
        let sessions: [UUID: Entry], timeZone: String, pots: [Int]
        struct Entry: Decodable {
            let id: UUID, widget: UUID, started: Date, label: String
            let completed: Bool, spans: [Span]
        }
        func idle(runIDs: Set<UUID>) -> Bool {
            let completed = sessions.values.lazy.filter(\.completed).count
            guard pots.allSatisfy({ (0...completed).contains($0) }) else { return false }
            for (id, entry) in sessions {
                guard id == entry.id, !entry.spans.isEmpty,
                      entry.spans.allSatisfy({ $0.seconds > 0 && $0.seconds <= 86400 }),
                      entry.spans.reduce(0.0, { $0 + $1.seconds }) <= 86400.001 else { return false }
                // FocusStore.remove retains partial history after a reset.
                // A partial row still attached to a run is not safe to interrupt.
                if !entry.completed && runIDs.contains(id) { return false }
            }
            return true
        }
    }
    struct Item: Decodable {
        let id: UUID, kind: String, panel: Int?, timer: Countdown, options: [String: String]
        let origin: CGPoint, scale: Double, locked: Bool, compact: Bool, floating: Bool
        let accent: String, finish: String, label: String
        private static let known = Set("""
            timer stopwatch pomodoro countdown flip word world year day clock simpleClock calendar
            reminders weather air radar news music audio hourglass landscape mac concert system
            activity battery energy temperature devices cameraMic network disks ports timeMachine
            appTime github speedTest note quote photos apps shortcut home web git reading breaks
            breathe water pollen clipboard dropZone folder trash calculator convert currencies stocks
            crypto password toolbox dropTools revenue terminal compare aiLimits servers pulls uptime
            map moon sun football stars mirror
            """.split(whereSeparator: \.isWhitespace).map(String.init))
        private static let panels = [
            "", "air", "countdown", "clock", "dropZone", "timer", "day", "system", "currencies",
            "activity", "audio", "stocks", "music", "weather", "battery", "network", "mac", "radar",
            "disks", "activity", "calendar", "clipboard", "ports", "toolbox", "", "reminders",
            "clock", "clock", "aiLimits"
        ]

        var idle: Bool {
            guard Self.known.contains(kind), (0.65...2).contains(scale), timer.idle else { return false }
            if let panel, !Self.panels.indices.contains(panel) || Self.panels[panel] != kind { return false }
            // ClockRun is separate from Countdown. Pomodoro (including breaks),
            // stopwatch and break reminders retain elapsed seconds when paused.
            guard options["anchor"] == nil, options["laps", default: ""].isEmpty,
                  options["interrupted", default: "0"] == "0" else { return false }
            if let elapsed = options["elapsed"], Double(elapsed) != 0 { return false }
            return true
        }
    }
    struct Countdown: Decodable {
        let minutes: Int, activeMinutes: Int, preciseSeconds: Int?, preciseActive: Int?
        let tone: String, length: String, runID: UUID?
        let phase: [String: [String: Double]]
        var idle: Bool {
            // No deadline arithmetic. Even an overdue running timer may be
            // ringing or about to transition when Orbit processes a wake event.
            guard phase == ["finished": [:]] || (phase == ["ready": [:]] && runID == nil) else { return false }
            for (m,s) in [(minutes,preciseSeconds), (activeMinutes,preciseActive)] {
                guard (0...1440).contains(m) else { return false }
                let seconds = s ?? m * 60
                guard (1...86400).contains(seconds), m == seconds / 60 else { return false }
            }
            return true
        }
    }

    var idle: Bool {
        guard (1...2).contains(version), items.count < 20000, quarantine == nil,
              version == 1 || (board != nil && focus != nil),
              (0.65...2).contains(preferences?.scale ?? 1),
              Set(items.map(\.id)).count == items.count, items.allSatisfy(\.idle) else { return false }
        if let board, !board.profiles.contains(where: { $0.id == board.active }) { return false }
        if let spans = counterDay, let first = spans.first {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = focus.flatMap { TimeZone(identifier: $0.timeZone) } ?? .current
            guard let day = calendar.dateInterval(of: .day, for: first.start) else { return false }
            var last = day.start
            for span in spans {
                guard span.start >= last, span.start < span.end, span.end <= day.end else { return false }
                last = span.end
            }
        }
        return focus?.idle(runIDs: Set(items.compactMap { $0.timer.runID })) ?? true
    }
}

private func idle(_ data: Data) -> Bool {
    guard data.count < maxBytes, let layout = try? JSONDecoder().decode(Layout.self, from: data) else { return false }
    return layout.idle
}

private func writerQuiet(_ url: URL) -> Bool {
    var info = stat()
    guard lstat(url.appendingPathExtension("pending").path, &info) != 0, errno == ENOENT else { return false }
    let lock = Darwin.open(url.appendingPathExtension("lock").path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
    guard lock >= 0 else { return errno == ENOENT }
    defer { Darwin.close(lock) }
    // Probe only. Never hold a shared lock during a read or the settle interval.
    return fstat(lock, &info) == 0 && info.st_mode & S_IFMT == S_IFREG &&
        info.st_uid == getuid() && flock(lock, LOCK_SH | LOCK_NB) == 0
}

private struct Snapshot: Equatable {
    let bytes: Data, device: dev_t, inode: ino_t
    let seconds: Int, nanoseconds: Int

    init?(_ url: URL) {
        guard writerQuiet(url) else { return nil }
        let fd = Darwin.open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        defer { Darwin.close(fd) }
        var info = stat(), after = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
              info.st_size > 0, info.st_size < maxBytes,
              let data = try? FileHandle(fileDescriptor: fd, closeOnDealloc: false).read(upToCount: Int(info.st_size)),
              data.count == info.st_size, lstat(url.path, &after) == 0,
              info.st_dev == after.st_dev, info.st_ino == after.st_ino, info.st_size == after.st_size,
              info.st_ctimespec.tv_sec == after.st_ctimespec.tv_sec,
              info.st_ctimespec.tv_nsec == after.st_ctimespec.tv_nsec, writerQuiet(url) else { return nil }
        bytes = data
        device = info.st_dev
        inode = info.st_ino
        seconds = info.st_ctimespec.tv_sec
        nanoseconds = info.st_ctimespec.tv_nsec
    }
}

private func stableAndIdle(_ url: URL, between: () -> Void = { Thread.sleep(forTimeInterval: 0.35) }) -> Bool {
    guard let first = Snapshot(url), idle(first.bytes) else { return false }
    // Desktop.scheduleSave coalesces edits for 160 ms. Do not block its writer.
    between()
    return Snapshot(url) == first
}

private func locked() -> Bool {
    let session = CGSessionCopyCurrentDictionary() as? [String: Any]
    return session?["CGSSessionScreenIsLocked"] as? Bool == true ||
           session?[kCGSessionOnConsoleKey] as? Bool == false
}

private func selfTest() throws -> Bool {
    typealias Object = [String: Any]
    let id = UUID().uuidString, run = UUID().uuidString, profile = UUID().uuidString
    let prefs: Object = ["style": "Cam", "scale": 1, "hidden": true]
    let board: Object = ["active": profile, "favorites": [], "pinned": [], "english": false, "orphans": [],
                         "profiles": [["id": profile, "name": "", "type": "personal", "initialized": true,
                                        "placements": [], "stacks": []] as Object]]
    func sample(_ kind: String = "timer", phase: String = "ready", options: [String: String] = [:],
                version: Int = 2, history: Bool? = nil, linked: Bool = false) throws -> Data {
        var timer: Object = ["minutes": 5, "activeMinutes": 5, "tone": "Glass", "length": "Bir kez",
                             "phase": [phase: Object()]]
        if linked { timer["runID"] = run }
        let item: Object = ["id": id, "kind": kind, "origin": [0,0], "compact": false, "locked": false,
                            "floating": false, "finish": "Cam", "accent": "Bal", "scale": 1,
                            "label": "", "options": options, "timer": timer]
        var rows: [Any] = []
        if let history {
            rows = [run, ["id": run, "widget": id, "label": "", "started": 1, "completed": history,
                          "spans": [["start": 1, "end": 61]]] as Object]
        }
        var layout: Object = ["version": version, "items": [item], "preferences": prefs]
        if version >= 2 {
            layout["board"] = board
            layout["focus"] = ["sessions": rows, "timeZone": "UTC", "pots": []] as Object
        }
        return try JSONSerialization.data(withJSONObject: layout)
    }

    let ready = try sample()
    guard idle(ready), try idle(sample(version: 1)), try idle(sample(history: false)),
          try idle(sample(phase: "finished",history: true,linked: true)),
          try !idle(sample(phase: "finished",history: false,linked: true)),
          try !idle(sample(version: 3)), try !idle(sample("other")),
          !idle(Data("{}".utf8)), !idle(Data(#"{"version":2,"items":[]}"#.utf8)) else { return false }
    for phase in ["running", "paused", "ringing", "unknown"] {
        guard try !idle(sample(phase: phase, options: ["orbitMode": "focus","studyBreak": "1"])),
              try !idle(sample("hourglass",phase: phase)) else { return false }
    }
    for kind in ["pomodoro", "stopwatch", "breaks"] {
        guard try idle(sample(kind)), try !idle(sample(kind,options: ["anchor":"1"])),
              try !idle(sample(kind,options: ["elapsed":"12.5"])),
              try !idle(sample(kind,options: ["elapsed":"invalid"])) else { return false }
    }
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: dir) }
    let url = dir.appendingPathComponent("layout.json")
    guard !stableAndIdle(url, between: {}) else { return false }
    try ready.write(to: url)
    guard stableAndIdle(url, between: {}),
          !stableAndIdle(url, between: { try? ready.write(to: url, options: .atomic) }) else { return false }
    let alias = dir.appendingPathComponent("alias")
    try fm.createSymbolicLink(at: alias, withDestinationURL: url)
    guard !stableAndIdle(alias, between: {}) else { return false }
    let lock = Darwin.open(url.appendingPathExtension("lock").path, O_RDWR | O_CREAT | O_EXCL, 0o600)
    guard lock >= 0 else { return false }
    defer { Darwin.close(lock) }
    guard flock(lock, LOCK_EX | LOCK_NB) == 0, !stableAndIdle(url, between: {}),
          flock(lock, LOCK_UN) == 0 else { return false }
    try ready.write(to: url.appendingPathExtension("pending"))
    return !stableAndIdle(url, between: {})
}

let args = Array(CommandLine.arguments.dropFirst())
if args == ["--self-test"] {
    exit((try? selfTest()) == true ? 0 : deferred)
} else if args.count == 2, args[0] == "--layout", args[1].hasPrefix("/") {
    exit(stableAndIdle(URL(fileURLWithPath: args[1])) ? 0 : deferred)
} else if args.isEmpty {
    let url = URL.applicationSupportDirectory.appendingPathComponent("KiyiDesktop/layout.json")
    exit(!locked() && stableAndIdle(url) && !locked() ? 0 : deferred)
}
exit(deferred)
