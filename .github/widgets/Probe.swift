import AppIntents
import SwiftUI
import WidgetKit

// The smallest widget extension that shares a file with its app and has a
// button. BUILD changes with every build, so an update can be told apart.
let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? ""

struct Press: AppIntent {
    static let title: LocalizedStringResource = "Count a press"
    static let openAppWhenRun = false
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "presses") + 1, forKey: "presses")
        return .result()
    }
}
struct Reading: TimelineEntry { let date: Date; let text: String; let presses: Int }
struct Readings: TimelineProvider {
    private func now(_ reason: String) -> Reading {
        let file = home + "/Library/Application Support/OrbitProbe/reading.txt"
        // The container keeps a diary that the probe reads afterwards.
        let diary = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("diary.txt")
        let old = (try? String(contentsOf: diary, encoding: .utf8)) ?? ""
        try? (old + "\(Date.now.formatted(.iso8601)) build \(BUILD) \(reason)\n").write(to: diary, atomically: true, encoding: .utf8)
        return .init(date: .now, text: (try? String(contentsOfFile: file, encoding: .utf8)) ?? "no access",
                     presses: UserDefaults.standard.integer(forKey: "presses"))
    }
    func placeholder(in context: Context) -> Reading { .init(date: .now, text: "placeholder", presses: 0) }
    func getSnapshot(in context: Context, completion: @escaping (Reading) -> Void) {
        completion(now(context.isPreview ? "gallery" : "snapshot"))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Reading>) -> Void) {
        completion(.init(entries: [now("timeline \(context.family)")], policy: .after(.now + 900)))
    }
}
struct ProbeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OrbitProbe", provider: Readings()) { entry in
            VStack(spacing: 6) {
                Text("Orbit probe \(BUILD)").bold()
                Text(entry.text)
                Text(entry.date, style: .timer).monospacedDigit()
                Button("Press \(entry.presses)", intent: Press())
            }
            .containerBackground(.black, for: .widget).foregroundStyle(.teal)
        }
        .configurationDisplayName("Orbit probe").description("Reads one line from its app.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
@main struct ProbeWidgets: WidgetBundle { var body: some Widget { ProbeWidget() } }
