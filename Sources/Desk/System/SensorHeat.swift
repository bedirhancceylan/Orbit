import SwiftUI

/// A temperature is neither good nor bad until it is too high. Red is reserved for the critical state that macOS itself
/// reports.
enum HeatScale {
    /// A battery is hot long before a processor is even warm.
    static func hot(_ celsius: Double, _ source: HeatSource) -> Bool { celsius >= (source == .battery ? 45 : 95) }
}

/// The visible band follows the readings in steps of two degrees. A flat
/// afternoon stays calm and a short peak is still easy to see.
struct HeatBand: Equatable {
    let low: Double
    let high: Double
    init(low: Double, high: Double) { (self.low, self.high) = (low, high) }
    /// From 0 at the foot of the band to 1 at its top.
    func share(_ value: Double) -> Double { (value - low) / (high - low) }
    init(_ values: [Double]) {
        let bottom = values.min() ?? 0, top = values.max() ?? 0
        let room = max(8, (top - bottom) * 1.25)
        let middle = (top + bottom) / 2
        low = ((middle - room / 2) / 2).rounded(.down) * 2
        high = ((middle + room / 2) / 2).rounded(.up) * 2
    }
}

/// The outline of a trace at evenly spaced places, from 0 at the foot to 1 at the top. Two sources share the same places,
/// so one outline can turn into the other.
struct HeatShape: Equatable {
    static let places = 57
    var heights: [Double?]

    init(heights: [Double?]) { self.heights = heights }
    init(_ runs: [[CGPoint]], now: Double, window: Double, band: HeatBand) {
        heights = (0..<Self.places).map { place in
            let time = now - window * (1 - Double(place) / Double(Self.places - 1))
            for run in runs {
                guard let after = run.firstIndex(where: { $0.x >= time }) else { continue }
                guard after > 0 else { if run[0].x == time { return band.share(run[0].y) } else { continue } }
                let a = run[after - 1], b = run[after]
                return band.share(a.y + (b.y - a.y) * (time - a.x) / (b.x - a.x))
            }
            return nil
        }
    }
    /// How much of the new outline is there. A change may begin in the middle of another one.
    static func share(_ turn: Double, from start: Double, to goal: Double) -> Double {
        goal > start ? min(1, max(0, (turn - start) / (goal - start))) : 1
    }
    /// Where only one of the two has a reading, that one is shown.
    func toward(_ other: Self, _ share: Double) -> Self {
        .init(heights: zip(heights, other.heights).map { a, b in
            guard let a, let b else { return a ?? b }
            return a + (b - a) * share
        })
    }
}

struct HeatTrace: View {
    let timeline: SensorTimeline
    let key: String
    /// The dot of now. It has the colour of the number when that is too high.
    var mark: Color
    /// Where the arrival of the card stands. The line draws itself from left to right.
    var run = 1.0
    /// A load has a fixed band. Without one it follows the readings.
    var band: HeatBand?
    /// The value of a thin line behind the trace.
    var zero: Double?
    /// How long a new reading takes to come in.
    var pace = 0.4
    @State private var former: HeatShape?
    /// Every other source is one turn further. `start` is where the newest one began.
    @State private var turn = 0.0
    @State private var start = 0.0
    @State private var memory = HeatCurve.Memory()
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let edge = timeline.edge(for: key)
        let band = self.band ?? HeatBand(timeline.points.compactMap { $0.values[key] })
        HeatCurve(runs: timeline.runs(key).map { $0.map { .init(x: $0.time, y: $0.values[key] ?? 0) } },
                  window: timeline.window, edge: edge, mark: mark, former: former, memory: memory, start: start, goal: turn, zero: zero,
                  time: edge.now, run: run, turn: turn, low: band.low, high: band.high)
            .animation(reduced || edge.previous == nil ? nil : .brief(pace), value: edge.now)
            .onChange(of: key) {
                // The other source starts from the outline that is seen now, also in the middle of a change.
                let still = reduced || NSApp?.currentEvent?.type == .keyDown
                former = still ? nil : memory.shown
                start = still ? turn + 1 : memory.turn
                withAnimation(still ? nil : CardLook.motion(.arrive, reduced: false)) { turn += 1 }
            }
            .accessibilityHidden(true)
    }
}

private struct HeatCurve: View, Animatable {
    /// What was drawn last.
    final class Memory {
        var shown: HeatShape?
        var turn = 0.0
    }
    let runs: [[CGPoint]]
    let window: TimeInterval
    let edge: ReadingEdge
    let mark: Color
    let former: HeatShape?
    let memory: Memory
    let start: Double, goal: Double, zero: Double?
    var time: TimeInterval
    var run: Double
    var turn: Double
    var low: Double
    var high: Double
    @Environment(\.colorScheme) private var scheme
    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, AnimatablePair<Double, Double>>> {
        get { .init(.init(run, turn), .init(time, .init(low, high))) }
        set {
            (run, turn) = (newValue.first.first, newValue.first.second)
            (time, low, high) = (newValue.second.first, newValue.second.second.first, newValue.second.second.second)
        }
    }
    var body: some View {
        Canvas { context, size in
            guard window > 0, high > low else { return }
            let p = SystemPalette(scheme), now = edge.time(at: time), band = HeatBand(low: low, high: high)
            // The dot of now ends at the edge of the card and never leaves the picture.
            let area = CGRect(x: 0, y: 4, width: size.width - 4, height: size.height - 8)
            func place(_ x: Double, _ share: Double) -> CGPoint { .init(x: area.minX + area.width * x, y: area.maxY - area.height * share) }
            let shape = HeatShape(runs, now: now, window: window, band: band)
            if let zero {
                let y = place(0, band.share(zero)).y.rounded(.down) + 0.5
                context.stroke(Path { $0.move(to: .init(x: 0, y: y)); $0.addLine(to: .init(x: size.width, y: y)) }, with: .color(p.text.opacity(0.1)), lineWidth: 1)
            }
            let morph = HeatShape.share(turn, from: start, to: goal)
            memory.turn = turn
            var lines: [[CGPoint]], end: CGPoint?
            if morph < 1, let former {
                let mixed = former.toward(shape, morph)
                memory.shown = mixed
                lines = [[]]
                for (index, height) in mixed.heights.enumerated() {
                    if let height { lines[lines.count - 1].append(place(Double(index) / Double(HeatShape.places - 1), height)) }
                    else if lines.last?.isEmpty == false { lines.append([]) }
                }
                end = mixed.heights.last?.map { place(1, $0) }
            } else {
                memory.shown = shape
                lines = runs.map { $0.map { place(1 - (now - $0.x) / window, band.share($0.y)) } }
                if let newest = runs.last?.last, Double(newest.x) == edge.now, var last = lines.last, let point = last.last {
                    if now < edge.now, last.count > 1 {
                        last[last.count - 1].y = edge.reveal(point.y, from: last[last.count - 2].y, at: now)
                        lines[lines.count - 1] = last
                    }
                    end = lines.last?.last
                }
            }
            let drawn = CardArrival.share(run, 1, of: 2)
            var pen = context
            if drawn < 1 { pen.clip(to: Path(CGRect(x: 0, y: 0, width: size.width * drawn, height: size.height))) }
            for line in lines where line.count > 1 {
                pen.stroke(HeatPath.smooth(line), with: .color(p.trace), style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let end {
                // The mark lands together with the line.
                context.opacity = min(1, max(0, drawn * 5 - 4))
                context.fill(Path(ellipseIn: .init(x: end.x - 4, y: end.y - 4, width: 8, height: 8)), with: .color(mark))
            }
        }
    }
}

enum HeatPath {
    /// A curve through every reading that never rises above or falls below
    /// its neighbours, so it can not suggest a peak that was not measured.
    static func smooth(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 1 else { return path }
        let slopes = zip(points, points.dropFirst()).map { a, b in b.x > a.x ? (b.y - a.y) / (b.x - a.x) : 0 }
        let tangents = points.indices.map { i -> CGFloat in
            if i == 0 { return slopes[0] }
            if i == points.count - 1 { return slopes[i - 1] }
            let a = slopes[i - 1], b = slopes[i]
            return a * b <= 0 ? 0 : 2 * a * b / (a + b)
        }
        for i in 1..<points.count {
            let a = points[i - 1], b = points[i], third = (b.x - a.x) / 3
            path.addCurve(to: b, control1: .init(x: a.x + third, y: a.y + tangents[i - 1] * third),
                          control2: .init(x: b.x - third, y: b.y - tangents[i] * third))
        }
        return path
    }
}

struct SensorTemperature: View {
    let data: MeterReadings
    @Binding var choice: String
    var refresh: (() -> Void)?
    @State private var expanded = false
    @State private var over = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var p: SystemPalette { .init(scheme) }
    private var power: SystemReadings.Power { data.powerSource ?? .init() }

    /// Only components that really gave a reading are offered.
    static func sources(_ data: MeterReadings) -> [HeatSource] {
        HeatSource.allCases.filter { source in
            source == .battery ? data.powerSource?.celsius != nil : data.heat?.known.contains(source) == true
        }
    }
    static func selection(_ choice: String, in sources: [HeatSource]) -> HeatSource? {
        HeatSource(rawValue: choice).flatMap { sources.contains($0) ? $0 : nil } ?? sources.first
    }
    private func value(_ source: HeatSource) -> Double? {
        switch source {
        case .battery: return power.celsius
        case .cpu: return data.heat?.cpu?.value
        case .gpu: return data.heat?.gpu?.value
        }
    }
    private func key(_ source: HeatSource) -> String { source == .battery ? power.temperatureKey : HeatReading.key(source) }

    static func name(_ source: HeatSource) -> String {
        switch source {
        case .battery: return orbitText("Pil", "Battery")
        case .cpu: return orbitText("İşlemci", "CPU")
        case .gpu: return "GPU"
        }
    }
    private func title(_ source: HeatSource) -> String {
        switch source {
        case .battery where power.heat?.source == .virtual: return orbitText("Tahmini pil sıcaklığı", "Estimated battery temp.")
        case .battery: return orbitText("Pil sıcaklığı", "Battery temperature")
        case .cpu: return orbitText("İşlemci sıcaklığı", "CPU temperature")
        case .gpu: return orbitText("Grafik işlemci sıcaklığı", "GPU temperature")
        }
    }
    /// The name above the number. It stands beside the switch, so it is shorter than the title.
    private func label(_ source: HeatSource) -> String {
        switch source {
        case .battery where power.heat?.source == .virtual: return orbitText("Pil, tahmini", "Battery, estimated")
        case .gpu: return orbitText("GPU sıcaklığı", "GPU temperature")
        default: return title(source)
        }
    }
    private var status: String {
        guard let state = power.thermalLabel else { return orbitText("Ayrıntılar", "Details") }
        return orbitText("Sistem ", "System ") + state.lowercased(with: OrbitFormat.current.locale)
    }
    private func tint(_ value: Double, _ source: HeatSource) -> Color? {
        power.thermal == .critical ? p.critical : HeatScale.hot(value, source) ? p.warm : nil
    }

    var body: some View {
        let sources = Self.sources(data), selected = Self.selection(choice, in: sources)
        // Around both pages, so the way back from the details is no second arrival.
        Arriving(ready: selected != nil) { run in
            if let source = selected {
                if expanded {
                    VStack(spacing: 0) {
                        HStack {
                            if sources.count > 1 { segments(sources, source) } else { Text(title(source)).cardText(.title, p.text) }
                            Spacer(minLength: 4)
                            close
                        }.frame(height: 28)
                        details(source)
                    }.padding(.top, 3).transition(.opacity)
                } else {
                    reading(sources, source, run: run).transition(.opacity)
                }
            } else { HeatStateFace(state: power.thermal, label: power.thermalLabel, recent: recent, refresh: refresh) }
        // The card already leaves 16 points around its content.
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, CardLook.inset - WidgetSize.inset - 3)
            .foregroundStyle(p.text).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// A sensor that answered a moment ago is silent, not missing.
    private var recent: String? {
        // The battery has several sensors. Without one of them the key of the last is unknown.
        let battery = Set(data.observations.points.flatMap(\.values.keys)).filter { $0.hasPrefix("temperature") }
        let keys = battery.map { (HeatSource.battery, $0) } + [HeatSource.cpu, .gpu].map { ($0, HeatReading.key($0)) }
        return keys.compactMap { source, key in data.observations.latest(key).map { (source, $0) } }
            .min { $0.1.age < $1.1.age }
            .map { Self.name($0.0) + " · " + Self.last($0.1, window: data.observations.window) }
    }

    private func segments(_ sources: [HeatSource], _ selected: HeatSource) -> some View {
        CardSegments(options: sources, selection: selected, title: { Self.name($0) }, spoken: { title($0) }) { choice = $0.rawValue }
    }
    private func toggle() {
        withAnimation(NSApp?.currentEvent?.type == .keyDown ? nil : CardLook.motion(.change, reduced: reduced)) { expanded.toggle() }
    }
    private var close: some View {
        Button(action: toggle) {
            Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(p.sub).frame(width: 28, height: 28).contentShape(Rectangle())
        }.buttonStyle(CardPress()).accessibilityLabel(orbitText("Kapat", "Close")).help(orbitText("Kapat", "Close"))
    }
    /// Quiet as long as macOS is calm. It opens the details.
    private var system: some View {
        Button(action: toggle) {
            Text(status).cardText(.note, power.thermal == .critical ? p.critical : power.thermal == .serious ? p.warm : over ? p.text : p.faint)
                .frame(minHeight: 20).contentShape(Rectangle())
        }.buttonStyle(CardPress()).onHover { over = $0 }.animation(CardLook.motion(.press, reduced: reduced), value: over)
            .accessibilityLabel(status).accessibilityHint(orbitText("Ayrıntılar", "Details")).help(orbitText("Ayrıntılar", "Details"))
    }

    private func reading(_ sources: [HeatSource], _ source: HeatSource, run: Double) -> some View {
        let values = data.observations.points.compactMap { $0.values[key(source)] }, value = value(source), several = sources.count > 1
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(label(source)).cardText(.label, p.sub)
                if let value {
                    CardNumber(run: run, value: value, unit: "°C", color: tint(value, source) ?? p.text, quiet: p.sub) { OrbitFormat.current.number($0, digits: 1) }
                        .animation(CardLook.motion(.change, reduced: reduced), value: tint(value, source) == nil)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(title(source)).accessibilityValue(SystemText.one(value) + " °C")
                } else {
                    // A graphics unit that switched itself off has no temperature. Orbit keeps asking.
                    Text(orbitText("Ölçüm bekleniyor", "Waiting for a reading")).cardText(.title, p.text)
                        .frame(height: 44).accessibilityLabel(title(source) + ", " + orbitText("ölçüm bekleniyor", "waiting for a reading"))
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            // Beside the number and not in one row with it. A number of three digits is wider than the room next to the switch.
            .overlay(alignment: .topTrailing) {
                VStack(alignment: .trailing, spacing: 6) {
                    if several { segments(sources, source) }
                    system
                }.padding(.top, several ? 3 : 0)
            }
            HeatTrace(timeline: data.observations, key: key(source), mark: value.flatMap { tint($0, source) } ?? p.mint, run: run)
                .frame(maxHeight: .infinity).padding(.top, 8).padding(.bottom, 4)
            HStack(spacing: 8) {
                if value != nil {
                    if let span = span(source) { Text(span).cardText(.note, p.faint) }
                    Spacer(minLength: 0)
                    if let range = Self.range(values) { Text(range).cardText(.note, p.faint) }
                } else {
                    Text(Self.last(data.observations.latest(key(source)), window: data.observations.window)).cardText(.note, p.faint)
                    Spacer(minLength: 0)
                }
            }.frame(height: 15)
        }
    }

    /// An old value never stands alone. Its age says that it is no measurement of now.
    static func last(_ reading: (value: Double, age: TimeInterval)?, window: TimeInterval) -> String {
        guard let reading else {
            let time = SystemText.duration(window)
            return orbitText("Son \(time) içinde okuma yok", "No reading in the last \(time)")
        }
        let time = SystemText.duration(max(1, reading.age)), value = SystemText.one(reading.value) + " °C"
        return orbitText("Son okuma \(time) önce · \(value)", "Last reading \(time) ago · \(value)")
    }

    /// Name the time that was measured, not the width of the chart.
    private func span(_ source: HeatSource) -> String? {
        let seconds = Double(data.observations.measured(key(source))), window = data.observations.window
        return seconds < 1 ? nil : SystemText.duration(seconds > window * 0.9 ? window : seconds)
    }
    static func range(_ values: [Double]) -> String? {
        guard let low = values.min(), let high = values.max(), high - low >= 0.1 else { return nil }
        return SystemText.one(low) + " – " + SystemText.one(high) + "°"
    }

    private func details(_ source: HeatSource) -> some View {
        VStack(spacing: 6) {
            row(title(source), value(source).map { SystemText.one($0) + " °C" } ?? "—")
            if let warmest = warmest(source) {
                row(orbitText("En sıcak nokta", "Hottest spot"), SystemText.one(warmest.0) + " °C · " +
                    orbitText("\(warmest.1) sensör", "\(warmest.1) sensors"))
            }
            if let state = power.thermalLabel { row(orbitText("Sistemin ısıl durumu", "System thermal state"), state) }
            if let fans = data.heat?.fans, !fans.isEmpty { row(orbitText("Fan", "Fan"), Self.fans(fans)) }
            // The time of this component. The others may still be answering.
            if let measured = data.measuredAt, let latest = data.observations.latest(key(source)) {
                row(orbitText("Son ölçüm", "Last reading"), OrbitFormat.current.time(measured - latest.age, seconds: true))
            }
            Spacer(minLength: 0)
        }.padding(.top, 10).font(CardLook.Role.label.font).lineLimit(1).minimumScaleFactor(0.75).monospacedDigit()
    }
    private func warmest(_ source: HeatSource) -> (Double, Int)? {
        switch source {
        case .battery: return power.heat.flatMap { heat in heat.values.count > 1 ? heat.value.map { ($0, heat.values.count) } : nil }
        case .cpu: return data.heat?.cpu.flatMap { $0.count > 1 ? ($0.warmest, $0.count) : nil }
        case .gpu: return data.heat?.gpu.flatMap { $0.count > 1 ? ($0.warmest, $0.count) : nil }
        }
    }
    static func fans(_ fans: [HeatFan]) -> String {
        if fans.allSatisfy({ $0.rpm < 1 }) { return orbitText("Kapalı", "Off") }
        return fans.map { OrbitFormat.current.number($0.rpm, grouping: true) }.joined(separator: " · ") + orbitText(" dev/dk", " rpm")
    }
    private func row(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).foregroundStyle(p.sub)
            Spacer(minLength: 8)
            Text(value)
        }.accessibilityElement(children: .combine)
    }
}

/// Shown on a Mac without a readable sensor. macOS always rates how warm the
/// system is, and that rating is useful by itself.
struct HeatStateFace: View {
    let state: ProcessInfo.ThermalState?
    let label: String?
    /// The last temperature, when a sensor has answered in the last minutes.
    var recent: String?
    var refresh: (() -> Void)?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced

    static func level(_ state: ProcessInfo.ThermalState?) -> Int? {
        switch state {
        case .nominal: return 0
        case .fair: return 1
        case .serious: return 2
        case .critical: return 3
        default: return nil
        }
    }
    private func color(_ level: Int, _ p: SystemPalette) -> Color { level == 3 ? p.critical : level == 2 ? p.warm : p.lilac }
    private func note(_ level: Int?) -> String {
        switch level {
        case 0: return orbitText("Mac’in rahat çalışıyor", "Your Mac is running comfortably")
        case 1: return orbitText("Biraz ısındı, performans etkilenmiyor", "A little warm, performance is not affected")
        case 2: return orbitText("macOS hızı düşürebilir", "macOS may slow things down")
        case 3: return orbitText("Ağır işleri durdur", "Stop heavy tasks")
        default: return orbitText("Isıl durum okunamadı", "Can’t read the thermal state")
        }
    }
    var body: some View {
        let p = SystemPalette(scheme), level = Self.level(state)
        VStack(spacing: 0) {
            HStack {
                Text(orbitText("Isıl durum", "Thermal state")).cardText(.label, p.sub)
                Spacer()
                if let refresh {
                    Button(action: refresh) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold))
                            .frame(width: 28, height: 24).contentShape(Rectangle())
                    }.buttonStyle(CardPress()).foregroundStyle(p.sub).accessibilityLabel(orbitText("Yeniden dene", "Retry"))
                        .help(orbitText("Yeniden dene", "Retry"))
                }
            }.frame(height: 16)
            Text(label ?? orbitText("Okunamadı", "Unavailable")).cardText(.figure, level.map { $0 < 2 ? p.text : color($0, p) } ?? p.sub)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            Text(note(level)).cardText(.label, p.sub).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2)
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { index in
                    Capsule().fill(index <= (level ?? -1) ? color(index, p) : p.plate).frame(height: index == level ? 7 : 4)
                }
            }.frame(height: 7).accessibilityHidden(true)
            Text(recent ?? orbitText("Bu Mac sıcaklık değeri paylaşmıyor", "This Mac does not share a temperature"))
                .cardText(.note, p.faint).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
        }.animation(CardLook.motion(.change, reduced: reduced), value: level)
    }
}
