import AppKit
import SwiftUI

/// The layers of the river. Every stiff part of an animal, every wave and every cloud is a
/// picture that is painted when the light changes. Core Animation moves the pictures.
struct RiverLayers: NSViewRepresentable {
    /// The sky up to the mountains, and everything from there to the viewer.
    enum Part { case sky, life }
    struct Look: Equatable {
        let light: RiverLight
        var part: Part
        /// Low Power Mode halves the frames. Its change has to reach the layers.
        var saving = false
        /// Reduce Motion. One moment of the scene and nothing that moves.
        var frozen = false
        /// Nobody can see the card. The layers stay, and nothing is played or painted.
        var paused = false

        func showing(_ part: Part) -> Look {
            var copy = self
            copy.part = part
            return copy
        }
    }
    let look: Look
    /// Told once, when the first picture is there.
    let ready: () -> Void

    func makeNSView(context: Context) -> RiverStage { RiverStage(frame: .zero) }
    func updateNSView(_ view: RiverStage, context: Context) {
        view.ready = ready
        view.show(look)
    }
}

/// Lives as long as its card shows this visitor, also while the card is covered. So the
/// recordings are made once for a visitor, and uncovering a card only lets the layers go on.
@MainActor final class RiverStage: LayerStage {
    private final class Node {
        let kind: RiverReel.Kind
        let layer = CALayer()
        var tracks: [RiverReel.Track] = [], children: [Node] = [], saving = false, began = 0.0
        /// The motions of this layer were started, and the media time at which its strip began.
        var plays = false, strip = 0.0
        init(_ kind: RiverReel.Kind) { self.kind = kind }
        /// The same layers can show this recording.
        func fits(_ reel: RiverReel) -> Bool {
            children.count == reel.parts.count && zip(children, reel.parts).allSatisfy { child, part in
                child.kind == part.kind && part.reel.map(child.fits) != false
            }
        }
    }
    /// One recording on its way into the layers.
    private struct Delivery {
        let look: RiverLayers.Look, reel: RiverReel, tree: Node
        /// The clock of the scene and the one of the layers at the same instant.
        let now: Double, media: TimeInterval
        /// Sheets that still wait, and the first of their parts that does.
        var waiting: [(reel: RiverReel, node: Node, part: Int)]
        var piece = Piece()
    }
    var ready: () -> Void = {}
    /// What each piece of the last delivery took from the thread of the cards and sent on.
    struct Piece {
        var seconds = 0.0, pictures = 0, pixels = 0
    }
    private(set) var pieces: [Piece] = []
    private(set) var shelf = RiverShelf()
    private var look: RiverLayers.Look?, room = CGSize.zero
    /// What the layers show.
    private var shown: (look: RiverLayers.Look, room: CGSize, density: Double)?
    private var tree: Node?
    /// What the layers play, and the clock of the scene at a media time.
    private var played: (reel: RiverReel, now: Double, media: TimeInterval)?
    /// Asks for the frames of a scene while a visitor walks or bows. Nobody can see it.
    private let beat = CALayer()
    /// The scene runs on from here. Its own clock starts again with every hour.
    private var start: EndlessMotion.Moment?
    /// A recording is being made or delivered, and something changed meanwhile.
    private(set) var busy = false
    private var late = false

    func show(_ next: RiverLayers.Look) {
        guard next != look else { return }
        if next.light.visitor != look?.light.visitor || next.frozen != look?.frozen { shelf = RiverShelf(frozen: next.frozen) }
        look = next
        rest()
        refresh()
    }
    override func layout() {
        super.layout()
        if room != bounds.size { refresh() }
    }
    override func compose() { refresh() }
    override func changePace() {
        look?.saving = Cadence.saving
        refresh()
    }
    /// A sheet is shown 1.27 times as large. The rest keeps a turning leg sharp.
    override var density: CGFloat { super.density * 2 }

    /// A covered card keeps its picture. Uncovered it is where it would have been anyway.
    private func rest() {
        guard let layer = tree?.layer, let look, (layer.speed == 0) != look.paused else { return }
        if look.paused {
            let now = layer.convertTime(EndlessMotion.moment.media, from: nil)
            layer.speed = 0
            layer.timeOffset = now
        } else {
            layer.speed = 1
            layer.timeOffset = 0
            drum()
        }
    }

    /// Water, mist and a resting animal do with the frames of clouds. Where something moves on by
    /// more than one point of the display in such a frame, the whole card gets those of a scene.
    static let brisk = Cadence.sky
    /// Seconds for which the quick moments are known ahead. The light changes every minute and
    /// brings the next ones.
    private static let ahead = 200.0
    private func drum() {
        beat.removeAllAnimations()
        guard let played, let look, look.part == .life, !look.frozen, !look.paused else { return }
        let now = played.now + EndlessMotion.moment.media - played.media, pace = Float(1 / Cadence.interval(Cadence.scene))
        for (i, moment) in played.reel.quick(from: now, to: now + Self.ahead, over: Self.brisk / Double(zoom)).enumerated() {
            let motion = CABasicAnimation(keyPath: "opacity")
            motion.fromValue = 0
            motion.toValue = 1
            motion.beginTime = played.media + moment.lowerBound - played.now
            motion.duration = moment.upperBound - moment.lowerBound
            motion.preferredFrameRateRange = CAFrameRateRange(minimum: min(15, pace), maximum: pace, preferred: pace)
            beat.add(motion, forKey: "beat \(i)")
        }
    }

    /// Records the scene on the queue of the river, one recording at a time.
    private func refresh() {
        guard let look, !look.paused, bounds.width > 0, bounds.height > 0 else { return }
        guard !busy else { late = true; return }
        room = bounds.size
        let moment = EndlessMotion.moment, clock = RiverVisit.clock(Date(timeIntervalSinceReferenceDate: moment.date))
        let density = Double(density), running = start.map { RiverVisit.clock(Date(timeIntervalSinceReferenceDate: $0.date)) + moment.media - $0.media }
        // The Mac slept or its clock was set. Otherwise both clocks never differ by more than a hair.
        let anew = running.map { abs(remainder($0 - clock, RiverVisit.round)) > 1 } ?? true
        if anew { start = moment } else if let shown, shown.look == look, shown.room == room, shown.density == density { return }
        let shelf = shelf, room = room, now = anew ? clock : running ?? clock
        busy = true
        shown = (look, room, density)
        // A test that holds the time gets its picture at once.
        if EndlessMotion.held != nil { deliver(Self.record(shelf, look, room, density, now), look, now, moment.media); return }
        RiverShelf.painter.async(qos: tree == nil ? .userInitiated : .utility) { [weak self] in
            let reel = Self.record(shelf, look, room, density, now)
            DispatchQueue.main.async { [weak self] in self?.deliver(reel, look, now, moment.media) }
        }
    }
    nonisolated private static func record(_ shelf: RiverShelf, _ look: RiverLayers.Look, _ room: CGSize, _ density: Double, _ now: Double) -> RiverReel {
        shelf.open(now: now, density: density)
        return RiverBrush(shelf, room, look.light).record(look.part, in: room)
    }

    /// Layers that fit get their new pictures. Otherwise new ones are built unseen first.
    private func deliver(_ reel: RiverReel, _ look: RiverLayers.Look, _ now: Double, _ media: TimeInterval) {
        pieces = []
        let old = tree.flatMap { $0.fits(reel) ? $0 : nil }, next = old ?? Node(.reel)
        if old == nil {
            next.layer.anchorPoint = .zero
            next.layer.isHidden = true
            layer?.addSublayer(next.layer)
        }
        clipsToBounds = true
        proceed(.init(look: look, reel: reel, tree: next, now: now, media: media, waiting: [(reel, next, 0)]))
    }

    /// What one piece may take. Setting a picture costs nothing, but at the end of the piece Core
    /// Animation copies each of them. With a new minute that would be nearly two hundred at once.
    private static let span = 0.002, load = 400_000
    static let handful = 20
    private func proceed(_ delivery: Delivery) {
        var delivery = delivery
        delivery.piece = Piece()
        let began = CACurrentMediaTime(), paced = EndlessMotion.held == nil
        func full(_ piece: Piece) -> Bool {
            paced && (piece.pictures >= Self.handful || piece.pixels >= Self.load || CACurrentMediaTime() - began > Self.span)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        while !full(delivery.piece), let next = delivery.waiting.popLast() {
            lay(next.reel, in: next.node, from: next.part, &delivery, full)
        }
        let done = delivery.waiting.isEmpty
        if done, tree !== delivery.tree {
            tree?.layer.removeFromSuperlayer()
            tree = delivery.tree
            tree?.layer.isHidden = false
            rest()
            // The view that waits for it may be in the middle of an update.
            DispatchQueue.main.async { [ready] in ready() }
        }
        if done {
            played = (delivery.reel, delivery.now, delivery.media)
            if delivery.look.part == .life, !delivery.look.frozen, beat.superlayer !== delivery.tree.layer {
                beat.name = "beat"
                beat.backgroundColor = CGColor(gray: 0, alpha: 0.01)
                beat.frame = CGRect(x: room.width / 2, y: room.height - 1, width: 1, height: 1)
                delivery.tree.layer.addSublayer(beat)
            }
            drum()
        }
        CATransaction.commit()
        delivery.piece.seconds = CACurrentMediaTime() - began
        pieces.append(delivery.piece)
        guard done else {
            // The next piece belongs to another frame, so a drag or a click comes in between.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.008) { [weak self] in self?.proceed(delivery) }
            return
        }
        busy = false
        if late { late = false; refresh() }
    }

    /// Only a way that changed is played again.
    private func lay(_ reel: RiverReel, in sheet: Node, from first: Int, _ delivery: inout Delivery, _ full: (Piece) -> Bool) {
        let saving = delivery.look.saving
        let passed = reel.period > 0 ? (delivery.now - reel.from) / reel.period : 0
        let began = delivery.media - (passed - passed.rounded(.down)) * reel.period
        for i in first..<max(first, reel.parts.count) {
            if i > first, full(delivery.piece) { delivery.waiting.append((reel, sheet, i)); return }
            let part = reel.parts[i], fresh = i == sheet.children.count
            if fresh { sheet.children.append(Node(part.kind)) }
            let node = sheet.children[i]
            dress(node.layer, part, delivery.now, &delivery.piece)
            // Nobody sees an empty picture move. Another light can fill it.
            node.layer.isHidden = part.image == nil && (part.kind == .picture || part.kind == .film)
            if node.layer.isHidden {
                if node.plays { node.layer.removeAllAnimations(); node.plays = false }
                if fresh { sheet.layer.addSublayer(node.layer) }
                continue
            }
            let film = part.film.map { ($0, delivery.media - $0.passed(at: delivery.now, from: part.start)) }
            let moved = reel.period > 0 && abs(remainder(began - node.began, reel.period)) > 0.05
                || film.map { abs(remainder($0.1 - node.strip, $0.0.period)) > 0.05 } == true
            if !node.plays || node.tracks != part.tracks || node.saving != saving || moved {
                node.layer.removeAllAnimations()
                for track in part.tracks {
                    EndlessMotion.play(node.layer, track.key, every: reel.period, began: began, frames: Cadence.sky, most: Cadence.scene, values: track.values, at: track.times)
                }
                if let (film, began) = film {
                    EndlessMotion.play(node.layer, "contentsRect", every: film.period, began: began, frames: Cadence.sky, most: Cadence.scene,
                                       values: film.times.indices.dropLast().map { NSValue(rect: film.cell($0)) }, at: film.times, leaping: true)
                    node.strip = began
                }
                (node.plays, node.tracks, node.saving, node.began) = (true, part.tracks, saving, began)
            }
            if fresh { sheet.layer.addSublayer(node.layer) }
            if let inner = part.reel { delivery.waiting.append((inner, node, 0)) }
        }
    }

    /// The state of a layer at this moment. A still picture of the card shows it.
    private func dress(_ layer: CALayer, _ part: RiverReel.Part, _ now: Double, _ piece: inout Piece) {
        layer.opacity = Float(part.place.opacity)
        switch part.kind {
        case .picture, .film:
            if layer.contents as AnyObject? !== part.image {
                layer.contents = part.image
                piece.pictures += 1
                piece.pixels += part.image.map { $0.width * $0.height } ?? 0
            }
            layer.bounds = CGRect(origin: .zero, size: part.rect.size)
            if let film = part.film { layer.contentsRect = film.cell(at: now, from: part.start) }
        case .reel:
            layer.anchorPoint = .zero
            // The painted marks fade one by one. As a group they would need a picture of their own for every frame.
            layer.allowsGroupOpacity = false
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
