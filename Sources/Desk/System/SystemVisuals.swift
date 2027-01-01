import SwiftUI

struct SystemPalette {
    let light: Bool
    init(_ scheme: ColorScheme) { light = scheme == .light }
    private func color(_ dark: Int, _ lightMode: Int) -> Color { InkColor.hex(light ? lightMode : dark) }
    var text: Color { color(CardLook.text, CardLook.Light.text) }
    var sub: Color { color(CardLook.quiet, CardLook.Light.quiet) }
    var plate: Color { color(CardLook.track, CardLook.Light.track) }
    var line: Color { color(CardLook.active, CardLook.Light.active) }
    var mint: Color { color(CardLook.accent, CardLook.Light.accent) }
    var aqua: Color { mint }
    /// A measure that is neither good nor bad.
    var lilac: Color { color(0xC9CCD2, CardLook.Light.quiet) }
    var warm: Color { color(CardLook.caution, CardLook.Light.caution) }
    var critical: Color { color(CardLook.critical, CardLook.Light.critical) }
    var faint: Color { color(CardLook.faint, CardLook.Light.faint) }
    /// A line that only shows its shape. It also writes the name of its line.
    var trace: Color { color(0x8F939B, CardLook.Light.faint) }
    var onMint: Color { color(CardLook.onAccent, CardLook.Light.onAccent) }
    var background: Color { color(CardLook.ground, CardLook.Light.ground) }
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
