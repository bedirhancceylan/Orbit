import SwiftUI
import SceneKit
import Engine

/// Procedural geometry, no scene assets or environmental maps.
private struct IslandFrame: Equatable {
    let angle, opening, fraction: Double
    let stream: Bool
    let sky: Int
    let night: Bool
}

private final class IslandModel {
    var previous: IslandFrame?
    let scene = SCNScene()
    let base = SCNNode()
    let cam = SCNNode()
    let kind: Kind
    let accent: NSColor
    let bronze = NSColor(srgbRed: 0.86, green: 0.47, blue: 0.18, alpha: 1)
    let sand = NSColor(srgbRed: 1, green: 0.80, blue: 0.41, alpha: 1)
    let night = NSColor(srgbRed: 0.09, green: 0.12, blue: 0.23, alpha: 1)
    let pine = NSColor(srgbRed: 0.10, green: 0.48, blue: 0.38, alpha: 1)
    var upper: SCNNode?, lower: SCNNode?, stream: SCNNode?, lid: SCNNode?
    var sky: SCNNode?
    let sunlight = SCNLight()
    let ambient = SCNLight()

    init(kind: Kind, tint: NSColor, reduceMotion: Bool) {
        self.kind = kind; accent = tint
        scene.rootNode.addChildNode(base)
        cam.camera = SCNCamera()
        cam.camera?.usesOrthographicProjection = true
        cam.camera?.orthographicScale = kind == .mac ? 3.06 : kind == .landscape ? 2.75 : 2.89
        cam.position = SCNVector3(0, kind == .hourglass ? 4.5 : 6.5, 10)
        cam.look(at: SCNVector3(0, kind == .hourglass ? 1.72 : 1.0, 0))
        scene.rootNode.addChildNode(cam)
        let fill = SCNNode()
        ambient.type = .ambient
        ambient.intensity = 415
        ambient.color = NSColor(srgbRed:0.90,green:0.91,blue:1,alpha:1)
        fill.light = ambient
        scene.rootNode.addChildNode(fill)
        let sun = SCNNode()
        sunlight.type = .directional
        sunlight.intensity = 820
        sunlight.castsShadow = true
        sunlight.shadowRadius = 4
        sunlight.shadowColor = NSColor.black.withAlphaComponent(0.32)
        sun.light = sunlight
        sun.position = SCNVector3(-3, 7, 5)
        sun.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(sun)
        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .directional
        rim.light?.color = NSColor(srgbRed:0.42,green:0.77,blue:1,alpha:1)
        rim.light?.intensity = 590
        rim.position = SCNVector3(4,3,-4)
        rim.look(at:SCNVector3Zero)
        scene.rootNode.addChildNode(rim)
        switch kind {
        case .hourglass: hourglass()
        case .mac: computer()
        case .landscape: hillside()
        default: break
        }
    }

    @discardableResult func put(_ geometry: SCNGeometry, _ color: NSColor, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat, parent: SCNNode? = nil) -> SCNNode {
        let part = SCNNode(geometry: geometry)
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.lightingModel = .blinn
        material.specular.contents = NSColor.white.withAlphaComponent(0.25)
        material.shininess = 0.55
        geometry.materials = [material]
        part.position = SCNVector3(x,y,z)
        (parent ?? base).addChildNode(part)
        return part
    }
    func box(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ r: CGFloat = 0.04) -> SCNBox {
        SCNBox(width: w, height: h, length: d, chamferRadius: r)
    }

    func hourglass() {
        put(SCNCylinder(radius: 1.74, height: 0.28), night, 0, -0.14, 0)
        put(SCNTorus(ringRadius: 1.68, pipeRadius:0.028), bronze,0,0,0)
        for s: CGFloat in [-1, 1] {
            put(SCNCylinder(radius: 1.25, height: 0.21), bronze, 0, 1.9 + s * 1.73, 0)
            put(SCNTorus(ringRadius: 1.08, pipeRadius: 0.046), sand, 0, 1.9 + s*1.59, 0)
            let glass = put(SCNCone(topRadius: 1, bottomRadius: 0.07, height: 1.63), NSColor(srgbRed:0.55,green:0.88,blue:1,alpha:1), 0, 1.9 + s*0.81, 0)
            glass.eulerAngles.z = s > 0 ? 0 : .pi
            glass.geometry?.firstMaterial?.transparency = 0.16
            glass.geometry?.firstMaterial?.writesToDepthBuffer = false
            glass.castsShadow = false
            glass.renderingOrder = 2
        }
        for n in 0..<3 {
            let a = CGFloat(n) * 2 * .pi / 3
            put(SCNCylinder(radius: 0.062, height: 3.5), bronze, 1.13*sin(a), 1.9, -1.13*cos(a))
        }
        upper = put(SCNCone(topRadius: 0.95, bottomRadius: 0.03, height: 1.58), sand, 0, 2.69, 0)
        lower = put(SCNCone(topRadius: 0, bottomRadius: 0.95, height: 1.58), sand, 0, 1.11, 0)
        stream = put(SCNCylinder(radius: 0.023, height: 1.58), sand, 0, 1.11, 0)
    }

    func computer() {
        let silver = NSColor(white: 0.77, alpha: 1)
        put(box(4.8,0.36,3.45,0.18), night, 0,-0.18,0)
        put(box(4.62,0.045,3.27,0.02), NSColor(srgbRed:0.35,green:0.23,blue:0.18,alpha:1),0,0,0)
        put(SCNCylinder(radius:0.40,height:0.04),bronze,1.85,0.035,0.4)
        put(box(3.2,0.12,2.2), silver,-0.25,0.07,0.15)
        put(box(1.1,0.03,0.59), .gray,-0.25,0.13,0.79)
        for row in 0..<5 {
            for col in 0..<13 {
                put(box(0.18,0.04,0.16,0.014), night, CGFloat(col)*0.217 - 1.55,0.15,CGFloat(row)*0.205-0.68)
            }
        }
        let n = SCNNode()
        lid = n; n.position = SCNVector3(-0.25,0.13,-0.94); base.addChildNode(n)
        put(box(3.2,2.13,0.10),silver,0,1.06,0,parent:n)
        put(box(3.1,2.02,0.07),night,0,1.06,0.052,parent:n)
        put(box(2.96,1.86,0.02,0.01),accent,0,1.06,0.095,parent:n)
        put(SCNSphere(radius: 0.32),sand,0.74,1.30,0.11,parent:n).scale.z = 0.015
        for i in 0..<3 {
            let c = NSColor(srgbRed: 0.24, green: 0.15 + CGFloat(i)*0.10, blue: 0.6, alpha: 1)
            let wave = put(SCNSphere(radius: 0.72), c, -0.72 + CGFloat(i)*0.72,0.5,0.13,parent:n)
            wave.scale = SCNVector3(1,0.47,0.02)
        }
        put(SCNCylinder(radius: 0.31,height: 0.63),.white,1.85,0.32,0.4)
        put(SCNCylinder(radius: 0.26,height: 0.02),.brown,1.85,0.64,0.4)
        put(SCNTorus(ringRadius: 0.14,pipeRadius: 0.04),.white,2.15,0.39,0.4).eulerAngles.x = .pi/2
    }

    func hillside() {
        put(SCNCylinder(radius: 2.28,height: 0.55), night,0,-0.29,0)
        put(SCNCylinder(radius: 2.31,height: 0.19), bronze,0,-0.17,0)
        put(SCNCylinder(radius: 2.34,height: 0.22), pine,0,0,0)
        put(SCNSphere(radius: 1.08), accent,0.57,0.1,1.13).scale = SCNVector3(1,0.06,0.6)
        put(box(1.77,1.25,1.43), sand,0.17,0.67,-0.58)
        let roof = put(SCNCone(topRadius: 0,bottomRadius: 1.61,height: 1.02),.systemRed,0.17,1.8,-0.58)
        (roof.geometry as? SCNCone)?.radialSegmentCount = 4
        roof.eulerAngles.y = .pi/4
        put(box(0.45,0.83,0.09),.brown,-0.05,0.5,0.16)
        put(box(0.43,0.47,0.10),.orange,0.63,0.78,0.16)
        put(box(0.28,0.88,0.30),night,0.76,1.88,-0.82)
        put(box(0.37,0.09,0.39),bronze,0.76,2.32,-0.82)
        put(box(0.055,0.48,0.04),night,0.63,0.78,0.223)
        put(box(0.44,0.055,0.04),night,0.63,0.78,0.223)
        put(SCNSphere(radius:0.043),sand,0.075,0.51,0.23)
        for i in 0..<3 {
            let x = -0.05 - CGFloat(i) * 0.15
            put(box(0.41,0.055,0.17),sand,x,0.14,0.33+CGFloat(i)*0.25)
        }
        for (x,z) in [(-1.46,0.35),(-1.37,-0.8),(1.65,0.05),(-0.88,1.1)] {
            put(SCNCylinder(radius: 0.092,height: 0.64),.brown,x,0.36,z)
            for j in 0...2 {
                put(SCNCone(topRadius: 0,bottomRadius: 0.49-0.07*CGFloat(j),height: 0.89), NSColor(srgbRed:0.09,green:0.43 + CGFloat(j)*0.07,blue:0.32,alpha:1),x,0.83+0.27*CGFloat(j),z)
            }
        }
        sky = put(SCNSphere(radius: 0.43),.yellow,1.43,2.53,-0.83)
    }
}

private struct IslandView: NSViewRepresentable {
    var kind: Kind
    var tint: Color
    var angle: Double
    var fraction: Double
    var running: Bool
    var opening: Double
    var sky: Int
    var night: Bool
    var animate: Bool
    @Environment(\.accessibilityReduceMotion) var reduced
    func makeCoordinator() -> IslandModel { IslandModel(kind: kind, tint: NSColor(tint), reduceMotion: reduced) }
    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.cam
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 24
        view.isPlaying = false
        view.rendersContinuously = false
        return view
    }
    func updateNSView(_ view: SCNView, context: Context) {
        let model = context.coordinator
        // The timer readout is independent. Freeze the sand, never the clock.
        let bounded = fraction.isFinite ? min(1,max(0,fraction)) : 0
        let sand = animate ? bounded : model.previous?.fraction ?? bounded
        let frame = IslandFrame(angle:angle,opening:opening,fraction:sand,stream:running && animate,
                                sky:sky,night:night)
        guard frame != model.previous else { return }
        model.previous = frame
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        defer { SCNTransaction.commit() }
        model.base.eulerAngles.y = angle
        model.lid?.eulerAngles.x = opening
        let a = cbrt(sand), b = cbrt(1-sand)
        model.upper?.scale = SCNVector3(a,a,a)
        model.lower?.scale = SCNVector3(b,b,b)
        model.upper?.position.y = 1.9 + a*0.79
        model.lower?.position.y = 0.32 + b*0.79
        model.stream?.isHidden = !frame.stream
        model.sunlight.intensity = night ? 310 : 820
        model.sky?.geometry?.firstMaterial?.diffuse.contents = sky > 0 ? NSColor.lightGray : night ? NSColor.white : NSColor.yellow
        model.sky?.scale.x = sky > 0 ? 2 : 1
        model.sky?.scale.y = sky > 0 ? 0.6 : 1
        view.needsDisplay = true
    }
    static func dismantleNSView(_ view:SCNView, coordinator:IslandModel) {
        view.isPlaying = false
        view.scene = nil
    }
}

// Only schedule redraws. The countdown owns its deadline independently of visibility.
struct IslandDrawSchedule: TimelineSchedule, Equatable {
    let live: Bool
    private let running: Bool

    init(visible: Bool, awake: Bool, unlocked: Bool, preview: Bool, running: Bool) {
        live = visible && awake && unlocked && !preview
        self.running = running
    }

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        // Supply one frame but no future wakeups. Keep the same scene and controls mounted.
        guard live else { return AnySequence(CollectionOfOne(startDate)) }
        let active: PeriodicTimelineSchedule = .periodic(from: startDate, by: running ? 1 : 60)
        return AnySequence(active.entries(from: startDate, mode: mode))
    }
}

struct IslandPresentation {
    let kind: Kind
    let supports3D: Bool

    var showsPower: Bool { kind == .mac }
    var showsLid: Bool { kind == .mac && supports3D }
    // The hourglass still needs its clock even when the sand is a still image.
    var usesTimeline: Bool { kind != .mac || supports3D }

    func powerLabel(_ reading: SystemReadings.Power) -> String {
        if reading.hasBattery == false { return "AC" }
        guard let level = reading.level, (0...1).contains(level) else {
            return reading.plugged ? "AC" : orbitText("Pil —","Battery —")
        }
        let percent = Int((level * 100).rounded())
        return orbitText("Pil %\(percent)","Battery \(percent)%") + (reading.charging ? " ⚡︎" : "")
    }

    func refreshPower(hasBattery: Bool?) -> Bool {
        showsPower && (supports3D || hasBattery != false)
    }
}

// Keep battery updates local to the readout, independent of scene rendering.
private struct IslandPower: View {
    let presentation: IslandPresentation
    let live: Bool
    @State private var power = ""

    var body: some View {
        Text(power).monospacedDigit()
            .task(id: live) {
                while live && !Task.isCancelled {
                    let p = SystemReadings.power(includeAdapter: presentation.supports3D)
                    let label = presentation.powerLabel(p)
                    if power != label { power = label }
                    guard presentation.refreshPower(hasBattery: p.hasBattery) else { return }
                    try? await Task.sleep(for: .seconds(30))
                }
            }
    }
}

struct IslandTile: View {
    @ObservedObject var tile: Tile
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var visible = false
    @State private var awake = true
    @State private var unlocked = true
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var angle = -0.45
    @State private var lid = -0.24
    @State private var weather: Reading?
    @State private var notice: String?
    @State private var loading = false
    @State private var weatherTask: Task<Void, Never>?
    private func isNight(_ now: Date) -> Bool {
        guard tile.kind == .landscape else { return false }
        if let place = tile.sourcePlace {
            return ClockSun(now).elevation(place.latitude, place.longitude) < -0.833
        }
        return !(7...18).contains(Calendar.current.component(.hour, from: now))
    }
    private func clearWeather() {
        weatherTask?.cancel()
        weatherTask = nil
        loading = false
        weather = nil
        notice = nil
    }
    var body: some View {
        if tile.isPreview {
            StudioScenePoster(kind:tile.kind,title:tile.title)
        } else if tile.kind == .concert {
            StagePlayer(tile:tile,player:tile.musicSession)
        } else {
            island
        }
    }
    @ViewBuilder private func scene(_ presentation: IslandPresentation, schedule: IslandDrawSchedule) -> some View {
        let k = presentation.kind
        if presentation.usesTimeline {
            let motion = SceneMotion(visible:schedule.live,awake:awake,reduced:reduced,
                                     lowPower:lowPower,paused:tile.motionPaused)
            TimelineView(schedule) { tick in
                VStack(spacing: 6) {
                    Group {
                        if presentation.supports3D {
                            IslandView(kind: k, tint: tile.tint, angle: angle, fraction: tile.timer.fraction(at: tick.date), running: tile.timer.running,
                               opening: lid, sky: weather?.weatherCode ?? 0, night: isNight(tick.date),
                               animate:motion.canAnimate)
                        } else { SceneStill(kind:k) }
                    }
                        .id(tile.accent).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false)
                        .overlay {
                            if k == .hourglass { Color.clear.contentShape(Rectangle()).onTapGesture { tile.toggle() } }
                        }
                    if k == .hourglass {
                        HStack(spacing: 14) {
                            Button { tile.toggle() } label: { Image(systemName: tile.timer.ringing ? "stop.fill" : tile.timer.running ? "pause.fill" : "play.fill") }
                                .accessibilityLabel(tile.timer.ringing ? orbitText("Durdur","Stop") : tile.timer.running ? orbitText("Duraklat","Pause") : orbitText("Başlat","Start"))
                            Text(tile.timer.display(at: tick.date)).monospacedDigit().font(.title.bold())
                            Button { tile.reset() } label: { Image(systemName: "arrow.counterclockwise") }
                                .accessibilityLabel(orbitText("Sıfırla","Reset"))
                        }
                    }
                }
            }
        } else {
            SceneStill(kind:k).allowsHitTesting(false)
        }
    }
    private var island: some View {
        let k = tile.kind
        let presentation = IslandPresentation(kind:k, supports3D:SceneMotion.supports3D)
        let schedule = IslandDrawSchedule(visible: visible, awake: awake, unlocked: unlocked,
                                          preview: tile.isPreview, running: tile.timer.running)
        return VStack(spacing: 5) {
            HStack {
                Text(tile.title).font(.headline).lineLimit(1)
                Spacer()
                if presentation.supports3D { WidgetSlider(value: $angle, in: -Double.pi...Double.pi).frame(width: 104).accessibilityLabel(orbitText("Döndür","Rotate")).help(orbitText("Döndür","Rotate")) }
            }
            scene(presentation, schedule:schedule)
            if presentation.showsPower {
                HStack {
                    if presentation.showsLid {
                        Text(orbitText("Kapak","Lid"))
                        WidgetSlider(value: $lid, in: -0.5...1.53)
                            .accessibilityLabel(orbitText("Kapak açısı","Lid angle"))
                    }
                    IslandPower(presentation:presentation, live:schedule.live)
                }
            } else if k == .landscape {
                HStack {
                    PlaceChooser(current: tile.sourcePlace) { match in
                        clearWeather()
                        tile.chooseSourcePlace(match.place)
                    }
                    Button(orbitText("Open-Meteo’ya gönder", "Send to Open-Meteo")) {
                        guard let place = tile.sourcePlace else { return }
                        loading = true
                        weatherTask = Task { @MainActor in
                            do {
                                let value = try await Feed.fetch(.landscape, input: place.coordinates)
                                guard !Task.isCancelled else { return }
                                weather = value
                                notice = nil
                            } catch {
                                guard !Task.isCancelled else { return }
                                notice = error.localizedDescription
                            }
                            loading = false
                        }
                    }.disabled(loading || tile.sourcePlace == nil)
                }.disabled(tile.isPreview)
        .background { if !tile.isPreview { MeterVisibility(visible:$visible) } }
        .onAppear { if !tile.isPreview { tile.motionAvailable = SceneMotion.supports3D } }
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.screensDidSleepNotification)) { _ in awake = false }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.screensDidWakeNotification)) { _ in awake = true }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)) { _ in unlocked = false }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidBecomeActiveNotification)) { _ in unlocked = true }
                    .onChange(of: tile.sourcePlace) { _,_ in clearWeather() }
                    .onDisappear { clearWeather() }
                if loading { ProgressView().controlSize(.small) }
                else if let notice { Text(notice).font(.caption).foregroundStyle(.orange) }
                else if let weather { Label(weather.headline + " · CC BY 4.0", systemImage: weather.symbol).font(.callout) }
                else { Text(orbitText("İsteğe bağlı hava · CC BY 4.0", "Optional weather · CC BY 4.0")).font(.caption) }
            }
        }.disabled(tile.isPreview)
        .background { if !tile.isPreview { MeterVisibility(visible:$visible) } }
        .onAppear { if !tile.isPreview { tile.motionAvailable = SceneMotion.supports3D } }
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.screensDidSleepNotification)) { _ in awake = false }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.screensDidWakeNotification)) { _ in awake = true }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)) { _ in unlocked = false }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidBecomeActiveNotification)) { _ in unlocked = true }
    }
}
