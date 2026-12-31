import SwiftUI
import WidgetKit

// The smallest widget extension that shares a file with its app.
struct Reading: TimelineEntry { let date: Date; let text: String }
struct Readings: TimelineProvider {
    private func now() -> Reading {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? ""
        let file = home + "/Library/Application Support/OrbitProbe/reading.txt"
        return .init(date: .now, text: (try? String(contentsOfFile: file, encoding: .utf8)) ?? "no access")
    }
    func placeholder(in context: Context) -> Reading { .init(date: .now, text: "placeholder") }
    func getSnapshot(in context: Context, completion: @escaping (Reading) -> Void) { completion(now()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Reading>) -> Void) {
        completion(.init(entries: [now()], policy: .after(.now + 900)))
    }
}
struct ProbeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OrbitProbe", provider: Readings()) { entry in
            VStack { Text("Orbit probe").bold(); Text(entry.text); Text(entry.date, style: .timer).monospacedDigit() }
                .containerBackground(.black, for: .widget).foregroundStyle(.teal)
        }
        .configurationDisplayName("Orbit probe").description("Reads one line from its app.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
@main struct ProbeWidgets: WidgetBundle { var body: some Widget { ProbeWidget() } }
