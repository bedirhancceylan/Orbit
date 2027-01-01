import Foundation

/// The stars of the night sky. Their places are the same on every Mac and at
/// every start. No star touches another one or the edge of the card.
struct StarField {
    struct Star: Equatable {
        let x, y, radius, light: Double
        /// Only the bright stars glimmer. One turn takes this many seconds.
        var period = 0.0
        var phase = 0.0

        func glimmer(at time: Double) -> Double {
            period > 0 ? 0.825 + 0.175 * sin(time / period * 2 * .pi + phase) : light
        }
    }
    static let night = StarField()
    static let size = (width: 320.0, height: 168.0)
    static let corner = 36.0
    static let margin = 8.0

    private(set) var small: [Star] = []
    private(set) var medium: [Star] = []
    private(set) var bright: [Star] = []
    /// Every star that only shines, the brightest first. In this order they come out.
    private(set) var calm: [Star] = []
    var all: [Star] { bright + medium + small }

    init(seed: UInt64 = 73) {
        var dice = Dice(state: seed)
        bright = place(7, apart: 58, &dice) { x, y, dice in
            Star(x: x, y: y, radius: 1.7, light: 1, period: dice.next(5...9), phase: dice.next(0...(2 * .pi)))
        }
        medium = place(24, apart: 22, &dice) { x, y, _ in Star(x: x, y: y, radius: 1.1, light: 0.80) }
        small = place(96, apart: 7, &dice) { x, y, dice in Star(x: x, y: y, radius: 0.7, light: dice.next(0.35...0.70)) }
        calm = (medium + small).sorted { $0.light > $1.light }
    }

    /// Tries places until one is free. The sky has far more room than stars.
    private func place(_ count: Int, apart: Double, _ dice: inout Dice, make: (Double, Double, inout Dice) -> Star) -> [Star] {
        let taken = all
        var made: [Star] = []
        for _ in 0..<20_000 where made.count < count {
            let x = dice.next(0...Self.size.width), y = dice.next(0...Self.size.height)
            guard Self.depth(x, y) >= Self.margin, !(taken + made).contains(where: { hypot($0.x - x, $0.y - y) < apart }) else { continue }
            made.append(make(x, y, &dice))
        }
        return made
    }

    /// How far a point lies inside the rounded card. Negative outside.
    static func depth(_ x: Double, _ y: Double) -> Double {
        let dx = abs(x - size.width / 2) - (size.width / 2 - corner), dy = abs(y - size.height / 2) - (size.height / 2 - corner)
        return corner - hypot(max(dx, 0), max(dy, 0)) - min(max(dx, dy), 0)
    }

    /// A small generator with a fixed start, because the one of the system differs every time.
    private struct Dice {
        var state: UInt64
        mutating func next(_ range: ClosedRange<Double>) -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            mixed ^= mixed >> 31
            return range.lowerBound + Double(mixed >> 11) / Double(1 << 53) * (range.upperBound - range.lowerBound)
        }
    }
}

/// This is presentation time only. A hidden or paused animation has no
/// elapsed catch-up; the first visible frame continues from the last pose.
struct ClockStarMotion: Equatable {
    private(set) var anchor: Date?
    private(set) var offset = 4.0
    func time(_ now: Date) -> Double { offset + max(0, anchor.map { now.timeIntervalSince($0) } ?? 0) }
    mutating func setRunning(_ running: Bool, at now: Date) {
        guard running != (anchor != nil) else { return }
        offset = time(now)
        anchor = running ? now : nil
    }
}

/// A shooting star answers the pointer or the end of a pause. It never comes by itself.
struct StarFlight: Equatable {
    static let seconds = 1.1
    static let rest = 8.0
    private(set) var start: Double?

    /// True if a new one begins.
    mutating func begin(at time: Double) -> Bool {
        if let start, time - start < Self.rest { return false }
        start = time
        return true
    }
    /// 0 to 1 on its way, otherwise nothing.
    func progress(at time: Double) -> Double? {
        guard let start, time >= start, time < start + Self.seconds else { return nil }
        return (time - start) / Self.seconds
    }
}
