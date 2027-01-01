import SwiftUI

/// The last minute of one reading, in the same way on every system card: a neutral line with the value of now at its
/// end, and under it how long was measured and how high it went.
struct SystemTrend: View {
    let timeline: SensorTimeline
    let key: String
    var mark: Color?
    /// Where the arrival of the card stands.
    var run = 1.0
    @Environment(\.colorScheme) private var scheme

    /// Names the time that was measured, not the width of the chart.
    static func span(_ timeline: SensorTimeline, _ key: String) -> String? {
        let seconds = Double(timeline.measured(key))
        return seconds < 1 ? nil : SystemText.duration(seconds > timeline.window * 0.9 ? timeline.window : seconds)
    }

    var body: some View {
        let p = SystemPalette(scheme), peak = timeline.points.compactMap { $0.values[key] }.max()
        VStack(spacing: 4) {
            HeatTrace(timeline: timeline, key: key, mark: mark ?? p.mint, run: run, band: .init(low: 0, high: 1), zero: 0, pace: 0.18)
            HStack(spacing: 8) {
                if let span = Self.span(timeline, key) { Text(span).cardText(.note, p.faint) }
                Spacer(minLength: 0)
                if let peak { Text(orbitText("En yüksek ", "Peak ") + SystemText.percent(peak)).cardText(.note, p.faint) }
            }.frame(height: 15)
        }
    }
}

/// How full one part of the Mac is. It leads with the name and the number, a neutral bar follows. Amber says that hardly
/// any room is left.
struct SystemShare: View {
    let name: String
    let value: Double?
    var run = 1.0
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = SystemPalette(scheme)
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(name).cardText(.note, p.sub)
                Spacer(minLength: 0)
                Text(SystemText.percent(value)).cardText(.label, p.text, minimum: 1)
            }.frame(height: 16)
            SystemBar(value: value, color: p.load(value), height: 6, run: run)
        }
    }
}
