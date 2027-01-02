import AppKit
import SwiftUI

/// The verdict on the air first, then five substances with their next day.
struct AirFace: View {
    let reading: Reading
    /// Older than an hour. The hour of the measurement then stands where "now" was.
    let old: Bool
    var preview = false
    @State private var chosen: PollutantSeries.Substance?

    init(reading: Reading, old: Bool, preview: Bool = false, chosen: PollutantSeries.Substance? = nil) {
        self.reading = reading
        self.old = old
        self.preview = preview
        _chosen = State(initialValue: chosen)
    }
    private var clock: String? { reading.observedHour.map { SourceFormatting.clock($0) } }

    var body: some View {
        Arriving(ready: true) { run in card(run) }
            .frame(width: AirScale.room, alignment: .leading)
            .onExitCommand(perform: chosen == nil ? nil : { chosen = nil })
    }
    private func card(_ run: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            verdict(run).frame(height: 44)
            AirScaleBar(index: reading.aqi, run: run).padding(.top, 8)
            HStack(spacing: 6) {
                Text(verbatim: old ? clock ?? "–" : orbitText("Şimdi", "Now"))
                Spacer(minLength: 0)
                Text(orbitText("24 saat sonra", "24 h later"))
            }
            .cardText(.note, WorkInk.gray, minimum: 1)
            .frame(width: AirRow.curve, height: 16).padding(.leading, AirRow.name).padding(.top, 14)
            // Without a single curve there is no time to label. The rows stay where they are.
            .opacity(reading.pollutants.contains { !$0.hours.isEmpty } ? 1 : 0).accessibilityHidden(true)
            VStack(spacing: 0) {
                ForEach(reading.pollutants.indices, id: \.self) { index in
                    let series = reading.pollutants[index]
                    AirRow(series: series, chosen: chosen == series.substance, preview: preview, drawn: AirDraw(run: run, index: index, count: reading.pollutants.count)) {
                        chosen = chosen == series.substance ? nil : series.substance
                    }
                }
            }.padding(.top, 4)
        }
    }

    private func verdict(_ run: Double) -> some View {
        let number = reading.aqi.map { SourceFormatting.number($0, format: .current, digits: 0...0) } ?? "–"
        let word = reading.aqi.map { ForecastLabels.quality(AirScale.word($0)) }
        return HStack(spacing: 12) {
            if let index = reading.aqi {
                CardNumber(run: run, value: index, color: WorkInk.white) { SourceFormatting.number($0, format: .current, digits: 0...0) }
            } else {
                Text(verbatim: number).cardText(.hero, WorkInk.white)
            }
            VStack(alignment: .leading, spacing: 4) {
                if let word { Text(verbatim: word).cardText(.title, AirTone.word(reading.aqi ?? 0)).workReading(word, numeric: false) }
                detail.workChange(chosen)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(orbitText("Avrupa hava kalitesi endeksi", "European air quality index"))
        .accessibilityValue(word.map { [number, $0, clock ?? ""].filter { !$0.isEmpty }.joined(separator: ", ") } ?? orbitText("bilinmiyor", "unknown"))
    }
    /// The hour of the index, or the peak of the chosen substance.
    @ViewBuilder private var detail: some View {
        let index = orbitText("Avrupa AQI", "European AQI")
        if let series = reading.pollutants.first(where: { $0.substance == chosen }) {
            ViewThatFits(in: .horizontal) {
                Text(verbatim: AirWords.peak(series, name: series.substance.name(), old: old))
                Text(verbatim: AirWords.peak(series, name: series.substance.symbol, old: old))
            }.cardText(.note, WorkInk.gray, minimum: 0.92)
        } else {
            Text(verbatim: clock.map { orbitText(index + " · saat " + $0, index + " at " + $0) } ?? index).cardText(.note, WorkInk.gray, minimum: 0.92)
        }
    }
}

/// Sentences about one substance, for the eye and for VoiceOver.
enum AirWords {
    /// The first hour is "now" only while the measurement is not old.
    static func peak(_ series: PollutantSeries, name: String, old: Bool = false, format: OrbitFormat = .current) -> String {
        guard let peak = series.peak else { return name }
        if peak == 0, !old { return name + (format.english ? " · at its peak now" : " · en yüksek şu an") }
        return name + (format.english ? " · peak at " : " · en yüksek ") + SourceFormatting.clock(series.hours[peak].hour, format: format)
    }
    static func spoken(_ series: PollutantSeries, format: OrbitFormat = .current) -> String {
        guard let value = series.value else { return series.substance.name(format) + (format.english ? ", no value" : ", ölçüm yok") }
        let number = PlaceText.amount(value, format: format)
        var parts = [series.substance.name(format)]
        if series.substance == .ultraviolet {
            parts += [number, ForecastLabels.quality(AirScale.ultraviolet(value))]
        } else {
            parts.append(format.english ? number + " micrograms per cubic meter" : "metreküpte " + number + " mikrogram")
        }
        if let peak = series.peak, peak > 0, let top = series.hours[peak].value {
            let hour = SourceFormatting.clock(series.hours[peak].hour, format: format), most = PlaceText.amount(top, format: format)
            parts += format.english ? ["peak " + most + " at " + hour] : ["en yüksek " + most, "saat " + hour]
        }
        return parts.joined(separator: ", ")
    }
}

/// The colours of the index are its own scale. Words need a darker tone on a light card.
enum AirTone {
    private static func ink(_ dark: Int, _ light: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
    static let steps: [Color] = [.rgb(0x56D2CC), .rgb(0x79D978), .rgb(0xF4CE54), .orange, .red]
    private static let words = [ink(0x56D2CC, 0x006D72), ink(0x79D978, 0x2C6E2B), ink(0xF4CE54, 0x7D5C00), ink(0xFF9F0A, 0x9A4B00), ink(0xFF453A, 0xB3261E)]
    static func word(_ index: Double) -> Color { words[AirScale.level(index)] }
}

/// The scale of the index. The mark travels to its value once, and from there to every new one.
private struct AirScaleBar: View, Animatable {
    let index: Double?
    var run: Double
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let level = index.map { AirScale.level($0) }
        HStack(spacing: AirScale.gap) {
            ForEach(AirTone.steps.indices, id: \.self) { step in
                Capsule().fill(AirTone.steps[step]).opacity(step == level ? 1 : 0.33)
            }
        }
        .frame(width: AirScale.room, height: 6)
        .overlay(alignment: .leading) {
            if let place = AirScale.position(index) {
                let start = AirScale.marker / 2, way = start + (place - start) * CGFloat(CardArrival.share(run))
                Circle().fill(WorkInk.black).frame(width: AirScale.marker + 4, height: AirScale.marker + 4)
                    .overlay { Circle().fill(WorkInk.white).frame(width: AirScale.marker, height: AirScale.marker) }
                    .offset(x: way - start - 2)
                    .animation(CardLook.travel(reduced: still || reduced), value: index)
            }
        }
        .workChange(level).accessibilityHidden(true)
    }
}

/// A curve that draws itself from left to right while the card arrives.
private struct AirDraw: Shape {
    var run: Double
    let index: Int, count: Int
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    /// The curve may leave its place by a few points, its first hour too.
    func path(in rect: CGRect) -> Path {
        let share = CGFloat(CardArrival.share(run, index, of: count))
        return Path(CGRect(x: rect.minX - 6, y: rect.minY - 6, width: (rect.width + 12) * share, height: rect.height + 12))
    }
}

/// Name, the next day as a curve and the value. The unit stands in one column with
/// the others. For ultraviolet light the unit is a word.
private struct AirRow: View {
    static let name: CGFloat = 60, curve: CGFloat = 132, height: CGFloat = 26
    let series: PollutantSeries
    let chosen: Bool
    let preview: Bool
    let drawn: AirDraw
    let select: () -> Void
    @State private var over = false

    var body: some View {
        ForecastSelection(preview: preview, action: select) {
            HStack(spacing: 0) {
                Text(verbatim: series.substance.symbol).cardText(.label, WorkInk.white).frame(width: Self.name, alignment: .leading)
                track.frame(width: Self.curve, height: Self.height).clipShape(drawn)
                value.frame(maxWidth: .infinity, alignment: .trailing).padding(.leading, 8)
            }
            .frame(width: AirScale.room, height: Self.height).contentShape(Rectangle())
        }
        .buttonStyle(CardPress(dims: true))
        .background { if chosen { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(WorkInk.ice.opacity(0.12)).padding(.horizontal, -6) } }
        .workHover($over).workChange(chosen)
        .help(AirWords.spoken(series))
        .accessibilityLabel(AirWords.spoken(series)).accessibilityAddTraits(chosen ? .isSelected : [])
    }
    /// Every curve runs from zero to its own largest value of the day.
    @ViewBuilder private var track: some View {
        if !series.hours.isEmpty {
            let plot = HourPlot(fromZero: series.hours.map(\.value), step: Self.curve / 23, height: 17, floor: 22)
            HourCurve(plot: plot, lineWidth: 1.75, fill: 0.13)
                .overlay(alignment: .topLeading) {
                    if let first = plot.points.first ?? nil {
                        Circle().fill(WorkInk.white).frame(width: 6, height: 6).offset(x: first.x - 3, y: first.y - 3)
                    }
                }
        } else { Color.clear }
    }
    @ViewBuilder private var value: some View {
        if let amount = series.value {
            let number = PlaceText.amount(amount)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: number).cardText(.label, WorkInk.white, minimum: 0.85).workReading(number)
                Text(verbatim: series.substance == .ultraviolet ? ForecastLabels.quality(AirScale.ultraviolet(amount)) : "µg/m³")
                    .workType(11, WorkInk.gray, minimum: 1).fixedSize()
            }
        } else {
            Text(verbatim: "–").workType(13, WorkInk.gray)
        }
    }
}
