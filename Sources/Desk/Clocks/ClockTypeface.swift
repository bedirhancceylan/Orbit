import Foundation

/// The sixteen typefaces of the simple clock: four designs in four weights. The
/// stored number is 4 x weight + design.
enum ClockTypeChoice {
    enum Design: Int, CaseIterable {
        case rounded, serif, monospaced, plain
        var title: String {
            switch self {
            case .rounded: return orbitText("Yuvarlak", "Rounded")
            case .serif: return orbitText("Tırnaklı", "Serif")
            case .monospaced: return orbitText("Eş aralıklı", "Monospaced")
            case .plain: return orbitText("Sade", "Plain")
            }
        }
    }
    enum Weight: Int, CaseIterable {
        case ultralight, light, medium, heavy
        var title: String {
            switch self {
            case .ultralight: return orbitText("Çok ince", "Ultralight")
            case .light: return orbitText("İnce", "Light")
            case .medium: return orbitText("Orta", "Medium")
            case .heavy: return orbitText("Kalın", "Heavy")
            }
        }
    }
    enum Step { case left, right, up, down }

    static func index(_ raw: String?) -> Int {
        guard let raw else { return 0 }
        guard let index = Int(raw), (0..<16).contains(index) else { return 11 }
        return index
    }
    static func design(_ index: Int) -> Design { Design(rawValue: index % 4) ?? .plain }
    static func weight(_ index: Int) -> Weight { Weight(rawValue: index / 4 % 4) ?? .medium }
    static func title(_ index: Int) -> String { design(index).title + ", " + weight(index).title }

    /// The neighbour in the grid of four columns. At an edge the choice stays.
    static func moved(_ index: Int, _ step: Step) -> Int {
        switch step {
        case .left: return index % 4 == 0 ? index : index - 1
        case .right: return index % 4 == 3 ? index : index + 1
        case .up: return index < 4 ? index : index - 4
        case .down: return index > 11 ? index : index + 4
        }
    }

    /// Chosen by typeface and format, so that 9:59 and 10:00 look alike. Wide
    /// typefaces and the day period need room.
    static func size(_ index: Int, twelveHour: Bool) -> Double {
        if design(index) == .monospaced { return twelveHour ? 82 : 96 }
        if weight(index) == .heavy { return twelveHour ? 84 : 98 }
        return twelveHour ? 92 : 101
    }
}

/// The digits and the small AM, PM, ÖÖ or ÖS beside them.
struct ClockDigits: Equatable {
    var digits = ""
    /// In Turkish before the digits, in English after them.
    var before: String?
    var after: String?

    init(_ text: String) {
        let parts = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let place = parts.firstIndex(where: { $0.contains(":") }) else {
            digits = text
            return
        }
        digits = parts[place]
        if place > 0 { before = parts[place - 1] }
        if place + 1 < parts.count { after = parts[place + 1] }
    }
}
