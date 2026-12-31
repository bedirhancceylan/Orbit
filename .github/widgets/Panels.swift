import AppKit

// Labelled panels at different levels, and a diary of everything an ordinary
// app could notice while a person edits widgets, shows the desktop or changes
// Space. panels DIARY
let icons = Int(CGWindowLevelForKey(.desktopIconWindow)), desktop = Int(CGWindowLevelForKey(.desktopWindow))
let resident: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
let cases: [(String, Int, NSWindow.CollectionBehavior)] = [
    ("A desktop+1", desktop + 1, resident),
    ("B icon+1 Orbit", icons + 1, resident),
    ("C icon+1 all apps", icons + 1, resident.union(.canJoinAllApplications)),
    ("D icon+20", icons + 20, resident),
    ("E normal-1", -1, resident),
    ("F normal", 0, resident),
    ("G floating", 3, resident),
    ("H icon+1 moves", icons + 1, [.canJoinAllSpaces, .ignoresCycle])
]
let started = Date.now
FileManager.default.createFile(atPath: CommandLine.arguments[1], contents: nil)
let diary = FileHandle(forWritingAtPath: CommandLine.arguments[1])!
func note(_ text: String) {
    diary.write(Data(String(format: "%7.2f %@\n", Date.now.timeIntervalSince(started), text).utf8))
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
var panels: [NSPanel] = []
for (i, row) in cases.enumerated() {
    let panel = NSPanel(contentRect: .init(x: 30 + (i % 4) * 200, y: 90 + (i / 4) * 110, width: 185, height: 95),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.level = .init(rawValue: row.1)
    panel.collectionBehavior = row.2
    panel.hidesOnDeactivate = false
    panel.title = row.0
    panel.backgroundColor = [.systemRed, .systemOrange, .systemGreen, .systemTeal, .systemBlue, .systemPurple, .systemPink, .systemBrown][i]
    let label = NSTextField(labelWithString: row.0)
    label.font = .boldSystemFont(ofSize: 15)
    label.frame = .init(x: 8, y: 36, width: 170, height: 22)
    panel.contentView?.addSubview(label)
    panel.orderFrontRegardless()
    panels.append(panel)
}
let names = NotificationCenter.default
names.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { event in
    guard let panel = event.object as? NSPanel else { return }
    note("panel \(panel.title) \(panel.occlusionState.contains(.visible) ? "visible" : "covered")")
}
NSWorkspace.shared.notificationCenter.addObserver(forName: nil, object: nil, queue: .main) { event in
    let other = (event.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier ?? ""
    note("workspace \(event.name.rawValue) \(other)")
}
DistributedNotificationCenter.default().addObserver(forName: nil, object: nil, queue: .main) { event in
    note("distributed \(event.name.rawValue) \(event.object ?? "")")
}
// Owners, layers and places need no permission. Names of windows would.
var last: Set<String> = []
Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
    let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let now = Set(rows.compactMap { row -> String? in
        let owner = row["kCGWindowOwnerName"] as? String ?? "?", box = row["kCGWindowBounds"] as? [String: Double] ?? [:]
        guard owner != "Panels", (box["Width"] ?? 0) > 40, (box["Height"] ?? 0) > 20 else { return nil }
        let place = ["X", "Y", "Width", "Height"].map { String(Int(box[$0] ?? 0)) }.joined(separator: " ")
        return "\(owner) #\(row["kCGWindowNumber"] ?? 0) layer \(row["kCGWindowLayer"] ?? 0) alpha \(row["kCGWindowAlpha"] ?? 0) · \(place)"
    })
    for item in now.subtracting(last).sorted() { note("+ " + item) }
    for item in last.subtracting(now).sorted() { note("- " + item) }
    last = now
}
names.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in note("screens changed") }
app.run()
