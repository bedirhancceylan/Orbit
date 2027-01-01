import SwiftUI
import WidgetKit

/// How a widget gives an order to Orbit: with buttons while Orbit runs, else with
/// links that open it. A small widget is one link as a whole.
enum WidgetWay {
    case buttons, links, whole
    static func of(_ feed: WidgetFeed, _ space: WidgetSpace) -> WidgetWay { feed.closed != true ? .buttons : space == .small ? .whole : .links }
}
private struct WidgetWayKey: EnvironmentKey { static let defaultValue = WidgetWay.buttons }
extension EnvironmentValues {
    var widgetWay: WidgetWay {
        get { self[WidgetWayKey.self] }
        set { self[WidgetWayKey.self] = newValue }
    }
}

/// The look of the cards. The widgets of macOS are a program of their own and compile only what they draw, so the values
/// of `CardLook` stand here once more. A test compares both.
enum WidgetInk {
    /// From the edge of a widget to everything on it, on all four sides.
    static let inset: CGFloat = 20
    static let card = Color.rgb(WidgetTone.ground.hex)

    /// The five roles of text. Size makes the order, weight does not.
    enum Role {
        case hero, figure, title, label, note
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
        var tone: WidgetTone {
            switch self {
            case .hero, .figure, .title: .text
            case .label: .quiet
            case .note: .faint
            }
        }
        /// The unit beside a number.
        var unit: Font { .system(size: self == .hero ? 17 : 14, weight: .medium) }
    }

    /// A widget is a picture. Only the way from one picture to the next can move, so a bar grows from its last height to
    /// the new one. Nothing for somebody who asked macOS for less motion.
    static func motion(_ wait: Double = 0, reduced: Bool) -> Animation? {
        reduced ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: pace).delay(wait)
    }
    static let pace = 0.28
    /// The bars of a week move as one wave.
    static func wave(_ index: Int, of count: Int) -> Double {
        guard count > 1 else { return 0 }
        let place = Double(min(max(index, 0), count - 1)) / Double(count - 1)
        return 0.16 * (1 - (1 - place) * (1 - place))
    }
}

/// A colour of the cards. In the clear and tinted looks macOS keeps only how solid a colour is, and a dark plate would
/// shine there like the brightest text. So the ramp becomes white of different strength.
struct WidgetTone: ShapeStyle, Equatable {
    let hex: Int
    let strength: Double
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.widgetRenderingMode == .accented ? .white.opacity(strength) : Color.rgb(hex)
    }

    static let ground = WidgetTone(hex: 0x0C0D0F, strength: 0), raised = WidgetTone(hex: 0x1A1B1E, strength: 0.14)
    static let active = WidgetTone(hex: 0x2C2E32, strength: 0.2), track = WidgetTone(hex: 0x1F2124, strength: 0.16)
    static let text = WidgetTone(hex: 0xEDEEF0, strength: 1), quiet = WidgetTone(hex: 0xA3A6AD, strength: 0.7), faint = WidgetTone(hex: 0x858991, strength: 0.58)
    static let accent = WidgetTone(hex: 0x7DF1D5, strength: 1), onAccent = WidgetTone(hex: 0x0C0D0F, strength: 1)
    static let caution = WidgetTone(hex: 0xFFB36B, strength: 1), critical = WidgetTone(hex: 0xFF7A66, strength: 1)
    /// A measured value that is neither good nor bad.
    static let data = WidgetTone(hex: 0xC9CCD2, strength: 0.9)
}

extension View {
    /// A text in one of the five roles. Numbers keep their places while they change.
    func widgetText(_ role: WidgetInk.Role, _ tone: WidgetTone? = nil, lines: Int = 1, minimum: CGFloat = 0.8) -> some View {
        font(role.font).tracking(role.tracking).monospacedDigit().lineLimit(lines).minimumScaleFactor(minimum).foregroundStyle(tone ?? role.tone)
    }
    /// The line of a large number is higher than its digits. A lower frame alone would make the number smaller, so only
    /// its width may do that.
    func widgetLine(_ height: CGFloat) -> some View { fixedSize(horizontal: false, vertical: true).frame(height: height) }
    /// The distance to the edge, measured to what is seen. A line of text begins three points below its box and ends
    /// four points above it, a shape fills its own.
    func widgetInset(textBelow: Bool = false) -> some View {
        padding(.horizontal, WidgetInk.inset).padding(.top, WidgetInk.inset - 3).padding(.bottom, WidgetInk.inset - (textBelow ? 4 : 0))
    }
}
