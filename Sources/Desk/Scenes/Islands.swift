import SwiftUI
import SceneKit
import Engine

/// Procedural geometry, no scene assets or environmental maps.
private final class IslandModel {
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
        cam.camera?.orthographicScale = kind == .concert ? 2.85 : kind == .mac ? 3.45 : 3.18
        cam.position = SCNVector3(0, kind == .hourglass ? 4.5 : 6.5, 10)
        cam.look(at: SCNVector3(0, kind == .hourglass ? 1.72 : 1.0, 0))
        scene.rootNode.addChildNode(cam)
        let fill = SCNNode()
        ambient.type = .ambient
        ambient.intensity = 540
        fill.light = ambient
        scene.rootNode.addChildNode(fill)
        let sun = SCNNode()
        sunlight.type = .directional
        sunlight.intensity = 1020
        sunlight.castsShadow = true
        sunlight.shadowRadius = 4
        sunlight.shadowColor = NSColor.black.withAlphaComponent(0.32)
        sun.light = sunlight
        sun.position = SCNVector3(-3, 7, 5)
        sun.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(sun)
        switch kind {
        case .hourglass: hourglass()
        case .mac: computer()
        case .landscape: hillside()
        default: stage(reduceMotion)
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
        put(SCNCylinder(radius: 1.94, height: 0.28), sand, 0, -0.14, 0)
        for s: CGFloat in [-1, 1] {
            put(SCNCylinder(radius: 1.25, height: 0.21), bronze, 0, 1.9 + s * 1.73, 0)
            put(SCNTorus(ringRadius: 1.08, pipeRadius: 0.046), sand, 0, 1.9 + s*1.59, 0)
            let glass = put(SCNCone(topRadius: 1, bottomRadius: 0.07, height: 1.63), .cyan, 0, 1.9 + s*0.81, 0)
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
        put(box(4.8,0.36,3.45,0.18), sand, 0,-0.18,0)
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
        put(SCNCylinder(radius: 2.31,height: 0.65), bronze,0,-0.33,0)
        put(SCNCylinder(radius: 2.34,height: 0.22), pine,0,0,0)
        put(SCNSphere(radius: 1.08), accent,0.57,0.1,1.13).scale = SCNVector3(1,0.06,0.6)
        put(box(1.77,1.25,1.43), sand,0.17,0.67,-0.58)
        let roof = put(SCNCone(topRadius: 0,bottomRadius: 1.61,height: 1.02),.systemRed,0.17,1.8,-0.58)
        (roof.geometry as? SCNCone)?.radialSegmentCount = 4
        roof.eulerAngles.y = .pi/4
        put(box(0.45,0.83,0.09),.brown,-0.05,0.5,0.16)
        put(box(0.43,0.47,0.10),.orange,0.63,0.78,0.16)
        for (x,z) in [(-1.46,0.35),(-1.37,-0.8),(1.65,0.05),(-0.88,1.1)] {
            put(SCNCylinder(radius: 0.092,height: 0.64),.brown,x,0.36,z)
            for j in 0...2 {
                put(SCNCone(topRadius: 0,bottomRadius: 0.49-0.07*CGFloat(j),height: 0.89), j == 0 ? pine : .systemGreen,x,0.83+0.27*CGFloat(j),z)
            }
        }
        sky = put(SCNSphere(radius: 0.43),.yellow,1.43,2.53,-0.83)
    }
    func stage(_ still: Bool) {
        put(box(5.5,0.41,2.45),night,0,0,0)
        put(box(4.1,2.04,0.15),night,0,1.27,-0.87)
        for i in 0..<15 {
            let h = 0.38 + abs(sin(CGFloat(i) * 0.75))
            let bar = put(box(0.17,1,0.12), i.isMultiple(of: 3) ? .systemPink : accent, CGFloat(i-7)*0.238,1.26,-0.68)
            bar.scale.y = h
            if !still {
                bar.runAction(.repeatForever(.sequence([.scaleY(0.3, 0.41 + 0.02*Double(i)), .scaleY(h,0.44)])))
            }
        }
        for s: CGFloat in [-1,1] {
            put(box(0.74,1.72,0.95),.black,2.31*s,1,0.12)
            for h: CGFloat in [0.65,1.28] {
                put(SCNCylinder(radius: 0.27,height: 0.14),.darkGray,2.31*s,h,0.61).eulerAngles.x = .pi/2
                put(SCNSphere(radius: 0.11),accent,2.31*s,h,0.69)
            }
        }
    }
}

private extension SCNAction {
    static func scaleY(_ target: CGFloat, _ seconds: TimeInterval) -> SCNAction {
        .customAction(duration: seconds) { node, _ in node.scale.y += (target-node.scale.y)*0.15 }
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
    @Environment(\.accessibilityReduceMotion) var reduced
    func makeCoordinator() -> IslandModel { IslandModel(kind: kind, tint: NSColor(tint), reduceMotion: reduced) }
    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.cam
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 24
        view.isPlaying = kind == .concert && !reduced
        return view
    }
    func updateNSView(_ view: SCNView, context: Context) {
        let model = context.coordinator
        model.base.eulerAngles.y = angle
        model.lid?.eulerAngles.x = opening
        let a = cbrt(fraction), b = cbrt(1-fraction)
        model.upper?.scale = SCNVector3(a,a,a)
        model.lower?.scale = SCNVector3(b,b,b)
        model.upper?.position.y = 1.9 + a*0.79
        model.lower?.position.y = 0.32 + b*0.79
        model.stream?.isHidden = !running
        model.sunlight.intensity = night ? 230 : 1020
        model.sky?.geometry?.firstMaterial?.diffuse.contents = sky > 0 ? NSColor.lightGray : night ? NSColor.white : NSColor.yellow
        model.sky?.scale.x = sky > 0 ? 2 : 1
        model.sky?.scale.y = sky > 0 ? 0.6 : 1
        view.needsDisplay = true
    }
}

struct IslandTile: View {
    @ObservedObject var tile: Tile
    @State private var angle = -0.45
    @State private var lid = -0.24
    @State private var weather: Reading?
    @State private var notice: String?
    @State private var power = ""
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
        let k = tile.kind
        VStack(spacing: 5) {
            HStack {
                Text(tile.title).font(.headline).lineLimit(1)
                Spacer()
                WidgetSlider(value: $angle, in: -Double.pi...Double.pi).frame(width: 104).accessibilityLabel("Döndür").help("Döndür")
            }
            TimelineView(.periodic(from: Date(), by: tile.timer.running ? 1 : 60)) { tick in
                VStack(spacing: 6) {
                    IslandView(kind: k, tint: tile.tint, angle: angle, fraction: tile.timer.fraction(at: tick.date), running: tile.timer.running,
                               opening: lid, sky: weather?.weatherCode ?? 0, night: isNight(tick.date))
                        .id(tile.accent).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false)
                        .overlay {
                            if k == .hourglass { Color.clear.contentShape(Rectangle()).onTapGesture { tile.toggle() } }
                        }
                    if k == .hourglass {
                        HStack(spacing: 14) {
                            Button { tile.toggle() } label: { Image(systemName: tile.timer.ringing ? "stop.fill" : tile.timer.running ? "pause.fill" : "play.fill") }
                            Text(tile.timer.display(at: tick.date)).monospacedDigit().font(.title.bold())
                            Button { tile.reset() } label: { Image(systemName: "arrow.counterclockwise") }
                        }
                    }
                }
            }
            if k == .mac {
                HStack { Text("Kapak"); WidgetSlider(value: $lid, in: -0.5...1.53).accessibilityLabel("Kapak açısı"); Text(power).monospacedDigit() }
                    .task {
                        while !tile.isPreview && !Task.isCancelled {
                            let p = SystemReadings.power()
                            power = p.level.map { "Pil %\(Int($0*100))" + (p.charging ? " ⚡︎" : "") } ?? "AC"
                            try? await Task.sleep(for: .seconds(30))
                        }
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
                    .onChange(of: tile.sourcePlace) { _,_ in clearWeather() }
                    .onDisappear { clearWeather() }
                if loading { ProgressView().controlSize(.small) }
                else if let notice { Text(notice).font(.caption).foregroundStyle(.orange) }
                else if let weather { Label(weather.headline + " · CC BY 4.0", systemImage: weather.symbol).font(.callout) }
                else { Text(orbitText("İsteğe bağlı hava · CC BY 4.0", "Optional weather · CC BY 4.0")).font(.caption) }
            } else if k == .concert {
                WorkMusic(stage: true).frame(height: 137).buttonStyle(.borderless)
            }
        }.disabled(tile.isPreview)
    }
}
