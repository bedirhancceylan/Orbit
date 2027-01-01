import SwiftUI

enum NetworkTrafficStyle {
    case ink, compact
    var size: CGSize {
        switch self {
        case .ink: return WidgetSize.wide.size
        case .compact: return WidgetSize.wide.sheet
        }
    }
    var inset: CGFloat { self == .ink ? 18 : 14 }
    var graphHeight: CGFloat { self == .ink ? 66 : 52 }
}

struct NetworkColors {
    let light: Bool
    var down: Color { InkColor.hex(light ? 0x006D72 : 0x65E7E1) }
    var up: Color { InkColor.hex(light ? 0x6B42B9 : 0xC0A8FF) }
    var text: Color { InkColor.hex(light ? 0x151920 : 0xF7F9FC) }
    var secondary: Color { InkColor.hex(light ? 0x505969 : 0xBBC2CF) }
    var background: Color { InkColor.hex(light ? 0xF5F6F8 : CardLook.ground) }
    func trace(compact: Bool, apart: Bool) -> NetworkTraceLayers.Look {
        .init(down: NSColor(down), up: NSColor(up), idle: NSColor(secondary).withAlphaComponent(0.7),
              grid: NSColor(text).withAlphaComponent(0.14), core: NSColor(background),
              ink: NSColor(text), compact: compact, apart: apart)
    }
}

/// What tells the two ways apart besides their colours, on a grey screen and for people who
/// see both hues alike. Received is a heavy line over a fill and ends in a disc, sent is a thin
/// line without a fill and ends in a ring. Nothing repeats along a line, so nothing crawls
/// or flickers while it moves.
enum NetworkForm {
    static func width(incoming: Bool, idle: Bool, compact: Bool) -> CGFloat {
        if idle { return compact ? 1.75 : 2 }
        return incoming ? (compact ? 2.25 : 2.5) : (compact ? 1.4 : 1.5)
    }
    /// The plot keeps three points around it, so a mark never leaves the picture.
    static let radius: CGFloat = 3, rim: CGFloat = 1.3
    static let fill = 0.34

    static func mark(_ context: GraphicsContext, at point: CGPoint, incoming: Bool, color: Color, core: Color) {
        func disc(_ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius))
        }
        context.fill(disc(radius), with: .color(color))
        if !incoming { context.fill(disc(radius - rim), with: .color(core)) }
    }

    /// Peaks above the knee of the scale are compressed. A thin line at that height and the
    /// break of an axis beside it say so, in the same place for as long as it is true.
    static func knee(_ scale: NetworkTrafficFrame.Scale, plot: CGRect) -> (line: Path, cut: Path)? {
        guard let knee = scale.knee else { return nil }
        let y = (plot.maxY - plot.height * scale.fraction(knee)).rounded(.down) + 0.5
        var line = Path(), cut = Path()
        line.move(to: .init(x: plot.minX + 11, y: y))
        line.addLine(to: .init(x: plot.maxX, y: y))
        for x in [plot.minX, plot.minX + 4] {
            cut.move(to: .init(x: x, y: y + 3))
            cut.addLine(to: .init(x: x + 3.5, y: y - 3))
        }
        return (line, cut)
    }
}

extension NetworkTrafficFrame {
    /// Says in words what the line across the plot means.
    var kneeNote: String? {
        scale.knee == nil ? nil : orbitText("Kesikli gri çizginin üstündeki tepeler sıkıştırıldı.", "Peaks above the dashed grey line are compressed.")
    }
}

/// A short piece of one line with its end, next to its name.
struct NetworkSample: View {
    let incoming: Bool, compact: Bool, colors: NetworkColors
    @Environment(\.accessibilityDifferentiateWithoutColor) private var apart

    var body: some View {
        Canvas { context, size in
            let end = CGPoint(x: size.width - NetworkForm.radius, y: size.height / 2), color = incoming ? colors.down : colors.up
            let width = NetworkForm.width(incoming: incoming, idle: false, compact: compact)
            var line = Path()
            line.move(to: .init(x: width / 2, y: end.y))
            line.addLine(to: end)
            context.stroke(line, with: .color(color), style: .init(lineWidth: width, lineCap: .round, dash: incoming || !apart ? [] : [4, 3]))
            NetworkForm.mark(context, at: end, incoming: incoming, color: color, core: colors.background)
        }.frame(width: 22, height: 6)
    }
}

struct NetworkTrafficFace: View {
    let frame: NetworkTrafficFrame
    let style: NetworkTrafficStyle
    var interactive = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var solid
    @State private var showing = false
    @AppStorage("Orbit.Network.Minute") private var minute = false

    /// Examples always show the same thirty seconds.
    private var shown: NetworkTrafficFrame { interactive && minute ? frame.extended : frame }
    private var colors: NetworkColors { .init(light: style != .ink && scheme == .light) }
    private var compact: Bool { style == .compact }
    private var measuring: String { orbitText("Ölçülüyor…", "Measuring…") }
    private var error: String {
        frame.status == .disconnected ? orbitText("Etkin ağ yok", "No active network") :
            orbitText("Ölçülemedi", "Reading unavailable")
    }
    private func label(_ pair: NetworkRatePair) -> String {
        guard frame.last != nil else { return frame.status == .warming ? measuring : error }
        return orbitText("Alınan", "Received") + " \(pair.down.number) \(pair.down.unit), " +
            orbitText("Gönderilen", "Sent") + " \(pair.up.number) \(pair.up.unit)"
    }

    var body: some View {
        let pair = NetworkRatePair(frame.last, bits: style == .ink)
        if interactive && frame.hasHistory {
            Button { showing.toggle() } label: { content(pair).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .help(shown.kneeNote ?? "")
                .accessibilityLabel(label(pair))
                .accessibilityHint(orbitText("Son 30 veya 60 saniyenin ayrıntılarını göster", "Show details for the last 30 or 60 seconds"))
                .popover(isPresented: $showing) {
                    NetworkTrafficDetail(frame: shown, bits: style == .ink, minute: $minute)
                }
                .onDisappear { showing = false }
        } else {
            content(pair).accessibilityElement(children: .ignore).accessibilityLabel(label(pair))
        }
    }

    private func content(_ pair: NetworkRatePair) -> some View {
        VStack(spacing: style == .ink ? 3 : 8) {
            Group {
                if frame.status == .warming {
                    Text(measuring).font(.system(size: compact ? 17 : 20, weight: .medium))
                } else if frame.last == nil {
                    VStack(spacing: 3) {
                        HStack(spacing: compact ? 10 : 16) {
                            missingColumn(incoming: true)
                            missingColumn(incoming: false)
                        }
                        Text(error).font(.system(size: 13, weight: .medium)).foregroundStyle(colors.secondary)
                    }
                } else {
                    HStack(spacing: compact ? 10 : 16) {
                        column(pair.down, incoming: true)
                        column(pair.up, incoming: false)
                    }
                }
            }.frame(height: frame.hasHistory ? (style == .ink ? 54 : 46) : nil)
            if frame.hasHistory {
                let shown = shown
                NetworkTraceView(shown: shown, colors: colors, compact: compact, moving: interactive && !reduced)
                    .frame(height: style.graphHeight)
                    .accessibilityHidden(true)
                if style == .ink {
                    HStack {
                        Text(orbitText("\(Int(shown.window)) sn önce", "\(Int(shown.window)) s ago"))
                        Spacer(minLength: 6)
                        if let note = Self.note(shown) {
                            Text(note).foregroundStyle(colors.text.opacity(0.86)).monospacedDigit().minimumScaleFactor(0.8)
                            Spacer(minLength: 6)
                        }
                        Text(orbitText("Şimdi", "Now"))
                    }
                    .padding(.horizontal, 3)
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(colors.secondary)
                    .accessibilityHidden(true)
                }
            }
        }
        .foregroundStyle(colors.text)
        .padding(.horizontal, style.inset)
        .frame(width: style.size.width, height: style.size.height)
        .background(style == .ink || solid ? colors.background : Color.clear)
    }

    /// The way out and the highest measured speed, between the two times.
    static func note(_ frame: NetworkTrafficFrame) -> String? {
        var parts: [String] = []
        if frame.last != nil, let link = frame.link?.label { parts.append(link) }
        if let peak = frame.summary?.peak, peak.peak > 0 {
            let top = NetworkRatePair(.init(end: 0, span: 0, down: peak.peak, up: 0), bits: true).down
            parts.append(orbitText("Tepe ", "Peak ") + top.number + " " + top.unit)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func direction(_ incoming: Bool) -> some View {
        let name = incoming ? orbitText("Alınan", "Received") : orbitText("Gönderilen", "Sent")
        return HStack(spacing: 5) {
            Image(systemName: incoming ? "arrow.down" : "arrow.up").fontWeight(.bold)
            Text(name)
            if frame.last != nil { NetworkSample(incoming: incoming, compact: compact, colors: colors).padding(.leading, 2) }
        }.font(.system(size: compact ? 12 : 13, weight: .semibold))
            .foregroundStyle(incoming ? colors.down : colors.up).lineLimit(1).minimumScaleFactor(0.85)
    }

    private func missingColumn(incoming: Bool) -> some View {
        HStack(spacing: 5) {
            direction(incoming)
            Text("—").font(.system(size: 17, weight: .semibold)).fixedSize()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func column(_ rate: MeterReadings.Rate, incoming: Bool) -> some View {
        VStack(alignment: .leading, spacing: style == .ink ? 3 : 1) {
            direction(incoming)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(rate.number).font(.system(size: style == .ink ? 29 : 23, weight: .semibold, design: .rounded))
                    .monospacedDigit().minimumScaleFactor(0.55)
                if !rate.unit.isEmpty {
                    Text(rate.unit).font(.system(size: compact ? 12 : 13, weight: .medium))
                        .foregroundStyle(colors.secondary).layoutPriority(1)
                }
            }.lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct NetworkTrafficDetail: View {
    let frame: NetworkTrafficFrame
    let bits: Bool
    @Binding var minute: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let summary = frame.summary
        let colors = NetworkColors(light: scheme == .light)
        let top = NetworkRatePair(summary?.peak, bits: bits, detail: true)
        let average = NetworkRatePair(summary?.average, bits: bits, detail: true)
        let bound = NetworkRatePair(.init(end: frame.now, span: 0, down: frame.ceiling, up: 0), bits: bits, detail: true).down
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                SystemSegments(left: orbitText("30 sn", "30 s"), right: orbitText("60 sn", "60 s"), second: $minute).frame(width: 132)
                if let link = frame.link?.label { Text(link).font(.system(size: 13, weight: .semibold)).padding(.leading, 4) }
                Spacer()
                if let label = summary?.coverageLabel {
                    Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(colors.secondary)
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 7) {
                GridRow {
                    Text("")
                    Text(orbitText("Alınan", "Received")).foregroundStyle(colors.down)
                    Text(orbitText("Gönderilen", "Sent")).foregroundStyle(colors.up)
                }.fontWeight(.semibold)
                row(orbitText("En yüksek", "Peak"), top, colors.secondary)
                row(orbitText("Ortalama", "Average"), average, colors.secondary)
            }.font(.system(size: 13, weight: .medium)).monospacedDigit()
            HStack {
                Text(frame.scale.knee == nil ? orbitText("Ölçek", "Scale") :
                     orbitText("Zirveler sıkıştırıldı", "Peaks compressed"))
                Spacer()
                Text("0 – \(bound.number) \(bound.unit)").monospacedDigit()
            }.font(.system(size: 12)).foregroundStyle(colors.secondary)
        }
        .foregroundStyle(colors.text).lineLimit(1).minimumScaleFactor(0.8)
        .padding(18).frame(width: WidgetSize.width, height: WidgetSize.wide.height)
        .background(colors.background)
    }

    private func row(_ label: String, _ pair: NetworkRatePair, _ color: Color) -> some View {
        GridRow {
            Text(label).foregroundStyle(color)
            Text("\(pair.down.number) \(pair.down.unit)")
            Text("\(pair.up.number) \(pair.up.unit)")
        }
    }
}

/// Interpolate screen heights between two confirmed scales. The new tip
/// starts at the prior reading's height, even while a peak enters or exits.
struct NetworkPlotMotion {
    typealias Vector = Double
    var vector: Vector

    init(_ frame: NetworkTrafficFrame) { vector = frame.now }

    func point(_ sample: NetworkTrafficFrame.Reading, incoming: Bool, frame: NetworkTrafficFrame,
               cursor: ReadingEdge, plot: CGRect) -> CGPoint {
        let time = cursor.time(at: vector)
        var point = frame.point(sample, incoming: incoming, edge: time, plot: plot)
        guard time < frame.now, let prior = frame.samples.dropLast().last else { return point }
        let old = sample.end == frame.now ? prior : sample
        let fraction = frame.previousScale.fraction(incoming ? old.down : old.up)
        point.y = cursor.reveal(point.y, from: plot.maxY - plot.height * fraction, at: time)
        return point
    }
}

/// A monotone cubic through the recorded coordinates. A local maximum or
/// a level pair has horizontal tangents. There are no overshoots or new
/// extrema, including when sample times are uneven.
enum NetworkTrace {
    /// One slope for each point.
    static func tangents(_ points: [CGPoint]) -> [CGFloat] {
        guard points.count > 1 else { return points.map { _ in 0 } }
        func slope(_ index: Int) -> CGFloat {
            let a = points[index], b = points[index + 1]
            return b.x > a.x ? (b.y - a.y) / (b.x - a.x) : 0
        }
        return points.indices.map { index in
            if index == 0 { return slope(0) }
            if index == points.count - 1 { return slope(index - 1) }
            let left = slope(index - 1), right = slope(index)
            guard left * right > 0 else { return 0 }
            return 2 * left * right / (left + right)
        }
    }
    static func path(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 1 else { return path }
        let tangents = tangents(points)
        var outgoing = tangents[0]
        for index in 1..<points.count {
            let a = points[index - 1], b = points[index]
            let third = (b.x - a.x) / 3
            let incoming = tangents[index]
            if third > 0 {
                path.addCurve(to: b,
                              control1: CGPoint(x: a.x + third, y: a.y + third * outgoing),
                              control2: CGPoint(x: b.x - third, y: b.y - third * incoming))
            } else if a != b {
                path.addLine(to: b)
            }
            outgoing = incoming
        }
        return path
    }
}

struct NetworkHistory: View, Animatable {
    let frame: NetworkTrafficFrame
    let colors: NetworkColors
    let compact: Bool
    let cursor: ReadingEdge
    private let active: Bool
    private let runs: [(points: [NetworkTrafficFrame.Reading], idle: Bool)]
    var motion: NetworkPlotMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var apart

    init(frame: NetworkTrafficFrame, colors: NetworkColors, compact: Bool,
         cursor: ReadingEdge, motion: NetworkPlotMotion) {
        self.frame = frame
        self.colors = colors
        self.compact = compact
        self.cursor = cursor
        self.motion = motion
        // Segments and their status belong to a reading, not the display clock.
        active = frame.hasActivity
        runs = frame.runs.map { ($0, $0.allSatisfy { $0.peak == 0 }) }
    }

    var animatableData: NetworkPlotMotion.Vector {
        get { motion.vector }
        set { motion.vector = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let plot = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
            if active {
                for i in 1...3 {
                    let x = plot.minX + plot.width * CGFloat(i) / 4
                    var line = Path()
                    line.move(to: .init(x: x, y: 0))
                    line.addLine(to: .init(x: x, y: plot.maxY))
                    context.stroke(line, with: .color(colors.text.opacity(0.14)),
                                   style: .init(lineWidth: 1, dash: [1, 4]))
                }
            }
            if let knee = NetworkForm.knee(frame.scale, plot: plot) {
                context.stroke(knee.line, with: .color(colors.text.opacity(0.3)), style: .init(lineWidth: 1, dash: [3, 3]))
                context.stroke(knee.cut, with: .color(colors.text.opacity(0.75)), style: .init(lineWidth: NetworkForm.rim, lineCap: .round))
            }
            for (run, idle) in runs {
                for incoming in [true, false] where incoming || !idle {
                    let points = run.map {
                        motion.point($0, incoming: incoming, frame: frame, cursor: cursor, plot: plot)
                    }
                    guard let first = points.first, let last = points.last else { continue }
                    let color = idle ? colors.secondary.opacity(0.7) : (incoming ? colors.down : colors.up)
                    let width = NetworkForm.width(incoming: incoming, idle: idle, compact: compact)
                    if points.count == 1 {
                        let dot = CGRect(x: last.x - width / 2, y: last.y - width / 2, width: width, height: width)
                        context.fill(Path(ellipseIn: dot), with: .color(color))
                        continue
                    }
                    let path = NetworkTrace.path(points)
                    if incoming, points.contains(where: { plot.maxY - $0.y > 1 }) {
                        var fill = path
                        fill.addLine(to: .init(x: last.x, y: plot.maxY))
                        fill.addLine(to: .init(x: first.x, y: plot.maxY))
                        fill.closeSubpath()
                        let fade = Gradient(colors: [color.opacity(NetworkForm.fill), color.opacity(0.01)])
                        context.fill(fill, with: .linearGradient(fade, startPoint: .zero, endPoint: .init(x: 0, y: plot.maxY)))
                    }
                    context.stroke(path, with: .color(color),
                                   style: .init(lineWidth: width, lineCap: .round, lineJoin: .round,
                                                dash: incoming || idle || !apart ? [] : [5, 4]))
                    if plot.maxY - last.y >= 3 && run.last?.end == frame.now {
                        NetworkForm.mark(context, at: last, incoming: incoming, color: color, core: colors.background)
                    }
                }
            }
        }
    }
}

extension NetworkTrafficFrame {
    /// No display clock is scheduled between observations. Each new interval
    /// scrolls smoothly across most of its measured duration.
    func revealDuration(live: Bool, reduced: Bool) -> TimeInterval? {
        guard live, !reduced, let from = historyEdge.previous else { return nil }
        return min(1, (now - from) * 0.94)
    }

    var historyEdge: ReadingEdge {
        let previous = samples.dropLast().last
        guard let last, last.end == now, let previous, last.follows(previous), hasActivity else {
            return .init(now: now, previous: nil)
        }
        return .init(now: now, previous: previous.end)
    }

    /// Separate subpaths preserve gaps for both stroke and gradient. Treat
    /// coincident zeroes as one neutral line even if a peak is still visible.
    var runs: [[Reading]] {
        var segments: [[Reading]] = []
        var quiet = true
        for sample in samples {
            if let previous = segments.last?.last, sample.follows(previous) {
                let count = segments.count
                let idle = sample.peak == 0
                if previous.peak == 0 && quiet != idle && segments[count - 1].count > 1 {
                    segments.append([previous, sample])
                    quiet = idle
                } else {
                    segments[count - 1].append(sample)
                    quiet = quiet && idle
                }
            } else {
                segments.append([sample])
                quiet = sample.peak == 0
            }
        }
        return segments
    }

    func point(_ sample: Reading, incoming: Bool, edge: TimeInterval, plot: CGRect) -> CGPoint {
        let age = min(window, max(0, edge - sample.end))
        let height = plot.height * scale.fraction(incoming ? sample.down : sample.up)
        return .init(x: plot.maxX - plot.width * age / window, y: plot.maxY - height)
    }
}
