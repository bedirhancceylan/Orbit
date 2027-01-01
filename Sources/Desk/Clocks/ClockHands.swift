import AppKit
import SwiftUI

/// A hand of the dial. It points up at midnight and turns around the middle of the dial.
struct ClockHand: Equatable {
    let width: CGFloat, length: CGFloat
    /// Seconds of one turn.
    let period: Double
    static let hour = ClockHand(width: 6, length: 34, period: 43_200)
    static let minute = ClockHand(width: 3.5, length: 47, period: 3600)
    static let second = ClockHand(width: 1.4, length: 54, period: 60)
    /// How far it reaches over the middle on the other side.
    static let tail: CGFloat = 8

    /// Seconds since midnight on the clock of this Mac.
    static func time(_ date: Date, fraction: Bool = true) -> Double {
        let parts = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        let hours = parts.hour ?? 0, minutes = 60 * hours + (parts.minute ?? 0), seconds = Double(60 * minutes + (parts.second ?? 0))
        return fraction ? seconds + Double(parts.nanosecond ?? 0) * 1e-9 : seconds
    }
}

/// The three hands while they move. Each keeps one even pace, so Core Animation turns them
/// and Orbit paints nothing. `PrecisionDial` paints the hands that stand still.
struct ClockHands: NSViewRepresentable {
    /// Changes with every second of the card. The stage then looks whether the clock was set.
    let now: Date

    func makeNSView(context: Context) -> ClockHandStage { ClockHandStage(frame: .zero) }
    func updateNSView(_ view: ClockHandStage, context: Context) {
        view.show(ClockInk.white.resolve(in: context.environment), ClockInk.ember.resolve(in: context.environment))
    }
}

@MainActor final class ClockHandStage: LayerStage {
    private var colors: [Color.Resolved] = []
    /// Media time of the last midnight.
    private var midnight = 0.0, room = CGSize.zero

    /// Only a new colour and a clock that was set or moved to another time zone put the
    /// hands in a new place.
    func show(_ main: Color.Resolved, _ second: Color.Resolved) {
        let moment = EndlessMotion.moment
        let began = moment.media - ClockHand.time(Date(timeIntervalSinceReferenceDate: moment.date))
        guard colors != [main, second] || abs(began - midnight) > 0.05 else { return }
        (colors, midnight) = ([main, second], began)
        rebuild()
    }
    override func layout() {
        super.layout()
        if room != bounds.size { rebuild() }
    }

    override func compose() {
        guard let stage = layer, colors.count == 2, bounds.width > 0 else { return }
        room = bounds.size
        stage.sublayers = nil
        for (hand, color) in [(ClockHand.hour, colors[0]), (.minute, colors[0]), (.second, colors[1])] {
            let bar = CALayer(), whole = hand.length + ClockHand.tail
            bar.bounds = CGRect(x: 0, y: 0, width: hand.width, height: whole)
            bar.cornerRadius = hand.width / 2
            bar.backgroundColor = color.cgColor
            bar.anchorPoint = CGPoint(x: 0.5, y: hand.length / whole)
            bar.position = CGPoint(x: bounds.midX, y: bounds.midY)
            EndlessMotion.play(bar, "transform.rotation.z", every: hand.period, began: midnight, frames: Cadence.drift, steps: 1) { $0 * 2 * .pi }
            stage.addSublayer(bar)
        }
    }
}
