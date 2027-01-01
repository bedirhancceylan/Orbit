import SwiftUI

struct SystemPalette {
    let light: Bool
    init(_ scheme: ColorScheme) { light = scheme == .light }
    private func color(_ dark: Int, _ lightMode: Int) -> Color { InkColor.hex(light ? lightMode : dark) }
    var text: Color { color(CardLook.text, 0x151920) }
    var sub: Color { color(CardLook.quiet, 0x505969) }
    var plate: Color { color(CardLook.track, 0xE4E9F1) }
    var line: Color { color(CardLook.active, 0xCDD5DF) }
    var mint: Color { color(CardLook.accent, 0x096B58) }
    var aqua: Color { mint }
    /// A measure that is neither good nor bad.
    var lilac: Color { color(0xC9CCD2, 0x505969) }
    var warm: Color { color(CardLook.caution, 0x974800) }
    var critical: Color { color(CardLook.critical, 0xBE1E1E) }
    var faint: Color { color(CardLook.faint, 0x5F6878) }
    /// A line that only shows its shape.
    var trace: Color { color(0x8F939B, 0x6B7484) }
    var onMint: Color { color(CardLook.onAccent, 0xFFFFFF) }
    var background: Color { color(CardLook.ground, 0xF8F9FC) }
    /// A battery follows the words that its card shows.
    func charge(_ mood: BatteryMood) -> Color { mood == .calm ? mint : mood == .low ? warm : critical }
    /// A part of the Mac that is nearly full is amber, everything else is neutral.
    func load(_ share: Double?) -> Color { share.map(SensorCores.busy) == true ? warm : lilac }
}

enum SystemText {
    static var wait: String { orbitText("Ölçülüyor…", "Measuring…") }
    static var unavailable: String { orbitText("Ölçülemedi", "Reading unavailable") }
    static var resume: String { orbitText("Devam et", "Resume") }
    static var freeSpace: String { orbitText("Boş alan", "Free space") }
    static var memory: String { orbitText("Bellek", "Memory") }
    static var processes: String { orbitText("Yoğun işlemler", "Top processes") }
    static var cancel: String { orbitText("Vazgeç", "Cancel") }
    static var stop: String { orbitText("Durdur", "Stop") }
    static func percent(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return OrbitFormat.current.percent(value * 100)
    }
    static func one(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return OrbitFormat.current.number(rounded, digits: rounded == rounded.rounded() ? 0 : 1)
    }
    static func bytes(_ bytes: Int64) -> String {
        let count = Double(bytes)
        let f = OrbitFormat.current
        if count >= 1e12 {
            let tera = (count / 1e10).rounded() / 100
            let digits = tera == tera.rounded() ? 0 : tera * 10 == (tera * 10).rounded() ? 1 : 2
            return f.number(tera, digits: digits) + " TB"
        }
        if count >= 1e9 { return one(count / 1e9) + " GB" }
        if count >= 1e6 { return f.number(count / 1e6) + " MB" }
        if count >= 1000 { return f.number(count / 1000) + " kB" }
        return f.number(count) + " B"
    }
    static func memory(_ reading: MeterReadings) -> String {
        guard let (amount, capacity) = memoryParts(reading) else { return "—" }
        return orbitText("\(amount) / \(capacity) GiB kullanılıyor", "\(amount) of \(capacity) GiB used")
    }
    static func memoryParts(_ reading: MeterReadings) -> (used: String, total: String)? {
        guard let used = reading.memoryUsed, let total = reading.memoryTotal, total > 0 else { return nil }
        return (one(Double(used) / 1_073_741_824), one(Double(total) / 1_073_741_824))
    }
    static func stamp(_ date: Date) -> String {
        OrbitFormat.current.date(date, template: "d MMM") + " · " + OrbitFormat.current.time(date)
    }
    static func duration(_ seconds: Double) -> String {
        let n = Int(max(0, seconds))
        if n < 60 { return orbitText("\(n) sn", "\(n) s") }
        return OrbitFormat.current.duration(minutes: n / 60)
    }
}

/// A single discrete change on a reading or its selected marker.
/// No appearance timer or implicit animation on the surrounding panel.
private struct ReadingChange<Value: Equatable>: ViewModifier {
    let value: Value
    let numbers: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    func body(content: Content) -> some View {
        content
            .contentTransition(reduced || !numbers ? .identity : .number)
            .animation(reduced ? nil : .brief(0.18), value: value)
    }
}

extension View {
    func readingChange<Value: Equatable>(_ value: Value, numbers: Bool = false) -> some View {
        modifier(ReadingChange(value: value, numbers: numbers))
    }
}

/// Advance the viewport through just the latest connected segment. A gap,
/// resumption or missing sample has no path to reveal and settles immediately.
/// This affects geometry only. No intermediate reading is stored or announced.
struct ReadingEdge {
    let now: TimeInterval
    let previous: TimeInterval?

    init(now: TimeInterval, previous: TimeInterval?) {
        self.now = now
        if let previous, previous.isFinite, now.isFinite, previous < now {
            self.previous = previous
        } else {
            self.previous = nil
        }
    }

    func time(at edge: TimeInterval) -> TimeInterval {
        guard let previous, edge.isFinite else { return now }
        return min(now, max(previous, edge))
    }

    func reveal(_ target: CGFloat, from start: CGFloat?, at edge: TimeInterval) -> CGFloat {
        guard let previous, let start, edge < now else { return target }
        let t = (time(at: edge) - previous) / (now - previous)
        return start + (target - start) * t
    }
}

extension SensorTimeline {
    func edge(for key: String) -> ReadingEdge {
        guard let last = points.last else { return .init(now: 0, previous: nil) }
        let previous = points.dropLast().last
        let connected = last.span > 0 && previous?.values[key] != nil && last.values[key] != nil
        return .init(now: last.time, previous: connected ? previous?.time : nil)
    }
}

struct SystemBar: View {
    let value: Double?
    let color: Color
    var height: CGFloat = 7
    var instant = false
    /// Where the arrival of the card stands. The bar grows from its left end.
    var run = 1.0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.cardIsLive) private var live
    private var layered: Bool { live && !instant && !reduced }
    var body: some View {
        GeometryReader { size in
            if layered {
                ReadingBars(shares: [value.flatMap { $0.isFinite ? $0 : nil }], color: color, plate: SystemPalette(scheme).plate,
                            grown: run > 0, duration: CardLook.Pace.change.rawValue)
            } else {
                ZStack(alignment: .leading) {
                    Capsule().fill(SystemPalette(scheme).plate)
                    if let value, value.isFinite {
                        Capsule().fill(color).frame(width: size.size.width * min(1, max(0, value)))
                    }
                }.clipShape(Capsule())
            }
        }
        .frame(height: height)
        .animation(instant || reduced || layered ? nil : .brief(0.16), value: value)
        .accessibilityHidden(true)
    }
}

struct SystemDial: View {
    let value: Double?
    let color: Color
    var stroke: CGFloat = 4.5
    /// Where the arrival of the card stands, and the place of this ring in its row.
    var run = 1.0, index = 0, count = 1
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private struct Arc: Shape {
        var value: Double, run: Double
        let index: Int, count: Int
        var animatableData: AnimatablePair<Double, Double> {
            get { .init(value, run) }
            set { (value, run) = (newValue.first, newValue.second) }
        }
        func path(in rect: CGRect) -> Path {
            let share = min(1, max(0, value)) * CardArrival.share(run, index, of: count)
            guard share > 0 else { return Path() }
            return Path { $0.addArc(center: .init(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2,
                                    startAngle: .degrees(-90), endAngle: .degrees(360 * share - 90), clockwise: false) }
        }
    }
    var body: some View {
        ZStack {
            Circle().strokeBorder(SystemPalette(scheme).plate, lineWidth: stroke)
            if let value, value.isFinite {
                Arc(value: value, run: run, index: index, count: count).stroke(color, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                    .padding(stroke / 2)
            }
        }
        .animation(reduced ? nil : .brief(0.18), value: value)
        .accessibilityHidden(true)
    }
}

struct SystemSegments: View {
    private let labels: [String]
    @Binding private var selection: Int
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    init(left: String, right: String, second: Binding<Bool>) {
        self.init([left, right], selection: Binding(get: { second.wrappedValue ? 1 : 0 }, set: { second.wrappedValue = $0 == 1 }))
    }
    init(_ labels: [String], selection: Binding<Int>) {
        self.labels = labels
        _selection = selection
    }
    var body: some View {
        let p = SystemPalette(scheme)
        return HStack(spacing: 3) {
            ForEach(labels.indices, id: \.self) { index in
                Button {
                    withAnimation(reduced ? nil : .easeOut(duration: 0.14)) { selection = index }
                } label: {
                    Text(labels[index]).font(.system(size: 12, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.82)
                        .foregroundStyle(selection == index ? p.background : p.sub)
                        .frame(maxWidth: .infinity).frame(height: 22)
                        .background(selection == index ? p.text : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(selection == index ? [.isSelected] : [])
            }
        }.padding(2).background(p.plate, in: RoundedRectangle(cornerRadius: 9))
    }
}

struct SystemAction: View {
    let label: String
    var prominent = false
    var height: CGFloat = 31
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = SystemPalette(scheme)
        Button(action: action) {
            Text(label).font(.system(size: 13, weight: .bold)).lineLimit(1).minimumScaleFactor(0.78)
                .foregroundStyle(prominent ? p.onMint : p.text).frame(maxWidth: .infinity).frame(height: height)
                .background(prominent ? p.mint : p.plate, in: Capsule()).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct SystemPages: View {
    let count: Int
    @Binding var page: Int
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        if count > 1 {
            let a = max(0, min(count - 7, page - 3))
            let b = min(count, a + 7)
            HStack(spacing: 0) {
                ForEach(a..<b, id: \.self) { index in
                    Button { page = index } label: {
                        Capsule().fill(SystemPalette(scheme).text.opacity(page == index ? 1 : 0.6))
                            .frame(width: page == index ? 14 : 6, height: 6)
                            .readingChange(page == index)
                            .frame(width: 18, height: 18).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityLabel(orbitText("Sayfa \(index+1) / \(count)", "Page \(index+1) of \(count)"))
                        .accessibilityAddTraits(page == index ? [.isSelected] : [])
                }
            }
        }
    }
}

struct SystemHistory: View {
    let timeline: SensorTimeline
    let key: String
    let tint: Color
    var scale = 1.0
    var centered = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let edge = timeline.edge(for: key)
        SystemTrace(timeline: timeline, key: key, tint: tint, scale: scale, centered: centered,
                    edge: edge, time: edge.now)
            .animation(reduced || edge.previous == nil ? nil : .brief(0.18), value: edge.now)
    }
}

private struct SystemTrace: View, Animatable {
    private struct Sample {
        let time: TimeInterval
        let ratio: Double
    }
    private let runs: [[Sample]]?
    private let window: TimeInterval
    let tint: Color
    let centered: Bool
    let edge: ReadingEdge
    var time: TimeInterval

    init(timeline: SensorTimeline, key: String, tint: Color, scale: Double, centered: Bool,
         edge: ReadingEdge, time: TimeInterval) {
        window = timeline.window
        self.tint = tint
        self.centered = centered
        self.edge = edge
        self.time = time
        // Resolve the sensor key and normalize once per observation. An absent
        // key still draws the baseline, unlike an empty or invalid timeline.
        guard !timeline.points.isEmpty, window > 0, scale > 0 else { runs = nil; return }
        runs = timeline.runs(key).map { run in
            run.compactMap { point in
                guard let value = point.values[key] else { return nil }
                return Sample(time: point.time, ratio: min(1, max(centered ? -1 : 0, value / scale)))
            }
        }
    }

    @Environment(\.colorScheme) private var scheme
    var animatableData: Double {
        get { time }
        set { time = newValue }
    }
    var body: some View {
        Canvas { ctx, size in
            guard let runs else { return }
            let now = edge.time(at: time)
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
            let zero = centered ? rect.midY : rect.maxY
            var baseline = Path()
            baseline.move(to: .init(x: rect.minX, y: zero))
            baseline.addLine(to: .init(x: rect.maxX, y: zero))
            ctx.stroke(baseline, with: .color(SystemPalette(scheme).line), lineWidth: 1)
            for run in runs {
                var points = run.map { point in
                    let x = rect.maxX - rect.width * max(0, now - point.time) / window
                    return CGPoint(x: x, y: zero - rect.height * point.ratio / (centered ? 2 : 1))
                }
                if now < edge.now, run.last?.time == edge.now, points.count > 1 {
                    let i = points.count - 1
                    points[i].y = edge.reveal(points[i].y, from: points[i - 1].y, at: now)
                }
                guard let first = points.first, let end = points.last else { continue }
                var path = Path()
                path.move(to: first)
                for point in points.dropFirst() { path.addLine(to: point) }
                var fill = path
                fill.addLine(to: .init(x: end.x, y: zero))
                fill.addLine(to: .init(x: first.x, y: zero))
                fill.closeSubpath()
                ctx.fill(fill, with: .linearGradient(.init(colors: [tint.opacity(0.24), tint.opacity(0.01)]),
                                                     startPoint: .zero, endPoint: .init(x: 0, y: rect.maxY)))
                ctx.stroke(path, with: .color(tint), style: .init(lineWidth: 2.1, lineCap: .round, lineJoin: .round))
                if end.x == rect.maxX || points.count == 1 {
                    ctx.fill(Path(ellipseIn: .init(x: end.x - 2.7, y: end.y - 2.7, width: 5.4, height: 5.4)),
                             with: .color(tint))
                }
            }
        }.accessibilityHidden(true)
    }
}
