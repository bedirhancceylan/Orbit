import SwiftUI

extension WidgetFeed {
    /// Invented data for the gallery and the guides.
    static func sample(_ now: Date) -> WidgetFeed {
        var feed = WidgetFeed(written: now, language: OrbitFormat.current.choice, english: OrbitFormat.current.english, goal: 90)
        let a = Topic(name: "CS 301", slot: 0), b = Topic(name: "CS 310", slot: 1), c = Topic(name: orbitText("Bitirme projesi", "Thesis"), slot: 2), none = Topic()
        let week: [[(Topic, Double)]] = [[(none, 48)], [(a, 63), (b, 42)], [(b, 47), (none, 32)], [(a, 62), (b, 38), (a, 40)], [(c, 58)], [(b, 35)], [(a, 57), (c, 38)]]
        let calendar = feed.calendar, today = calendar.startOfDay(for: now), back = (calendar.component(.weekday, from: today) + 5) % 7
        // The richest of the invented days always stands at today.
        feed.days = (0..<7).compactMap { index in
            guard let start = calendar.date(byAdding: .day, value: index - back, to: today) else { return nil }
            let parts = index > back ? [] : week[index == back ? 3 : index == 3 ? back : index]
            return Day(start: start, pieces: parts.map { Piece(topic: $0.0, seconds: $0.1 * 60) })
        }
        feed.recent = [a, b, c]
        feed.tasks = [.init(id: UUID(), title: orbitText("İndeks sorularını çöz", "Solve the index exercises"), course: "CS 306", done: true, own: true),
                      .init(id: UUID(), title: orbitText("Proje özetini hazırla", "Draft the project summary"), course: "CS 310", done: false, own: true),
                      .init(id: UUID(), title: orbitText("Kitabı iade et", "Return the book"), course: "", done: false, own: true)]
        feed.limits = [.init(name: "Codex", windows: [.init(title: orbitText("5 saatlik", "5 hours"), left: 68, reset: now + 11_400), .init(title: orbitText("Haftalık", "Weekly"), left: 42, reset: now + 190_000)], read: now),
                       .init(name: "Claude", windows: [.init(title: orbitText("Oturum", "Session"), left: 81, reset: now + 7_300), .init(title: orbitText("Haftalık", "Weekly"), left: 27, reset: now + 98_000)], read: now)]
        feed.targets = [.init(title: orbitText("Bitirme sunumu", "Thesis defense"), date: today + 12 * 86400 + 14 * 3600),
                        .init(title: orbitText("Gezi", "Trip"), date: today + 25 * 86400 + 9 * 3600), .init(title: orbitText("Mezuniyet", "Graduation"), date: today + 61 * 86400 + 17 * 3600)]
        return feed
    }
}

/// While private cards are covered in Orbit.
struct WidgetCover: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "eye.slash").font(.system(size: 20, weight: .medium)).foregroundStyle(WidgetInk.quiet)
            Text(verbatim: orbitText("Örtülü", "Covered")).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore).accessibilityLabel(orbitText("Örtülü", "Covered"))
    }
}

/// Before Orbit has been opened for the first time.
struct WidgetWelcome: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Orbit").font(.system(size: 15, weight: .bold))
            Text(verbatim: orbitText("Orbit’i bir kez aç, bu widget verilerini göstersin.", "Open Orbit once and this widget shows your data."))
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(WidgetInk.quiet).lineLimit(5)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
