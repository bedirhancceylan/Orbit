import AppKit
import SwiftUI

/// Now, the next twelve hours and the next days, in three bands.
struct WeatherFace: View {
    let reading: Reading
    let place: ForecastPlace
    let now: Date
    /// Older than an hour. The hour of the reading then stands where "now" was.
    let old: Bool
    var preview = false
    /// Kept for pictures of a chosen hour.
    var chosen: Int?

    private var today: Date? { PlaceDay.today(now, in: reading.zone) }
    private var first: Date? { reading.outlook.first?.day }
    private var fresh: Bool { PlaceDay.fresh(first, today: today) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            current.frame(height: 60)
            if reading.forecastHours.isEmpty {
                // Without hours the days take their place, as many as came.
                VStack(spacing: 0) {
                    ForEach(reading.outlook.indices.prefix(7), id: \.self) { row($0).frame(height: 23) }
                }.padding(.top, 2)
            } else {
                HourTrack(hours: hours, start: old ? reading.observedHour : nil, preview: preview, pinned: chosen).padding(.top, 4)
                Rectangle().fill(WorkInk.track).frame(height: 1).padding(.top, 8)
                HStack(alignment: .top, spacing: 9) {
                    ForEach(reading.outlook.indices.prefix(3), id: \.self) { column($0).frame(width: 90, alignment: .leading) }
                }.padding(.top, 5)
            }
        }.frame(width: 288, alignment: .leading)
    }

    /// The measured temperature and the twelve hours after it.
    private var hours: [PlaceHour] {
        [PlaceHour(hour: reading.observedHour ?? "", value: reading.celsius)] + reading.forecastHours.prefix(12).map { PlaceHour(hour: $0.hour, value: $0.temp) }
    }
    private var night: Bool { !preview && ClockSun(now).elevation(place.latitude, place.longitude) < -0.833 }

    private var current: some View {
        let degrees = PlaceText.degrees(reading.celsius), sky = ForecastLabels.sky(reading.weatherCode)
        let feels = PlaceText.degrees(reading.feels)
        return HStack(spacing: 8) {
            Text(verbatim: degrees).clockType(56, WorkInk.white, minimum: 0.5).workReading(degrees)
                .frame(width: 112, alignment: .leading).help(reading.display().headline)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    SkyIcon(code: reading.weatherCode, night: night).frame(width: 26, height: 22)
                    Text(verbatim: sky).workType(15, WorkInk.white, .semibold, minimum: 0.85)
                }.frame(height: 22)
                Text(verbatim: orbitText("Hissedilen ", "Feels like ") + feels).workType(13, WorkInk.gray, minimum: 0.9).monospacedDigit().frame(height: 17)
                // The range belongs to the first day. After midnight in the city that is yesterday.
                if fresh, let day = reading.outlook.first {
                    HStack(spacing: 12) {
                        extreme("arrow.down", day.low)
                        extreme("arrow.up", day.high)
                    }.frame(height: 17)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reading.display().headline + ", " + sky)
        .accessibilityValue(spoken)
    }
    private var spoken: String {
        let feels = orbitText("hissedilen ", "feels like ") + PlaceText.degrees(reading.feels)
        guard fresh, let day = reading.outlook.first else { return feels }
        return feels + ", " + Self.range(day)
    }
    private func extreme(_ symbol: String, _ value: Double) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(WorkInk.gray)
            Text(verbatim: PlaceText.degrees(value)).workType(13, WorkInk.gray, .semibold).monospacedDigit()
        }
    }

    // MARK: Days

    private func name(_ index: Int) -> String { PlaceDay.name(reading.outlook[index].day, first: first, today: today) }

    private func column(_ index: Int) -> some View {
        let day = reading.outlook[index]
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: name(index)).workType(12, WorkInk.gray, minimum: 0.92).frame(height: 16)
            HStack(spacing: 6) {
                Text(verbatim: PlaceText.degrees(day.high)).foregroundStyle(WorkInk.white).fontWeight(.semibold)
                Text(verbatim: PlaceText.degrees(day.low)).foregroundStyle(WorkInk.gray).fontWeight(.medium)
            }.font(.system(size: 15)).monospacedDigit().lineLimit(1).frame(height: 20)
            rain(day.rain).frame(height: 16)
        }.accessibilityElement(children: .ignore).accessibilityLabel(name(index)).accessibilityValue(Self.spoken(day))
    }
    private func row(_ index: Int) -> some View {
        let day = reading.outlook[index]
        return HStack(spacing: 0) {
            Text(verbatim: name(index)).workType(13, WorkInk.white).frame(width: 102, alignment: .leading)
            rain(day.rain).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                Text(verbatim: PlaceText.degrees(day.low)).workType(13, WorkInk.gray)
                Text(verbatim: PlaceText.degrees(day.high)).workType(13, WorkInk.white, .semibold)
            }.monospacedDigit()
        }.accessibilityElement(children: .ignore).accessibilityLabel(name(index)).accessibilityValue(Self.spoken(day))
    }
    @ViewBuilder private func rain(_ chance: Double?) -> some View {
        if let chance {
            HStack(spacing: 5) {
                Image(systemName: "drop.fill").font(.system(size: 10)).foregroundStyle(WorkInk.ice)
                Text(verbatim: Self.rain(chance)).workType(12, WorkInk.white, minimum: 0.92).monospacedDigit()
            }.help(orbitText("Gün içindeki en yüksek yağış olasılığı", "Highest chance of rain during the day"))
        } else {
            Text(verbatim: "–").workType(12, WorkInk.gray)
        }
    }
    private static func rain(_ chance: Double) -> String { OrbitFormat.current.percent(chance) + orbitText(" yağış", " rain") }

    static func range(_ day: DayOutlook) -> String {
        let low = PlaceText.degrees(day.low).dropLast(), high = PlaceText.degrees(day.high).dropLast()
        return orbitText("en düşük \(low), en yüksek \(high) derece", "low \(low), high \(high) degrees")
    }
    static func spoken(_ day: DayOutlook) -> String {
        range(day) + (day.rain.map { ", " + rain($0) } ?? "")
    }
}

/// The curve of the next twelve hours. The pointer, a click or the arrow keys
/// pick one of them. A drag still moves the card.
private struct HourTrack: View {
    static let height: CGFloat = 92
    let hours: [PlaceHour]
    /// The hour of an old reading, which is no longer "now".
    let start: String?
    let preview: Bool
    @State private var over: Int?
    @State private var pinned: Int?
    /// Only the keyboard brings the ring. A panel gives its first control the focus by itself.
    @State private var ring = false
    @FocusState private var focused: Bool
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(hours: [PlaceHour], start: String?, preview: Bool, pinned: Int? = nil) {
        self.hours = hours
        self.start = start
        self.preview = preview
        _pinned = State(initialValue: pinned)
    }
    private var plot: HourPlot { HourPlot(hours.map(\.value), left: 16, step: 256 / 12, top: 32, bottom: 64, floor: 74, span: 4) }
    private var picked: Int? { [over, pinned].compactMap(\.self).first { hours.indices.contains($0) } }

    var body: some View {
        if preview { drawing } else { live }
    }

    private var live: some View {
        drawing.contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { tap in
                let hour = plot.nearest(tap.location.x)
                pinned = pinned == hour ? nil : hour
            })
            .onContinuousHover { phase in
                if case .active(let point) = phase { over = plot.nearest(point.x) } else { over = nil }
            }
            .focusable(true, interactions: .edit).focusEffectDisabled().focused($focused).takesKeys($focused)
            .keyboardMark($ring, focused: focused)
            .onKeyPress(keys: [.leftArrow, .rightArrow, .home, .end]) { press in
                switch press.key {
                case .home: pin(0)
                case .end: pin(hours.count - 1)
                case .leftArrow: pin((picked ?? 0) - 1)
                default: pin((picked ?? 0) + 1)
                }
                return .handled
            }
            .onKeyPress(.escape) {
                guard pinned != nil else { return .ignored }
                pinned = nil
                return .handled
            }
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2).opacity(ring ? 1 : 0).allowsHitTesting(false) }
            .onChange(of: hours) { _, _ in pinned = nil }
            .accessibilityElement()
            .accessibilityLabel(orbitText("Önümüzdeki 12 saat", "Next 12 hours"))
            .accessibilityValue(spoken(picked ?? 0))
            .accessibilityAdjustableAction { way in pin((picked ?? 0) + (way == .increment ? 1 : -1)) }
    }
    private func pin(_ hour: Int) {
        over = nil
        pinned = min(hours.count - 1, max(0, hour))
        ring = focused
    }

    private var drawing: some View {
        let plot = self.plot, picked = self.picked
        return ZStack(alignment: .topLeading) {
            HourCurve(plot: plot, lineWidth: 2, fill: 0, ink: WorkInk.gray).id(hours.map(\.value)).transition(.opacity)
            if let picked {
                let top = plot.points[picked]?.y ?? 48
                Rectangle().fill(WorkInk.white.opacity(0.35)).frame(width: 1, height: plot.floor - top).position(x: plot.x(picked), y: (top + plot.floor) / 2)
            }
            ForEach(Array(stride(from: 0, to: hours.count, by: 3)), id: \.self) { hour in
                let distance = picked.map { abs(plot.x($0) - plot.x(hour)) }
                mark(hour, plot, strong: false).opacity(distance.map { $0 < 30 ? 0 : 0.35 } ?? 1)
            }.animation(still || reduced ? nil : .easeOut(duration: 0.12), value: picked == nil)
            if let picked { mark(picked, plot, strong: true) }
        }
        .frame(width: 288, height: Self.height).workChange(plot)
    }
    /// The degrees above the line and the hour below it.
    @ViewBuilder private func mark(_ hour: Int, _ plot: HourPlot, strong: Bool) -> some View {
        let x = plot.x(hour), point = plot.points[hour], inside = min(260, max(28, x))
        // Only now and a picked hour have a mark. An old reading has no now.
        if let point, strong || hour == 0 {
            if !strong { Rectangle().fill(WorkInk.white.opacity(0.35)).frame(width: 1, height: plot.floor - point.y).position(x: x, y: (point.y + plot.floor) / 2) }
            Circle().fill(hour == 0 && start == nil ? WorkInk.mint : strong ? WorkInk.white : WorkInk.gray).frame(width: 8, height: 8).position(point)
        }
        Text(verbatim: PlaceText.degrees(hours[hour].value)).workType(13, WorkInk.white, .semibold).monospacedDigit().fixedSize()
            .position(x: strong ? inside : x, y: (point?.y ?? 62) - 14)
        // The hour of an old reading is too long to stand in the middle below the first point.
        Text(verbatim: name(hour)).workType(11, strong ? WorkInk.white : WorkInk.gray).monospacedDigit().fixedSize()
            .position(x: strong || (hour == 0 && start != nil) ? inside : x, y: 84)
    }
    private func name(_ hour: Int) -> String {
        guard hour == 0 else { return PlaceText.hour(hours[hour].hour) }
        return start.map { PlaceText.hour($0) } ?? orbitText("Şimdi", "Now")
    }
    private func spoken(_ hour: Int) -> String {
        guard hours.indices.contains(hour) else { return "" }
        guard hours[hour].value != nil else { return name(hour) + ", " + orbitText("değer yok", "no value") }
        return name(hour) + ", " + PlaceText.degrees(hours[hour].value).dropLast() + orbitText(" derece", " degrees")
    }
}

/// The sky in the colours of the card, so a cloud is also seen on a light one.
private struct SkyIcon: View {
    let code: Int?
    let night: Bool

    private var symbol: String {
        switch code ?? -1 {
        case 0: return night ? "moon.stars.fill" : "sun.max.fill"
        case 1...2: return night ? "cloud.moon.fill" : "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        case 51...67, 80...82: return "cloud.rain.fill"
        default: return "cloud"
        }
    }
    var body: some View {
        let sun = code == 0, few = code == 1 || code == 2
        Image(systemName: symbol).resizable().scaledToFit().symbolRenderingMode(.palette)
            .foregroundStyle(sun ? WorkInk.gold : WorkInk.white, few || sun ? WorkInk.gold : WorkInk.ice, WorkInk.gold)
            .accessibilityHidden(true)
    }
}
