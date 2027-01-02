import SwiftUI
import SceneKit

/// One static scene graph per mounted card. No SCNActions or continuous
/// drawing. Playback changes only the diffuse light behind the cabinets.
struct StageWorld: NSViewRepresentable {
    let angle: Double
    func makeCoordinator() -> StageRig { StageRig() }
    func makeNSView(context:Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.camera
        view.antialiasingMode = .multisampling4X
        view.backgroundColor = .clear
        view.isPlaying = false
        view.rendersContinuously = false
        return view
    }
    func updateNSView(_ view:SCNView,context:Context) {
        let root = context.coordinator
        guard root.yaw != angle else { return }
        root.rotate(to:angle)
        view.needsDisplay = true
    }
    static func dismantleNSView(_ view: SCNView, coordinator: StageRig) {
        view.isPlaying = false
        view.scene = nil
    }
}

struct StagePlayer: View {
    @ObservedObject var tile: Tile
    @ObservedObject var player: PersonalMusicSession
    var legacy = false
    var externalPreview = false
    private var preview: Bool { tile.isPreview || externalPreview }
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.openURL) private var openURL
    @State private var selected: PersonalMusicSource = .apple
    @State private var angle = StageRig.initialYaw
    @State private var client = UUID()
    @State private var visible = false
    @State private var awake = true
    @State private var unlocked = true
    private var strength: Double {
        switch tile.finish {
        case .pearl, .dusk: return 1
        case .clear: return 0
        default: return 0.36
        }
    }
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var status: StageStatus {
        if preview { return .track("Sunlit","Mira West",playing:true) }
        guard let source = tile.musicSource else { return .disconnected }
        if let issue = player.issue {
            return issue == .denied ? .denied : .unavailable
        }
        if player.link == .changing { return .track(player.link.note ?? "",source.rawValue,playing:false) }
        guard let track = player.track, track.identity.source == source else { return .waiting }
        return track.title.isEmpty ? .empty : .track(track.title,player.link.note ?? track.artist,playing:track.playing && player.link.moving)
    }
    private var active: Bool { visible && awake && unlocked && !preview }
    private var light: Bool {
        !legacy && SceneMotion.supports3D &&
        status.lights(visible:visible,preview:preview,reduced:reduced,awake:awake && unlocked,
                      lowPower:lowPower,pendingPause:player.pending,paused:tile.motionPaused)
    }
    private func act(_ action: StageSurface<StudioWorld, StageRotation>.Action) {
        guard !preview else { return }
        switch action {
        case .select(let name): selected = name == "Spotify" ? .spotify : .apple
        case .connect:
            guard !player.pending else { return }
            player.connect(tile.musicSource ?? selected)
        case .previous: player.send(.back)
        case .play: player.send(.play)
        case .next: player.send(.next)
        case .settings:
            if let settings = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                openURL(settings)
            }
        case .disconnect:
            selected = tile.musicSource ?? selected
            player.disconnect()
        }
    }

    var body: some View {
        StageSurface(title:tile.title,source:(tile.musicSource ?? selected).rawValue,
                     status:status,english:OrbitLanguage.english,lights:light,preview:preview,
                     busy:player.pending,surfaceStrength:strength,action:act) {
            StudioWorld(legacy:legacy,angle:angle)
        } rotation: {
            StageRotation(angle:$angle,hidden:legacy || !SceneMotion.supports3D)
        }
        .allowsHitTesting(!preview)
        .background { if !preview { MeterVisibility(visible:$visible) } }
        .onChange(of:status.playing,initial:true) { _,playing in
            if !preview && !legacy { tile.motionAvailable = playing && SceneMotion.supports3D }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)) { _ in unlocked = false }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidBecomeActiveNotification)) { _ in unlocked = true }
        .onChange(of:active,initial:true) { _,next in player.display(client,visible:next) }
        .onChange(of:tile.musicSource) { _,_ in player.display(client,visible:active) }
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange).receive(on:RunLoop.main)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.screensDidSleepNotification)) { _ in awake = false }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.screensDidWakeNotification)) { _ in awake = true }
        .onDisappear { player.display(client,visible:false) }
    }
}

struct StudioWorld: View {
    let legacy: Bool
    let angle: Double
    var body: some View {
        if legacy {
            PlayerSleeve().frame(width:186,height:186)
                .clipShape(RoundedRectangle(cornerRadius:20,style:.continuous))
                .shadow(color:.black.opacity(0.3),radius:8,y:6)
        } else if SceneMotion.supports3D { StageWorld(angle:angle) }
        else { SceneStill(kind:.concert) }
    }
}

struct StageRotation: View {
    @Binding var angle: Double
    let hidden: Bool
    var body: some View {
        if !hidden {
            HStack(spacing:8) {
            Image(systemName:"rotate.3d").font(.system(size:14,weight:.medium)).accessibilityHidden(true)
            WidgetSlider(value:$angle,in:-Double.pi...Double.pi).frame(width:88,height:24)
                .accessibilityLabel(orbitText("Döndür","Rotate")).help(orbitText("Döndür","Rotate"))
            }
        }
    }
}
