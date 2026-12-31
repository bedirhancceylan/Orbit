import AppIntents
import SwiftUI
import WidgetKit

/// Large figures share one voice on every widget.
private struct Figure: View {
    let text: Text
    let size: CGFloat
    /// A running time keeps its width. A number that stands still begins where
    /// the words below it begin.
    let steady: Bool
    init(_ value: String, _ size: CGFloat, steady: Bool = true) { self.init(Text(verbatim: value), size, steady: steady) }
    init(_ text: Text, _ size: CGFloat, steady: Bool = true) { self.text = text; self.size = size; self.steady = steady }
    var body: some View {
        let font = Font.system(size: size, weight: .bold, design: .rounded)
        text.font(steady ? font.monospacedDigit() : font).lineLimit(1).minimumScaleFactor(0.55)
    }
}

/// The word above a figure.
private struct Caption: View {
    let text: String
    var color = WidgetInk.quiet
    var body: some View { Text(verbatim: text).font(.system(size: 13, weight: .semibold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.8) }
}

private struct TopicName: View {
    let topic: WidgetFeed.Topic
    var size: CGFloat = 13
    var body: some View {
        HStack(spacing: 5) {
            StudyDot(slot: topic.slot, size: size * 0.66)
            Text(verbatim: topic.name ?? orbitText("Odak", "Focus")).font(.system(size: size, weight: .semibold)).lineLimit(1)
        }
    }
}

private struct RingShare: View {
    let share: Double
    var line: CGFloat = 4
    var color = WidgetInk.mint
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.14), lineWidth: line)
            Circle().trim(from: 0, to: share).stroke(color, style: .init(lineWidth: line, lineCap: .round)).rotationEffect(.degrees(-90))
        }.padding(line / 2)
    }
}

/// Gives Orbit an order. A button reaches only an Orbit that runs. While it is
/// closed the same place is a link that opens it with the order.
private struct OrderButton<Intent: AppIntent, Label: View>: View {
    let order: WidgetOrder
    let intent: Intent
    @ViewBuilder let label: () -> Label
    @Environment(\.widgetWay) private var way
    var body: some View {
        switch way {
        case .buttons: Button(intent: intent, label: label).buttonStyle(.plain)
        case .links: Link(destination: order.link, label: label)
        case .whole: label()
        }
    }
}

/// A button in the shape that the cards use.
private struct Pill<Intent: AppIntent>: View {
    let title: String
    let symbol: String
    let order: WidgetOrder
    let intent: Intent
    @Environment(\.widgetRenderingMode) private var mode
    var body: some View {
        // Behind another app macOS draws a widget in one colour. A filled shape
        // would swallow its own label there.
        let filled = mode == .fullColor
        OrderButton(order: order, intent: intent) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 11, weight: .bold))
                Text(verbatim: title).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(filled ? Color.rgb(0x06211C) : .white).frame(maxWidth: .infinity).frame(height: 32)
            .background(filled ? WidgetInk.nova : .white.opacity(0.2), in: Capsule())
        }
    }
}

private struct Invitation: View {
    let title: String
    let text: String
    let symbol: String
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(color)
            Spacer(minLength: 0)
            Text(verbatim: title).font(.system(size: 15, weight: .bold)).lineLimit(2).minimumScaleFactor(0.8)
            Text(verbatim: text).font(.system(size: 12, weight: .medium)).foregroundStyle(WidgetInk.quiet).lineLimit(4).minimumScaleFactor(0.85)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: Study

/// The seven days from Monday with the topics in their colours.
private struct WeekBars: View {
    let feed: WidgetFeed
    let now: Date
    private var top: Double { max(3600, (feed.goal.map { Double($0) * 66 } ?? 0), feed.days.map(\.study).max() ?? 0) }
    var body: some View {
        GeometryReader { space in
            let calendar = feed.calendar, tall = max(10, space.size.height - 15), step = space.size.width / 7
            ZStack(alignment: .topLeading) {
                ForEach(Array(feed.days.prefix(7).enumerated()), id: \.offset) { index, day in
                    let today = calendar.isDate(day.start, inSameDayAs: now), later = day.start > now
                    let height = day.study > 0 ? max(4, tall * day.study / top) : 0
                    VStack(spacing: 3) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(.white.opacity(later ? 0.04 : 0.08))
                            StudyStack(parts: day.parts).frame(height: height).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }.frame(height: tall)
                        Text(verbatim: OrbitFormat.current.date(day.start, zone: calendar.timeZone, template: "EEEEE"))
                            .font(.system(size: 10, weight: today ? .bold : .medium)).foregroundStyle(today ? .white : WidgetInk.quiet).frame(height: 12)
                    }
                    .frame(width: max(6, step - max(3, step * 0.26))).offset(x: step * CGFloat(index) + max(3, step * 0.26) / 2)
                }
                if let goal = feed.goal {
                    Path { path in
                        let y = tall * (1 - Double(goal) * 60 / top)
                        path.move(to: .init(x: 0, y: y))
                        path.addLine(to: .init(x: space.size.width, y: y))
                    }.stroke(WidgetInk.mint.opacity(0.7), style: .init(lineWidth: 1, dash: [3, 3]))
                }
            }
        }
    }
}

extension WidgetFeed.Day {
    var parts: [StudyPart] {
        let whole = study
        return whole > 0 ? pieces.map { .init(slot: $0.topic.slot, share: $0.seconds / whole, chosen: true) } : []
    }
    /// One entry for each topic, in the order of the day.
    var topics: [WidgetFeed.Piece] {
        pieces.reduce(into: []) { result, piece in
            if let index = result.firstIndex(where: { $0.topic == piece.topic }) { result[index].seconds += piece.seconds } else { result.append(piece) }
        }
    }
}

struct StudyWidgetFace: View {
    let feed: WidgetFeed
    let now: Date
    let space: WidgetSpace
    private var today: WidgetFeed.Day { feed.today(now) }
    private func time(_ seconds: Double) -> String { OrbitFormat.current.duration(minutes: Int(seconds) / 60) }

    var body: some View {
        switch space {
        case .small:
            VStack(alignment: .leading, spacing: 2) {
                head(28)
                Figure(time(today.study), 25)
                Spacer(minLength: 4)
                WeekBars(feed: feed, now: now).frame(maxHeight: 62)
            }
        case .medium:
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    head(30)
                    Figure(time(today.study), 27)
                    Spacer(minLength: 2)
                    note
                }.frame(maxWidth: 124, alignment: .leading)
                WeekBars(feed: feed, now: now)
            }
        case .large:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Caption(text: orbitText("Bugünkü çalışma", "Study today"), color: WidgetInk.ice)
                        Figure(time(today.study), 32)
                    }
                    Spacer(minLength: 8)
                    if let share = feed.share(now) {
                        RingShare(share: share, line: 5).frame(width: 56, height: 56)
                            .overlay { Figure(OrbitFormat.current.percent((share * 100).rounded(.down)), 13).padding(.horizontal, 9) }
                    }
                }
                WeekBars(feed: feed, now: now).padding(.top, 12)
                Rectangle().fill(.white.opacity(0.12)).frame(height: 1).padding(.top, 12).padding(.bottom, 9)
                topics
            }
        }
    }
    private func head(_ ring: CGFloat) -> some View {
        HStack(spacing: 4) {
            if let session = feed.session, session.ends != nil { TopicName(topic: session.topic) }
            else { Caption(text: orbitText("Bugün", "Today"), color: WidgetInk.ice) }
            Spacer(minLength: 2)
            if let share = feed.share(now) { RingShare(share: share).frame(width: ring, height: ring) }
        }.frame(height: ring)
    }
    @ViewBuilder private var note: some View {
        if let goal = feed.goal {
            let left = Double(goal * 60) - today.study
            Text(verbatim: left <= 0 ? orbitText("Günlük hedef tamam", "Daily goal reached") : orbitText("Hedefe \(time(left + 59))", "\(time(left + 59)) to go"))
                .font(.system(size: 12, weight: .medium)).foregroundStyle(WidgetInk.quiet).lineLimit(1).minimumScaleFactor(0.8)
        } else {
            Text(verbatim: orbitText("Hafta \(time(feed.days.reduce(0) { $0 + $1.study }))", "Week \(time(feed.days.reduce(0) { $0 + $1.study }))"))
                .font(.system(size: 12, weight: .medium)).foregroundStyle(WidgetInk.quiet).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
    @ViewBuilder private var topics: some View {
        let list = today.topics.sorted { $0.seconds > $1.seconds }
        if list.isEmpty {
            Text(verbatim: orbitText("Bugün henüz çalışma kaydı yok.", "No study time today yet.")).font(.system(size: 13, weight: .medium)).foregroundStyle(WidgetInk.quiet)
                .frame(height: 66, alignment: .topLeading)
        } else {
            VStack(spacing: 6) {
                ForEach(Array(list.prefix(3).enumerated()), id: \.offset) { _, piece in
                    HStack(spacing: 7) {
                        StudyDot(slot: piece.topic.slot, size: 9)
                        Text(verbatim: piece.topic.name ?? orbitText("Sınıflandırılmamış", "Unclassified")).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(verbatim: time(piece.seconds)).monospacedDigit().foregroundStyle(WidgetInk.quiet)
                    }.font(.system(size: 13, weight: .medium))
                }
            }.frame(height: 66, alignment: .top)
        }
    }
}

// MARK: Nova

struct NovaWidgetFace: View {
    let feed: WidgetFeed
    let now: Date
    let space: WidgetSpace

    var body: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 3) { timer }.frame(maxWidth: space == .small ? .infinity : 136, alignment: .leading)
            if space != .small { side.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
        }
    }
    @ViewBuilder private var timer: some View {
        if let session = feed.session, session.left > 0 {
            TopicName(topic: session.topic).frame(height: 18)
            if let ends = session.ends {
                Figure(Text(timerInterval: now...max(now, ends), countsDown: true), 34)
                Spacer(minLength: 4)
                ProgressView(timerInterval: ends.addingTimeInterval(-max(1, session.total))...ends, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .tint(WidgetInk.nova).padding(.bottom, 6)
                Pill(title: orbitText("Duraklat", "Pause"), symbol: "pause.fill", order: .pause, intent: HoldNovaIntent(paused: false))
            } else {
                Figure(String(format: "%d:%02d", Int(session.left) / 60, Int(session.left) % 60), 34)
                Spacer(minLength: 4)
                ProgressView(value: min(1, max(0, session.left / max(1, session.total)))).tint(.white.opacity(0.5)).padding(.bottom, 6)
                Pill(title: orbitText("Sürdür", "Resume"), symbol: "play.fill", order: .resume, intent: HoldNovaIntent(paused: true))
            }
        } else {
            Caption(text: "Nova", color: WidgetInk.nova).frame(height: 18)
            Figure(OrbitFormat.current.minutes(feed.minutes), 34)
            Text(verbatim: feed.session == nil ? orbitText("Odaklan", "Focus time") : orbitText("Tamamlandı", "Finished")).font(.system(size: 12, weight: .medium)).foregroundStyle(WidgetInk.quiet)
            Spacer(minLength: 4)
            Pill(title: orbitText("Başlat", "Start"), symbol: "play.fill", order: .start(nil), intent: StartNovaIntent(nil))
        }
    }
    @ViewBuilder private var side: some View {
        let today = feed.today(now)
        if feed.session.map({ $0.left > 0 }) == true || feed.recent.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Caption(text: orbitText("Bugün", "Today"), color: WidgetInk.ice).frame(height: 18)
                Figure(OrbitFormat.current.duration(minutes: Int(today.study) / 60), 22)
                Spacer(minLength: 4)
                if !today.parts.isEmpty { StudyStack(parts: today.parts, across: true).frame(height: 10).clipShape(Capsule()).padding(.bottom, 4) }
                Text(verbatim: end).font(.system(size: 12, weight: .medium)).foregroundStyle(WidgetInk.quiet).lineLimit(2).minimumScaleFactor(0.85)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Caption(text: orbitText("Konuyla başlat", "Start with a topic")).frame(height: 18)
                ForEach(Array(feed.recent.prefix(3).enumerated()), id: \.offset) { index, topic in
                    OrderButton(order: .start(index), intent: StartNovaIntent(index)) {
                        HStack(spacing: 0) {
                            TopicName(topic: topic)
                            Spacer(minLength: 4)
                            Image(systemName: "play.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(WidgetInk.quiet)
                        }
                        .padding(.horizontal, 10).frame(height: 30).background(.white.opacity(0.1), in: Capsule())
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
    private var end: String {
        if let ends = feed.session?.ends, ends > now { return OrbitFormat.current.until(ends) }
        if feed.session?.ends == nil, feed.session != nil { return orbitText("Duraklatıldı", "Paused") }
        return orbitText("Konu yazarsan son konuların burada görünür.", "Topics you name appear here.")
    }
}

// MARK: Tasks

struct TasksWidgetFace: View {
    let feed: WidgetFeed
    let space: WidgetSpace
    private var done: Int { feed.tasks.filter(\.done).count }

    var body: some View {
        if feed.tasks.isEmpty {
            Invitation(title: orbitText("Bugünün Üçü", "Today’s Three"), text: orbitText("Orbit’teki karta bugünün üç işini ekle.", "Add three things for today on the card in Orbit."),
                       symbol: "checklist", color: WidgetInk.mint)
        } else if space == .small {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Figure("\(done)/\(feed.tasks.count)", 25)
                    Spacer(minLength: 4)
                    RingShare(share: Double(done) / Double(feed.tasks.count)).frame(width: 28, height: 28)
                }
                Spacer(minLength: 2)
                if let next = feed.tasks.first(where: { !$0.done }) {
                    Caption(text: orbitText("Sıradaki", "Next"))
                    Text(verbatim: name(next)).font(.system(size: 15, weight: .semibold)).lineLimit(3).minimumScaleFactor(0.85)
                } else {
                    Text(verbatim: orbitText("Bugünün üçü de tamam.", "All three are done.")).font(.system(size: 15, weight: .semibold)).lineLimit(3)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Caption(text: orbitText("Bugünün Üçü", "Today’s Three"), color: WidgetInk.mint)
                    Spacer()
                    Caption(text: "\(done)/\(feed.tasks.count)", color: .white)
                }
                Spacer(minLength: 4)
                VStack(alignment: .leading, spacing: 8) { ForEach(feed.tasks.prefix(3)) { row($0) } }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
    private func name(_ task: WidgetFeed.Task) -> String { task.title.isEmpty ? orbitText("Anımsatıcı", "Reminder") : task.title }
    private func row(_ task: WidgetFeed.Task) -> some View {
        HStack(spacing: 9) {
            if task.own { OrderButton(order: .task(task.id), intent: ToggleTaskIntent(task.id)) { mark(task) } } else { mark(task) }
            Text(verbatim: name(task)).font(.system(size: 14, weight: .semibold)).strikethrough(task.done).foregroundStyle(task.done ? WidgetInk.quiet : .white).lineLimit(1)
            Spacer(minLength: 6)
            Text(verbatim: task.course).font(.system(size: 12, weight: .medium)).foregroundStyle(WidgetInk.quiet).lineLimit(1).layoutPriority(1)
        }.frame(height: 24)
    }
    private func mark(_ task: WidgetFeed.Task) -> some View {
        Image(systemName: task.done ? "checkmark.circle.fill" : "circle").font(.system(size: 19, weight: .medium))
            .foregroundStyle(task.done ? WidgetInk.mint : .white.opacity(0.75)).frame(width: 24, height: 24).contentShape(Rectangle())
            .accessibilityLabel(task.done ? orbitText("Tamamlandı", "Done") : orbitText("Tamamla", "Finish"))
    }
}

// MARK: AI limits

struct LimitsWidgetFace: View {
    let feed: WidgetFeed
    let now: Date
    let space: WidgetSpace

    var body: some View {
        if let first = feed.limits.first {
            if space == .small { rings(first, 1) }
            else if feed.limits.count > 1 { HStack(spacing: 20) { ForEach(Array(feed.limits.prefix(2).enumerated()), id: \.offset) { rings($0.element, 1) } } }
            else { rings(first, 2) }
        } else {
            Invitation(title: orbitText("AI limitleri", "AI limits"), text: orbitText("Orbit’teki karttan hesabını bağla.", "Connect your account on the card in Orbit."),
                       symbol: "gauge.with.dots.needle.33percent", color: WidgetInk.rose)
        }
    }
    private func title(_ window: WidgetFeed.Limit.Window) -> String {
        guard let minutes = window.minutes else { return orbitText("Limit", "Limit") }
        if minutes == 10080 { return orbitText("Haftalık", "Weekly") }
        if minutes % 1440 == 0 { return orbitText("\(minutes / 1440) gün", minutes == 1440 ? "1 day" : "\(minutes / 1440) days") }
        return orbitText("\(minutes / 60) saat", minutes < 120 ? "1 hour" : "\(minutes / 60) hours")
    }
    private func color(_ left: Double) -> Color { left <= 10 ? Color.rgb(0xFF6B5E) : left <= 30 ? WidgetInk.sand : WidgetInk.rose }
    /// One large ring for the shorter window and a bar for each further one.
    private func rings(_ limit: WidgetFeed.Limit, _ large: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Caption(text: limit.name, color: WidgetInk.rose)
                Spacer(minLength: 4)
                // An old reading says so instead of pretending to be live.
                if now.timeIntervalSince(limit.read) >= WidgetFeed.Limit.fresh { Text(verbatim: OrbitFormat.current.time(limit.read)).font(.system(size: 11, weight: .medium)).foregroundStyle(WidgetInk.quiet) }
            }
            Spacer(minLength: 6)
            HStack(spacing: 18) {
                ForEach(Array(limit.windows.prefix(large).enumerated()), id: \.offset) { _, window in ring(window).frame(maxWidth: .infinity) }
            }
            Spacer(minLength: 6)
            ForEach(Array(limit.windows.dropFirst(large).prefix(1).enumerated()), id: \.offset) { _, window in
                HStack(spacing: 6) {
                    Text(verbatim: title(window)).foregroundStyle(WidgetInk.quiet)
                    Spacer(minLength: 2)
                    Text(verbatim: percent(window)).monospacedDigit()
                }.font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                Capsule().fill(.white.opacity(0.14)).frame(height: 5).overlay(alignment: .leading) {
                    GeometryReader { room in Capsule().fill(color(window.left ?? 0)).frame(width: room.size.width * min(1, max(0, (window.left ?? 0) / 100))) }
                }.padding(.top, 3)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    private func percent(_ window: WidgetFeed.Limit.Window) -> String { window.left.map { OrbitFormat.current.percent($0.rounded(.down)) } ?? "—" }
    private func ring(_ window: WidgetFeed.Limit.Window) -> some View {
        HStack(spacing: 10) {
            RingShare(share: min(1, max(0, (window.left ?? 0) / 100)), line: 6, color: color(window.left ?? 0)).frame(width: 58, height: 58)
                .overlay { Figure(percent(window), 15).padding(.horizontal, 8) }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title(window)).font(.system(size: 12, weight: .semibold))
                if let reset = window.reset, reset > now {
                    Text(reset, style: .relative).font(.system(size: 11, weight: .medium)).foregroundStyle(WidgetInk.quiet).lineLimit(2).minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: Countdown

struct CountdownWidgetFace: View {
    let feed: WidgetFeed
    let now: Date
    let space: WidgetSpace

    var body: some View {
        let ahead = feed.targets.filter { $0.date > now }
        if let first = ahead.first {
            HStack(alignment: .top, spacing: 18) {
                main(first)
                if space != .small, ahead.count > 1 {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(Array(ahead.dropFirst().prefix(3).enumerated()), id: \.offset) { _, target in
                            HStack(spacing: 8) {
                                Text(verbatim: target.title).lineLimit(1)
                                Spacer(minLength: 4)
                                Text(verbatim: short(target)).monospacedDigit().foregroundStyle(WidgetInk.sand)
                            }.font(.system(size: 13, weight: .semibold))
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
            }
        } else {
            Invitation(title: orbitText("Geri sayım", "Countdown"), text: orbitText("Orbit’teki Geri sayım kartına bir tarih yaz.", "Set a date on the Countdown card in Orbit."),
                       symbol: "calendar.badge.clock", color: WidgetInk.sand)
        }
    }
    private func days(_ target: WidgetFeed.Target) -> Int { feed.calendar.dateComponents([.day], from: now, to: target.date).day ?? 0 }
    private func short(_ target: WidgetFeed.Target) -> String {
        let count = days(target)
        return count > 0 ? orbitText("\(count) gün", count == 1 ? "1 day" : "\(count) days") : OrbitFormat.current.duration(minutes: max(1, Int(target.date.timeIntervalSince(now)) / 60))
    }
    private func main(_ target: WidgetFeed.Target) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: target.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(WidgetInk.sand).lineLimit(2).minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            if days(target) > 0 {
                Figure("\(days(target))", 50, steady: false)
                Text(verbatim: orbitText("gün", days(target) == 1 ? "day" : "days") + " " + hours(target)).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            } else {
                Figure(Text(timerInterval: now...target.date, countsDown: true), 32)
            }
            Spacer(minLength: 4)
            Text(verbatim: OrbitFormat.current.date(target.date, zone: feed.calendar.timeZone, template: "d MMMM") + " · " + OrbitFormat.current.time(target.date, zone: feed.calendar.timeZone))
                .font(.system(size: 12, weight: .medium)).foregroundStyle(WidgetInk.quiet).lineLimit(1).minimumScaleFactor(0.8)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    private func hours(_ target: WidgetFeed.Target) -> String {
        let count = feed.calendar.dateComponents([.day, .hour], from: now, to: target.date).hour ?? 0
        return count > 0 ? orbitText("\(count) saat", count == 1 ? "1 hour" : "\(count) hours") : ""
    }
}

// MARK: Day

/// The river of the card with the visitor of this hour. A widget is a picture,
/// so nothing moves until its next one.
struct DayWidgetFace: View {
    let now: Date
    let zone: TimeZone
    let space: WidgetSpace

    var body: some View {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let start = calendar.startOfDay(for: now), end = calendar.date(byAdding: .day, value: 1, to: start) ?? start + 86400
        let share = now.timeIntervalSince(start) / end.timeIntervalSince(start), left = Int(end.timeIntervalSince(now)) / 60, format = OrbitFormat.current
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: format.date(now, zone: zone, template: "EEEE")).font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 4)
                Text(verbatim: format.date(now, zone: zone, template: "d MMM")).font(.system(size: 12, weight: .medium))
            }.lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            // One line below the animals, on the dark end of the scene.
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Figure(format.percent((share * 100).rounded(.down)), space == .large ? 34 : 22).layoutPriority(1)
                Text(verbatim: orbitText("\(format.duration(minutes: left)) kaldı", "\(format.duration(minutes: left)) left"))
                    .font(.system(size: space == .large ? 15 : 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            Capsule().fill(.white.opacity(0.28)).frame(height: 3).overlay(alignment: .leading) {
                GeometryReader { room in Capsule().fill(.white).frame(width: max(3, room.size.width * share)) }
            }.padding(.top, 5)
        }.foregroundStyle(.white)
    }
}

struct DayWidgetScene: View {
    let now: Date
    let zone: TimeZone
    var body: some View {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        return ZStack {
            RiverScene(light: RiverLight(hour: parts.hour ?? 12, minute: parts.minute ?? 0), still: true, phase: 0)
            RiverShade(compact: true)
        }
    }
}
