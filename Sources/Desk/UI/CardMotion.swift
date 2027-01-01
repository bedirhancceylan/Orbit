import SwiftUI

/// How a card comes to the desktop: one gesture that runs from 0 to 1 and ends with the last part of its wave.
enum CardArrival {
    static let length = 0.16 + CardLook.Pace.arrive.rawValue
    /// The curve of `CardLook.motion`, for parts that start at different times of the same run.
    private static let curve = UnitCurve.bezier(startControlPoint: .init(x: 0.23, y: 1), endControlPoint: .init(x: 0.32, y: 1))

    /// How far one part has come, from 0 to 1. The lead is the first one.
    static func share(_ run: Double, _ index: Int = 0, of count: Int = 1) -> Double {
        guard run < 1 else { return 1 }
        return curve.value(at: min(1, max(0, (run * length - CardLook.wave(index, of: count)) / CardLook.Pace.arrive.rawValue)))
    }
}

/// Kept by a card that takes its face away while nobody can see it. The next face knows from it that the card has arrived.
final class ArrivalMemory { var done = false }

extension EnvironmentValues {
    @Entry var arrivalMemory: ArrivalMemory? = nil
}

/// Lets a card arrive once, with its first data. A refresh, a cover that goes away and another value never repeat it.
/// Examples, pictures and a card whose motion was paused stand still at the end of it. With less motion the card only
/// fades in.
struct Arriving<Content: View>: View {
    let ready: Bool
    @ViewBuilder let content: (Double) -> Content
    @State private var arrived = false
    @Environment(\.cardIsLive) private var live
    @Environment(\.arrivalMemory) private var memory
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var there: Bool { arrived || memory?.done == true }

    var body: some View {
        content(there || reduced || still || !live ? 1 : 0)
            .opacity(reduced && live && ready && !there ? 0 : 1)
            .onChange(of: ready, initial: true) { _, ready in
                guard ready, live, !there else { return }
                // What a key brought is there at once.
                withAnimation(WorkKeys.pressed ? nil : .linear(duration: reduced ? CardLook.Pace.press.rawValue : CardArrival.length)) { arrived = true }
                memory?.done = true
            }
    }
}

/// The number of a card with its quiet unit on the same line. It counts up while the card arrives. Later only the digits
/// that differ roll on, up for more and down for less.
struct CardNumber: View, Animatable {
    /// Where the arrival of the card stands.
    var run = 1.0
    let value: Double
    var unit = ""
    /// Turkish writes the percent sign in front.
    var unitFirst = false
    var role = CardLook.Role.hero
    var color: Color?
    var quiet: Color?
    let text: (Double) -> String
    @State private var way = Way()
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    /// Remembers the last value, so a new one knows from which side it comes.
    final class Way {
        private var last: Double?
        private var down = false
        func falls(_ value: Double) -> Bool {
            if let last, last != value { down = value < last }
            last = value
            return down
        }
    }

    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    private var size: CGFloat { role == .hero ? 44 : 28 }
    private var small: some View {
        Text(unit).font(.system(size: role == .hero ? 17 : 14, weight: .medium)).tracking(0).foregroundStyle(quiet ?? InkColor.hex(CardLook.quiet))
    }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            if unitFirst, !unit.isEmpty { small }
            if run < 1 {
                Text(text(value * CardArrival.share(run))).transition(.identity)
            } else {
                RollingDigits(text: text(value), height: size, down: way.falls(value), still: reduced || still).transition(.identity)
            }
            if !unitFirst, !unit.isEmpty { small }
        }
        .font(role.font).tracking(role.tracking).monospacedDigit().lineLimit(1).fixedSize()
        .foregroundStyle(color ?? InkColor.hex(role.color))
        // The line of a large number is higher than its digits.
        .frame(height: size)
    }
}

/// Answers a press at once.
struct CardPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.97 : 1).opacity(configuration.isPressed && reduced ? 0.74 : 1)
            .animation(CardLook.motion(.press, reduced: reduced), value: configuration.isPressed)
    }
}

extension View {
    /// The distance to the edge, measured to what is seen. A line of text begins three points below its box and ends
    /// four points above it, a shape fills its own.
    func cardInset(textBelow: Bool = false) -> some View {
        padding(.horizontal, CardLook.inset).padding(.top, CardLook.inset - 3).padding(.bottom, CardLook.inset - (textBelow ? 4 : 0))
    }
}
