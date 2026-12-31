import AppIntents
import AppKit

/// The file that Orbit writes for its widgets, seen from their sandbox.
enum WidgetFile {
    /// The home folder of the person, not the container of the widgets.
    static var url: URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home, isDirectory: true).appendingPathComponent(WidgetFeed.folder, isDirectory: true).appendingPathComponent(WidgetFeed.file)
    }
    static func read() -> WidgetFeed? { WidgetFeed.read(try? Data(contentsOf: url)) }
    static var stamp: Date? { (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date }
}

extension WidgetOrder {
    /// Waits a moment for the answer, so that the widget shows it at once.
    func send() async {
        let before = WidgetFile.stamp
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil, true)
        if await answered(since: before, tenths: 15) { return }
        // Orbit is closed. It starts in the background with this order.
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard app.pathExtension == "app", NSRunningApplication.runningApplications(withBundleIdentifier: "local.kiyi.desktop").isEmpty else { return }
        let quietly = NSWorkspace.OpenConfiguration()
        quietly.activates = false
        quietly.addsToRecentItems = false
        guard (try? await NSWorkspace.shared.open([link], withApplicationAt: app, configuration: quietly)) != nil else { return }
        _ = await answered(since: before, tenths: 120)
    }
    private func answered(since before: Date?, tenths: Int) async -> Bool {
        for _ in 0..<tenths {
            try? await Task.sleep(for: .milliseconds(100))
            if WidgetFile.stamp != before { return true }
        }
        return false
    }
}

struct StartNovaIntent: AppIntent {
    static let title: LocalizedStringResource = "Start a session"
    static let isDiscoverable = false
    @Parameter(title: "Topic") var topic: Int?
    init() {}
    init(_ topic: Int?) { self.topic = topic }
    func perform() async throws -> some IntentResult {
        await WidgetOrder.start(topic).send()
        return .result()
    }
}

struct HoldNovaIntent: AppIntent {
    static let title: LocalizedStringResource = "Pause or resume"
    static let isDiscoverable = false
    @Parameter(title: "Paused") var paused: Bool
    init() { paused = false }
    init(paused: Bool) { self.paused = paused }
    func perform() async throws -> some IntentResult {
        await (paused ? WidgetOrder.resume : .pause).send()
        return .result()
    }
}

struct ToggleTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Finish a task"
    static let isDiscoverable = false
    @Parameter(title: "Task") var task: String
    init() { task = "" }
    init(_ id: UUID) { task = id.uuidString }
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: task) { await WidgetOrder.task(id).send() }
        return .result()
    }
}
