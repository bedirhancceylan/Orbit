import AppKit

// Six labelled panels at different levels. Shows which of them macOS keeps on
// the desktop while a person edits widgets, shows the desktop or changes Space.
let icons = Int(CGWindowLevelForKey(.desktopIconWindow))
let cases: [(String, Int, NSWindow.CollectionBehavior)] = [
    ("A icon+1 stationary", icons + 1, [.canJoinAllSpaces, .stationary, .ignoresCycle]),
    ("B icon+1 joins apps", icons + 1, [.canJoinAllSpaces, .stationary, .ignoresCycle, .canJoinAllApplications]),
    ("C icon+20 stationary", icons + 20, [.canJoinAllSpaces, .stationary, .ignoresCycle]),
    ("D normal-1 stationary", -1, [.canJoinAllSpaces, .stationary, .ignoresCycle]),
    ("E normal stationary", 0, [.canJoinAllSpaces, .stationary, .ignoresCycle]),
    ("F floating stationary", 3, [.canJoinAllSpaces, .stationary, .ignoresCycle])
]
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
var panels: [NSPanel] = []
for (i, row) in cases.enumerated() {
    let panel = NSPanel(contentRect: .init(x: 40 + (i % 3) * 250, y: 120 + (i / 3) * 140, width: 230, height: 120),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.level = .init(rawValue: row.1)
    panel.collectionBehavior = row.2
    panel.hidesOnDeactivate = false
    panel.title = row.0
    panel.backgroundColor = [.systemRed, .systemOrange, .systemGreen, .systemTeal, .systemBlue, .systemPurple][i]
    let label = NSTextField(labelWithString: row.0)
    label.font = .boldSystemFont(ofSize: 17)
    label.frame = .init(x: 10, y: 48, width: 210, height: 24)
    panel.contentView?.addSubview(label)
    panel.orderFrontRegardless()
    panels.append(panel)
}
app.run()
