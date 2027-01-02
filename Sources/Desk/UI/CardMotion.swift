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

/// Remembers, for as long as a card lies on the desktop, when it arrived. The readings of a covered card go away and
/// come back with new views, and those must not arrive again.
@MainActor final class ArrivalMemory {
    private var began: TimeInterval?
    private var interrupted = false
    /// The first part that asks begins the arrival. Another part of the same card still joins it, a later one stands still.
    func joins(at now: TimeInterval) -> Bool {
        if began == nil { began = now }
        return !over(at: now)
    }
    /// Hiding a card during the wave ends it. A card hidden before its first reading can still arrive.
    func conceal() { interrupted = began != nil }
    func over(at now: TimeInterval) -> Bool { interrupted || (began.map { now - $0 > CardArrival.length } ?? false) }
}

extension EnvironmentValues {
    @Entry var cardArrival: ArrivalMemory?
}

/// Lets a card arrive once, with its first data. A refresh, a cover that goes away and another value never repeat it.
/// Examples and pictures stand still at the end of it. With less motion the card only fades in.
struct Arriving<Content: View>: View {
    let ready: Bool
    @ViewBuilder let content: (Double) -> Content
    @State private var arrived = false
    @Environment(\.cardArrival) private var memory
    @Environment(\.cardIsLive) private var live
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let done = arrived || !live || memory?.over(at: EndlessMotion.moment.media) == true
        content(done || reduced ? 1 : 0)
            .opacity(reduced && ready && !done ? 0 : 1)
            .onChange(of: ready, initial: true) { _, ready in
                guard ready, live, !arrived else { return }
                let joins = memory?.joins(at: EndlessMotion.moment.media) ?? true
                withAnimation(joins ? .linear(duration: reduced ? CardLook.Pace.press.rawValue : CardArrival.length) : nil) { arrived = true }
            }
    }
}

/// One part of a card that comes with the wave: it appears and rises a little. The lead is the first part.
private struct PartArrival: ViewModifier, Animatable {
    var run: Double
    let index: Int
    let count: Int
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    func body(content: Content) -> some View {
        let share = CardArrival.share(run, index, of: count)
        content.opacity(share).offset(y: 8 * (1 - share))
    }
}

extension View {
    /// `run` is the one of `Arriving`, so examples and pictures show the end.
    func arrives(_ run: Double, _ index: Int, of count: Int) -> some View {
        modifier(PartArrival(run: run, index: index, count: count))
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
                RollingDigits(text: text(value), height: size, down: way.falls(value), still: reduced).transition(.identity)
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
    /// Dims what cannot be pressed now.
    var dims = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.97 : 1)
            .opacity(dims && !enabled ? 0.42 : configuration.isPressed && reduced ? 0.74 : 1)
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
