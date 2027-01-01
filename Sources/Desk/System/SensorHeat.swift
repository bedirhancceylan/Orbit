import SwiftUI

/// Every colour on the card stands for a temperature. Blue is cool, turquoise
/// and green are everyday values, yellow and orange are warm. Red is reserved
/// for the critical state that macOS itself reports.
enum HeatScale {
    struct Tone: Equatable {
        let red, green, blue: Double
        init(_ hex: Int) {
            red = Double(hex >> 16 & 255) / 255; green = Double(hex >> 8 & 255) / 255; blue = Double(hex & 255) / 255
        }
        private init(_ r: Double, _ g: Double, _ b: Double) { red = r; green = g; blue = b }
        func mixed(_ other: Tone, _ t: Double) -> Tone {
            .init(red + (other.red - red) * t, green + (other.green - green) * t, blue + (other.blue - blue) * t)
        }
        var color: Color { Color(.sRGB, red: red, green: green, blue: blue) }
    }
    private static let dark = [0x93D2FF, 0x5FE6DA, 0x86EFAE, 0xFFD666, 0xFF9450].map(Tone.init)
    private static let light = [0x1668A8, 0x00706F, 0x1C7141, 0x7C5A00, 0xA84300].map(Tone.init)

    /// A battery is hot long before a processor is even warm.
    static func anchors(_ source: HeatSource) -> [Double] {
        source == .battery ? [14, 24, 31, 38, 45] : [32, 46, 60, 78, 95]
    }
    static func tone(_ celsius: Double, _ source: HeatSource, light isLight: Bool) -> Tone {
        let tones = isLight ? light : dark, stops = anchors(source)
        guard let above = stops.firstIndex(where: { celsius < $0 }) else { return tones[tones.count - 1] }
        guard above > 0 else { return tones[0] }
        let t = (celsius - stops[above - 1]) / (stops[above] - stops[above - 1])
        return tones[above - 1].mixed(tones[above], t)
    }
    static func critical(light isLight: Bool) -> Color { InkColor.hex(isLight ? 0xBE1E1E : 0xFF5F57) }
}

/// The visible band follows the readings in steps of two degrees. A flat
/// afternoon stays calm and a short peak is still easy to see.
struct HeatBand: Equatable {
    let low: Double
    let high: Double
    init(_ values: [Double]) {
        let bottom = values.min() ?? 0, top = values.max() ?? 0
        let room = max(8, (top - bottom) * 1.25)
        let middle = (top + bottom) / 2
        low = ((middle - room / 2) / 2).rounded(.down) * 2
        high = ((middle + room / 2) / 2).rounded(.up) * 2
    }
}

struct HeatTrace: View {
    let timeline: SensorTimeline
    let key: String
    let source: HeatSource
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let edge = timeline.edge(for: key)
        let band = HeatBand(timeline.points.compactMap { $0.values[key] })
        HeatCurve(runs: timeline.runs(key).map { $0.map { .init(x: $0.time, y: $0.values[key] ?? 0) } },
                  window: timeline.window, source: source, edge: edge, time: edge.now, low: band.low, high: band.high)
            .animation(reduced || edge.previous == nil ? nil : .easeOut(duration: 0.45), value: edge.now)
            .accessibilityHidden(true)
    }
}

private struct HeatCurve: View, Animatable {
    let runs: [[CGPoint]]
    let window: TimeInterval
    let source: HeatSource
    let edge: ReadingEdge
    var time: TimeInterval
    var low: Double
    var high: Double
    @Environment(\.colorScheme) private var scheme
    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(time, .init(low, high)) }
        set { time = newValue.first; low = newValue.second.first; high = newValue.second.second }
    }
    var body: some View {
        Canvas { context, size in
            guard window > 0, high > low else { return }
            let light = scheme == .light
            let now = edge.time(at: time)
            let area = CGRect(x: 0, y: 5, width: size.width - 6, height: size.height - 8)
            func place(_ point: CGPoint) -> CGPoint {
                .init(x: area.maxX - area.width * (now - point.x) / window,
                      y: area.maxY - area.height * (point.y - low) / (high - low))
            }
            // The height of a point is its temperature, so the colour of the
            // line is a measurement and not decoration.
            let shades = (0...6).map { step -> Gradient.Stop in
                let part = Double(step) / 6
                return .init(color: HeatScale.tone(high - (high - low) * part, source, light: light).color, location: part)
            }
            let paint = GraphicsContext.Shading.linearGradient(.init(stops: shades), startPoint: .init(x: 0, y: area.minY),
                                                              endPoint: .init(x: 0, y: area.maxY))
            for run in runs {
                var points = run.map(place)
                let newest = run.last.map { Double($0.x) == edge.now } ?? false
                if now < edge.now, newest, points.count > 1 {
                    let last = points.count - 1
                    points[last].y = edge.reveal(points[last].y, from: points[last - 1].y, at: now)
                }
                guard let first = points.first, let end = points.last else { continue }
                let line = HeatPath.smooth(points)
                if points.count > 1 {
                    var fill = line
                    fill.addLine(to: .init(x: end.x, y: size.height))
                    fill.addLine(to: .init(x: first.x, y: size.height))
                    fill.closeSubpath()
                    context.drawLayer { layer in
                        layer.fill(fill, with: paint)
                        layer.blendMode = .destinationIn
                        layer.fill(Path(CGRect(origin: .zero, size: size)),
                                   with: .linearGradient(.init(colors: [.black.opacity(light ? 0.30 : 0.34), .clear]),
                                                         startPoint: .init(x: 0, y: area.minY), endPoint: .init(x: 0, y: size.height)))
                    }
                    context.stroke(line, with: paint, style: .init(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                }
                if newest {
                    context.fill(Path(ellipseIn: .init(x: end.x - 3.6, y: end.y - 3.6, width: 7.2, height: 7.2)), with: paint)
                }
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
    private var status: String {
        guard let state = power.thermalLabel else { return orbitText("Ayrıntılar", "Details") }
        return orbitText("Sistem · ", "System · ") + state
    }
    private func tint(_ value: Double, _ source: HeatSource) -> Color {
        power.thermal == .critical ? HeatScale.critical(light: p.light)
            : HeatScale.tone(value, source, light: p.light).color
    }

    var body: some View {
        let sources = Self.sources(data)
        Group {
            if let source = Self.selection(choice, in: sources) {
                VStack(spacing: 0) {
                    header(sources, source)
                    if expanded { details(source) } else { reading(source) }
                }
            } else { HeatStateFace(state: power.thermal, label: power.thermalLabel, recent: recent, refresh: refresh) }
        }.padding(.horizontal, 3).foregroundStyle(p.text).frame(maxWidth: .infinity, maxHeight: .infinity)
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

    private func header(_ sources: [HeatSource], _ selected: HeatSource) -> some View {
        HStack(spacing: 2) {
            if sources.count == 1 || selected == .battery && power.heat?.source == .virtual && expanded {
                Text(title(selected)).font(.system(size: 15, weight: .bold))
            } else {
                ForEach(sources, id: \.self) { source in
                    let on = source == selected
                    Button { choice = source.rawValue } label: {
                        Text(Self.name(source)).font(.system(size: 13, weight: on ? .bold : .medium))
                            .foregroundStyle(on ? p.text : p.sub)
                            .padding(.horizontal, 9).frame(height: 24)
                            .background(on ? p.plate : .clear, in: Capsule()).contentShape(Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? [.isSelected] : [])
                        .accessibilityLabel(title(source))
                }
            }
            Spacer(minLength: 4)
            Button { withAnimation(reduced ? nil : .easeInOut(duration: 0.2)) { expanded.toggle() } } label: {
                HStack(spacing: 5) {
                    if !expanded { Text(status) }
                    Image(systemName: expanded ? "xmark" : "chevron.right").font(.system(size: 10, weight: .bold))
                }.frame(minWidth: 24, minHeight: 24).contentShape(Rectangle())
            }.buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                .accessibilityLabel(expanded ? orbitText("Kapat", "Close") : status)
        }.frame(height: 24).lineLimit(1).minimumScaleFactor(0.8)
    }

    private func reading(_ source: HeatSource) -> some View {
        let values = data.observations.points.compactMap { $0.values[key(source)] }
        return VStack(spacing: 0) {
            if let value = value(source) {
                let shown = SystemText.one(value)
                HStack(alignment: .top, spacing: 3) {
                    // Balances the unit so that the number itself is centred.
                    Text("°C").hidden()
                    Text(shown).font(.system(size: 54, weight: .semibold, design: .rounded)).monospacedDigit()
                        .contentTransition(reduced ? .identity : .numericText(value: value))
                    Text("°C").foregroundStyle(p.sub).padding(.top, 9)
                }.font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(tint(value, source)).frame(height: 56)
                    .animation(reduced ? nil : .easeInOut(duration: 0.5), value: value)
                    .animation(reduced ? nil : .easeInOut(duration: 0.3), value: source)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(title(source)).accessibilityValue(shown + " °C")
                Text(range(values, source)).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                    .monospacedDigit().frame(height: 15)
            } else {
                // A graphics unit that switched itself off has no temperature. Orbit keeps asking.
                Text(orbitText("Ölçüm bekleniyor", "Waiting for a reading")).font(.system(size: 22, weight: .semibold, design: .rounded))
                    .frame(height: 56).accessibilityLabel(title(source) + ", " + orbitText("ölçüm bekleniyor", "waiting for a reading"))
                Text(Self.last(data.observations.latest(key(source)), window: data.observations.window))
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub).monospacedDigit().frame(height: 15)
            }
            HeatTrace(timeline: data.observations, key: key(source), source: source).id(key(source))
                .frame(maxHeight: .infinity)
        }.lineLimit(1).minimumScaleFactor(0.8)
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

    private func range(_ values: [Double], _ source: HeatSource) -> String {
        if source == .battery, power.heat?.source == .virtual { return title(source) }
        guard let low = values.min(), let high = values.max(), high - low >= 0.1 else { return title(source) }
        let span = SystemText.one(low) + "–" + SystemText.one(high) + "°"
        // Name the time that was measured, not the width of the chart.
        let seconds = Double(data.observations.measured(key(source)))
        let full = seconds > data.observations.window * 0.9
        let time = SystemText.duration(full ? data.observations.window : seconds)
        return orbitText("Son \(time)  ", "Last \(time)  ") + span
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
        }.padding(.top, 10).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75).monospacedDigit()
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
    private func color(_ level: Int, _ p: SystemPalette) -> Color {
        level == 3 ? HeatScale.critical(light: p.light)
            : HeatScale.tone(HeatScale.anchors(.cpu)[[1, 3, 4][min(2, max(0, level))]], .cpu, light: p.light).color
    }
    private func note(_ level: Int?) -> String {
        switch level {
        case 0: return orbitText("Mac’in rahat çalışıyor.", "Your Mac is running comfortably.")
        case 1: return orbitText("Biraz ısındı. Performans etkilenmiyor.", "A little warm. Performance is not affected.")
        case 2: return orbitText("Sıcak. macOS hızı düşürebilir.", "Hot. macOS may slow things down.")
        case 3: return orbitText("Çok sıcak. Ağır işleri durdur.", "Very hot. Stop heavy tasks.")
        default: return orbitText("Isıl durum okunamadı.", "Can’t read the thermal state.")
        }
    }
    var body: some View {
        let p = SystemPalette(scheme), level = Self.level(state)
        VStack(spacing: 0) {
            HStack {
                Text(orbitText("Isıl durum", "Thermal state")).font(.system(size: 15, weight: .bold))
                Spacer()
                if let refresh {
                    Button(action: refresh) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .semibold))
                            .frame(width: 28, height: 24).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(p.sub).accessibilityLabel(orbitText("Yeniden dene", "Retry"))
                        .help(orbitText("Yeniden dene", "Retry"))
                }
            }.frame(height: 24)
            Spacer(minLength: 0)
            Text(label ?? orbitText("Okunamadı", "Unavailable")).font(.system(size: label == nil ? 28 : 42, weight: .semibold, design: .rounded))
                .foregroundStyle(level.map { color($0, p) } ?? p.sub)
            Text(note(level)).font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub).padding(.top, 1)
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { index in
                    Capsule().fill(index <= (level ?? -1) ? color(index, p) : p.plate).frame(height: index == level ? 7 : 4)
                }
            }.frame(height: 7).accessibilityHidden(true)
            Text(recent ?? orbitText("Bu Mac sıcaklık değeri paylaşmıyor.", "This Mac does not share a temperature."))
                .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(p.sub).padding(.top, 7)
        }.lineLimit(1).minimumScaleFactor(0.8)
            .animation(reduced ? nil : .easeInOut(duration: 0.4), value: level)
    }
}
