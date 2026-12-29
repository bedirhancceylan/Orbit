import SwiftUI

struct PersonalDayPanel: View {
    @ObservedObject var tile: Tile
    let date: PersonalDateModel
    let reduced: Bool
    @State private var detail = false

    var body: some View {
        PersonalDayFace(date:date,reduced:reduced)
            .overlay(alignment:.top) {
                if !tile.isPreview {
                    Button { detail = true } label: {
                        Color.clear.frame(width:252,height:42).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(orbitText("Saat dilimi","Time zone"))
                    .help(orbitText("Saat dilimi","Time zone"))
                    .popover(isPresented:$detail) {
                        PersonalSettings(tile:tile,id:.day).frame(width:265).padding(16).lineLimit(nil)
                    }
                }
            }
            .overlay(alignment:.top) {
                if let city = date.zoneLabel {
                    Text(city).font(.system(size:11,weight:.semibold))
                        .lineLimit(1).minimumScaleFactor(0.78).frame(maxWidth:125)
                        .padding(.horizontal,7).padding(.vertical,3)
                        .background(.black.opacity(0.73),in:Capsule())
                        .padding(.top,37).allowsHitTesting(false)
                }
            }
    }
}

struct PersonalDaylight: View {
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
        }
    }

    private func crossing(_ time: String, rise: Bool) -> some View {
        let name = rise ? orbitText("Doğuş", "Sunrise") : orbitText("Batış", "Sunset")
        return Label(time, systemImage: rise ? "sunrise" : "sunset")
            .accessibilityLabel(name + " " + time)
    }
}
