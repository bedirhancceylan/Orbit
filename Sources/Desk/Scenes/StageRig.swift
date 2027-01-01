import SceneKit
import AppKit

/// Static stereo pair. It builds itself once and leans towards the pointer. Music never drives geometry, random bars, equalizer
/// data or a microphone. The only playback response lives in StageLight.
final class StageRig {
    let scene = SCNScene()
    let camera = SCNNode()
    private let deck = SCNNode()
    private(set) var yaw:Double = StageRig.initialYaw
    private(set) var lean = SceneLean()
    static let initialYaw = -0.22

    init() {
        scene.rootNode.addChildNode(deck)
        scene.rootNode.addChildNode(camera)
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.projectionDirection = .vertical
        camera.position = SCNVector3(0,4.9,12)
        camera.look(at: SCNVector3(0,1.55,0))
        scene.background.contents = NSColor.clear
        light(.ambient, 420, 0xE4DEFF, 0,0,0)
        light(.directional, 920, 0xFFEDE4, -4,7,6)
        light(.directional, 910, 0x63D9FF, 5,3,-4)
        light(.directional, 740, 0xBE74FF, -4,1,-3)
        platform()
        speaker(left:true)
        speaker(left:false)
        rotate(to:Self.initialYaw)
    }

    private func color(_ n: Int) -> NSColor {
        NSColor(srgbRed:CGFloat((n>>16)&255)/255,green:CGFloat((n>>8)&255)/255,
                blue:CGFloat(n&255)/255,alpha:1)
    }

    private func light(_ type:SCNLight.LightType,_ intensity:CGFloat,_ tint:Int,
                       _ x:CGFloat,_ y:CGFloat,_ z:CGFloat) {
        let node = SCNNode(), lamp = SCNLight()
        lamp.type = type
        lamp.color = color(tint)
        lamp.intensity = intensity
        node.light = lamp
        if type != .ambient {
            node.position = SCNVector3(x,y,z)
            node.look(at: SCNVector3Zero)
        }
        scene.rootNode.addChildNode(node)
    }

    @discardableResult private func put(_ geometry:SCNGeometry, _ tint:Int, in parent:SCNNode,
                                        _ x:CGFloat,_ y:CGFloat,_ z:CGFloat,
                                        gloss:CGFloat = 0.08, lit:Bool = false) -> SCNNode {
        let material = SCNMaterial()
        material.lightingModel = lit ? .constant : .blinn
        material.diffuse.contents = color(tint)
        material.shininess = gloss > 0.3 ? 0.64 : 0.3
        material.specular.contents = NSColor(white: gloss,alpha:1)
        geometry.materials = [material]
        let node = SCNNode(geometry:geometry)
        node.position = SCNVector3(x,y,z)
        parent.addChildNode(node)
        return node
    }

    private func box(_ width:CGFloat,_ height:CGFloat,_ depth:CGFloat,_ radius:CGFloat) -> SCNBox {
        let geo = SCNBox(width:width,height:height,length:depth,chamferRadius:radius)
        geo.chamferSegmentCount = 5
        return geo
    }

    private func platform() {
        put(box(5.95,0.22,2.08,0.105),0x0C1021,in:deck,0,0.01,0.04)
        put(box(6.08,0.22,2.17,0.105),0x343958,in:deck,0,0.17,0.04)
        put(box(5.78,0.04,0.04,0.018),0x7983A7,in:deck,0,0.147,1.113,lit:true)
        // One continuous ribbon with a half twist, behind the enclosures.
        // Use a double-sided lit material to keep the contour readable from the back.
        var vertices = [SCNVector3](), normals = [SCNVector3](), indices = [Int32]()
        var colors = [Float]()
        let count = 112
        for i in 0...count {
            let t = CGFloat(i) / CGFloat(count), arc = t * .pi
            let x = -2.12*cos(arc), y = 0.55+2.56*sin(arc), z = -0.66+0.3*sin(arc*2)
            let twist = arc * 1.36 - 0.5
            for sign:CGFloat in [-1,1] {
                let band = sign*0.36
                vertices.append(SCNVector3(x-band*cos(arc)*cos(twist),y+band*sin(arc)*cos(twist),z+band*sin(twist)))
                normals.append(SCNVector3(0,0,1))
                let c = t < 0.53 ? color(0x03D7B6).blended(withFraction:t/0.53,of:color(0x2254FD)) :
                    color(0x2254FD).blended(withFraction:(t-0.53)/0.47,of:color(0xB12BFB))
                let ink = (c ?? .white).usingColorSpace(.sRGB)!
                let k: CGFloat = sign < 0 ? 0.65 : 1
                colors += [Float(ink.redComponent*k),Float(ink.greenComponent*k),Float(ink.blueComponent*k),1]
            }
            if i > 0 {
                let a = Int32(i*2)
                indices += [a-2,a-1,a,a,a-1,a+1]
            }
        }
        let source = SCNGeometrySource(data:colors.withUnsafeBytes { Data($0) },semantic:.color,
            vectorCount:vertices.count,usesFloatComponents:true,componentsPerVector:4,
            bytesPerComponent:4,dataOffset:0,dataStride:16)
        let strip = SCNGeometry(sources:[SCNGeometrySource(vertices:vertices),SCNGeometrySource(normals:normals),source],
                                elements:[SCNGeometryElement(indices:indices,primitiveType:.triangles)])
        let node = put(strip,0xFFFFFF,in:deck,0,0,0,lit:true)
        node.geometry?.firstMaterial?.isDoubleSided = true
    }

    private func speaker(left: Bool) {
        let s:CGFloat = left ? -1 : 1
        let cabinet = SCNNode()
        cabinet.position = SCNVector3(1.75*s,0.28,0.05)
        cabinet.eulerAngles.y = -0.12*s
        deck.addChildNode(cabinet)
        // Felt foot, satin shell, inset baffle, then individual turned drivers.
        put(box(1.68,0.12,1.35,0.055),0x070A14,in:cabinet,0,0.06,0)
        put(box(1.88,2.68,1.5,0.16),left ? 0x28505B : 0x46416F,in:cabinet,0,1.41,0,gloss:0.20)
        put(box(1.823,2.617,0.20,0.095),0x4B5070,in:cabinet,0,1.41,0.682)
        put(box(1.79,2.584,0.20,0.097),0x0F1421,in:cabinet,0,1.41,0.70)
        for x:CGFloat in [-0.73,0.73] {
            for y:CGFloat in [0.30,2.52] {
                put(SCNSphere(radius:0.027),0x60657A,in:cabinet,x,y,0.793,gloss:0.25)
            }
        }
        let accent = left ? 0x65E6CA : 0xB499FF
        driver(on:cabinet, y:1.04, radius:0.728, accent:accent)
        driver(on:cabinet, y:2.179, radius:0.318, accent:0xFBBE88)
    }

    private func driver(on cabinet:SCNNode, y:CGFloat, radius:CGFloat, accent:Int) {
        let g = SCNNode()
        cabinet.addChildNode(g)
        g.position = SCNVector3(0,y,0.8)
        g.eulerAngles.x = .pi/2
        g.scale = SCNVector3(radius,radius,radius)
        let shell = SCNCylinder(radius:1.025,height:0.055)
        shell.radialSegmentCount=72
        put(shell,0x080A14,in:g,0,0.02,0)
        for (r,w,z,tint) in [(1.0,0.018,0.05,0x7A8195),(0.95,0.032,0.06,0x11131D),
                              (0.862,0.058,0.064,accent),(0.765,0.073,0.074,0x1B1C29),
                              (0.354,0.032,0.04,0x030510)] {
            let ring = SCNTorus(ringRadius:r,pipeRadius:w)
            ring.ringSegmentCount=60
            ring.pipeSegmentCount=10
            put(ring,tint,in:g,0,z,0,gloss:0.15)
        }
        let cone = SCNTube(innerRadius:0.315,outerRadius:0.745,height:0.09)
        cone.radialSegmentCount=72
        let diaphragm = put(cone,0x2C2E43,in:g,0,0.065,0,gloss:0.22)
        diaphragm.geometry?.firstMaterial?.isDoubleSided=true
        let lens = put(SCNSphere(radius:0.35),0x1B2031,in:g,0,0.052,0,gloss:0.65)
        lens.scale.y=0.6
    }

    /// What arrives when the stage builds itself.
    var parts:[SCNNode] { deck.childNodes }

    func rotate(to angle:Double,lean:SceneLean = .init()) {
        let yaw = angle.isFinite ? angle : Self.initialYaw
        self.yaw = yaw
        self.lean = lean
        deck.eulerAngles = SCNVector3(CGFloat(lean.y*SceneLean.tip),CGFloat(yaw+lean.x*SceneLean.turn),0)
        camera.camera?.orthographicScale = 2.16 + 0.36 * abs(sin(yaw))
    }
}
