import Foundation

/// A mark on its way to a new place. A new goal half way keeps the place and the speed of the mark, so it never jumps
/// or stops. It follows the same spring as every other mark that travels on a card.
struct GapTravel: Equatable {
    static let length = 0.5
    private static let damping = 0.88, turn = 2 * Double.pi / 0.4
    let start: Double, from: Double, to: Double
    var speed = 0.0

    private func way(_ time: Double) -> (value: Double, speed: Double) {
        let t = max(0, time - start), fall = Self.damping * Self.turn, swing = Self.turn * (1 - Self.damping * Self.damping).squareRoot()
        let a = from - to, b = (speed + fall * a) / swing, rest = exp(-fall * t)
        return (to + rest * (a * cos(swing * t) + b * sin(swing * t)),
                rest * ((swing * b - fall * a) * cos(swing * t) - (swing * a + fall * b) * sin(swing * t)))
    }
    func value(at time: Double) -> Double { time - start < Self.length ? way(time).value : to }
    /// The rest of the way with another goal.
    static func next(_ old: GapTravel?, from place: Double, to goal: Double, at time: Double) -> GapTravel {
        guard let old, time - old.start < length else { return .init(start: time, from: place, to: goal) }
        let now = old.way(time)
        return .init(start: time, from: now.value, to: goal, speed: now.speed)
    }
}

/// The short gestures of the band. Each begins at a moment of the clock and is over in less than half a second.
/// Between them the band is at rest, or it breathes by itself.
struct GapGestures: Equatable {
    /// The end of the chosen time, and the needle while it goes over to another meaning.
    var end: GapTravel?, needle: GapTravel?
    /// The band grows from the left, is sent off from the button, closes from both ends, and takes a new colour from the left.
    var arrive: Double?, launch: Double?, close: Double?, sweep: Double?
    static let length = 0.5

    private var begun: [Double] { [end?.start, needle?.start, arrive, launch, close, sweep].compactMap { $0 } }
    var last: Double? { begun.max() }
    /// What is over leaves the band in the state that it shows anyway.
    mutating func settle(at time: Double) {
        func over(_ start: Double?) -> Bool { start.map { time - $0 >= Self.length } ?? false }
        if over(end?.start) { end = nil }
        if over(needle?.start) { needle = nil }
        if over(arrive) { arrive = nil }
        if over(launch) { launch = nil }
        if over(close) { close = nil }
        if over(sweep) { sweep = nil }
    }

    /// How far one bar of a wave is, 0 to 1. `place` is its order in the wave, 0 to 1. The gaps shrink, so the last one
    /// waits no longer than 0.16 s.
    static func wave(_ passed: Double, _ place: Double) -> Double {
        let p = min(1, max(0, (passed - wait(place)) / 0.28))
        return 1 - pow(1 - p, 5)
    }
    private static func wait(_ place: Double) -> Double { 0.16 * (1 - (1 - place) * (1 - place)) }
    /// A crest that runs through the bars once. It begins and ends at nothing.
    static func crest(_ passed: Double, _ place: Double) -> Double {
        let p = min(1, max(0, (passed - wait(place)) / 0.28))
        return sin(.pi * p)
    }

    /// The gestures at one instant, for the drawing.
    struct Moment: Equatable {
        /// Seconds since each began.
        var arrive: Double?, launch: Double?, close: Double?, sweep: Double?
        static let rest = Moment()

        /// The height of a bar against its usual one. `unit` is its place in the band, `way` its distance from the button.
        func height(unit: Double, way: Double) -> Double {
            var height = 1.0
            if let arrive { height *= 0.2 + 0.8 * GapGestures.wave(arrive, unit) }
            if let launch { height *= 1 + 0.4 * GapGestures.crest(launch, way) }
            return height
        }
        func opacity(unit: Double) -> Double { arrive.map { GapGestures.wave($0, unit) } ?? 1 }
        /// How far the band is closed at this place. Both ends begin and meet in the middle.
        func closed(unit: Double) -> Double { close.map { GapGestures.wave($0, 1 - abs(2 * unit - 1)) } ?? 1 }
        /// The new colour has come this far.
        func front() -> Double { sweep.map { GapGestures.wave($0, 0) } ?? 1 }
    }
    func moment(at time: Double) -> Moment {
        .init(arrive: arrive.map { time - $0 }, launch: launch.map { time - $0 }, close: close.map { time - $0 }, sweep: sweep.map { time - $0 })
    }
}
