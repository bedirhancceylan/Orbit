import SwiftUI

struct PersonalDayPanel: View {
    @ObservedObject var tile: Tile
    let date: PersonalDateModel
    let reduced: Bool
    var seen = false, paused = false
    @State private var detail = false

    private var zoneValue: String {
        let zone = date.zoneLabel ?? orbitText("Mac ile aynı", "Same as Mac")
        if !tile.isPreview, let place = tile.desktop?.current.savedPlace, place.isValid {
            return zone + ". " + orbitText("Gün ışığı", "Daylight") + ". " + place.displayName
        }
        return zone + ". " + PersonalDaylight.estimate
    }

    var body: some View {
        PersonalDayFace(date: date, reduced: reduced, interactive: !tile.isPreview, seen: seen, paused: paused)
            .overlay(alignment:.top) {
                if !tile.isPreview {
                    Button { detail = true } label: {
                        Color.clear.frame(width: 252, height: 42).contentShape(Rectangle())
                    }
                    .buttonStyle(RiverZoneButton())
                    .focusEffectDisabled()
                    .onKeyPress(.return) { detail = true; return .handled }
                    .onKeyPress(.space) { detail = true; return .handled }
                    .accessibilityValue(zoneValue)
                    .accessibilityLabel(orbitText("Saat dilimi","Time zone"))
                    .help(orbitText("Saat dilimi","Time zone"))
                    .popover(isPresented:$detail) {
                        VStack(alignment: .leading, spacing: 12) {
                            PersonalSettings(tile: tile, id: .day)
                        }
                        .frame(width: 265).padding(16).lineLimit(nil)
                        .onExitCommand { detail = false }
                    }
                }
            }
            .overlay(alignment:.top) {
                if let city = date.zoneLabel {
                    Text(city).font(.system(size:10.5,weight:.medium))
                        .lineLimit(1).minimumScaleFactor(0.78).frame(maxWidth:125)
                        .padding(.horizontal,7).padding(.vertical,3)
                        .background(.black.opacity(0.73),in:RoundedRectangle(cornerRadius:6,style:.continuous))
                        .frame(maxWidth: .infinity, alignment: date.riverLight.lightX < 126 ? .trailing : .leading)
                        .padding(.horizontal, CardLook.inset / WidgetSize.sheetZoom).padding(.top, 35)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }
}

/// Let the native popover return to its presenting button. Read focus from
/// the button itself so static renders never create a second focus binding.
private struct RiverZoneButton: ButtonStyle {
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.overlay {
            if focused || configuration.isPressed {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white, lineWidth: 2)
                    .padding(.horizontal, 11).padding(.vertical, 5)
                    .allowsHitTesting(false)
            }
        }
    }
}

struct PersonalDaylight: View {
    static var estimate: String {
        orbitText("Işık saat dilimine göre yaklaşık gösteriliyor.",
                  "Lighting is estimated from the card’s local time.")
    }
    @ObservedObject var tile: Tile
    var body: some View {
        if !tile.isPreview, let place = tile.desktop?.current.savedPlace, place.isValid {
            let date = PersonalDateModel(tile:tile,date:.now)
            let events = date.dayReading.daylight(place)
            let zone = date.calendar.timeZone
            let rise = events.rise.map { ClockSolarDisplay.label($0, relativeTo: date.date, zone: zone, twelveHour: date.twelve) }
            let set = events.set.map { ClockSolarDisplay.label($0, relativeTo: date.date, zone: zone, twelveHour: date.twelve) }
            VStack(alignment: .leading, spacing: 7) {
                Text(orbitText("Gün ışığı", "Daylight")).font(.headline)
                Text(place.displayName).font(.callout)
                ViewThatFits(in: .horizontal) {
                    HStack {
                        crossing(rise ?? "—", rise: true)
                        Spacer(minLength: 12)
                        crossing(set ?? "—", rise: false)
                    }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 5) {
                        crossing(rise ?? "—", rise: true)
                        crossing(set ?? "—", rise: false)
                    }
                }
                if let offsets = ClockSolarDisplay.offsets(events.rise, events.set, zone: zone) {
                    Text(offsets).font(.caption).foregroundStyle(.secondary)
                }
                // Only a complete, ordered pair in this civil day defines a duration.
                if let start = events.rise, let end = events.set, end > start {
                    let shown = ClockSolarDisplay(DateInterval(start: start, end: end))
                    HStack {
                        Text(orbitText("Gündüz", "Daylight"))
                        Spacer()
                        Text(date.format.duration(minutes: shown.minutes)).fontWeight(.semibold)
                    }.font(.callout)
                }
            }.monospacedDigit()
        } else {
            Text(Self.estimate).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func crossing(_ time: String, rise: Bool) -> some View {
        let name = rise ? orbitText("Doğuş", "Sunrise") : orbitText("Batış", "Sunset")
        return Label(time, systemImage: rise ? "sunrise" : "sunset")
            .accessibilityLabel(name + " " + time)
    }
}
