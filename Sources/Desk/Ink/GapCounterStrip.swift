import SwiftUI

/// Places the running counter on Nova's four hours. The bars, the marker and
/// the clock labels below them share one scale, so a bar above 14:30 really
/// is what happens at 14:30.
struct CounterTimeline: Equatable {
    struct Part: Equatable {
        let start: Date
        let end: Date
        let rest: Bool
        let current: Bool
    }
    static let horizon = GapPlan.horizon
    private static let page = GapPlan.mark

    let origin: Date
    let now: Date
    let parts: [Part]
    let laps: [Date]
    private let cycleLength: TimeInterval?

    init(_ counter: GapConflict, now: Date) {
        self.now = now
        // The labels start with the phase and stand still while the marker
        // moves. A long session turns the page by one hour.
        let begin = now - counter.elapsed
        let turned = max(0, ((counter.elapsed - 3 * Self.page) / Self.page).rounded(.up)) * Self.page
        origin = begin + turned
        // Store one Pomodoro cycle. Even one-second phases then cost at most
        // 16 entries, and the last hour is as complete as the first.
        cycleLength = counter.source == .pomodoro ? counter.segments.reduce(0, +) : nil
        guard let duration = counter.duration, duration > 0 else {
            parts = [Part(start: begin, end: now, rest: false, current: true)]
            laps = counter.laps.map { begin + $0 }.filter { $0 >= begin + turned && $0 <= now }
            return
        }
        laps = []
        var list = [Part(start: begin, end: begin + duration, rest: counter.state == .onBreak, current: true)]
        // Only a Pomodoro continues by itself. Other counters end.
        if counter.source == .pomodoro, counter.segments.count > 1 {
            var next = counter.segment
            while let edge = list.last?.end, list.count < counter.segments.count {
                next = (next + 1) % counter.segments.count
                list.append(Part(start: edge, end: edge + max(1, counter.segments[next]), rest: next % 2 == 1, current: false))
            }
        }
        parts = list
    }

    func part(at date: Date) -> Part? {
        guard let first = parts.first, date >= first.start else { return nil }
        let shift = cycleLength.map { floor(date.timeIntervalSince(first.start) / $0) * $0 } ?? 0
        let instant = date - shift
        guard let part = parts.first(where: { $0.start <= instant && instant < $0.end }) else { return nil }
        guard shift > 0 else { return part }
        return Part(start: part.start + shift, end: part.end + shift, rest: part.rest, current: false)
    }

    /// The plan goes on outside the visible hours, on this side.
    var continuesLeft: Bool { parts.contains { $0.start < origin } }
    var continuesRight: Bool { cycleLength != nil || parts.contains { $0.end > origin + Self.horizon } }

    func position(_ date: Date) -> Double { date.timeIntervalSince(origin) / Self.horizon }
}

/// Nova's display reads a single snapshot from the source. Only the ribbon
/// interpolates between reads. It never advances a phase or starts a timer.
struct GapCounterStrip: View {
    let counter: GapConflict
    let now: Date
    let colors: GapPalette
    let visible: Bool
    let reduced: Bool
    var twelveHour: Bool?

    /// A break is the other half of the work. It is quieter, and nothing warns.
    private var accent: Color { counter.state == .onBreak ? colors.sub : colors.text }
    private var timeline: CounterTimeline { .init(counter, now: now) }

    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(ceil(ClockMath.duration(seconds)))
        if total < 3600 { return ClockMath.mmss(Double(total)) }
        return String(format: "%ld:%02ld:%02ld", total / 3600, (total / 60) % 60, total % 60)
    }
    private static func length(_ value: TimeInterval) -> String {
        let total = Int(ceil(value))
        return total % 60 == 0 ? OrbitFormat.current.minutes(total / 60) : clock(value)
    }

    private var time: String { Self.clock(counter.remaining ?? floor(counter.elapsed)) }
    private var elapsed: String {
        let value = Self.clock(floor(counter.elapsed))
        guard let fraction = counter.fraction else { return orbitText("\(value) geçti", "\(value) elapsed") }
        // The share belongs to the time that has passed, not to the time left.
        let share = OrbitFormat.current.percent((fraction * 100).rounded(.down))
        return orbitText("\(value) geçti · \(share)", "\(value) elapsed · \(share)")
    }
    private var subtitle: String {
        guard counter.duration != nil else { return counter.label.isEmpty ? orbitText("Geçen süre", "Elapsed time") : counter.label }
        return counter.label.isEmpty ? elapsed : counter.label + " · " + elapsed
    }
    /// Retain the elapsed time and progress when the next phase has a long name.
    private var compactElapsed: String {
        guard let fraction = counter.fraction else { return subtitle }
        let value = Self.clock(floor(counter.elapsed))
        return value + " · " + OrbitFormat.current.percent((fraction * 100).rounded(.down))
    }

    private var progress: String {
        guard counter.fraction == nil else { return orbitText("kaldı", "left") }
        return orbitText("\(counter.laps.count) tur", counter.laps.count == 1 ? "1 lap" : "\(counter.laps.count) laps")
    }

    /// What happens next, and when.
    static func upcoming(_ counter: GapConflict, now: Date, twelveHour: Bool? = nil) -> String {
        guard let end = counter.end(from: now) else {
            let began = OrbitFormat.current.time(now - counter.elapsed, twelveHour: twelveHour)
            return orbitText("Başlangıç \(began)", "Started \(began)")
        }
        let stamp = OrbitFormat.current.time(end, twelveHour: twelveHour)
        guard counter.source == .pomodoro, counter.segments.count > 1 else { return orbitText("Bitiş \(stamp)", "Ends \(stamp)") }
        let next = (counter.segment + 1) % counter.segments.count, length = Self.length(counter.segments[next])
        let phase = next % 2 == 0 ? orbitText("odak", "focus")
            : next == counter.segments.count - 1 ? orbitText("uzun mola", "long break") : orbitText("mola", "break")
        return orbitText("Sırada \(length) \(phase) · \(stamp)", "Next \(length) \(phase) · \(stamp)")
    }
    static func round(_ counter: GapConflict) -> String {
        switch counter.source {
        case .pomodoro: return orbitText("Tur ", "Round ") + "\(counter.segment / 2 + 1)/\(counter.segments.count / 2)"
        case .stopwatch: return ""
        default: return counter.state == .onBreak ? orbitText("Mola", "Break")
            : orbitText("Hedef ", "Goal ") + length(counter.duration ?? 0)
        }
    }

    /// Middles of this strip and of the hours under it on the card.
    static let middle: CGFloat = 51, hours: CGFloat = GapLead.axis + 20

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(counter.source.title).cardText(.title).layoutPriority(1)
                    let detail = Self.round(counter)
                    ViewThatFits(in: .horizontal) {
                        Text(detail).cardText(.note).fixedSize()
                        if counter.source == .pomodoro {
                            Text("\(counter.segment / 2 + 1)/\(counter.segments.count / 2)").cardText(.note).fixedSize()
                        } else if let duration = counter.duration, counter.state != .onBreak {
                            Text(Self.length(duration)).cardText(.note).fixedSize()
                        }
                        Color.clear.frame(width: 0, height: 1)
                    }.accessibilityElement(children: .ignore).accessibilityLabel(detail).help(detail)
                    Spacer(minLength: 0)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(time).cardText(.figure, accent)
                        Text(progress).cardText(.label)
                    }.fixedSize().layoutPriority(2)
                }.frame(height: 28)
                let next = Self.upcoming(counter, now: now, twelveHour: twelveHour)
                HStack(spacing: 6) {
                    ViewThatFits(in: .horizontal) {
                        Text(verbatim: subtitle).cardText(.note).fixedSize()
                        Text(verbatim: compactElapsed).cardText(.note).fixedSize()
                        if let fraction = counter.fraction {
                            Text(OrbitFormat.current.percent((fraction * 100).rounded(.down))).cardText(.note)
                        } else {
                            Text(verbatim: subtitle).cardText(.note).truncationMode(.tail)
                        }
                    }.accessibilityLabel(subtitle).help(subtitle)
                    Spacer(minLength: 0)
                    Text(next).cardText(.label).layoutPriority(1)
                }.frame(height: 16)
            }.frame(width: 280).padding(.bottom, 2)
            Group {
                if visible && !reduced {
                    let plan = timeline
                    ZStack {
                        GapCounterBars(bars: bars(plan), elapsed: counter.elapsed, now: now)
                        ribbon(plan, painted: false)
                    }
                } else { ribbon(timeline, painted: true) }
            }.frame(width: 292, height: 28)
        }.lineLimit(1).frame(width: 292, height: 78)
            .accessibilityElement(children: .combine).accessibilityHint(counter.hint)
    }

    private static let count = 61
    private static func place(_ i: Int) -> CGFloat { (CGFloat(i) + 0.5) * GapCounterBar.length / CGFloat(count) }

    /// What is planned at each place. Nothing is planned where a bar is missing.
    private func planned(_ line: CounterTimeline) -> [GapCounterBar?] {
        let width = GapCounterBar.length, at = CGFloat(line.position(now)) * width
        return (0..<Self.count).map { i in
            let x = Self.place(i), date = line.origin + Double(x / width) * CounterTimeline.horizon
            guard let part = line.part(at: date) ??
                    (counter.duration == nil && x <= at ? line.parts.first : nil) else { return nil }
            let length = max(1, part.end.timeIntervalSince(part.start))
            let unit = min(1, max(0, date.timeIntervalSince(part.start) / length))
            return GapCounterBar(x: x, unit: counter.duration == nil ? Double(x / max(1, at)) : unit, tint: part.rest ? colors.sub : colors.ink,
                                 opacity: x <= at ? nil : part.current ? 0.36 : 0.22)
        }
    }
    private func bars(_ line: CounterTimeline) -> [GapCounterBar] { planned(line).compactMap { $0 } }

    /// The planned bars are only painted where nothing may move.
    private func ribbon(_ line: CounterTimeline, painted: Bool) -> some View {
        let plan = planned(line)
        return Canvas { context, size in
            context.translateBy(x: 6, y: 0)
            let width = GapCounterBar.length, mid = size.height / 2
            let at = CGFloat(line.position(now)) * width
            let phase = reduced ? 0.07 : counter.elapsed.truncatingRemainder(dividingBy: OrbitGapRibbon.period) / OrbitGapRibbon.period
            func bar(_ x: CGFloat, _ wide: CGFloat, _ half: CGFloat, _ tint: Color) {
                context.fill(Path(roundedRect: CGRect(x: x - wide / 2, y: mid - half * 0.74, width: wide, height: 1.48 * half),
                                  cornerRadius: wide / 2), with: .color(tint))
            }
            for (i, one) in plan.enumerated() {
                if let one {
                    if painted { bar(one.x, GapCounterBar.width, one.height(phase) / 1.48, one.tint.opacity(one.light(phase))) }
                } else {
                    // Nothing is planned here. The axis itself stays visible.
                    bar(Self.place(i), 2, 1.6, colors.bar)
                }
            }
            // Keep the axis fixed. An arrow says that more follows.
            func arrow(_ tip: CGFloat, _ back: CGFloat) {
                var path = Path()
                path.move(to: CGPoint(x: back, y: mid - 3.5))
                path.addLine(to: CGPoint(x: tip, y: mid))
                path.addLine(to: CGPoint(x: back, y: mid + 3.5))
                context.stroke(path, with: .color(colors.sub), style: .init(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
            if line.continuesLeft { arrow(-4.8, -2) }
            if line.continuesRight { arrow(width + 4.8, width + 2) }
            for lap in line.laps { bar(CGFloat(line.position(lap)) * width, 2, 13, colors.sub) }
            let marker = min(width, max(0, at))
            bar(marker, 2, 17, colors.text)
            let disc = Path(ellipseIn: CGRect(x: marker - 4, y: mid - 4, width: 8, height: 8))
            context.fill(disc, with: .color(colors.text))
            context.stroke(disc, with: .color(colors.card), lineWidth: 1.5)
        }.accessibilityHidden(true)
    }
}
