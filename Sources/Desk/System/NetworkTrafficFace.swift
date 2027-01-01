import SwiftUI

enum NetworkTrafficStyle {
    /// The black card counts in bits. The one in bytes follows the material of the other cards.
    case ink, bytes
}

struct NetworkColors {
    let light: Bool
    private var p: SystemPalette { .init(light ? .light : .dark) }
    var down: Color { p.mint }
    var up: Color { p.trace }
    /// The value of now on the sent line.
    var upMark: Color { p.lilac }
    var text: Color { p.text }
    var secondary: Color { p.sub }
    var background: Color { InkColor.hex(light ? 0xF5F6F8 : CardLook.ground) }
    func trace(mirrored: Bool, apart: Bool) -> NetworkTraceLayers.Look {
        .init(down: NSColor(down), up: NSColor(up), upMark: NSColor(upMark), idle: NSColor(secondary).withAlphaComponent(0.7),
              core: NSColor(background), ink: NSColor(text), mirrored: mirrored, apart: apart)
    }
}

/// What tells the two ways apart besides their colours, on a grey screen and for people who see both hues alike.
/// On a mirrored chart it is the side: received stands above the line of zero and sent hangs below it, on one scale.
/// On the low chart of the tool both stand on the floor. There received is a heavy line over a fill and ends in a disc,
/// sent is a thin line without a fill and ends in a ring. Nothing repeats along a line, so nothing crawls or flickers
/// while it moves.
enum NetworkForm {
    static func width(incoming: Bool, idle: Bool, mirrored: Bool) -> CGFloat {
        if mirrored { return incoming && !idle ? 2 : 1.5 }
        return idle ? 1.75 : incoming ? 2.25 : 1.4
    }
    static let rim: CGFloat = 1.3
    static func radius(mirrored: Bool) -> CGFloat { mirrored ? 4 : 3 }
    /// The strength of the fill at the top of the plot and at its floor.
    static func fill(mirrored: Bool) -> [Double] { mirrored ? [0.16, 0.16] : [0.34, 0.01] }
    /// The plot keeps room for the marks, so none of them leaves the picture. A mirrored one begins at the edge of its card.
    static func plot(_ size: CGSize, mirrored: Bool) -> CGRect {
        mirrored ? CGRect(x: 0, y: 4, width: size.width - 4, height: size.height - 8) : CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
    }

    /// The line of zero.
    static func floor(_ plot: CGRect, mirrored: Bool) -> CGFloat { mirrored ? plot.midY : plot.maxY }
    static func level(_ fraction: Double, incoming: Bool, plot: CGRect, mirrored: Bool) -> CGFloat {
        guard mirrored else { return plot.maxY - plot.height * fraction }
        return plot.midY + (incoming ? -0.5 : 0.5) * plot.height * fraction
    }
    /// A mark so near to zero would hide the line. On the mirrored chart the one of received says where now is.
    static func marked(_ y: CGFloat, incoming: Bool, plot: CGRect, mirrored: Bool) -> Bool {
        mirrored && incoming || abs(floor(plot, mirrored: mirrored) - y) >= 3
    }

    static func mark(_ context: GraphicsContext, at point: CGPoint, incoming: Bool, color: Color, core: Color, mirrored: Bool) {
        func disc(_ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius))
        }
        let radius = radius(mirrored: mirrored)
        context.fill(disc(radius), with: .color(color))
        if !incoming, !mirrored { context.fill(disc(radius - rim), with: .color(core)) }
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

    /// One line of the axis, in the colour of the text.
    struct Rule {
        let path: Path, opacity: Double
        var width: CGFloat = 1, dash: [CGFloat] = [], round = false
    }
    /// Everything that stands still behind the trace.
    static func axis(_ frame: NetworkTrafficFrame, plot: CGRect, mirrored: Bool) -> [Rule] {
        var rules: [Rule] = []
        if mirrored {
            func level(_ y: CGFloat) -> Path {
                let y = y.rounded(.down) + 0.5
                return Path { $0.move(to: .init(x: plot.minX, y: y)); $0.addLine(to: .init(x: plot.maxX, y: y)) }
            }
            rules.append(.init(path: level(plot.midY), opacity: 0.1))
            if let knee = frame.scale.knee {
                // The same height on both sides. What goes beyond it is compressed.
                for incoming in [true, false] {
                    rules.append(.init(path: level(Self.level(frame.scale.fraction(knee), incoming: incoming, plot: plot, mirrored: true)), opacity: 0.16))
                }
            }
            // The mark of now, the same as in every chart.
            rules.append(.init(path: Path { $0.move(to: .init(x: plot.maxX, y: plot.minY - 4)); $0.addLine(to: .init(x: plot.maxX, y: plot.maxY + 4)) }, opacity: 0.35))
            return rules
        }
        if frame.hasActivity {
            let lines = Path { path in
                for i in 1...3 {
                    let x = plot.minX + plot.width * CGFloat(i) / 4
                    path.move(to: .init(x: x, y: 0))
                    path.addLine(to: .init(x: x, y: plot.maxY))
                }
            }
            rules.append(.init(path: lines, opacity: 0.14, dash: [1, 4]))
        }
        if let knee = knee(frame.scale, plot: plot) {
            rules.append(.init(path: knee.line, opacity: 0.3, dash: [3, 3]))
            rules.append(.init(path: knee.cut, opacity: 0.75, width: rim, round: true))
        }
        return rules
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
    let incoming: Bool, colors: NetworkColors
    @Environment(\.accessibilityDifferentiateWithoutColor) private var apart

    var body: some View {
        Canvas { context, size in
            let end = CGPoint(x: size.width - NetworkForm.radius(mirrored: false), y: size.height / 2), color = incoming ? colors.down : colors.up
            let width = NetworkForm.width(incoming: incoming, idle: false, mirrored: false)
            var line = Path()
            line.move(to: .init(x: width / 2, y: end.y))
            line.addLine(to: end)
            context.stroke(line, with: .color(color), style: .init(lineWidth: width, lineCap: .round, dash: incoming || !apart ? [] : [4, 3]))
            NetworkForm.mark(context, at: end, incoming: incoming, color: color, core: colors.background, mirrored: false)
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
    nonisolated static let graph: CGFloat = 68

    /// Examples always show the same thirty seconds.
    private var shown: NetworkTrafficFrame { interactive && minute ? frame.extended : frame }
    private var bits: Bool { style == .ink }
    private var colors: NetworkColors { .init(light: style != .ink && scheme == .light) }
    /// Without a value of now the card says why.
    private var state: String {
        switch frame.status {
        case .warming: orbitText("Ölçülüyor…", "Measuring…")
        case .disconnected: orbitText("Etkin ağ yok", "No active network")
        default: orbitText("Ölçülemedi", "Reading unavailable")
        }
    }
    private func label(_ pair: NetworkRatePair) -> String {
        guard frame.last != nil else { return state }
        return orbitText("Alınan", "Received") + " \(pair.down.number) \(pair.down.unit), " +
            orbitText("Gönderilen", "Sent") + " \(pair.up.number) \(pair.up.unit)"
    }

    var body: some View {
        let pair = NetworkRatePair(frame.last, bits: bits)
        let shown = self.shown
        Group {
            if interactive && frame.hasHistoryInEitherWindow {
                Button { showing.toggle() } label: { content(pair, shown).contentShape(Rectangle()) }
                    .buttonStyle(CardPress())
                    .help(Self.hint(shown, bits: bits))
                    .accessibilityLabel(label(pair))
                    .accessibilityHint(orbitText("Son 30 veya 60 saniyenin ayrıntılarını göster", "Show details for the last 30 or 60 seconds"))
                    .popover(isPresented: $showing) {
                        NetworkTrafficDetail(frame: shown, bits: bits, minute: $minute)
                    }
                    .onDisappear { showing = false }
            } else {
                content(pair, shown).accessibilityElement(children: .ignore).accessibilityLabel(label(pair))
            }
        }.frame(width: WidgetSize.width, height: WidgetSize.wide.height)
            .background(style == .ink || solid ? colors.background : Color.clear)
    }

    private func content(_ pair: NetworkRatePair, _ shown: NetworkTrafficFrame) -> some View {
        Arriving(ready: frame.status != .warming) { run in
            VStack(spacing: 0) {
                if let last = frame.last {
                    HStack(alignment: .top, spacing: 8) {
                        column(pair, last.down, incoming: true, run)
                        column(pair, last.up, incoming: false, run)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(orbitText("Ağ", "Network")).cardText(.label, colors.secondary)
                        Text(state).cardText(.title, colors.text).frame(height: 28)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                Spacer(minLength: 0)
                if shown.hasHistory {
                    NetworkTraceView(shown: shown, colors: colors, mirrored: true, moving: interactive && !reduced, grown: run > 0)
                        .frame(height: Self.graph).accessibilityHidden(true)
                }
            }.cardInset()
        }
    }

    private func column(_ pair: NetworkRatePair, _ value: Double, incoming: Bool, _ run: Double) -> some View {
        let rate = incoming ? pair.down : pair.up
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                // The arrow has the colour of its half.
                Image(systemName: incoming ? "arrow.down" : "arrow.up").font(.system(size: 11, weight: .semibold)).foregroundStyle(incoming ? colors.down : colors.upMark)
                Text(incoming ? orbitText("Alınan", "Received") : orbitText("Gönderilen", "Sent")).cardText(.label, colors.secondary)
            }
            CardNumber(run: run, value: value, unit: rate.unit, role: .figure, color: colors.text, quiet: colors.secondary) { $0 == value ? rate.number : pair.number($0) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What the chart does not write on itself: its time, the way out, the highest speed and its scale.
    static func hint(_ frame: NetworkTrafficFrame, bits: Bool) -> String {
        let top = NetworkRatePair(.init(end: frame.now, span: 0, down: frame.ceiling, up: 0), bits: bits).down, seconds = Int(frame.window)
        var lines = [[orbitText("Son \(seconds) sn", "Last \(seconds) s"), note(frame, bits: bits)].compactMap(\.self).joined(separator: " · ")]
        if frame.hasActivity {
            lines.append(orbitText("İki yön aynı ölçekte, en çok ", "Both ways on one scale, up to ") + top.number + " " + top.unit)
        }
        if frame.scale.knee != nil {
            lines.append(orbitText("Dış çizgilerin ötesindeki tepeler sıkıştırıldı", "Peaks beyond the outer lines are compressed"))
        }
        return lines.joined(separator: "\n")
    }
    /// The way out and the highest measured speed.
    static func note(_ frame: NetworkTrafficFrame, bits: Bool = true) -> String? {
        var parts: [String] = []
        if frame.last != nil, let link = frame.link?.label { parts.append(link) }
        if let peak = frame.summary?.peak, peak.peak > 0 {
            let top = NetworkRatePair(.init(end: 0, span: 0, down: peak.peak, up: 0), bits: bits).down
            parts.append(orbitText("Tepe ", "Peak ") + top.number + " " + top.unit)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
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
                if summary == nil {
                    Text(orbitText("Bu aralıkta ölçüm yok", "No readings in this period"))
                } else {
                    Text(frame.scale.knee == nil ? orbitText("Ölçek", "Scale") :
                         orbitText("Zirveler sıkıştırıldı", "Peaks compressed"))
                    Spacer()
                    Text("0 – \(bound.number) \(bound.unit)").monospacedDigit()
                }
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
               cursor: ReadingEdge, plot: CGRect, mirrored: Bool = false) -> CGPoint {
        let time = cursor.time(at: vector)
        var point = frame.point(sample, incoming: incoming, edge: time, plot: plot, mirrored: mirrored)
        guard time < frame.now, let prior = frame.samples.dropLast().last else { return point }
        let old = sample.end == frame.now ? prior : sample
        let fraction = frame.previousScale.fraction(incoming ? old.down : old.up)
        point.y = cursor.reveal(point.y, from: NetworkForm.level(fraction, incoming: incoming, plot: plot, mirrored: mirrored), at: time)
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
    let mirrored: Bool
    let cursor: ReadingEdge
    private let runs: [(points: [NetworkTrafficFrame.Reading], idle: Bool)]
    var motion: NetworkPlotMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var apart

    init(frame: NetworkTrafficFrame, colors: NetworkColors, mirrored: Bool,
         cursor: ReadingEdge, motion: NetworkPlotMotion) {
        self.frame = frame
        self.colors = colors
        self.mirrored = mirrored
        self.cursor = cursor
        self.motion = motion
        // Segments and their status belong to a reading, not the display clock.
        runs = frame.runs.map { ($0, $0.allSatisfy { $0.peak == 0 }) }
    }

    var animatableData: NetworkPlotMotion.Vector {
        get { motion.vector }
        set { motion.vector = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let plot = NetworkForm.plot(size, mirrored: mirrored), floor = NetworkForm.floor(plot, mirrored: mirrored)
            for rule in NetworkForm.axis(frame, plot: plot, mirrored: mirrored) {
                context.stroke(rule.path, with: .color(colors.text.opacity(rule.opacity)),
                               style: .init(lineWidth: rule.width, lineCap: rule.round ? .round : .butt, dash: rule.dash))
            }
            for (run, idle) in runs {
                for incoming in [true, false] where incoming || !idle {
                    let points = run.map {
                        motion.point($0, incoming: incoming, frame: frame, cursor: cursor, plot: plot, mirrored: mirrored)
                    }
                    guard let first = points.first, let last = points.last else { continue }
                    let color = idle ? colors.secondary.opacity(0.7) : (incoming ? colors.down : colors.up)
                    let width = NetworkForm.width(incoming: incoming, idle: idle, mirrored: mirrored)
                    if points.count == 1 {
                        let dot = CGRect(x: last.x - width / 2, y: last.y - width / 2, width: width, height: width)
                        context.fill(Path(ellipseIn: dot), with: .color(color))
                        continue
                    }
                    let path = NetworkTrace.path(points)
                    if incoming, points.contains(where: { floor - $0.y > 1 }) {
                        var fill = path
                        fill.addLine(to: .init(x: last.x, y: floor))
                        fill.addLine(to: .init(x: first.x, y: floor))
                        fill.closeSubpath()
                        let fade = Gradient(colors: NetworkForm.fill(mirrored: mirrored).map { color.opacity($0) })
                        context.fill(fill, with: .linearGradient(fade, startPoint: .zero, endPoint: .init(x: 0, y: plot.maxY)))
                    }
                    context.stroke(path, with: .color(color),
                                   style: .init(lineWidth: width, lineCap: .round, lineJoin: .round,
                                                dash: incoming || idle || !apart || mirrored ? [] : [5, 4]))
                    if run.last?.end == frame.now, NetworkForm.marked(last.y, incoming: incoming, plot: plot, mirrored: mirrored) {
                        NetworkForm.mark(context, at: last, incoming: incoming, color: mirrored && !incoming ? colors.upMark : color, core: colors.background, mirrored: mirrored)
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

    func point(_ sample: Reading, incoming: Bool, edge: TimeInterval, plot: CGRect, mirrored: Bool = false) -> CGPoint {
        let age = min(window, max(0, edge - sample.end))
        return .init(x: plot.maxX - plot.width * age / window,
                     y: NetworkForm.level(scale.fraction(incoming ? sample.down : sample.up), incoming: incoming, plot: plot, mirrored: mirrored))
    }
}
