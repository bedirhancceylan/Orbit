import AppKit
import SwiftUI

/// The moving parts of the river. Every stiff part of an animal, every wave and every cloud
/// is a picture that is painted when the light changes. Core Animation moves the pictures.
struct RiverLayers: NSViewRepresentable, Equatable {
    enum Part { case sky, life }
    let light: RiverLight
    let part: Part
    /// Low Power Mode halves the frames. Its change has to reach the layers.
    let saving: Bool

    func makeNSView(context: Context) -> RiverStage { RiverStage(frame: .zero) }
    func updateNSView(_ view: RiverStage, context: Context) { view.show(self) }
}

@MainActor final class RiverStage: LayerStage {
    private final class Node {
        let kind: RiverReel.Kind, layer: CALayer
        var tracks: [RiverReel.Track] = [], children: [Node] = [], saving = false
        init(_ kind: RiverReel.Kind) {
            self.kind = kind
            layer = kind == .line ? CAShapeLayer() : CALayer()
        }
    }
    private var river: RiverLayers?, room = CGSize.zero
    private var shelf = RiverShelf(), nodes: [Node] = []
    /// The scene runs on from here. Its own clock starts again with every hour.
    private var start: EndlessMotion.Moment?

    func show(_ next: RiverLayers) {
        guard next != river else { return }
        if next.light.visitor != river?.light.visitor { shelf = RiverShelf() }
        river = next
        rebuild()
    }
    override func layout() {
        super.layout()
        if room != bounds.size { rebuild() }
    }
    /// A sheet is shown 1.27 times as large. The rest keeps a turning leg sharp.
    override var density: CGFloat { super.density * 2 }

    /// The layers stay. A new light gives them new pictures, and only a way that changed
    /// is played again.
    override func compose() {
        guard let stage = layer, let river, bounds.width > 0, bounds.height > 0 else { return }
        room = bounds.size
        clipsToBounds = true
        let moment = EndlessMotion.moment, first = start ?? moment
        start = first
        shelf.open(now: RiverVisit.clock(Date(timeIntervalSinceReferenceDate: first.date)) + moment.media - first.media, density: density)
        nodes = lay(RiverBrush(shelf, room, river.light).record(river.part), in: stage, over: nodes, at: moment.media)
    }

    private func lay(_ reel: RiverReel, in parent: CALayer, over old: [Node], at media: TimeInterval) -> [Node] {
        let same = old.map(\.kind) == reel.parts.map(\.kind), saving = river?.saving == true
        if !same { old.forEach { $0.layer.removeFromSuperlayer() } }
        let passed = reel.period > 0 ? (shelf.now - reel.from) / reel.period : 0
        let began = media - (passed - passed.rounded(.down)) * reel.period
        return reel.parts.enumerated().map { i, part in
            let node = same ? old[i] : Node(part.kind)
            dress(node.layer, part)
            if !same { parent.addSublayer(node.layer) }
            if node.tracks != part.tracks || node.saving != saving {
                node.layer.removeAllAnimations()
                for track in part.tracks {
                    EndlessMotion.play(node.layer, track.key, every: reel.period, began: began, frames: river?.part == .sky ? Cadence.sky : Cadence.scene,
                                       values: track.values, at: track.times)
                }
                (node.tracks, node.saving) = (part.tracks, saving)
            }
            if let inner = part.reel { node.children = lay(inner, in: node.layer, over: node.children, at: media) }
            return node
        }
    }

    /// The state of a layer at this moment. A still picture of the card shows it.
    private func dress(_ layer: CALayer, _ part: RiverReel.Part) {
        layer.opacity = Float(part.place.opacity)
        switch part.kind {
        // An outline is already where it belongs.
        case .line:
            guard let shape = layer as? CAShapeLayer else { return }
            shape.path = part.outline
            shape.fillColor = nil
            shape.strokeColor = part.tint.cgColor
            shape.lineWidth = part.width
            shape.lineCap = .round
            shape.lineJoin = .round
            return
        case .picture:
            layer.contents = part.image
            layer.bounds = CGRect(origin: .zero, size: part.rect.size)
        case .reel: layer.anchorPoint = .zero
        case .window:
            layer.anchorPoint = .zero
            layer.masksToBounds = true
            layer.allowsGroupOpacity = true
            layer.bounds = CGRect(x: part.rect.minX, y: part.rect.minY, width: part.rect.width, height: part.place.height)
        }
        layer.position = CGPoint(x: part.place.matrix.tx, y: part.place.matrix.ty)
        layer.transform = part.place.transform
    }
}
