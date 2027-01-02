import SwiftUI
import SceneKit
import QuartzCore
import Engine

/// What a scene shows at one moment. Two equal poses are never drawn twice.
struct IslandPose: Equatable {
    static let front = -0.45
    var angle = IslandPose.front
    /// The share of the sand that is still in the upper glass.
    var sand = 1.0
    var pouring = false
    var lid = MacLid.open
    /// After a click the lid moves by itself. A slider sets it directly.
    var gliding = false
    var sky = CottageSky.clear
    var night = false
    var lean = SceneLean()
}

/// How far a scene leans towards the pointer, from -1 to 1 on both axes.
struct SceneLean: Equatable {
    /// The turn and the tip at the edge of the card, in radians. A larger tip would leave the picture at the bottom.
    static let turn = 0.16, tip = 0.03
    var x = 0.0, y = 0.0

    init() {}
    /// From the middle of the card, in twenty steps to each side. A hand that almost rests draws nothing.
    init(_ point: CGPoint, in room: CGSize) {
        func share(_ place: CGFloat, _ length: CGFloat) -> Double {
            guard length > 0, place.isFinite else { return 0 }
            return (min(1, max(-1, Double(place / length) * 2 - 1)) * 20).rounded() / 20
        }
        x = share(point.x, room.width)
        y = share(point.y, room.height)
    }
}

/// The order in which the parts of a scene come: what lies at the bottom first, then from the back to the front.
enum SceneBuild {
    /// From below to the place, in units of the scene.
    static let rise = 0.35
    static func order(_ places: [(y: Double, z: Double)]) -> [Int] {
        func depth(_ place: (y: Double, z: Double)) -> Double { place.y < 0.05 ? -100 + place.y : place.z }
        return places.indices.sorted { a, b in
            let first = depth(places[a]), second = depth(places[b])
            return first == second ? a < b : first < second
        }
    }

    /// Lets every part rise into its place once. The model itself stands at the end already, so nothing is missing on a
    /// Mac that plays nothing.
    static func play(_ parts: [SCNNode]) {
        for (index, number) in order(parts.map { (y: Double($0.position.y), z: Double($0.position.z)) }).enumerated() {
            let part = parts[number], place = part.position
            let fade = CABasicAnimation(keyPath: "opacity"), way = CABasicAnimation(keyPath: "position")
            fade.fromValue = 0
            fade.toValue = part.opacity
            way.fromValue = NSValue(scnVector3: SCNVector3(place.x, place.y - CGFloat(rise), place.z))
            way.toValue = NSValue(scnVector3: place)
            for motion in [fade, way] {
                motion.duration = CardLook.Pace.arrive.rawValue
                motion.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
                let play = SCNAnimation(caAnimation: motion)
                play.startDelay = CardLook.wave(index, of: parts.count)
                play.fillsBackward = true
                part.addAnimation(play, forKey: "arrive." + (motion.keyPath ?? ""))
            }
        }
    }

    /// The model already has the final values. Leave other animations on the same nodes alone.
    static func stop(_ parts: [SCNNode]) -> Bool {
        var stopped = false
        for part in parts {
            for key in part.animationKeys where key == "arrive.position" || key == "arrive.opacity" {
                part.removeAnimation(forKey: key)
                stopped = true
            }
        }
        return stopped
    }
}

/// Holds a new scene back until its first picture is drawn. Building that one takes a moment, and the parts would have
/// arrived before anybody sees them.
@MainActor final class SceneCurtain: NSObject, SCNSceneRendererDelegate {
    private let scene: SCNScene
    private let open: @MainActor () -> Void
    private weak var view: SCNView?
    private var closed = true

    init(_ scene: SCNScene, in view: SCNView, open: @escaping @MainActor () -> Void) {
        self.scene = scene
        self.view = view
        self.open = open
        super.init()
        scene.rootNode.opacity = 0
        view.delegate = self
        // A scene never stays away, even where no picture is reported.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            self?.lift()
        }
    }
    nonisolated func renderer(_ renderer: SCNSceneRenderer, didRenderScene scene: SCNScene, atTime time: TimeInterval) {
        Task { @MainActor [weak self] in self?.lift() }
    }
    @discardableResult func lift(animated: Bool = true) -> Bool {
        guard closed else { return false }
        closed = false
        view?.delegate = nil
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        scene.rootNode.opacity = 1
        if animated { open() }
        SCNTransaction.commit()
        view?.needsDisplay = true
        return true
    }
}

/// Where a scene is seen from. The scale is half the height of the view in
/// units of the scene.
struct IslandCamera {
    let scale, height, target: Double

    static func of(_ kind: Kind) -> IslandCamera {
        switch kind {
        case .hourglass: return .init(scale: 2.72, height: 4.5, target: 1.72)
        case .mac: return .init(scale: 2.53, height: 6.3, target: 0.8)
        default: return .init(scale: 2.55, height: 6.5, target: 1)
        }
    }
}

/// Procedural geometry, no scene assets or environmental maps.
final class IslandModel {
    let scene = SCNScene()
    /// Turns with the slider. The sky and the outline of the glass stay outside.
    let base = SCNNode()
    let cam = SCNNode()
    let kind: Kind
    private(set) var shown: IslandPose?
    private let accent: NSColor
    /// The card has a light finish, where pale glass would disappear.
    private let light: Bool
    private let bronze = NSColor(srgbRed: 0.86, green: 0.47, blue: 0.18, alpha: 1)
    private let sand = IslandModel.ink(0xFFCE74)
    private let night = NSColor(srgbRed: 0.09, green: 0.12, blue: 0.23, alpha: 1)
    private let pine = NSColor(srgbRed: 0.10, green: 0.48, blue: 0.38, alpha: 1)
    private var upper: SCNNode?, lower: SCNNode?, stream: SCNNode?, lid: SCNNode?, window: SCNNode?
    /// What is turned over stands on its base: the side that it shows, its tilt and the glass itself.
    private let side = SCNNode(), tilt = SCNNode(), glass = SCNNode()
    private var edges: [SCNNode] = []
    /// The sun or the moon. Only the cottage has one.
    private(set) var ball: SCNNode?
    private(set) var cloud: SCNNode?
    private let vapor = SCNMaterial()
    private let sunlight = SCNLight()
    private let ambient = SCNLight()
    private var curtain: SceneCurtain?

    init(kind: Kind, tint: NSColor, light: Bool = false) {
        self.kind = kind
        accent = tint
        self.light = light
        scene.rootNode.addChildNode(base)
        let view = IslandCamera.of(kind)
        cam.camera = SCNCamera()
        cam.camera?.usesOrthographicProjection = true
        cam.camera?.orthographicScale = view.scale
        cam.position = SCNVector3(0, view.height, 10)
        cam.look(at: SCNVector3(0, view.target, 0))
        scene.rootNode.addChildNode(cam)
        let fill = SCNNode()
        ambient.type = .ambient
        ambient.intensity = 415
        ambient.color = Self.daylight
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
        rim.light?.color = NSColor(srgbRed: 0.42, green: 0.77, blue: 1, alpha: 1)
        rim.light?.intensity = 590
        rim.position = SCNVector3(4, 3, -4)
        rim.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(rim)
        switch kind {
        case .hourglass: hourglass()
        case .mac: computer()
        case .landscape: hillside()
        default: break
        }
    }

    private static let daylight = NSColor(srgbRed: 0.90, green: 0.91, blue: 1, alpha: 1)
    private static func ink(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    @discardableResult
    private func put(_ geometry: SCNGeometry, _ color: NSColor, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat, shine: CGFloat = 0.25, parent: SCNNode? = nil) -> SCNNode {
        let part = SCNNode(geometry: geometry)
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.lightingModel = .blinn
        material.specular.contents = shine > 0 ? NSColor.white.withAlphaComponent(shine) : NSColor.black
        material.shininess = 0.55
        geometry.materials = [material]
        part.position = SCNVector3(x, y, z)
        (parent ?? base).addChildNode(part)
        return part
    }
    private func box(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, _ r: CGFloat = 0.04) -> SCNBox {
        SCNBox(width: w, height: h, length: d, chamferRadius: r)
    }

    // MARK: Hourglass

    private func hourglass() {
        put(SCNCylinder(radius: 1.40, height: 0.28), night, 0, -0.14, 0)
        put(SCNTorus(ringRadius: 1.34, pipeRadius: 0.028), bronze, 0, 0, 0)
        base.addChildNode(side)
        side.addChildNode(tilt)
        tilt.addChildNode(glass)
        side.position.y = CGFloat(GlassTurn.middle)
        glass.pivot = SCNMatrix4MakeTranslation(0, CGFloat(GlassTurn.middle), 0)
        for s: CGFloat in [-1, 1] {
            put(SCNCylinder(radius: 1.25, height: 0.21), bronze, 0, 1.9 + s * 1.73, 0, parent: glass)
            put(SCNTorus(ringRadius: 1.08, pipeRadius: 0.046), sand, 0, 1.9 + s * 1.59, 0, parent: glass)
            let bulb = put(SCNCone(topRadius: 1, bottomRadius: 0.07, height: 1.63), glassInk, 0, 1.9 + s * 0.81, 0, shine: 0.55, parent: glass)
            bulb.eulerAngles.z = s > 0 ? 0 : .pi
            bulb.castsShadow = false
            bulb.renderingOrder = 2
            let material = bulb.geometry?.firstMaterial
            material?.lightingModel = .phong
            material?.transparency = 0.07
            material?.writesToDepthBuffer = false
            outline(s)
        }
        for n in 0..<3 {
            let a = CGFloat(n) * 2 * .pi / 3
            put(SCNCylinder(radius: 0.062, height: 3.5), bronze, 1.13 * sin(a), 1.9, -1.13 * cos(a), parent: glass)
        }
        upper = put(SCNCone(topRadius: 0.95, bottomRadius: 0.03, height: 1.58), sand, 0, 2.69, 0, parent: glass)
        lower = put(SCNCone(topRadius: 0, bottomRadius: 0.95, height: 1.58), sand, 0, 1.11, 0, parent: glass)
        stream = put(SCNCylinder(radius: 0.023, height: 1.58), sand, 0, 1.11, 0, parent: glass)
        stream?.opacity = 0
    }

    private var glassInk: NSColor { Self.ink(light ? 0x4E7F92 : 0xBFEFFF) }

    /// Two thin lines along the edge of a bulb. Empty glass is almost clear, and
    /// without them it has no shape. The camera never moves and a cone looks the
    /// same from every side, so the lines belong to the scene and do not turn.
    private func outline(_ s: CGFloat) {
        let view = IslandCamera.of(.hourglass)
        let slope: CGFloat = 0.93 / 1.63
        let edge = acos(s * slope * CGFloat(view.height - view.target) / 10)
        for side in [edge, -edge] {
            let turn = SCNNode()
            turn.eulerAngles.y = side
            scene.rootNode.addChildNode(turn)
            edges.append(turn)
            let length = 1.63 * sqrt(1 + slope * slope)
            let line = put(SCNCylinder(radius: 0.011, height: length), glassInk, 0, 1.9 + s * 0.81, 0.535, parent: turn)
            line.eulerAngles.x = s * atan(slope)
            line.castsShadow = false
            line.renderingOrder = 3
            let material = line.geometry?.firstMaterial
            material?.lightingModel = .constant
            material?.transparency = 0.42
            material?.writesToDepthBuffer = false
        }
    }

    // MARK: Laptop

    private func computer() {
        let silver = NSColor(white: 0.77, alpha: 1)
        put(box(4.8, 0.36, 3.45, 0.18), night, 0, -0.18, 0)
        // Matt and clear of the desk. Its edge is thinner than a point, and a
        // highlight there would break into dashes.
        put(box(4.62, 0.045, 3.27, 0), NSColor(srgbRed: 0.35, green: 0.23, blue: 0.18, alpha: 1), 0, 0.03, 0, shine: 0)
        put(SCNCylinder(radius: 0.40, height: 0.04), bronze, 1.85, 0.0725, 0.4)
        put(box(3.2, 0.12, 2.2), silver, -0.25, 0.07, 0.15)
        put(box(1.1, 0.03, 0.59), .gray, -0.25, 0.13, 0.79)
        for row in 0..<4 {
            for col in 0..<10 {
                put(box(0.24, 0.04, 0.20, 0.014), night, CGFloat(col) * 0.28 - 1.51, 0.15, CGFloat(row) * 0.25 - 0.645, shine: 0)
            }
        }
        let n = SCNNode()
        lid = n
        n.position = SCNVector3(-0.25, 0.13, -0.94)
        base.addChildNode(n)
        put(box(3.2, 2.13, 0.10), silver, 0, 1.06, 0, parent: n)
        put(box(3.1, 2.02, 0.07), night, 0, 1.06, 0.052, parent: n)
        put(box(2.96, 1.86, 0.02, 0.01), accent, 0, 1.06, 0.095, parent: n)
        put(SCNSphere(radius: 0.32), sand, 0.74, 1.30, 0.11, parent: n).scale.z = 0.015
        for i in 0..<3 {
            let c = NSColor(srgbRed: 0.24, green: 0.15 + CGFloat(i) * 0.10, blue: 0.6, alpha: 1)
            let wave = put(SCNSphere(radius: 0.72), c, -0.72 + CGFloat(i) * 0.72, 0.5, 0.13, parent: n)
            wave.scale = SCNVector3(1, 0.47, 0.02)
        }
        put(SCNCylinder(radius: 0.31, height: 0.63), .white, 1.85, 0.32, 0.4)
        put(SCNCylinder(radius: 0.26, height: 0.02), .brown, 1.85, 0.64, 0.4)
        put(SCNTorus(ringRadius: 0.14, pipeRadius: 0.04), .white, 2.15, 0.39, 0.4).eulerAngles.x = .pi / 2
    }

    // MARK: Cottage

    private func hillside() {
        put(SCNCylinder(radius: 2.28, height: 0.55), night, 0, -0.29, 0)
        put(SCNCylinder(radius: 2.31, height: 0.19), bronze, 0, -0.17, 0)
        put(SCNCylinder(radius: 2.34, height: 0.22), pine, 0, 0, 0)
        put(SCNSphere(radius: 1.08), accent, 0.57, 0.1, 1.13).scale = SCNVector3(1, 0.06, 0.6)
        put(box(1.77, 1.25, 1.43), sand, 0.17, 0.67, -0.58)
        let roof = put(SCNCone(topRadius: 0, bottomRadius: 1.61, height: 1.02), .systemRed, 0.17, 1.8, -0.58)
        (roof.geometry as? SCNCone)?.radialSegmentCount = 4
        roof.eulerAngles.y = .pi / 4
        put(box(0.45, 0.83, 0.09), .brown, -0.05, 0.5, 0.16)
        window = put(box(0.43, 0.47, 0.10), .orange, 0.63, 0.78, 0.16)
        put(box(0.28, 0.88, 0.30), night, 0.76, 1.88, -0.82)
        put(box(0.37, 0.09, 0.39), bronze, 0.76, 2.32, -0.82)
        put(box(0.055, 0.48, 0.04), night, 0.63, 0.78, 0.223)
        put(box(0.44, 0.055, 0.04), night, 0.63, 0.78, 0.223)
        put(SCNSphere(radius: 0.043), sand, 0.075, 0.51, 0.23)
        for i in 0..<3 {
            put(box(0.41, 0.055, 0.17), sand, -0.05 - CGFloat(i) * 0.15, 0.14, 0.33 + CGFloat(i) * 0.25)
        }
        for (x, z) in [(-1.46, 0.35), (-1.37, -0.8), (1.65, 0.05), (-0.88, 1.1)] {
            put(SCNCylinder(radius: 0.092, height: 0.64), .brown, x, 0.36, z)
            for j in 0...2 {
                let green = NSColor(srgbRed: 0.09, green: 0.43 + CGFloat(j) * 0.07, blue: 0.32, alpha: 1)
                put(SCNCone(topRadius: 0, bottomRadius: 0.49 - 0.07 * CGFloat(j), height: 0.89), green, x, 0.83 + 0.27 * CGFloat(j), z)
            }
        }
        skyline()
    }

    /// The sky stands beside the island and does not turn with it. In this place
    /// neither the roof nor the chimney nor a tree reaches it at any angle.
    private func skyline() {
        let place = CottageSky.ball
        let sun = put(SCNSphere(radius: CottageSky.radius), .white, place.x, place.y, place.z, shine: 0, parent: scene.rootNode)
        sun.castsShadow = false
        ball = sun
        vapor.lightingModel = .blinn
        vapor.specular.contents = NSColor.black
        vapor.emission.intensity = 0.25
        let group = SCNNode()
        for (x, y, radius) in [(-0.27, -0.04, 0.22), (0, 0.04, 0.30), (0.27, -0.04, 0.22)] as [(CGFloat, CGFloat, CGFloat)] {
            let puff = SCNSphere(radius: radius)
            puff.materials = [vapor]
            let node = SCNNode(geometry: puff)
            node.castsShadow = false
            node.position = SCNVector3(x, y, 0)
            group.addChildNode(node)
        }
        scene.rootNode.addChildNode(group)
        cloud = group
    }

    // MARK: Pose

    /// Runs one change over the given time, or at once.
    private func ease(_ seconds: Double, _ curve: CAMediaTimingFunctionName = .easeOut, _ change: () -> Void) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = seconds
        SCNTransaction.disableActions = seconds == 0
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: curve)
        change()
        SCNTransaction.commit()
    }

    /// True if there is something new to draw. The first pose never moves.
    @MainActor func show(_ pose: IslandPose, still: Bool) -> Bool {
        var pose = pose
        if still { pose.lean = SceneLean() }
        // Motion can stop before the first frame or during the build, even with an unchanged pose.
        var stopped = false
        if still, let curtain {
            stopped = curtain.lift(animated: false) || SceneBuild.stop(parts)
            self.curtain = nil
        }
        guard pose != shown else { return stopped }
        let old = shown
        shown = pose
        let calm = still || old == nil
        // The outline of the glass does not turn, so the hourglass never tips.
        let tip = kind == .hourglass ? 0 : pose.lean.y * SceneLean.tip
        ease(0) { base.eulerAngles = SCNVector3(CGFloat(tip), CGFloat(pose.angle + pose.lean.x * SceneLean.turn), 0) }
        // The pointer leans the scene in many small steps. They must not cut short what still moves by itself.
        switch kind {
        case .hourglass: if old?.sand != pose.sand || old?.pouring != pose.pouring { pour(pose, after: old, calm: calm) }
        case .mac:
            if old?.lid != pose.lid { ease(calm || !pose.gliding ? 0 : 0.30, .easeInEaseOut) { lid?.eulerAngles.x = CGFloat(pose.lid) } }
        default: if old?.night != pose.night || old?.sky != pose.sky { shine(pose, after: old, calm: calm) }
        }
        return true
    }

    /// What can arrive: everything but the camera and the lights.
    var parts: [SCNNode] {
        let around = scene.rootNode.childNodes.filter { $0 !== base && $0.camera == nil && $0.light == nil }
        return around + base.childNodes
    }

    /// Lets the scene build itself once in this view.
    @MainActor func arrive(in view: SCNView) {
        curtain = SceneCurtain(scene, in: view) { [weak self] in
            if let self { SceneBuild.play(self.parts) }
        }
    }

    private func pour(_ pose: IslandPose, after old: IslandPose?, calm: Bool) {
        // The sand only rises after a reset. Then it returns once. Every other
        // change follows the clock and needs no movement of its own.
        let returns = pose.sand > (old?.sand ?? pose.sand) + 0.02, turns = !calm && GlassTurn.begins(old?.sand ?? 1, pose.sand)
        ease(calm || turns || !returns ? 0 : 0.35) {
            // The sand still lies below while the glass turns over.
            if turns { turnOver() }
            let a = max(0.001, cbrt(pose.sand)), b = max(0.001, cbrt(1 - pose.sand))
            upper?.scale = SCNVector3(a, a, a)
            lower?.scale = SCNVector3(b, b, b)
            upper?.position.y = CGFloat(1.9 + a * 0.79)
            lower?.position.y = CGFloat(0.32 + b * 0.79)
        }
        ease(calm || turns ? 0 : 0.15) { stream?.opacity = pose.pouring ? 1 : 0 }
    }
    private func turnOver() {
        GlassTurn.play(side: side, tilt: tilt, glass: glass, edges: edges, angle: Double(base.eulerAngles.y))
        for part in [upper, lower].compactMap({ $0 }) {
            GlassTurn.keep(part, "scale", NSValue(scnVector3: part.scale))
            GlassTurn.keep(part, "position", NSValue(scnVector3: part.position))
        }
        // Nothing falls on the way.
        if let stream { GlassTurn.keep(stream, "opacity", 0) }
    }

    private func shine(_ pose: IslandPose, after old: IslandPose?, calm: Bool) {
        ease(calm ? 0 : old?.night == pose.night ? 0.35 : 0.8) {
            sunlight.intensity = (pose.night ? 180 : 820) * (pose.sky == .heavy ? 0.7 : 1)
            sunlight.color = pose.night ? Self.ink(0x9DB4FF) : NSColor.white
            ambient.intensity = pose.night ? 210 : 415
            ambient.color = pose.night ? Self.ink(0xAAB8FF) : Self.daylight
            window?.geometry?.firstMaterial?.emission.contents = pose.night ? Self.ink(0xFFB84D) : NSColor.black
            // The moon and the sun shine by themselves, otherwise they look like a balloon.
            let disc = Self.ink(pose.night ? 0xE8ECFF : 0xFFD24A)
            ball?.geometry?.firstMaterial?.diffuse.contents = disc
            ball?.geometry?.firstMaterial?.emission.contents = disc
            ball?.geometry?.firstMaterial?.emission.intensity = pose.night ? 0.6 : 0.3
        }
        ease(calm ? 0 : 0.35) {
            let covered = pose.sky == .overcast || pose.sky == .heavy
            ball?.opacity = covered ? 0 : 1
            cloud?.opacity = pose.sky == .clear ? 0 : 1
            let place = CottageSky.ball, shift = covered ? CottageSky.cover : CottageSky.beside
            cloud?.position = SCNVector3(place.x + shift.x, place.y + shift.y, place.z + shift.z)
            let size: CGFloat = covered ? 1.4 : 1
            cloud?.scale = SCNVector3(size, size, size)
            let tone = Self.ink(pose.sky == .heavy ? 0x8E99AB : covered ? 0xC9D0DB : 0xFFFFFF)
            vapor.diffuse.contents = tone
            vapor.emission.contents = tone
        }
    }
}

struct IslandView: NSViewRepresentable {
    let kind: Kind
    let tint: Color
    let pose: IslandPose
    /// Nothing may move. Every change is drawn at once.
    let still: Bool
    var light = false
    /// The scene comes to the desktop and builds itself. Only a new view asks for it.
    var arrives = false

    func makeCoordinator() -> IslandModel { IslandModel(kind: kind, tint: NSColor(tint), light: light) }
    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.cam
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        // Only for what a person starts and for the moment of a change. Between them nothing is drawn.
        view.preferredFramesPerSecond = 60
        view.isPlaying = false
        view.rendersContinuously = false
        if arrives { context.coordinator.arrive(in: view) }
        return view
    }
    func updateNSView(_ view: SCNView, context: Context) {
        if context.coordinator.show(pose, still: still) { view.needsDisplay = true }
    }
    static func dismantleNSView(_ view: SCNView, coordinator: IslandModel) {
        view.isPlaying = false
        view.scene = nil
    }
}

/// Hands the lean to the model picture by picture, so the spring can get a new goal on its way.
struct LeaningIsland: View, Animatable {
    let kind: Kind
    let tint: Color
    var pose: IslandPose
    let still: Bool
    let light: Bool
    let arrives: Bool
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(pose.lean.x, pose.lean.y) }
        set { (pose.lean.x, pose.lean.y) = (newValue.first, newValue.second) }
    }
    var body: some View { IslandView(kind: kind, tint: tint, pose: pose, still: still, light: light, arrives: arrives) }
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
    /// The hourglass still needs its clock even when the sand is a still image.
    /// The laptop only changes when a person moves it.
    var usesTimeline: Bool { kind != .mac }

    /// Without a battery nothing on the card can change.
    func refreshPower(hasBattery: Bool?) -> Bool { showsPower && hasBattery != false }
}

/// The three cards with a scene of their own and the music stage. Visibility,
/// sleep and the lock of the session are watched here, once for all of them.
struct IslandTile: View {
    @ObservedObject var tile: Tile
    @State private var visible = false
    @State private var awake = true
    @State private var unlocked = true

    var body: some View {
        if tile.kind == .concert {
            StagePlayer(tile: tile, player: tile.musicSession)
        } else {
            island
        }
    }

    private var island: some View {
        let stage = IslandPresentation(kind: tile.kind, supports3D: SceneMotion.supports3D)
        let schedule = IslandDrawSchedule(visible: visible, awake: awake, unlocked: unlocked,
                                          preview: tile.isPreview, running: tile.timer.running)
        return Group {
            if stage.usesTimeline {
                TimelineView(schedule) { tick in card(stage, live: schedule.live, now: tick.date) }
            } else {
                card(stage, live: schedule.live, now: .now)
            }
        }
        .buttonStyle(CardPress(dims: true))
        .inert(tile)
        .background { if !tile.isPreview { MeterVisibility(visible: $visible) } }
        .onAppear { if !tile.isPreview { tile.motionAvailable = SceneMotion.supports3D } }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidSleepNotification)) { _ in awake = false }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidWakeNotification)) { _ in awake = true }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidResignActiveNotification)) { _ in unlocked = false }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification)) { _ in unlocked = true }
    }

    @ViewBuilder private func card(_ stage: IslandPresentation, live: Bool, now: Date) -> some View {
        switch tile.kind {
        case .hourglass: HourglassCard(tile: tile, stage: stage, now: now)
        case .mac: MacCard(tile: tile, stage: stage, live: live)
        default: CottageCard(tile: tile, stage: stage, now: now)
        }
    }
}
