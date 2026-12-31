import AppIntents
import Foundation
import WidgetKit

/// The file that Orbit writes for its widgets, seen from their sandbox.
enum WidgetFile {
    /// The home folder of the person, not the container of the widgets.
    static var url: URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home, isDirectory: true).appendingPathComponent(WidgetFeed.folder, isDirectory: true).appendingPathComponent(WidgetFeed.file)
    }
    static func read() -> WidgetFeed? {
        var feed = WidgetFeed.read(try? Data(contentsOf: url))
        if let stamp, let unanswered, abs(stamp.timeIntervalSince(unanswered)) < 0.001 { feed?.closed = true }
        return feed
    }
    static var stamp: Date? { (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date }
    /// The state of the file at which nobody answered. Orbit did not say goodbye
    /// then. Its next start writes the file anew and ends this.
    static var unanswered: Date? {
        get { UserDefaults.standard.object(forKey: "Orbit.Widgets.Unanswered") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "Orbit.Widgets.Unanswered") }
    }
}

extension WidgetOrder {
    /// Waits a moment for the answer, so that the widget shows it at once.
    func send() async {
        let before = WidgetFile.stamp
        for word in [name, Self.call] {
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(word as CFString), nil, nil, true)
        }
        for _ in 0..<15 {
            try? await Task.sleep(for: .milliseconds(100))
            if WidgetFile.stamp != before { return }
        }
        WidgetFile.unanswered = before
        // Only a widget with buttons looks different without Orbit. The fewer are
        // drawn, the sooner the next click opens Orbit.
        for kind in [widget] + [SystemWidget.nova, .tasks].filter({ $0 != widget }) { WidgetCenter.shared.reloadTimelines(ofKind: kind.rawValue) }
    }
}

struct StartNovaIntent: AppIntent {
    static let title: LocalizedStringResource = "Start a session"
    static let isDiscoverable = false
    @Parameter(title: "Topic") var topic: String?
    init() {}
    init(_ topic: String?) { self.topic = topic }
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
    @Parameter(title: "Done") var done: Bool
    init() {
        task = ""
        done = true
    }
    init(_ id: UUID, done: Bool) {
        task = id.uuidString
        self.done = done
    }
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: task) { await WidgetOrder.task(id, done: done).send() }
        return .result()
    }
}
