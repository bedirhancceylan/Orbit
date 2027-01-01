import Foundation

/// How often a motion that never ends is drawn. A display can ask for 144 frames a
/// second, and a slow line looks no smoother for it. What a person starts, like a
/// drag or an opening, keeps the pace of the display.
enum Cadence {
    /// Ribbons and lines that move a few points in a second.
    static let drift = 30.0
    /// Water and other scenes.
    static let scene = 30.0
    /// Clouds, and the river with all its animals. They move so calmly that it is enough.
    static let sky = 15.0

    /// Frames for something that moves this many points of the display in a second. From one to
    /// the next it moves half a point at most, one pixel of a Retina display, which is too little
    /// to be seen as a step. There are only two paces and one is half of the other, so the frames
    /// of several cards can fall together and the Mac draws the desktop once for all of them.
    static func pace(_ speed: Double) -> Double { abs(speed) <= sky / 2 ? sky : scene }

    /// A test switches the mode of the Mac with this.
    static var held: Bool?
    static var saving: Bool { held ?? ProcessInfo.processInfo.isLowPowerModeEnabled }

    static func interval(_ frames: Double, saving: Bool = Cadence.saving) -> TimeInterval {
        1 / (saving ? frames / 2 : frames)
    }
}
