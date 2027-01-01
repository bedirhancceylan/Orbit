import AppIntents
import SwiftUI
import WidgetKit

/// A number with its units small and quiet on the same line: 2 h 20 min, 68%, %68. On the way from one picture to the
/// next the old number fades into the new one.
struct WidgetFigure: View {
    struct Part: Equatable {
        var words: String
        var number: Bool
    }
    let parts: [Part]
    let role: WidgetInk.Role
    let tone: WidgetTone
    /// Digits of one width. A number that stands alone begins where the words below it begin.
    let steady: Bool
    /// A picture behind the number needs a brighter unit than the card.
    let unit: WidgetTone
    init(_ parts: [Part], role: WidgetInk.Role = .hero, tone: WidgetTone = .text, steady: Bool = true, unit: WidgetTone = .quiet) {
        self.parts = parts
        self.role = role
        self.tone = tone
        self.steady = steady
        self.unit = unit
    }
    init(_ words: String, role: WidgetInk.Role = .hero, tone: WidgetTone = .text, unit: WidgetTone = .quiet) {
        self.init(Self.split(words), role: role, tone: tone, unit: unit)
    }

    /// A comma or a point between two digits belongs to the number.
    nonisolated static func split(_ words: String) -> [Part] {
        let all = Array(words)
        var parts: [Part] = []
        for index in all.indices {
            let between = index > 0 && index + 1 < all.count && all[index - 1].isNumber && all[index + 1].isNumber
            let number = all[index].isNumber || (between && (all[index] == "," || all[index] == "."))
            if parts.last?.number == number { parts[parts.count - 1].words.append(all[index]) }
            else { parts.append(.init(words: String(all[index]), number: number)) }
        }
        return parts
    }
    private func text(_ index: Int) -> Text {
        let part = parts[index]
        if part.number { return Text(verbatim: part.words).font(role.font).tracking(role.tracking) }
        // The sign stands a little apart from its number. Turkish writes it in front.
        let words = part.words == "%" ? (index == 0 ? "%\u{200A}" : "\u{200A}%") : part.words
        return Text(verbatim: words).font(role.unit).foregroundStyle(unit)
    }
    private var line: Text {
        let whole = parts.indices.reduce(Text(verbatim: "")) { $0 + text($1) }
        return steady ? whole.monospacedDigit() : whole
    }
    var body: some View {
        line.foregroundStyle(tone).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.opacity)
            // The line of a large number is higher than its digits.
            .frame(height: role == .hero ? 44 : 28)
    }
}

private struct TopicName: View {
    let topic: WidgetFeed.Topic
    var role = WidgetInk.Role.label
    var body: some View {
        HStack(spacing: 6) {
            StudyDot(slot: topic.slot, size: 8)
            Text(verbatim: topic.name ?? orbitText("Odak", "Focus")).widgetText(role, role == .label ? .text : .quiet, minimum: 0.9)
        }
    }
}

private extension View {
    func goal(_ share: Double) -> some View {
        accessibilityElement(children: .ignore).accessibilityLabel(orbitText("Günlük hedef", "Daily goal"))
            .accessibilityValue(OrbitFormat.current.percent((share * 100).rounded(.down)))
    }
}

/// How much of a goal is done. The ring grows to its next share, and a check says that nothing is missing.
private struct RingShare: View {
    let share: Double
    var line: CGFloat = 4
    var check = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        ZStack {
            Circle().stroke(WidgetTone.track, lineWidth: line)
            arc.widgetAccentable()
            if check, share >= 1 {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(WidgetTone.accent)
                    .widgetAccentable().transition(.opacity)
            }
        }.padding(line / 2).animation(WidgetInk.motion(reduced: reduced), value: share)
    }
    private var arc: some View {
        Circle().trim(from: 0, to: share)
            .stroke(WidgetTone.accent, style: .init(lineWidth: line, lineCap: .round))
            .rotationEffect(.degrees(-90))
    }
}

/// A plain bar. Its end travels to the next value.
private struct PlainBar: View {
    let share: Double
    var tone = WidgetTone.data
    var height: CGFloat = 4
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var part: Double { min(1, max(0, share)) }
    var body: some View {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous).fill(WidgetTone.track).frame(height: height).overlay(alignment: .leading) {
            GeometryReader { room in
                RoundedRectangle(cornerRadius: height / 2, style: .continuous).fill(tone)
                    .frame(width: part > 0 ? max(height, room.size.width * part) : 0)
                    .widgetAccentable().animation(WidgetInk.motion(reduced: reduced), value: part)
            }
        }.accessibilityHidden(true)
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

/// The one main action of a widget.
private struct MainButton<Intent: AppIntent>: View {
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
                Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                Text(verbatim: title).widgetText(.title, filled ? .onAccent : .text)
            }
            .foregroundStyle(filled ? WidgetTone.onAccent : .text).frame(maxWidth: .infinity).frame(height: 36)
            .background(filled ? WidgetTone.accent : .active, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

private struct Invitation: View {
    let title: String
    let text: String
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(WidgetTone.quiet).padding(.top, 3)
            Spacer(minLength: 0)
            Text(verbatim: title).widgetText(.title, lines: 2)
            Text(verbatim: text).widgetText(.note, .quiet, lines: 4, minimum: 0.85)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: Study

/// The seven days from Monday with the topics in their colours.
private struct WeekBars: View {
    let feed: WidgetFeed
    let now: Date
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var top: Double { max(3600, (feed.goal.map { Double($0) * 66 } ?? 0), feed.days.map(\.study).max() ?? 0) }
    var body: some View {
        GeometryReader { space in
            let tall = max(10, space.size.height - 18), gap = max(4, space.size.width * 0.035), wide = max(6, (space.size.width - gap * 6) / 7)
            ZStack(alignment: .topLeading) {
                ForEach(Array(feed.days.prefix(7).enumerated()), id: \.offset) { index, day in
                    column(index, day, tall).frame(width: wide).offset(x: (wide + gap) * CGFloat(index))
                }
                if let goal = feed.goal {
                    Rectangle().fill(WidgetTone.accent).frame(height: 1).opacity(0.55).widgetAccentable()
                        .offset(y: tall * (1 - Double(goal) * 60 / top))
                }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(orbitText("Bu hafta", "This week")).accessibilityValue(words)
    }
    private func column(_ index: Int, _ day: WidgetFeed.Day, _ tall: CGFloat) -> some View {
        let calendar = feed.calendar, today = calendar.isDate(day.start, inSameDayAs: now), later = day.start > now
        let height: CGFloat = day.study > 0 ? max(4, tall * day.study / top) : 0
        let name = OrbitFormat.current.date(day.start, zone: calendar.timeZone, template: "EEEEE")
        return VStack(spacing: 4) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 4, style: .continuous).fill(WidgetTone.track).opacity(later ? 0.5 : 1)
                // The thin line that says "now" in every chart of Orbit.
                if today { Rectangle().fill(WidgetTone.text).frame(width: 1).opacity(0.35) }
                StudyStack(parts: day.parts).frame(height: height).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .animation(WidgetInk.motion(WidgetInk.wave(index, of: 7), reduced: reduced), value: height)
            }.frame(height: tall)
            Text(verbatim: name).widgetText(.note, today ? .accent : .faint).widgetAccentable(today).frame(height: 14)
        }
    }
    private var words: String {
        let format = OrbitFormat.current
        return feed.days.prefix(7).filter { $0.start <= now }.map { format.date($0.start, zone: feed.calendar.timeZone, template: "EEEE") + " " + format.duration(minutes: Int($0.study) / 60) }.joined(separator: ", ")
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
            VStack(alignment: .leading, spacing: 0) {
                head(24)
                WidgetFigure(time(today.study), role: .figure)
                WeekBars(feed: feed, now: now).padding(.top, 8)
            }.widgetInset(textBelow: true)
        case .medium:
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 0) {
                    head(28)
                    WidgetFigure(time(today.study), role: .figure)
                    Spacer(minLength: 4)
                    note
                }.frame(maxWidth: 124, alignment: .leading)
                WeekBars(feed: feed, now: now).padding(.top, 3)
            }.widgetInset(textBelow: true)
        case .large:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: orbitText("Bugünkü çalışma", "Study today")).widgetText(.label)
                        WidgetFigure(time(today.study))
                    }
                    Spacer(minLength: 8)
                    if let share = feed.share(now) { ring(share) }
                }
                WeekBars(feed: feed, now: now).padding(.top, 16)
                Rectangle().fill(WidgetTone.track).frame(height: 1).padding(.vertical, 12)
                topics
            }.widgetInset(textBelow: true)
        }
    }
    private func ring(_ share: Double) -> some View {
        RingShare(share: share, line: 5, check: false).frame(width: 56, height: 56)
            .overlay {
                Text(verbatim: OrbitFormat.current.percent((share * 100).rounded(.down))).widgetText(.label, .text, minimum: 0.7)
                    .contentTransition(.opacity).padding(.horizontal, 8)
            }
            .goal(share).padding(.top, 3)
    }
    private func head(_ ring: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 4) {
            Text(verbatim: orbitText("Bugün", "Today")).widgetText(.label)
            Spacer(minLength: 2)
            if let share = feed.share(now) { RingShare(share: share).frame(width: ring, height: ring).goal(share).padding(.top, 3) }
        }.frame(height: ring + 3, alignment: .top)
    }
    @ViewBuilder private var note: some View {
        if let session = feed.session, session.ends != nil, session.left > 0 {
            // What is being studied right now.
            TopicName(topic: session.topic, role: .note)
        } else if let goal = feed.goal {
            let left = Double(goal * 60) - today.study
            Text(verbatim: left <= 0 ? orbitText("Günlük hedef tamam", "Daily goal reached") : orbitText("Hedefe \(time(left + 59))", "\(time(left + 59)) to go"))
                .widgetText(.note, .quiet)
        } else {
            Text(verbatim: orbitText("Hafta \(time(feed.days.reduce(0) { $0 + $1.study }))", "Week \(time(feed.days.reduce(0) { $0 + $1.study }))"))
                .widgetText(.note, .quiet)
        }
    }
    @ViewBuilder private var topics: some View {
        let list = today.topics.sorted { $0.seconds > $1.seconds }
        if list.isEmpty {
            Text(verbatim: orbitText("Bugün henüz çalışma yok", "No study time today yet")).widgetText(.label).frame(height: 64, alignment: .topLeading)
        } else {
            VStack(spacing: 8) {
                ForEach(Array(list.prefix(3).enumerated()), id: \.offset) { _, piece in
                    HStack(spacing: 8) {
                        StudyDot(slot: piece.topic.slot, size: 8)
                        Text(verbatim: piece.topic.name ?? orbitText("Sınıflandırılmamış", "Unclassified")).widgetText(.label, .text, minimum: 1)
                        Spacer(minLength: 8)
                        Text(verbatim: time(piece.seconds)).widgetText(.label).contentTransition(.opacity).layoutPriority(1)
                    }.frame(height: 16)
                }
            }.frame(height: 64, alignment: .top)
        }
    }
}

// MARK: Nova

struct NovaWidgetFace: View {
    let feed: WidgetFeed
    let now: Date
    let space: WidgetSpace
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 2) { timer }.frame(maxWidth: space == .small ? .infinity : 136, alignment: .leading)
            if space != .small { side.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
        }.widgetInset()
    }
    @ViewBuilder private var timer: some View {
        if let session = feed.session, session.left > 0 {
            TopicName(topic: session.topic).frame(height: 16)
            if let ends = session.ends {
                clock(Text(timerInterval: now...max(now, ends), countsDown: true))
                Spacer(minLength: 4)
                // macOS itself moves the time and this bar while the session runs. Its own height differs from place to place.
                ProgressView(timerInterval: ends.addingTimeInterval(-max(1, session.total))...ends, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .tint(Color.rgb(WidgetTone.accent.hex)).widgetAccentable().frame(height: 6).padding(.bottom, 8)
                MainButton(title: orbitText("Duraklat", "Pause"), symbol: "pause.fill", order: .pause, intent: HoldNovaIntent(paused: false))
            } else {
                clock(Text(verbatim: String(format: "%d:%02d", Int(session.left) / 60, Int(session.left) % 60)))
                Spacer(minLength: 4)
                PlainBar(share: session.left / max(1, session.total), height: 6).padding(.bottom, 8)
                if session.check == true { MainButton(title: orbitText("Kontrol et", "Check again"), symbol: "calendar", order: .resume, intent: HoldNovaIntent(paused: true)) }
                else { MainButton(title: orbitText("Sürdür", "Resume"), symbol: "play.fill", order: .resume, intent: HoldNovaIntent(paused: true)) }
            }
        } else {
            Text(verbatim: "Nova").widgetText(.label).frame(height: 16)
            WidgetFigure(OrbitFormat.current.minutes(feed.minutes)).invalidatableContent()
            if feed.session != nil { finished }
            else if let ready = feed.ready { TopicName(topic: ready, role: .note) }
            else { Text(verbatim: orbitText("Odaklan", "Focus time")).widgetText(.note) }
            Spacer(minLength: 4)
            MainButton(title: orbitText("Başlat", "Start"), symbol: "play.fill", order: .start(nil), intent: StartNovaIntent(nil))
        }
    }
    /// Comes once, in the picture that ends a session.
    private var finished: some View {
        HStack(spacing: 4) {
            Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(WidgetTone.accent)
            Text(verbatim: orbitText("Tamamlandı", "Finished")).widgetText(.note, .accent)
        }.widgetAccentable().transition(reduced ? AnyTransition.opacity : AnyTransition.scale(scale: 0.96).combined(with: .opacity))
    }
    /// The time that is left. It looks pale from a click until Orbit has answered.
    private func clock(_ text: Text) -> some View {
        text.widgetText(.hero, minimum: 0.55).frame(height: 44).invalidatableContent()
    }
    @ViewBuilder private var side: some View {
        let today = feed.today(now)
        if feed.session.map({ $0.left > 0 }) == true || feed.recent.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: orbitText("Bugün", "Today")).widgetText(.label).frame(height: 16)
                WidgetFigure(OrbitFormat.current.duration(minutes: Int(today.study) / 60), role: .figure).frame(height: 44)
                Spacer(minLength: 4)
                if !today.parts.isEmpty {
                    StudyStack(parts: today.parts, across: true).frame(height: 8).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous)).padding(.bottom, 4)
                }
                Text(verbatim: end).widgetText(.note, .quiet, lines: 2, minimum: 0.85)
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: orbitText("Konuyla başlat", "Start with a topic")).widgetText(.label).frame(height: 16)
                ForEach(Array(feed.recent.prefix(3).enumerated()), id: \.offset) { _, topic in
                    OrderButton(order: .start(topic.mark), intent: StartNovaIntent(topic.mark)) { choice(topic) }
                }
                Spacer(minLength: 0)
            }
        }
    }
    private func choice(_ topic: WidgetFeed.Topic) -> some View {
        HStack(spacing: 0) {
            TopicName(topic: topic)
            Spacer(minLength: 4)
            Image(systemName: "play.fill").font(.system(size: 9, weight: .medium)).foregroundStyle(WidgetTone.quiet)
        }
        .padding(.horizontal, 10).frame(height: 28).background(WidgetTone.raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .contentShape(Rectangle())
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
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var done: Int { feed.tasks.filter(\.done).count }
    /// A finished task leaves upwards and the next one follows it.
    private var follow: AnyTransition { reduced ? .opacity : .push(from: .bottom) }
    /// The text of these two ends with a line of letters, the list ends with a mark.
    private var below: Bool { feed.tasks.isEmpty || space == .small }

    var body: some View {
        Group {
            if feed.tasks.isEmpty {
                Invitation(title: orbitText("Bugünün Üçü", "Today’s Three"), text: orbitText("Orbit’teki karta bugünün üç işini ekle.", "Add three things for today on the card in Orbit."),
                           symbol: "checklist")
            } else if space == .small { single } else { list }
        }.widgetInset(textBelow: below)
    }
    private var single: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 4) {
                WidgetFigure([.init(words: "\(done)", number: true), .init(words: " / \(feed.tasks.count)", number: false)])
                Spacer(minLength: 4)
                RingShare(share: Double(done) / Double(feed.tasks.count)).frame(width: 28, height: 28).accessibilityHidden(true).padding(.top, 3)
            }
            Spacer(minLength: 2)
            Group {
                if let next = feed.tasks.first(where: { !$0.done }) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: orbitText("Sıradaki", "Next")).widgetText(.note)
                        Text(verbatim: name(next)).widgetText(.title, lines: 3, minimum: 0.85)
                    }.id(next.id)
                } else {
                    Text(verbatim: orbitText("Bugünün işleri tamam", "Everything for today is done")).widgetText(.title, lines: 3)
                }
            }.transition(follow)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: orbitText("Bugünün Üçü", "Today’s Three")).widgetText(.label)
                Spacer()
                Text(verbatim: "\(done) / \(feed.tasks.count)").widgetText(.label, .text).contentTransition(.opacity).invalidatableContent()
            }.frame(height: 16)
            Spacer(minLength: 4)
            VStack(alignment: .leading, spacing: 8) { ForEach(feed.tasks.prefix(3)) { row($0) } }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    private func name(_ task: WidgetFeed.Task) -> String { task.title.isEmpty ? orbitText("Anımsatıcı", "Reminder") : task.title }
    private func row(_ task: WidgetFeed.Task) -> some View {
        HStack(spacing: 8) {
            if task.own { OrderButton(order: .task(task.id, done: !task.done), intent: ToggleTaskIntent(task.id, done: !task.done)) { mark(task) } } else { mark(task) }
            Text(verbatim: name(task)).strikethrough(task.done).widgetText(.title, task.done ? .quiet : .text, minimum: 1)
            Spacer(minLength: 6)
            if !task.course.isEmpty {
                // The task comes first. A long course gives way.
                Text(verbatim: task.course).widgetText(.note, .quiet, minimum: 1).frame(maxWidth: 104, alignment: .trailing).fixedSize(horizontal: task.course.count < 13, vertical: false)
            }
        }.frame(height: 24)
    }
    private func mark(_ task: WidgetFeed.Task) -> some View {
        Image(systemName: task.done ? "checkmark.circle.fill" : "circle").font(.system(size: 19, weight: .medium))
            .foregroundStyle(task.done ? WidgetTone.accent : .quiet).widgetAccentable(task.done).contentTransition(.opacity)
            .frame(width: 24, height: 24, alignment: .leading).contentShape(Rectangle())
            .accessibilityLabel(name(task)).accessibilityValue(task.done ? orbitText("Tamamlandı", "Done") : orbitText("Yapılacak", "To do"))
    }
}

// MARK: AI limits

struct LimitsWidgetFace: View {
    let feed: WidgetFeed
    let now: Date
    let space: WidgetSpace

    var body: some View {
        Group {
            if let first = feed.limits.first {
                if space == .small { account(first, 1) }
                else if feed.limits.count > 1 { HStack(spacing: 20) { ForEach(Array(feed.limits.prefix(2).enumerated()), id: \.offset) { account($0.element, 1) } } }
                else { account(first, 2) }
            } else {
                Invitation(title: orbitText("AI limitleri", "AI limits"), text: orbitText("Orbit’teki karttan hesabını bağla.", "Connect your account on the card in Orbit."),
                           symbol: "gauge.with.dots.needle.33percent")
            }
        }.widgetInset(textBelow: feed.limits.isEmpty)
    }
    /// What is left, or nothing once the period of the reading is over.
    private func left(_ window: WidgetFeed.Limit.Window) -> Double? { window.ended(now) ? nil : window.left }
    private func read(_ limit: WidgetFeed.Limit) -> String {
        let format = OrbitFormat.current
        return WidgetFeed.calendar().isDate(limit.read, inSameDayAs: now) ? format.time(limit.read) : format.date(limit.read, template: "d MMM")
    }
    private func percent(_ window: WidgetFeed.Limit.Window) -> String { left(window).map { OrbitFormat.current.percent($0.rounded(.down)) } ?? "—" }
    /// Amber and red say that little is left. Everything else is a plain reading.
    private func warning(_ window: WidgetFeed.Limit.Window) -> WidgetTone? {
        guard let left = left(window) else { return nil }
        return left <= 10 ? .critical : left <= 30 ? .caution : nil
    }
    private func bar(_ window: WidgetFeed.Limit.Window, _ height: CGFloat) -> some View {
        PlainBar(share: (left(window) ?? 0) / 100, tone: warning(window) ?? .data, height: height)
    }
    /// The shorter window leads with a number, each further one has a line of its own.
    private func account(_ limit: WidgetFeed.Limit, _ large: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(verbatim: limit.name).widgetText(.label)
                Spacer(minLength: 4)
                // An old reading says so instead of pretending to be live.
                if !limit.windows.isEmpty, now.timeIntervalSince(limit.read) >= WidgetFeed.Limit.fresh { Text(verbatim: read(limit)).widgetText(.note) }
            }.frame(height: 16)
            if limit.windows.isEmpty {
                Text(verbatim: orbitText("Kalan hakkın, Orbit’teki kart görünürken okunur.", "What is left is read while the card in Orbit is visible."))
                    .widgetText(.note, .quiet, lines: 5).padding(.top, 8)
            }
            HStack(alignment: .top, spacing: 20) {
                ForEach(Array(limit.windows.prefix(large).enumerated()), id: \.offset) { _, window in lead(window).frame(maxWidth: .infinity) }
            }.padding(.top, 2)
            Spacer(minLength: 4)
            ForEach(Array(limit.windows.dropFirst(large).prefix(1).enumerated()), id: \.offset) { _, window in further(window) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    private func lead(_ window: WidgetFeed.Limit.Window) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if left(window) == nil { WidgetFigure([.init(words: "—", number: true)], tone: .faint) }
            else { WidgetFigure(percent(window), tone: warning(window) ?? .text) }
            bar(window, 6)
            HStack(spacing: 4) {
                Text(verbatim: window.title).widgetText(.note, .quiet).layoutPriority(1)
                Spacer(minLength: 2)
                reset(window)
            }
        }
    }
    @ViewBuilder private func reset(_ window: WidgetFeed.Limit.Window) -> some View {
        if let reset = window.reset, reset > now {
            Text(reset, style: .relative).widgetText(.note, minimum: 0.7).multilineTextAlignment(.trailing)
        } else if window.ended(now) {
            Text(verbatim: orbitText("Yeni dönem", "New period")).widgetText(.note)
        }
    }
    private func further(_ window: WidgetFeed.Limit.Window) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 6) {
                Text(verbatim: window.title).widgetText(.note, .quiet)
                Spacer(minLength: 2)
                Text(verbatim: percent(window)).widgetText(.note, warning(window) ?? .text).contentTransition(.opacity).layoutPriority(1)
            }
            bar(window, 4)
        }
    }
}

// MARK: Countdown

struct CountdownWidgetFace: View {
    let feed: WidgetFeed
    let now: Date
    let space: WidgetSpace
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Group {
            let ahead = feed.targets.filter { $0.date > now }
            // Without a further date the last one of today says that it has come.
            if let first = ahead.first ?? feed.targets.last(where: { WidgetFeed.calendar().isDate($0.date, inSameDayAs: now) }) {
                HStack(alignment: .top, spacing: 20) {
                    main(first)
                    if space != .small, ahead.count > 1 { further(Array(ahead.dropFirst().prefix(3))) }
                }
            } else {
                Invitation(title: orbitText("Geri sayım", "Countdown"), text: orbitText("Orbit’teki Geri sayım kartına bir tarih yaz.", "Set a date on the Countdown card in Orbit."),
                           symbol: "calendar.badge.clock")
            }
        }.widgetInset(textBelow: true)
    }
    private var arrival: AnyTransition { reduced ? .opacity : .scale(scale: 0.96).combined(with: .opacity) }
    // The same division as on the card.
    private func days(_ target: WidgetFeed.Target) -> Int { Int(target.date.timeIntervalSince(now)) / 86400 }
    private func number(_ count: Int) -> String { OrbitFormat.current.number(Double(count), grouping: true) }
    private func unit(_ count: Int) -> String { orbitText(" gün", count == 1 ? " day" : " days") }
    private func main(_ target: WidgetFeed.Target) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: target.title).widgetText(.title, lines: 2, minimum: 0.85)
            Spacer(minLength: 4)
            if days(target) > 0 {
                WidgetFigure([.init(words: number(days(target)), number: true), .init(words: unit(days(target)), number: false)], steady: false)
                if let rest = hours(target) { Text(verbatim: rest).widgetText(.label).contentTransition(.opacity).padding(.top, 2) }
            } else if target.date > now {
                Text(timerInterval: now...target.date, countsDown: true).widgetText(.hero, minimum: 0.55).frame(height: 44)
            } else {
                // Comes once, when the time is up.
                Text(verbatim: orbitText("Süre doldu", "Time’s up")).widgetText(.figure, minimum: 0.7)
                    .transition(arrival)
            }
            Spacer(minLength: 4)
            Text(verbatim: OrbitFormat.current.date(target.date, zone: WidgetFeed.here, template: "d MMMM") + " · " + OrbitFormat.current.time(target.date, zone: WidgetFeed.here))
                .widgetText(.note)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    private func further(_ targets: [WidgetFeed.Target]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(targets.enumerated()), id: \.offset) { _, target in
                HStack(spacing: 8) {
                    Text(verbatim: target.title).widgetText(.label, minimum: 0.9)
                    Spacer(minLength: 4)
                    // Less than a day counts by itself, so it is never old.
                    if days(target) > 0 {
                        Text(verbatim: number(days(target)) + unit(days(target))).widgetText(.label, .text).contentTransition(.opacity).layoutPriority(1)
                    } else {
                        Text(timerInterval: now...target.date, countsDown: true).widgetText(.label, .text).multilineTextAlignment(.trailing).frame(width: 66, alignment: .trailing)
                    }
                }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
    private func hours(_ target: WidgetFeed.Target) -> String? {
        let count = Int(target.date.timeIntervalSince(now)) % 86400 / 3600
        return count > 0 ? orbitText("\(count) saat", count == 1 ? "1 hour" : "\(count) hours") : nil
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
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: format.date(now, zone: zone, template: "EEEE")).widgetText(.title)
                Spacer(minLength: 4)
                Text(verbatim: format.date(now, zone: zone, template: "d MMM")).widgetText(.label, .text)
            }
            Spacer(minLength: 0)
            // One line below the animals, on the dark end of the scene.
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                WidgetFigure(format.percent((share * 100).rounded(.down)), role: space == .large ? .hero : .figure, unit: .text).layoutPriority(1)
                Text(verbatim: orbitText("\(format.duration(minutes: left)) kaldı", "\(format.duration(minutes: left)) left"))
                    .widgetText(space == .large ? .label : .note, .text, minimum: 0.7).contentTransition(.opacity)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            DayLine(share: share)
        }
        // The line keeps the distance, the dot on it reaches four points below.
        .padding(.horizontal, WidgetInk.inset).padding(.top, WidgetInk.inset - 3).padding(.bottom, WidgetInk.inset - 4)
        .accessibilityElement(children: .combine).accessibilityHint(DayWidgetScene.light(now, calendar).description(english: format.english))
    }
}

/// The day from midnight to midnight. The dot says "now", as in every chart of Orbit, and travels with each picture.
private struct DayLine: View {
    let share: Double
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        GeometryReader { room in
            let place = room.size.width * min(1, max(0, share))
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.28)).frame(height: 3)
                Capsule().fill(WidgetTone.text).frame(width: max(3, place), height: 3)
                Circle().fill(WidgetTone.accent).frame(width: 8, height: 8).widgetAccentable()
                    .offset(x: min(max(0, place - 4), max(0, room.size.width - 8)))
            }.animation(WidgetInk.motion(reduced: reduced), value: share)
        }.frame(height: 8)
    }
}

struct DayWidgetScene: View {
    let now: Date
    let zone: TimeZone
    var body: some View {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return ZStack {
            RiverScene(light: Self.light(now, calendar), still: true, phase: 0)
            RiverShade(compact: true)
        }
    }
    static func light(_ now: Date, _ calendar: Calendar) -> RiverLight {
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        return RiverLight(hour: parts.hour ?? 12, minute: parts.minute ?? 0)
    }
}
