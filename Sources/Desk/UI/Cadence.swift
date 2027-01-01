import Foundation

/// How often a motion that never ends is drawn. A display can ask for 144 frames a
/// second, and a slow line looks no smoother for it. What a person starts, like a
/// drag or an opening, keeps the pace of the display.
enum Cadence {
    /// Ribbons and lines that move a few points in a second.
    static let drift = 30.0
    /// Water, animals and other scenes.
    static let scene = 30.0
    /// Clouds need fewer frames than legs.
    static let sky = 15.0

    /// A test switches the mode of the Mac with this.
    static var held: Bool?
    static var saving: Bool { held ?? ProcessInfo.processInfo.isLowPowerModeEnabled }

    static func interval(_ frames: Double, saving: Bool = Cadence.saving) -> TimeInterval {
        1 / (saving ? frames / 2 : frames)
    }
}
