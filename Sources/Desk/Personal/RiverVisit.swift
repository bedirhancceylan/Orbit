import Foundation

/// Every animal comes to the river, stays for a while and leaves again. A
/// round takes 90 seconds. The bank is empty when an hour ends, so the next
/// visitor never replaces the last one in front of your eyes.
struct RiverVisit: Equatable {
    enum Way {
        case walk, swim, sink, stay
        /// Second of a round at which a visitor changes its side. Nobody sees it then.
        var seam: Double { self == .walk ? RiverVisit.back : self == .swim ? RiverVisit.gone : 0 }
    }
    static let round = 90.0, handover = 66.0
    /// Seconds of a round: a walker turns away from the water, goes, is out of sight, comes back
    /// and stands at the water again. The layers show fifteen moments of a second, so nobody hurries.
    static let turn = 46.2, go = 49.4, gone = 63.3, back = 68.5, here = 82.0
    /// Ground covered by one full cycle of the legs.
    static let pace = 39.0

    /// Scene points from the place at the water. The land lies behind it.
    private(set) var offset = 0.0
    private(set) var facing = 1.0
    /// Nobody drinks on the way.
    private(set) var calm = 1.0
    private(set) var gait = 0.0
    private(set) var stride = 0.0
    /// How far the body is under water.
    private(set) var depth = 0.0
    /// Out of the picture, where a body may turn or change sides unseen.
    private(set) var away = false

    /// Half-hour and quarter-hour time zones share the same whole rounds.
    static func clock(_ date: Date) -> Double {
        (date.timeIntervalSinceReferenceDate + handover).truncatingRemainder(dividingBy: round * 40)
    }

    init(_ time: Double, _ way: Way) {
        guard way != .stay, time.isFinite else { return }
        let rest = time.truncatingRemainder(dividingBy: Self.round)
        let t = rest < 0 ? rest + Self.round : rest
        calm = t < 60 ? 1 - RiverLight.smooth((t - Self.turn + 1.6) / 1.6) : RiverLight.smooth((t - 82.4) / 1.6)
        if way == .sink {
            depth = t < 66 ? RiverLight.smooth((t - 53) / 5) : 1 - RiverLight.smooth((t - 74) / 6)
            return
        }
        let turns = way == .walk, distance = turns ? 205.0 : 252
        switch t {
        case ..<Self.turn, Self.here...: break
        case ..<Self.go where turns: facing = cos(.pi * (t - Self.turn) / (Self.go - Self.turn))
        case ..<Self.gone:
            let start = turns ? Self.go : Self.turn, p = (t - start) / (Self.gone - start)
            move(distance * Self.glide(p), p)
            facing = turns ? -1 : 1
            offset *= turns ? -1 : 1
            if !turns { depth = RiverLight.smooth(p * 2.2) }
        case ..<Self.back:
            offset = -distance
            facing = turns ? -1 : 1
        default:
            let p = (t - Self.back) / (Self.here - Self.back)
            move(distance * Self.glide(p), p)
            offset -= distance
        }
        away = abs(offset) >= distance - 1
    }

    /// A way at one even pace, with a fifth of it to begin and a fifth to end.
    static func glide(_ p: Double) -> Double {
        let soft = 0.2, top = 1 / (1 - soft), rest = min(p, 1 - p)
        guard rest < soft else { return top * (p - soft / 2) }
        let edge = top * rest * rest / (2 * soft)
        return p < 0.5 ? edge : 1 - edge
    }

    private mutating func move(_ length: Double, _ p: Double) {
        offset = length
        stride = length / Self.pace * 2 * .pi
        gait = min(1, 6 * p * (1 - p))
    }
}

extension RiverPose {
    init(time: Double, _ visit: RiverVisit) {
        self.init(time: time, calm: visit.calm, gait: visit.gait, stride: visit.stride)
    }
}

extension RiverLight.Visitor {
    /// These draw rings where they touch the water.
    var drinks: Bool {
        switch self {
        case .fox, .hare, .owl, .eagleOwl, .giraffe, .rhino: return false
        default: return true
        }
    }

    /// These come with their young.
    var young: Bool { self == .stag || self == .gazelle || self == .zebra || self == .elephant }

    var way: RiverVisit.Way {
        switch self {
        case .crocodile, .caiman: return .swim
        case .hippo: return .sink
        case .owl, .eagleOwl, .fox, .crane, .flamingo: return .stay
        default: return .walk
        }
    }
}
