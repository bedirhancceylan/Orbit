import SwiftUI

/// The look that all cards share. A card that needs another value has a reason of its own and says it there.
enum CardLook {
    /// From the edge of a card to everything on it, on all four sides.
    static let inset: CGFloat = 20
    /// Steps between the parts of a card. Inside a group the smaller ones, between two groups the larger ones.
    static let steps: [CGFloat] = [4, 8, 12, 16, 20, 24]

    /// One neutral ramp, three roles of text, one accent. Amber and red only mean something: too hot, late, failed.
    static let ground = 0x0C0D0F, raised = 0x1A1B1E, active = 0x2C2E32, track = 0x1F2124
    static let text = 0xEDEEF0, quiet = 0xA3A6AD, faint = 0x858991
    static let accent = 0x7DF1D5, onAccent = 0x0C0D0F
    static let caution = 0xFFB36B, critical = 0xFF7A66
    /// The same roles on a card with the light finish. A card that can be light takes its colours from `SystemPalette`
    /// or `ClockInk`, they know both. On the active plate only `text` and `quiet` are readable, in both finishes.
    enum Light {
        static let ground = 0xF6F6F6, raised = 0xE4E9F1, active = 0xCDD5DF, track = 0xE4E9F1
        static let text = 0x151920, quiet = 0x505969, faint = 0x5F6878
        static let accent = 0x096B58, onAccent = 0xFFFFFF
        static let caution = 0x974800, critical = 0xBE1E1E
    }

    /// The five roles of text. Size makes the order, weight does not.
    enum Role {
        /// The one number of a card.
        case hero
        /// A number beside another one.
        case figure
        case title, label, note
        var font: Font {
            switch self {
            case .hero: .system(size: 44, weight: .medium)
            case .figure: .system(size: 28, weight: .medium)
            case .title: .system(size: 15, weight: .semibold)
            case .label: .system(size: 13, weight: .medium)
            case .note: .system(size: 12, weight: .regular)
            }
        }
        var tracking: CGFloat {
            switch self {
            case .hero: -0.9
            case .figure: -0.4
            default: 0
            }
        }
        var color: Int {
            switch self {
            case .hero, .figure, .title: CardLook.text
            case .label: CardLook.quiet
            case .note: CardLook.faint
            }
        }
    }

    /// Three lengths and one family of curves. A press answers at once, a value changes, something arrives.
    enum Pace: Double {
        case press = 0.14, change = 0.22, arrive = 0.28
    }
    /// For everything that appears, leaves or changes its value: fast at first, then calm.
    /// Nothing for somebody who asked macOS for less motion.
    static func motion(_ pace: Pace, reduced: Bool) -> Animation? {
        reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: pace.rawValue)
    }
    /// For a mark that travels on the card and may get a new goal on its way, like a needle or the end of a bar.
    static func travel(reduced: Bool) -> Animation? { reduced ? nil : .spring(duration: 0.4, bounce: 0.12) }
    /// The wait of one part of a group that arrives together. The gaps shrink, so the group comes as a wave and not
    /// like a clock, and the last part waits no longer than 0.16 s.
    static func wave(_ index: Int, of count: Int) -> Double {
        guard count > 1 else { return 0 }
        let place = Double(min(max(index, 0), count - 1)) / Double(count - 1)
        return 0.16 * (1 - (1 - place) * (1 - place))
    }
}

extension View {
    /// A text in one of the five roles. Numbers keep their places while they change.
    func cardText(_ role: CardLook.Role, _ color: Color? = nil, minimum: CGFloat = 0.8) -> some View {
        font(role.font).tracking(role.tracking).monospacedDigit().lineLimit(1).minimumScaleFactor(minimum)
            .foregroundStyle(color ?? InkColor.hex(role.color))
    }
}

/// The mark of Orbit: a thin line that says "now" or "here" in every chart, with the value as a dot on it.
struct NowMark: View {
    /// Where the value stands, from the top of the chart. Nothing for a mark without a value.
    var value: CGFloat?
    var color = InkColor.hex(CardLook.accent)
    /// The ink of the line. A card that can be light gives its own text colour, off white would disappear there.
    var line = InkColor.hex(CardLook.text)
    var body: some View {
        GeometryReader { room in
            Rectangle().fill(line.opacity(0.35)).frame(width: 1)
                .position(x: room.size.width / 2, y: room.size.height / 2)
            if let value { Circle().fill(color).frame(width: 8, height: 8).position(x: room.size.width / 2, y: value) }
        }.frame(width: 8).accessibilityHidden(true)
    }
}
