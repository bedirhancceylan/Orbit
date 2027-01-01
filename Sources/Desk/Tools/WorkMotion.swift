import SwiftUI

private struct WorkStillKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// True while nothing on a card may move: Reduce Motion, Low Power Mode or a
    /// card whose motion the person has paused. Changes then happen at once.
    var workStill: Bool {
        get { self[WorkStillKey.self] }
        set { self[WorkStillKey.self] = newValue }
    }
}

/// What a key did is there at once, because keys come one after the other. The eye follows only what the pointer did and
/// what came by itself.
@MainActor enum WorkKeys {
    static var pressed: Bool { NSApp?.currentEvent?.type == .keyDown }
}

private struct WorkMotion: ViewModifier {
    let tile: Tile
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var saving = ProcessInfo.processInfo.isLowPowerModeEnabled

    func body(content: Content) -> some View {
        content.environment(\.workStill, reduced || saving || tile.motionPaused)
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
                saving = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
    }
}

private struct WorkChange<Value: Equatable>: ViewModifier {
    let value: Value
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced
    func body(content: Content) -> some View {
        content.animation(CardLook.motion(.change, reduced: still || reduced || WorkKeys.pressed), value: value)
    }
}

/// The pointer over a row, a cell or a tile.
private struct WorkHover: ViewModifier {
    let inset: CGFloat
    let radius: CGFloat
    @Binding var over: Bool
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced
    func body(content: Content) -> some View {
        content.background {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(WorkInk.white.opacity(over ? 0.06 : 0)).padding(.horizontal, -inset)
                .animation(CardLook.motion(.press, reduced: still || reduced), value: over)
        }.onHover { over = $0 }
    }
}

/// Lets running text fade at an edge where it goes on. It is a mask, so it is
/// right on every finish.
private struct WorkEdgeFade: ViewModifier {
    let size: CGFloat
    @State private var above = false
    @State private var below = false
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: [Bool].self) { place in
                [place.contentOffset.y + place.contentInsets.top > 1, place.contentOffset.y + place.containerSize.height < place.contentSize.height - 1]
            } action: { _, more in above = more[0]; below = more[1] }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(above ? 0 : 1), .black], startPoint: .top, endPoint: .bottom).frame(height: size)
                    Rectangle()
                    LinearGradient(colors: [.black, .black.opacity(below ? 0 : 1)], startPoint: .top, endPoint: .bottom).frame(height: size)
                }
            }
    }
}

extension View {
    /// Once around the face of a card. Everything inside asks `workStill`.
    func workMotion(_ tile: Tile) -> some View { modifier(WorkMotion(tile: tile)) }
    /// A change of content: 0.22 s, or at once after a key.
    func workChange<Value: Equatable>(_ value: Value) -> some View { modifier(WorkChange(value: value)) }
    func workHover(_ over: Binding<Bool>, inset: CGFloat = 6, radius: CGFloat = 10) -> some View {
        modifier(WorkHover(inset: inset, radius: radius, over: over))
    }
    /// Only on a ScrollView with free text. Lists end with a whole row instead.
    func workEdgeFade(_ size: CGFloat = 16) -> some View { modifier(WorkEdgeFade(size: size)) }
}

extension View {
    /// Something hangs over the card and may be dropped. The line lies on the
    /// true edge of the card. For a view that fills the content room.
    func workDropRim(_ active: Bool, radius: CGFloat) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2.5).padding(-WidgetSize.inset)
                .opacity(active ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
        }.workChange(active)
    }
}
