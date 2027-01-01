import SwiftUI

/// When the work of one day happened. A full bar is a full hour, so days and
/// weeks can be compared without reading a scale.
struct StudyHoursChart: View {
    let hours: [StudyHour]
    let calendar: Calendar
    let now: Date
    var palette = StudyPalette()
    var chosen: String?
    var single = false
    var still = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hovered: Int?
    @State private var grown = false

    /// The same ground and the same height as the bars of the week, so a change of the view moves only the bars.
    private static let plot = StudyWeekChart.tallest, top = StudyWeekChart.ground - plot
    private static let width = StudyWeekChart.size.width - StudyWeekChart.gutter
    private var step: CGFloat { Self.width / CGFloat(max(1, hours.count)) }

    static func range(_ hour: StudyHour, calendar: Calendar) -> String {
        let format = OrbitFormat.current
        return format.range(hour.start, hour.end, zone: calendar.timeZone)
    }

    /// Short marks at midnight, morning, noon and evening.
    static func mark(_ hour: StudyHour, calendar: Calendar) -> String? {
        let parts = calendar.dateComponents([.hour, .minute], from: hour.start)
        guard let value = parts.hour, parts.minute == 0, value % 6 == 0 else { return nil }
        guard OrbitFormat.current.usesTwelveHour(nil) else { return String(format: "%02d", value) }
        return "\(value % 12 == 0 ? 12 : value % 12) " + (value < 12 ? "AM" : "PM")
    }

    private func height(_ seconds: Double) -> CGFloat {
        guard grown || still || reduced, seconds > 0 else { return 0 }
        return max(2, min(1, seconds / 3600) * Self.plot)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.white.opacity(0.09)).frame(width: Self.width, height: 1).offset(y: Self.top)
            Rectangle().fill(.white.opacity(0.18)).frame(width: Self.width, height: 1).offset(y: Self.top + Self.plot)
            Text(StudyWeekGuides.text(3600)).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                .frame(width: StudyWeekChart.gutter - 4, alignment: .trailing)
                .position(x: StudyWeekChart.size.width - (StudyWeekChart.gutter - 4) / 2, y: Self.top).accessibilityHidden(true)
            if let current = hours.firstIndex(where: { $0.start <= now && now < $0.end }) {
                let share = now.timeIntervalSince(hours[current].start) / 3600
                Rectangle().fill(LinearGradient(colors: [.clear, Color.rgb(0x77EAD2)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 1.5, height: Self.plot)
                    .offset(x: step * (CGFloat(current) + share) - 0.75, y: Self.top)
                    .accessibilityHidden(true)
            }
            HStack(spacing: 0) {
                ForEach(hours.indices, id: \.self) { index in column(index) }
            }
            ForEach(hours.indices, id: \.self) { index in
                if let mark = Self.mark(hours[index], calendar: calendar) {
                    Text(mark).font(.system(size: 11, weight: .medium)).monospacedDigit()
                        .foregroundStyle(.white.opacity(0.72)).fixedSize()
                        .offset(x: step * CGFloat(index), y: Self.top + Self.plot + 6).accessibilityHidden(true)
                }
            }
            if let hovered, hours.indices.contains(hovered) {
                StudyBubble(parts: Self.brief(hours[hovered], calendar: calendar),
                            center: step * (CGFloat(hovered) + 0.5))
            }
        }
        .frame(width: StudyWeekChart.size.width, height: StudyWeekChart.size.height, alignment: .topLeading)
        .onAppear { grown = true }
    }

    /// Every topic of the hour, and all timers if there were others.
    static func value(_ hour: StudyHour) -> String {
        if hour.future { return orbitText("Henüz başlamadı", "Upcoming") }
        let shares = StudyShare.of(hour.pieces)
        let study = shares.contains { $0.topic != nil }
            ? shares.map { StudyTopic.title($0.topic) + " " + StudyTime.text($0.seconds) }.joined(separator: " · ") : StudyTime.text(hour.study)
        guard let total = hour.total, total - hour.study >= 1 else { return study }
        return study + orbitText(" · tüm sayaçlar ", " · all timers ") + StudyTime.text(total)
    }
    /// What the bubble has room for. The two longest topics keep their names,
    /// VoiceOver reads the whole hour.
    static func brief(_ hour: StudyHour, calendar: Calendar) -> [StudyBubble.Part] {
        let shares = StudyShare.of(hour.pieces), span = range(hour, calendar: calendar)
        guard !hour.future, shares.contains(where: { $0.topic != nil }) else { return [.figure(span + " · " + value(hour))] }
        let longest = Set(shares.sorted { $0.seconds > $1.seconds }.prefix(2).map(\.id))
        var parts: [StudyBubble.Part] = [.figure(span.replacingOccurrences(of: ":00", with: "").replacingOccurrences(of: " – ", with: "–"))]
        for share in shares where longest.contains(share.id) {
            parts += [.figure(" · "), .name(StudyTopic.title(share.topic)), .figure(" " + StudyTime.short(share.seconds))]
        }
        if shares.count > longest.count { parts.append(.figure(" · +\(shares.count - longest.count)")) }
        else if shares.count == 1, let total = hour.total, total - hour.study >= 1 {
            parts.append(.figure(orbitText(" · tüm sayaçlar ", " · all timers ") + StudyTime.short(total)))
        }
        return parts
    }

    private func column(_ index: Int) -> some View {
        let hour = hours[index], total = max(hour.study, hour.total ?? 0)
        let delay = Double(index) * 0.009
        let motion: Animation? = reduced || still ? nil : .timingCurve(0.22, 0.78, 0.22, 1, duration: 0.34).delay(delay)
        return ZStack(alignment: .bottom) {
            Color.clear
            if total <= 0, !hour.future { Capsule().fill(.white.opacity(0.22)).frame(height: 2).padding(.bottom, 2) }
            // The parts of an hour stand in the order in which they happened, with
            // the other counters above them, like on the bars of the week.
            StudyStack(parts: StudyPart.of(hour.pieces, palette: palette, chosen: chosen), focus: single ? 1 : 0,
                       others: total > 0 ? 1 - hour.study / total : 0)
                .frame(height: height(total))
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                .animation(motion, value: height(total))
                .animation(reduced || still ? nil : .easeOut(duration: 0.18), value: single)
        }
        .padding(.horizontal, 1)
        .frame(width: step, height: Self.top + Self.plot)
        .brightness(hovered == index ? 0.16 : 0)
        .contentShape(Rectangle())
        .onHover { over in
            if over { hovered = index } else if hovered == index { hovered = nil }
        }
        .accessibilityElement()
        .accessibilityLabel(Self.range(hour, calendar: calendar))
        .accessibilityValue(Self.value(hour))
        .accessibilityHidden(hour.future)
    }
}

/// The reading under the pointer. It stays inside the chart and never moves
/// anything else. A long name gives way, a figure is never cut.
struct StudyBubble: View {
    enum Part: Equatable {
        case name(String), figure(String)
        var text: String { switch self { case .name(let text), .figure(let text): return text } }
    }
    let parts: [Part]
    var mark: StudyDot?
    let center: CGFloat
    @State private var width: CGFloat = 0

    var body: some View {
        let room = StudyWeekChart.size.width
        HStack(spacing: 5) {
            mark
            Snug(limit: room - (mark == nil ? 16 : 34)) {
                HStack(spacing: 0) {
                    ForEach(parts.indices, id: \.self) { index in
                        switch parts[index] {
                        case .name(let text): Text(verbatim: text).lineLimit(1).truncationMode(.tail)
                        case .figure(let text): Text(verbatim: text).lineLimit(1).fixedSize().layoutPriority(1)
                        }
                    }
                }
            }
        }.font(.system(size: 11.5, weight: .semibold)).monospacedDigit().fixedSize()
            .foregroundStyle(Color.rgb(0x0B1020)).padding(.horizontal, 8).frame(height: 19)
            .background(Color.rgb(0xE4F3FF), in: Capsule())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .offset(x: min(max(0, center - width / 2), max(0, room - width)))
            .opacity(width > 0 ? 1 : 0)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// How much of the daily goal is done. Reaching it while the card is open is
/// worth one short burst of light. Nothing moves when it was reached earlier.
struct StudyGoalRing: View {
    let progress: StudyGoalProgress?
    /// A different day or goal never celebrates.
    let identity: String
    var still = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var burst = 1.0
    private static let mint = Color.rgb(0x77EAD2)

    private struct Moment: Equatable { let identity: String, reached: Bool }

    static func celebrates(_ old: Bool, _ new: Bool, same: Bool) -> Bool { same && !old && new }

    var body: some View {
        ZStack {
            if let progress {
                Circle().inset(by: 2.75).stroke(.white.opacity(0.13), lineWidth: 5.5)
                Circle().inset(by: 2.75).trim(from: 0, to: progress.share)
                    .stroke(Self.mint, style: .init(lineWidth: 5.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity(progress.share > 0 ? 1 : 0)
                    .animation(reduced || still ? nil : .timingCurve(0.22, 0.78, 0.22, 1, duration: 0.45), value: progress.share)
                if progress.reached {
                    Image(systemName: "checkmark").font(.system(size: 18, weight: .bold)).foregroundStyle(Self.mint)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                } else {
                    Text(OrbitFormat.current.percent((progress.share * 100).rounded(.down)))
                        .font(.system(size: 13.5, weight: .bold, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7).frame(width: 36)
                        .contentTransition(reduced || still ? .identity : .number)
                }
            } else {
                Circle().fill(.white.opacity(0.08))
                Image(systemName: "target").font(.system(size: 21, weight: .medium)).foregroundStyle(Self.mint)
            }
        }
        .frame(width: 52, height: 52)
        // The sparks fly past the ring and must not take part in its size.
        .overlay { StudyBurst(phase: burst) }
        .scaleEffect(1 + 0.1 * sin(min(1, burst) * .pi))
        .onChange(of: Moment(identity: identity, reached: progress?.reached == true)) { old, new in
            guard !reduced, !still, Self.celebrates(old.reached, new.reached, same: old.identity == new.identity) else { return }
            burst = 0
            withAnimation(.easeOut(duration: 0.9)) { burst = 1 }
        }
    }
}

private struct StudyBurst: View, Animatable {
    var phase: Double
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }
    var body: some View {
        Canvas { context, size in
            guard phase > 0, phase < 1 else { return }
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            for i in 0..<14 {
                let angle = Double(i) / 14 * 2 * .pi, far = i.isMultiple(of: 2)
                let radius = 25 + (far ? 19 : 12) * phase, dot = (far ? 3.2 : 2.2) * (1 - phase * 0.6)
                let point = CGPoint(x: middle.x + radius * cos(angle), y: middle.y + radius * sin(angle))
                context.opacity = 1 - phase
                context.fill(Path(ellipseIn: CGRect(x: point.x - dot / 2, y: point.y - dot / 2, width: dot, height: dot)),
                             with: .color(far ? Color.rgb(0x77EAD2) : Color.rgb(0x98E2FF)))
            }
        }.frame(width: 102, height: 102).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The goal applies to every day. Recorded time never changes with it.
struct StudyGoalEditor: View {
    let current: Int?
    let save: (Int?) -> Bool
    let close: () -> Void
    @State private var minutes: Int
    @State private var failed = false
    init(current: Int?, save: @escaping (Int?) -> Bool, close: @escaping () -> Void) {
        self.current = current
        self.save = save
        self.close = close
        _minutes = State(initialValue: current ?? 120)
    }

    private func commit(_ value: Int?) {
        if save(value) { close() } else { failed = true }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(orbitText("Günlük hedef", "Daily goal")).font(.headline)
            HStack(spacing: 6) {
                ForEach([60, 120, 180, 240], id: \.self) { value in
                    Button(OrbitFormat.current.duration(minutes: value)) { minutes = value }
                        .buttonStyle(.bordered).tint(value == minutes ? .accentColor : nil)
                }
            }
            Stepper(value: $minutes, in: 15...FocusArchive.goals.upperBound, step: 15) {
                Text(OrbitFormat.current.duration(minutes: minutes)).font(.title3.weight(.semibold)).monospacedDigit()
            }
            Text(failed ? orbitText("Kaydedilemedi. Yeniden dene.", "Could not save. Try again.")
                        : orbitText("Net ders süresi bu hedefle karşılaştırılır.", "Your net study time is compared with this goal."))
                .font(.caption).foregroundStyle(failed ? Color.orange : .secondary)
            HStack {
                if current != nil {
                    Button(orbitText("Hedefi kaldır", "Remove goal"), role: .destructive) { commit(nil) }
                }
                Spacer()
                Button(orbitText("Vazgeç", "Cancel"), action: close).keyboardShortcut(.cancelAction)
                Button(orbitText("Kaydet", "Save")) { commit(minutes) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }.buttonStyle(.automatic).padding(16).frame(width: 340)
    }
}
