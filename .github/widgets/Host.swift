import AppKit

// Stands in for Orbit on a disposable Mac: the real file, the real bridge and
// invented data. Its diary shows which buttons of the widgets arrived.
@MainActor final class Host {
    let bridge: WidgetBridge
    var feed = WidgetFeed.sample(.now)
    let diary = URL.homeDirectory.appendingPathComponent("orbit-orders.txt")

    init?() {
        guard let bridge = WidgetBridge(beside: URL.applicationSupportDirectory.appendingPathComponent("KiyiDesktop/layout.json")) else { return nil }
        self.bridge = bridge
        feed.language = OrbitLanguage.snapshot.choice
        bridge.obey = { [unowned self] in obey($0) }
        publish()
    }
    func note(_ text: String) {
        let old = (try? String(contentsOf: diary, encoding: .utf8)) ?? ""
        try? (old + "\(Date.now.formatted(.iso8601)) \(text)\n").write(to: diary, atomically: true, encoding: .utf8)
    }
    func publish() {
        feed = feed.at(.now)
        bridge.publish(feed)
        note("feed written, session \(feed.session?.topic.name ?? "–"), macOS widgets at \(SystemPlaces.current())")
    }
    func obey(_ order: WidgetOrder) {
        note("order \(order.name)")
        switch order {
        case .start(let mark): feed.session = .init(topic: feed.recent.first { $0.mark == mark } ?? .init(), ends: .now + 1500, left: 1500, total: 1500)
        case .pause:
            feed = feed.at(.now)
            feed.session?.ends = nil
        case .resume: if let left = feed.session?.left { feed.session?.ends = .now + left }
        case .task(let id, let done): if let row = feed.tasks.firstIndex(where: { $0.id == id }) { feed.tasks[row].done = done }
        }
        publish()
    }
}
/// What macOS tells the app after a click beside the buttons.
@MainActor final class Clicks: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        host?.note("opened with \(urls.map(\.absoluteString)), kind \(urls.first.flatMap(SystemWidget.init(link:))?.rawValue ?? "none"), active \(NSApp.isActive)")
        if let order = urls.first.flatMap(WidgetOrder.init(link:)) { host?.obey(order) }
    }
    func applicationWillTerminate(_ notification: Notification) { host?.bridge.leave(); host?.note("quit") }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { host?.note("reopened"); return true }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
OrbitLanguage.snapshot = OrbitFormat(choice: ProcessInfo.processInfo.arguments.contains("--english") ? .english : .turkish)
let host = MainActor.assumeIsolated { Host() }
if host == nil { print("no widgets in this app"); exit(3) }
let clicks = MainActor.assumeIsolated { Clicks() }
app.delegate = clicks
app.run()
