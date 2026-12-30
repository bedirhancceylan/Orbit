import SwiftUI

enum NetworkTrafficStyle {
    case ink, compact, tool
    var size: CGSize {
        switch self {
        case .ink: return .init(width: 320, height: 168)
        case .compact: return .init(width: 252, height: 118)
        case .tool: return .init(width: 324, height: 124) // Leave room for the existing local address.
        }
    }
    var inset: CGFloat { self == .ink ? 18 : self == .compact ? 13 : 7 }
    var graphHeight: CGFloat { self == .ink ? 66 : self == .compact ? 42 : 54 }
}

private struct NetworkColors {
    let light: Bool
    var down: Color { InkColor.hex(light ? 0x006D72 : 0x65E7E1) }
    var up: Color { InkColor.hex(light ? 0x6B42B9 : 0xC0A8FF) }
    var text: Color { InkColor.hex(light ? 0x151920 : 0xF7F9FC) }
    var secondary: Color { InkColor.hex(light ? 0x505969 : 0xBBC2CF) }
    var background: Color { InkColor.hex(light ? 0xF5F6F8 : 0x090B10) }
}

struct NetworkTrafficFace: View {
    let frame: NetworkTrafficFrame
    let style: NetworkTrafficStyle
    var interactive = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var solid
    @State private var showing = false

    private var colors: NetworkColors { .init(light: style != .ink && scheme == .light) }
    private var compact: Bool { style == .compact }
    private var measuring: String { orbitText("Ölçülüyor…", "Measuring…") }
    private var error: String {
        frame.status == .disconnected ? orbitText("Etkin ağ yok", "No active network") :
            orbitText("Ölçülemedi", "Reading unavailable")
    }
    private var rates: NetworkRatePair { .init(frame.last, bits: style == .ink) }
    private var label: String {
        guard frame.last != nil else { return frame.status == .warming ? measuring : error }
        let pair = rates
        return orbitText("Alınan", "Received") + " \(pair.down.number) \(pair.down.unit), " +
            orbitText("Gönderilen", "Sent") + " \(pair.up.number) \(pair.up.unit)"
    }

    var body: some View {
        if interactive && frame.hasHistory {
            Button { showing.toggle() } label: { content.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(label)
                .accessibilityHint(orbitText("Son 30 saniyenin ayrıntılarını göster", "Show details for the last 30 seconds"))
                .popover(isPresented: $showing) {
                    NetworkTrafficDetail(frame: frame, bits: style == .ink)
                }
                .onDisappear { showing = false }
        } else {
            content.accessibilityElement(children: .ignore).accessibilityLabel(label)
        }
    }

    private var content: some View {
        VStack(spacing: style == .ink ? 11 : 8) {
            if frame.status == .warming {
                Text(measuring).font(.system(size: compact ? 17 : 20, weight: .medium))
                    .frame(height: frame.hasHistory ? (style == .ink ? 57 : 46) : nil)
            } else {
                let pair = rates
                HStack(spacing: compact ? 10 : 16) {
                    column(pair.down, incoming: true)
                    column(pair.up, incoming: false)
                }
            }
            if frame.hasHistory {
                let cursor = frame.historyEdge
                NetworkHistory(frame: frame, colors: colors, compact: compact, cursor: cursor, edge: frame.now)
                    .frame(height: style.graphHeight)
                    .animation(interactive && !reduced && cursor.previous != nil ? .easeOut(duration: 0.18) : nil,
                               value: frame.now)
                    .accessibilityHidden(true)
            } else if frame.status == .disconnected || frame.status == .unavailable {
                Text(error).font(.system(size: 13, weight: .medium)).foregroundStyle(colors.secondary)
            }
        }
        .foregroundStyle(colors.text)
        .padding(.horizontal, style.inset)
        .frame(width: style.size.width, height: style.size.height)
        .background(style == .ink || solid ? colors.background : Color.clear)
    }

    private func column(_ rate: MeterReadings.Rate, incoming: Bool) -> some View {
        let name = incoming ? orbitText("Alınan", "Received") : orbitText("Gönderilen", "Sent")
        return VStack(alignment: .leading, spacing: style == .ink ? 3 : 1) {
            HStack(spacing: 5) {
                Image(systemName: incoming ? "arrow.down" : "arrow.up").fontWeight(.bold)
                Text(name)
                Path { path in
                    path.move(to: .init(x: 0, y: 3))
                    path.addLine(to: .init(x: 18, y: 3))
                }.stroke(style: .init(lineWidth: 1.7, lineCap: .round, dash: incoming ? [] : [4, 3]))
                    .frame(width: 18, height: 6).padding(.leading, 2)
            }.font(.system(size: compact ? 12 : 13, weight: .semibold))
                .foregroundStyle(incoming ? colors.down : colors.up).lineLimit(1).minimumScaleFactor(0.85)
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
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let summary = frame.summary
        let colors = NetworkColors(light: scheme == .light)
        let top = NetworkRatePair(summary?.peak, bits: bits, detail: true)
        let average = NetworkRatePair(summary?.average, bits: bits, detail: true)
        let bound = NetworkRatePair(.init(end: frame.now, span: 0, down: frame.ceiling, up: 0), bits: bits, detail: true).down
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text(orbitText("Son 30 sn", "Last 30 s")).font(.system(size: 16, weight: .semibold))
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
                Text(orbitText("Ölçek", "Scale"))
                Spacer()
                Text("0 – \(bound.number) \(bound.unit)").monospacedDigit()
            }.font(.system(size: 12)).foregroundStyle(colors.secondary)
        }
        .foregroundStyle(colors.text).lineLimit(1).minimumScaleFactor(0.8)
        .padding(18).frame(width: 320, height: 168)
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

/// Time advances only when a new measurement arrives. The transition moves
/// the window horizontally. It never interpolates rates or rescales the plot.
private struct NetworkHistory: View, Animatable {
    let frame: NetworkTrafficFrame
    let colors: NetworkColors
    let compact: Bool
    let cursor: ReadingEdge
    var edge: TimeInterval
    var animatableData: Double {
        get { edge }
        set { edge = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let plot = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
            let width: CGFloat = compact ? 1.75 : 2
            if frame.hasActivity {
                for i in 1...3 {
                    let x = plot.minX + plot.width * CGFloat(i) / 4
                    var line = Path()
                    line.move(to: .init(x: x, y: 0))
                    line.addLine(to: .init(x: x, y: plot.maxY))
                    context.stroke(line, with: .color(colors.text.opacity(0.14)),
                                   style: .init(lineWidth: 1, dash: [1, 4]))
                }
            }
            for run in frame.runs {
                let idle = run.allSatisfy { $0.peak == 0 }
                for incoming in [true, false] where incoming || !idle {
                    let time = cursor.time(at: edge)
                    var points = run.map {
                        frame.point($0, incoming: incoming, edge: time, plot: plot)
                    }
                    if time < frame.now, run.last?.end == frame.now, points.count > 1 {
                        let i = points.count - 1
                        points[i].y = cursor.reveal(points[i].y, from: points[i - 1].y, at: time)
                    }
                    guard let first = points.first, let last = points.last else { continue }
                    let color = idle ? colors.secondary.opacity(0.7) : (incoming ? colors.down : colors.up)
                    func mark(radius: CGFloat) {
                        let dot = CGRect(x: last.x - radius, y: last.y - radius, width: 2 * radius, height: 2 * radius)
                        context.fill(Path(ellipseIn: dot), with: .color(color))
                    }
                    if points.count == 1 {
                        mark(radius: width / 2)
                        continue
                    }
                    var path = Path()
                    path.move(to: first)
                    for point in points.dropFirst() { path.addLine(to: point) }
                    if points.contains(where: { plot.maxY - $0.y > 1 }) {
                        var fill = path
                        fill.addLine(to: .init(x: last.x, y: plot.maxY))
                        fill.addLine(to: .init(x: first.x, y: plot.maxY))
                        fill.closeSubpath()
                        let fade = Gradient(colors: [color.opacity(0.25), color.opacity(0.01)])
                        context.fill(fill, with: .linearGradient(fade, startPoint: .zero, endPoint: .init(x: 0, y: plot.maxY)))
                    }
                    context.stroke(path, with: .color(color),
                                   style: .init(lineWidth: width, lineCap: .round, lineJoin: .round,
                                                dash: incoming || idle ? [] : [5, 4]))
                    if plot.maxY - last.y >= 3 && run.last?.end == frame.now { mark(radius: 2.8) }
                }
            }
        }
    }
}

extension NetworkTrafficFrame {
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
        for sample in samples {
            if let previous = segments.last?.last, sample.follows(previous) {
                let count = segments.count
                let wasQuiet = segments[count - 1].allSatisfy { $0.peak == 0 }
                if previous.peak == 0 && wasQuiet != (sample.peak == 0) && segments[count - 1].count > 1 {
                    segments.append([previous, sample])
                } else {
                    segments[count - 1].append(sample)
                }
            } else {
                segments.append([sample])
            }
        }
        return segments
    }

    func point(_ sample: Reading, incoming: Bool, edge: TimeInterval, plot: CGRect) -> CGPoint {
        let age = min(Self.seconds, max(0, edge - sample.end))
        let height = plot.height * (incoming ? sample.down : sample.up) / ceiling
        return .init(x: plot.maxX - plot.width * age / Self.seconds, y: plot.maxY - height)
    }
}
