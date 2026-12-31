import SwiftUI
import WidgetKit

// The widgets of Orbit in the gallery of macOS. They run in their own sandbox
// and read one small file that Orbit writes. See Docs/Widgets.md.

struct OrbitEntry: TimelineEntry {
    let date: Date
    /// Nothing until Orbit has been opened once.
    let feed: WidgetFeed?
}

struct OrbitProvider: TimelineProvider {
    let kind: SystemWidget

    /// The widgets speak the language that is chosen in Orbit.
    private func open() -> WidgetFeed? {
        let feed = WidgetFile.read()
        OrbitLanguage.snapshot = OrbitFormat(choice: feed?.language ?? .system)
        return feed
    }
    func placeholder(in context: Context) -> OrbitEntry {
        _ = open()
        return .init(date: .now, feed: .sample(.now))
    }
    func getSnapshot(in context: Context, completion: @escaping (OrbitEntry) -> Void) {
        let feed = open()
        completion(.init(date: .now, feed: context.isPreview ? .sample(.now) : feed?.at(.now)))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<OrbitEntry>) -> Void) {
        let feed = open(), moments = kind.moments(feed, from: .now)
        // Orbit asks for new pictures when something changes. The end of the
        // list only matters while Orbit is closed.
        completion(.init(entries: moments.map { .init(date: $0, feed: feed?.at($0)) }, policy: .after(moments.last! + 60)))
    }
}

private struct OrbitSheet<Face: View, Ground: View>: View {
    let kind: SystemWidget
    let entry: OrbitEntry
    @ViewBuilder let face: (WidgetFeed, WidgetSpace) -> Face
    @ViewBuilder let ground: () -> Ground
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let feed = entry.feed {
                face(feed, family == .systemSmall ? .small : family == .systemLarge ? .large : .medium)
            } else { WidgetWelcome() }
        }
        .foregroundStyle(.white).environment(\.colorScheme, .dark)
        // A date that counts by itself would speak the language of the Mac.
        .environment(\.locale, OrbitFormat.current.locale)
        .containerBackground(for: .widget) { ground() }
        .widgetURL(kind.link)
    }
}

extension SystemWidget {
    var title: String {
        switch self {
        case .study: return orbitText("Bugünkü çalışma", "Study Today")
        case .nova: return "Nova"
        case .tasks: return orbitText("Bugünün Üçü", "Today’s Three")
        case .limits: return orbitText("AI limitleri", "AI Limits")
        case .countdown: return orbitText("Geri sayım", "Countdown")
        case .day: return orbitText("Günün akışı", "Day Progress")
        }
    }
    var about: String {
        switch self {
        case .study: return orbitText("Bugünün çalışma süresi, haftan ve konularının renkleri.", "Today’s study time, your week and the colors of your topics.")
        case .nova: return orbitText("Odak süreni buradan başlat, duraklat ve sürdür.", "Start, pause and resume your focus time from here.")
        case .tasks: return orbitText("Bugünün üç işi. Bitirdiğini tek tıkla işaretle.", "Three things for today. Tick one off with a click.")
        case .limits: return orbitText("Bağladığın hesapların kalan kullanım hakkı.", "What is left of the limits of your connected accounts.")
        case .countdown: return orbitText("Orbit’te belirlediğin tarihe kalan süre.", "The time left until a date you set in Orbit.")
        case .day: return orbitText("Nehir kıyısında günün ne kadarı geçti.", "How much of the day has passed, by the river.")
        }
    }
    @MainActor func configuration<Face: View, Ground: View>(_ families: [WidgetFamily], @ViewBuilder face: @escaping (WidgetFeed, Date, WidgetSpace) -> Face,
                                                            @ViewBuilder ground: @escaping (WidgetFeed?, Date) -> Ground) -> some WidgetConfiguration {
        StaticConfiguration(kind: rawValue, provider: OrbitProvider(kind: self)) { entry in
            OrbitSheet(kind: self, entry: entry, face: { face($0, entry.date, $1) }, ground: { ground(entry.feed, entry.date) })
        }
        .configurationDisplayName(title).description(about).supportedFamilies(families)
    }
}

struct StudyWidget: Widget {
    var body: some WidgetConfiguration {
        SystemWidget.study.configuration([.systemSmall, .systemMedium, .systemLarge], face: { StudyWidgetFace(feed: $0, now: $1, space: $2) }, ground: { _, _ in WidgetInk.card })
    }
}
struct NovaWidget: Widget {
    var body: some WidgetConfiguration {
        SystemWidget.nova.configuration([.systemSmall, .systemMedium], face: { NovaWidgetFace(feed: $0, now: $1, space: $2) }, ground: { _, _ in WidgetInk.card })
    }
}
struct TasksWidget: Widget {
    var body: some WidgetConfiguration {
        SystemWidget.tasks.configuration([.systemSmall, .systemMedium], face: { feed, _, space in TasksWidgetFace(feed: feed, space: space) }, ground: { _, _ in WidgetInk.card })
    }
}
struct LimitsWidget: Widget {
    var body: some WidgetConfiguration {
        SystemWidget.limits.configuration([.systemSmall, .systemMedium], face: { LimitsWidgetFace(feed: $0, now: $1, space: $2) }, ground: { _, _ in WidgetInk.card })
    }
}
struct CountdownWidget: Widget {
    var body: some WidgetConfiguration {
        SystemWidget.countdown.configuration([.systemSmall, .systemMedium], face: { CountdownWidgetFace(feed: $0, now: $1, space: $2) }, ground: { _, _ in WidgetInk.card })
    }
}
struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        SystemWidget.day.configuration([.systemSmall, .systemMedium, .systemLarge], face: { DayWidgetFace(now: $1, zone: $0.calendar.timeZone, space: $2) },
                                       ground: { feed, now in DayWidgetScene(now: now, zone: feed?.calendar.timeZone ?? .current) })
    }
}

@main struct OrbitWidgets: WidgetBundle {
    init() { OrbitLanguage.snapshot = OrbitFormat(choice: WidgetFile.read()?.language ?? .system) }
    var body: some Widget {
        StudyWidget()
        NovaWidget()
        TasksWidget()
        LimitsWidget()
        CountdownWidget()
        DayWidget()
    }
}
