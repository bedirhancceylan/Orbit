import AppKit
import SwiftUI

/// How a model turns. The slider is free, VoiceOver goes in steps of 15 degrees
/// and passes the back without an end.
enum SceneTurn {
    static let range = -Double.pi...Double.pi
    static let step = Double.pi / 12

    static func turned(_ angle: Double, by steps: Int) -> Double {
        var next = angle + Double(steps) * step
        if next > Double.pi { next -= 2 * Double.pi }
        if next < -Double.pi { next += 2 * Double.pi }
        return next
    }
}

/// One slider of a scene.
struct SceneKnob: Identifiable {
    let symbol: String
    let label: String
    let value: Binding<Double>
    let range: ClosedRange<Double>
    var id: String { symbol }

    static func turn(_ angle: Binding<Double>) -> SceneKnob {
        .init(symbol: "rotate.3d", label: orbitText("Döndür", "Rotate"), value: angle, range: SceneTurn.range)
    }
}

/// The name of the card. The sliders that move the model stand beside it, but
/// they only appear with the pointer or when the keyboard reaches one of them.
struct SceneHeader: View {
    let title: String
    /// The pointer is on the card.
    let over: Bool
    /// Empty in the catalog and without a 3D scene.
    let knobs: [SceneKnob]
    @State private var tabbed = false
    @Environment(\.workStill) private var still
    private var shown: Bool { over || tabbed }

    /// One slider of 104 points, or two of 80 with their symbols.
    static func room(_ count: Int) -> CGFloat { count == 0 ? 0 : count == 1 ? 104 : 210 }

    var body: some View {
        WorkHeader(title, role: .label)
            .padding(.trailing, shown && !knobs.isEmpty ? Self.room(knobs.count) + 8 : 0)
            .overlay(alignment: .trailing) { if !knobs.isEmpty { sliders } }
    }

    private var sliders: some View {
        HStack(spacing: 10) {
            ForEach(knobs) { knob in
                HStack(spacing: 4) {
                    if knobs.count > 1 {
                        Image(systemName: knob.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(WorkInk.gray).frame(width: 16)
                            .accessibilityHidden(true)
                    }
                    WidgetSlider(value: knob.value, in: knob.range).frame(width: knobs.count > 1 ? 80 : 104, height: 22)
                        .accessibilityLabel(knob.label).help(knob.label)
                }
            }
        }
        .frame(width: Self.room(knobs.count), height: 22, alignment: .trailing)
        .background { KnobFocus(active: $tabbed) }
        // Never quite gone: a control without any opacity can drop out of the keyboard loop.
        .opacity(shown ? 1 : 0.004)
        .animation(still ? nil : .easeOut(duration: 0.12), value: shown)
    }
}

/// Tells whether the keyboard has reached one of the sliders. AppKit owns that
/// state. A slider keeps the keyboard after a drag too, and there it must not
/// hold the sliders on the card, so only a key counts.
private struct KnobFocus: NSViewRepresentable {
    @Binding var active: Bool

    final class Probe: NSView {
        var report: ((Bool) -> Void)?
        private var watch: NSKeyValueObservation?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
            watch = window?.observe(\.firstResponder) { [weak self] _, _ in MainActor.assumeIsolated { self?.check() } }
            if let window {
                NotificationCenter.default.addObserver(self, selector: #selector(leave), name: NSWindow.didResignKeyNotification, object: window)
            }
        }
        private func check() {
            guard let knob = window?.firstResponder as? WidgetKnob, NSApp.currentEvent?.type == .keyDown else { return tell(false) }
            tell(bounds.intersects(convert(knob.bounds, from: knob)))
        }
        @objc private func leave() { tell(false) }
        private func tell(_ active: Bool) {
            DispatchQueue.main.async { [weak self] in self?.report?(active) }
        }
    }

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.report = { if active != $0 { active = $0 } }
        return probe
    }
    func updateNSView(_ view: Probe, context: Context) {}
    static func dismantleNSView(_ view: Probe, coordinator: ()) { view.report = nil }
}

/// The object of a card, or a still picture where there is no Metal device. For
/// VoiceOver it is one element that also turns.
struct SceneStage: View {
    let tile: Tile
    let stage: IslandPresentation
    let pose: IslandPose
    /// What the picture shows, in words.
    let label: String
    @Binding var angle: Double
    @State private var built = false
    @Environment(\.workStill) private var still
    @Environment(\.cardIsLive) private var live
    @Environment(\.sceneLean) private var lean
    @Environment(\.colorScheme) private var scheme
    private var leaning: IslandPose {
        var pose = pose
        pose.lean = lean
        return pose
    }

    var body: some View {
        Group {
            if stage.supports3D {
                LeaningIsland(kind: stage.kind, tint: tile.tint, pose: leaning, still: still, light: scheme == .light, arrives: live && !still && !built)
                    // The colours of the model are chosen when it is built.
                    .id([tile.accent, scheme] as [AnyHashable])
                    .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityAddTraits(.isImage)
                    .accessibilityAdjustableAction { angle = SceneTurn.turned(angle, by: $0 == .decrement ? -1 : 1) }
            } else {
                SceneStill(kind: stage.kind, diameter: stage.kind == .hourglass ? 132 : 152).foregroundStyle(WorkInk.white)
                    .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityAddTraits(.isImage)
            }
        }.allowsHitTesting(false)
            // Another colour makes a new model. That one stands there at once.
            .onAppear { built = true }
    }
}

private struct SceneLeanKey: EnvironmentKey { static let defaultValue = SceneLean() }

extension EnvironmentValues {
    /// How the pointer leans the scene of this card.
    var sceneLean: SceneLean {
        get { self[SceneLeanKey.self] }
        set { self[SceneLeanKey.self] = newValue }
    }
}

/// Leans the scene of a card towards the pointer. It comes back when the pointer leaves.
struct SceneLeaning: ViewModifier {
    let room: CGSize
    @State private var lean = SceneLean()
    @Environment(\.workStill) private var still
    @Environment(\.cardIsLive) private var live

    func body(content: Content) -> some View {
        content.environment(\.sceneLean, lean)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                var next = SceneLean()
                if case .active(let point) = phase, live, !still { next = SceneLean(point, in: room) }
                guard next != lean else { return }
                withAnimation(CardLook.travel(reduced: still)) { lean = next }
            }
    }
}

extension View {
    /// The content room of a scene. The pointer anywhere on it shows the sliders and leans the scene.
    func sceneRoom(_ over: Binding<Bool>) -> some View {
        frame(width: WidgetSize.square.content.width, height: WidgetSize.square.content.height, alignment: .topLeading)
            .modifier(SceneLeaning(room: WidgetSize.square.content)).onHover { over.wrappedValue = $0 }
    }
}

extension OrbitFormat {
    /// 14:35’te, 2:35 PM. The Turkish ending comes from the sentence that already knows it.
    func at(_ date: Date, zone: TimeZone = .autoupdatingCurrent) -> String {
        english ? time(date, zone: zone) : String(free(date, zone: zone).dropLast(" boş".count))
    }
    /// 4 saat 10 dakika, 4 hours and 10 minutes. For VoiceOver, which reads "sa" and "dk" as letters.
    func spoken(minutes count: Int) -> String {
        let hours = count / 60, rest = count % 60
        let long = english ? "\(hours) " + (hours == 1 ? "hour" : "hours") : "\(hours) saat"
        let short = english ? "\(rest) " + (rest == 1 ? "minute" : "minutes") : "\(rest) dakika"
        if hours == 0 { return short }
        return rest == 0 ? long : long + (english ? " and " : " ") + short
    }
}
