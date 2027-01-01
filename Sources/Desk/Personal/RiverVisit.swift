import Foundation

/// Every animal comes to the river, stays for a while and leaves again. A
/// round takes 90 seconds. The bank is empty when an hour ends, so the next
/// visitor never replaces the last one in front of your eyes.
struct RiverVisit: Equatable {
    enum Way {
        case walk, swim, sink, stay
        /// Second of a round at which a visitor changes its side. Nobody sees it then.
        var seam: Double { self == .walk ? 72 : self == .swim ? 62 : 0 }
    }
    static let round = 90.0, handover = 66.0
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
        calm = t < 60 ? 1 - RiverLight.smooth((t - 50.4) / 1.6) : RiverLight.smooth((t - 82) / 1.6)
        if way == .sink {
            depth = t < 66 ? RiverLight.smooth((t - 53) / 5) : 1 - RiverLight.smooth((t - 74) / 6)
            return
        }
        let turns = way == .walk, distance = turns ? 205.0 : 252
        switch t {
        case ..<52, 82...: break
        case ..<53: if turns { facing = cos(.pi * (t - 52)) }
        case ..<62:
            let p = (t - 53) / 9
            move(distance * RiverLight.smooth(p), p)
            facing = turns ? -1 : 1
            offset *= turns ? -1 : 1
            if !turns { depth = RiverLight.smooth(p * 2.2) }
        case ..<72:
            offset = -distance
            facing = turns ? -1 : 1
        default:
            let p = (t - 72) / 10
            move(distance * RiverLight.smooth(p), p)
            offset -= distance
        }
        away = abs(offset) >= distance - 1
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
