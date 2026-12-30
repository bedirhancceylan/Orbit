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
        case .urgent: return orbitText("Hemen şarj et", "Charge now")
        case .closing: return orbitText("Mac birazdan kapanacak", "This Mac will shut down soon")
        case .calm, .low: return nil
        }
    }
}

/// Green turns to yellow and yellow to red little by little, so the colour of
/// two neighbouring percentages never jumps.
struct ChargeTint: Equatable {
    struct RGB: Equatable {
        var red, green, blue: Double
        init(_ value: Int) {
            red = Double(value >> 16 & 255) / 255
            green = Double(value >> 8 & 255) / 255
            blue = Double(value & 255) / 255
        }
        func toward(_ other: RGB, _ share: Double) -> RGB {
            var next = self
            next.red += (other.red - red) * share
            next.green += (other.green - green) * share
            next.blue += (other.blue - blue) * share
            return next
        }
        /// Relative luminance, for the contrast check.
        var luminance: Double {
            func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }
    }
    let top, bottom: RGB
    /// For words and thin lines on the card itself.
    let line: RGB

    private static let green = (top: RGB(0xACFFDA), bottom: RGB(0x31BB83), dark: RGB(0x91F5D2), light: RGB(0x096B58))
    private static let yellow = (top: RGB(0xFFF0A8), bottom: RGB(0xF2B01E), dark: RGB(0xFFD35C), light: RGB(0x7A5200))
    private static let red = (top: RGB(0xFF9A8A), bottom: RGB(0xE23A2E), dark: RGB(0xFF8A7D), light: RGB(0xB3261E))

    /// `power` runs from 0 on battery to 1 on the adapter and may stop between.
    init(level: Double, power: Double, light: Bool = false) {
        func ease(_ value: Double) -> Double { let x = min(1, max(0, value)); return x * x * (3 - 2 * x) }
        let level = level.isFinite ? level : 1
        let warm = ease((0.40 - level) / 0.12) * (1 - ease(power)), hot = ease((0.19 - level) / 0.08)
        func mix(_ a: RGB, _ b: RGB, _ c: RGB) -> RGB { a.toward(b.toward(c, hot), warm) }
        top = mix(Self.green.top, Self.yellow.top, Self.red.top)
        bottom = mix(Self.green.bottom, Self.yellow.bottom, Self.red.bottom)
        line = light ? mix(Self.green.light, Self.yellow.light, Self.red.light) : mix(Self.green.dark, Self.yellow.dark, Self.red.dark)
    }
}
