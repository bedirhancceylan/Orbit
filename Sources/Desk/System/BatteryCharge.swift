import Foundation

/// What the charge asks of the person. Words appear at fixed levels, judged
/// by the same whole percentage that the card shows.
enum BatteryMood: Int, Comparable {
    case calm, low, urgent, closing

    static func of(_ level: Double?, powered: Bool) -> Self {
        guard let level, level.isFinite, !powered else { return .calm }
        switch Int((min(1, max(0, level)) * 100).rounded()) {
        case ..<5: return .closing
        case ...10: return .urgent
        case ...20: return .low
        default: return .calm
        }
    }
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// Short enough for one line on every card.
    var call: String? {
        switch self {
        case .urgent: return orbitText("Acil şarj et", "Charge now")
        case .closing: return orbitText("Mac birazdan kapanacak", "This Mac will shut down soon")
        case .calm, .low: return nil
        }
    }
}
