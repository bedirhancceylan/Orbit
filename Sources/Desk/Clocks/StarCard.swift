import SwiftUI

/// One night sky over the whole card. It is opaque in every finish. The seven
/// bright stars glimmer until a click pauses them.
struct StarCard: View {
    @ObservedObject var tile: Tile
    /// Not in the catalog and not in a layout that cannot be changed.
    let live: Bool
    /// The card is in sight and the Mac is awake and unlocked.
    let visible: Bool
    /// The pointer is on the card.
    @State var over = false
    @State private var motion = ClockStarMotion()
    @State private var flight = StarFlight()
    @State private var flying = false
    @State private var saving = ProcessInfo.processInfo.isLowPowerModeEnabled
    /// The sky is pressed.
    @State private var down = false
    @FocusState private var focused: Bool
    @State private var ring = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var held: Bool { reduced || saving }
    private var running: Bool { live && visible && !held && !tile.motionPaused }
    private var name: String { tile.kind.localizedToolName }
    private var action: String { tile.motionPaused ? orbitText("Hareketi sürdür", "Resume motion") : orbitText("Hareketi durdur", "Pause motion") }

    var body: some View {
        // The stars come out once, when the sky is seen for the first time. This lies around both forms of the card, so
        // another power mode never lets them come out again.
        Arriving(ready: visible) { run in
            if held {
                sky(run).accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityAddTraits(.isImage)
                    .help(reduced ? orbitText("Hareketi Azalt açıkken gökyüzü durur.", "The sky stays still while Reduce Motion is on.")
                          : orbitText("Düşük Güç Modu’nda gökyüzü durur.", "The sky stays still in Low Power Mode."))
            } else {
                Button(action: toggle) { sky(run).overlay(alignment: .bottomTrailing) { control } }
                    .buttonStyle(SkyPress(down: $down)).focused($focused).focusEffectDisabled().keyboardMark($ring, focused: focused)
                    .help(action).accessibilityLabel(name).accessibilityHint(action)
            }
        }
        // The content room ends before the edge, the sky does not.
        .padding(-WidgetSize.inset)
        .onHover { inside in
            over = inside
            if inside { fly() }
        }
        .onAppear {
            // The first versions kept the pause in the layout. It counts once, or no click could ever end it for good.
            guard live, let paused = tile.options["pause"] else { return }
            tile.options["pause"] = nil
            if paused == "1" { tile.motionPaused = true }
        }
        .onChange(of: held, initial: true) { _, held in if live { tile.motionAvailable = !held } }
        .onChange(of: running, initial: true) { _, running in motion.setRunning(running, at: .now) }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            saving = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .task(id: flight) {
            guard flying else { return }
            try? await Task.sleep(for: .seconds(StarFlight.seconds + 0.1))
            if !Task.isCancelled { flying = false }
        }
    }

    private func toggle() {
        guard live else { return }
        tile.motionPaused.toggle()
        if !tile.motionPaused { fly() }
    }
    private func fly() {
        guard live, visible, !held, !tile.motionPaused else { return }
        if flight.begin(at: motion.time(.now)) { flying = true }
    }

    private func sky(_ run: Double) -> some View {
        NightSky(accent: tile.tint).equatable()
            .overlay {
                StarsOut(run: run)
                Group {
                    if running { StarLayers(motion: motion) } else { SkyLights(time: motion.time(.now)) }
                }.modifier(FirstLight(run: run))
                ZStack {
                    // Only the short way of a shooting star asks for frames. A pause on its way lets it fade.
                    if running, flying {
                        TimelineView(.animation(minimumInterval: 1.0 / 60)) { frame in
                            ShootingStar(way: flight.progress(at: motion.time(frame.date)))
                        }.transition(.opacity)
                    }
                }.animation(CardLook.motion(.change, reduced: reduced), value: running)
            }
            .frame(width: StarField.size.width, height: StarField.size.height).contentShape(Rectangle())
    }

    /// What a key did is there at once.
    private func pace(_ pace: CardLook.Pace) -> Animation? { CardLook.motion(pace, reduced: reduced || WorkKeys.pressed) }

    private var control: some View {
        let shown = over || ring, paused = tile.motionPaused
        return ZStack {
            Image(systemName: "play.fill").offset(x: 1).opacity(paused ? 1 : 0).scaleEffect(paused ? 1 : 0.96)
            Image(systemName: "pause.fill").opacity(paused ? 0 : 1).scaleEffect(paused ? 0.96 : 1)
        }
        .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white)
        .animation(pace(.change), value: paused)
        .frame(width: 30, height: 30).background(Color.rgb(CardLook.ground).opacity(down ? 0.8 : 0.55), in: Circle())
        .overlay { Circle().strokeBorder(Color.rgb(CardLook.accent), lineWidth: 2).opacity(ring ? 1 : 0) }
        .scaleEffect(down ? 0.95 : shown ? 1 : 0.96).opacity(shown ? 1 : 0)
        .animation(pace(.press), value: [shown, down])
        // The same distance to both edges, so its circle follows the corner of the card.
        .padding(CardLook.inset)
    }
}

/// A press on the sky changes the motion. The picture itself stays calm, only its sign answers.
private struct SkyPress: ButtonStyle {
    @Binding var down: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.onChange(of: configuration.isPressed, initial: true) { _, pressed in down = pressed }
    }
}

/// Everything that never moves. It is drawn once.
private struct NightSky: View, Equatable {
    let accent: Color

    var body: some View {
        Canvas { context, size in
            let field = Path(CGRect(origin: .zero, size: size))
            context.fill(field, with: .linearGradient(Gradient(colors: [.rgb(0x070A18), .rgb(0x141B40)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            let glow = Gradient(colors: [accent.opacity(0.34), Color.rgb(0x544399).opacity(0.22), .clear])
            context.fill(field, with: .radialGradient(glow, center: CGPoint(x: 246, y: 204), startRadius: 0, endRadius: 300))
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 18))
                var band = Path()
                band.move(to: CGPoint(x: -40, y: 155))
                band.addLine(to: CGPoint(x: 360, y: 5))
                layer.stroke(band, with: .color(.white.opacity(0.05)), lineWidth: 56)
            }
        }
    }
}

/// The stars that only shine. While the card arrives they come out one after the other, the brightest first. Then the
/// picture rests and is not drawn again.
private struct StarsOut: View, Animatable {
    var run: Double
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }

    var body: some View {
        Canvas { context, _ in
            let stars = StarField.night.calm
            for (index, star) in stars.enumerated() {
                let light = star.light * CardArrival.share(run, index, of: stars.count)
                guard light > 0 else { continue }
                context.fill(Path(ellipseIn: CGRect(x: star.x - star.radius, y: star.y - star.radius, width: 2 * star.radius, height: 2 * star.radius)),
                             with: .color(.white.opacity(light)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// The seven bright stars lead. They are there before the last of the others.
private struct FirstLight: ViewModifier, Animatable {
    var run: Double
    var animatableData: Double {
        get { run }
        set { run = newValue }
    }
    func body(content: Content) -> some View { content.opacity(CardArrival.share(run)) }
}

/// The bright stars at one moment.
struct SkyLights: View {
    let time: Double

    var body: some View {
        Canvas { context, _ in
            for star in StarField.night.bright {
                let light = star.glimmer(at: time), center = CGPoint(x: star.x, y: star.y)
                context.fill(Path(ellipseIn: CGRect(x: star.x - 7, y: star.y - 7, width: 14, height: 14)),
                             with: .radialGradient(Gradient(colors: [.white.opacity(0.30 * light), .clear]), center: center, startRadius: 0, endRadius: 7))
                context.fill(Path(ellipseIn: CGRect(x: star.x - star.radius, y: star.y - star.radius, width: 2 * star.radius, height: 2 * star.radius)),
                             with: .color(.white.opacity(light)))
            }
        }
        .allowsHitTesting(false)
    }
}

private struct ShootingStar: View {
    /// 0 to 1 on its way, otherwise nothing.
    let way: Double?

    var body: some View {
        Canvas { context, _ in
            guard let way else { return }
            let light = sin(Double.pi * way), length = 54 * light
            let x = 286 - 190 * way, y = 22 + 82 * way
            let head = CGPoint(x: x, y: y), tail = CGPoint(x: x + 0.918 * length, y: y - 0.396 * length)
            var streak = Path()
            streak.move(to: tail)
            streak.addLine(to: head)
            context.stroke(streak, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(light)]), startPoint: tail, endPoint: head),
                           style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        }
        .allowsHitTesting(false)
    }
}
