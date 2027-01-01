import SwiftUI

extension PersonalDateModel {
    var riverLight: RiverLight {
        RiverLight(hour: clock.hour ?? 0, minute: clock.minute ?? 0,
                   solarElevation: riverSun?.elevation, hourAngle: riverSun?.angle, night: riverSun?.night)
    }
}

/// The river responds to the sun. The bar and percentage always measure the
/// same elapsed civil day, including clock changes and midnight boundaries.
struct PersonalDayFace: View {
    let date: PersonalDateModel
    let reduced: Bool
    var phase: Double? = nil
    var interactive = false
    /// Somebody saw this card on the desktop. Before that, and in the catalog, its river is painted.
    var seen = false, paused = false

    var body: some View {
        let light = date.riverLight
        ZStack {
            RiverScene(light: light, still: !seen, phase: phase, frozen: reduced, paused: paused)
                .id(light.visitor)
                .transition(.opacity)
                .animation(reduced ? nil : .easeInOut(duration: 0.72), value: light.visitor)
            RiverShade()
            Arriving(ready: seen) { run in words(run) }
        }
        .frame(width: 252, height: 252)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((date.english ? "Day Progress. " : "Günün akışı. ") + date.fullDate)
        .accessibilityValue("\(date.elapsedDay), \(date.remainingText). \(light.description(english: date.english))")
    }

    /// The text over the river, laid out in the points of the card and shown on its sheet.
    private func words(_ run: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(date.weekDay).cardText(.title, .white)
                Spacer(minLength: 0)
                Text(date.shortDate).cardText(.label, .white)
                if interactive { Image(systemName: "chevron.down").font(.system(size: 11, weight: .medium)) }
            }.frame(height: 18)
            Spacer(minLength: 0)
            sentence(run)
            Text(date.remainingText).cardText(.label, .white.opacity(0.85)).padding(.top, 6)
            ClockDayLine(fraction: date.progress, run: run, ground: .white.opacity(0.25), passed: .white)
                .animation(CardLook.travel(reduced: reduced || paused), value: date.progress).padding(.top, 8)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, CardLook.inset).padding(.top, CardLook.inset - 3).padding(.bottom, CardLook.inset)
        .frame(width: WidgetSize.width, height: WidgetSize.width).scaleEffect(1 / WidgetSize.sheetZoom).frame(width: 252, height: 252)
    }
    /// The number is large, the rest of the sentence stands beside it on the same line.
    private func sentence(_ run: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if !date.english { Text("Günün").cardText(.label, .white).padding(.trailing, 6) }
            CardNumber(run: run, value: Double(date.percent), unit: "%", unitFirst: !date.english, color: .white, quiet: .white.opacity(0.85)) { date.format.number($0) }
            Text(date.daySuffix).cardText(.label, .white).padding(.leading, date.english ? 6 : 1)
        }
    }
}
