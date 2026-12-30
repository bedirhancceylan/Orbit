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

    var body: some View {
        let light = date.riverLight
        ZStack {
            RiverScene(light: light, still: reduced, phase: phase)
                .id(light.visitor)
                .transition(.opacity)
                .animation(reduced ? nil : .easeInOut(duration: 0.72), value: light.visitor)
            RiverShade()
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(date.weekDay).font(.system(size: 16, weight: .semibold))
                    Spacer()
                    Text(date.shortDate).font(.system(size: 14, weight: .medium))
                    if interactive {
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                    }
                }.frame(height: 42)
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    if !date.english { Text("Günün").padding(.trailing, 6) }
                    Text(date.percentage)
                        .font(.system(size: 37, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(date.daySuffix).padding(.leading, date.english ? 6 : 0)
                }.font(.system(size: 13, weight: .semibold))
                Text(date.remainingText)
                    .font(.system(size: 14, weight: .medium)).monospacedDigit()
                Capsule().fill(.white.opacity(0.25))
                    .overlay(alignment: .leading) {
                        Capsule().fill(.white).frame(width: 216 * date.progress)
                    }.frame(width: 216, height: 2.5).padding(.top, 8)
            }
            .frame(width: 216).padding(.bottom, 14)
            .lineLimit(1).minimumScaleFactor(0.75)
            .foregroundStyle(.white)
        }
        .frame(width: 252, height: 252)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((date.english ? "Day Progress. " : "Günün akışı. ") + date.fullDate)
        .accessibilityValue("\(date.elapsedDay), \(date.remainingText). \(light.description(english: date.english))")
    }
}

/// Fixed contrast beds. In the wide catalog the labels are farther apart.
struct RiverShade: View {
    var compact = false
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let enhanced = opaque || contrast == .increased
        let ink = Color(red: 0.01, green: 0.03, blue: 0.09)
        LinearGradient(stops: [
            .init(color: ink.opacity(enhanced ? 1 : 0.83), location: 0),
            .init(color: ink.opacity(enhanced ? 0.94 : 0.71), location: compact ? 0.16 : 0.12),
            .init(color: .clear, location: compact ? 0.29 : 0.22),
            .init(color: .clear, location: 0.63),
            .init(color: ink.opacity(enhanced ? 0.98 : 0.83), location: compact ? 0.79 : 0.76),
            .init(color: ink.opacity(0.97), location: 1)
        ], startPoint: .top, endPoint: .bottom)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
