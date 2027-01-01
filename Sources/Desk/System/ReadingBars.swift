import AppKit
import SwiftUI

extension EnvironmentValues {
    /// The card is on the desktop. Its readings can then live in layers. An example, and the
    /// picture that is dragged, are painted, because their renderer cannot draw a view of AppKit.
    @Entry var cardIsLive = false
}

/// Columns side by side whose edges lie on whole pixels, so none of them is blurred. All have
/// one width and one gap, and the first stands at the left end of its room.
struct ReadingColumns: Equatable {
    /// In the points of the room. `step` leads from one column to the next, `grain` is one pixel.
    let first: CGFloat, width: CGFloat, step: CGFloat, top: CGFloat, height: CGFloat, grain: CGFloat

    /// `near` and `far` are the first and the last corner of the room in the pixels of the display.
    init(_ count: Int, in size: CGSize, from near: CGPoint, to far: CGPoint) {
        let scale = size.width > 0 ? abs(far.x - near.x) / size.width : 1
        grain = scale.isFinite && scale > 0 ? 1 / scale : 1
        /// The whole pixels between two edges. Numbers from a transform miss one by a hair.
        func inside(_ a: CGFloat, _ b: CGFloat) -> (start: CGFloat, length: CGFloat) {
            let low = (min(a, b) - 0.01).rounded(.up), high = (max(a, b) + 0.01).rounded(.down)
            return (a <= b ? low - a : a - high, max(0, high - low))
        }
        let across = inside(near.x, far.x), down = inside(near.y, far.y), count = CGFloat(max(1, count))
        func gap(_ step: CGFloat) -> CGFloat { step > 1 ? max(1, (step * 0.22).rounded()) : 0 }
        // The nearest whole step, or the one below it where the last column would not fit.
        var step = max(1, (across.length / count).rounded())
        if step > 1, count * step - gap(step) > across.length { step -= 1 }
        first = across.start * grain
        width = (step - gap(step)) * grain
        self.step = step * grain
        top = down.start * grain
        height = down.length * grain
    }

    /// A filled part ends on a whole pixel as well.
    func length(_ share: Double) -> CGFloat { (height * CGFloat(min(1, max(0, share))) / grain).rounded() * grain }
}

/// Bars that find their new length with every reading. The card is painted once for it, and
/// Core Animation plays the short way.
struct ReadingBars: NSViewRepresentable {
    /// Filled share of each bar. Nothing where there is no reading.
    let shares: [Double?]
    let color: Color
    /// A bar that is nearly full, where that means something.
    var busy: Color?
    let plate: Color
    /// Bars side by side that grow up, or one that grows to the right.
    var upright = false
    /// False until the card arrives. Then the bars grow from their feet, one after the other.
    var grown = true
    /// Nothing where a reading may not move.
    let duration: TimeInterval?

    func makeNSView(context: Context) -> ReadingBarStage { ReadingBarStage(frame: .zero) }
    func updateNSView(_ view: ReadingBarStage, context: Context) {
        view.show(.init(shares: shares.map { $0.map { min(1, max(0, $0)) } }, color: color.resolve(in: context.environment), busy: busy?.resolve(in: context.environment),
                        plate: plate.resolve(in: context.environment), upright: upright, grown: grown), over: duration)
    }
}

@MainActor final class ReadingBarStage: LayerStage {
    struct Look: Equatable {
        let shares: [Double?], color: Color.Resolved
        var busy: Color.Resolved?
        let plate: Color.Resolved, upright: Bool
        var grown = true
        /// Everything but the lengths.
        func matches(_ other: Look) -> Bool {
            (color, busy, plate) == (other.color, other.busy, other.plate) && upright == other.upright && shares.count == other.shares.count
        }
        func paint(_ i: Int) -> CGColor {
            guard let busy, let share = shares[i], SensorCores.busy(share) else { return color.cgColor }
            return busy.cgColor
        }
    }
    private var look: Look?, room = CGSize.zero, columns: ReadingColumns?
    private var bars: [(track: CALayer, fill: CALayer)] = []
    private var motionEnabled = false
    /// When the card arrived. Layers that are built again in the middle of it go on from there.
    private var arrived: CFTimeInterval?

    func show(_ next: Look, over duration: TimeInterval?) {
        let old = look
        look = next
        // Reduce Motion can change between readings. The model layers already hold the final values.
        if motionEnabled && duration == nil {
            arrived = nil
            for bar in bars { bar.fill.removeAllAnimations() }
        }
        motionEnabled = duration != nil
        if motionEnabled, old?.grown == false, next.grown { arrived = EndlessMotion.moment.media }
        // The card may have another size or stand on another display.
        guard let old, old.matches(next), room == bounds.size, columns == grid(), !bars.isEmpty else { rebuild(); return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for i in next.shares.indices where next.shares[i] != old.shares[i] || next.grown != old.grown { fill(i, over: old.shares[i] == nil ? nil : duration) }
        CATransaction.commit()
    }
    override func layout() {
        super.layout()
        if room != bounds.size { rebuild() }
    }
    /// Every change asks for its own frames.
    override func changePace() {}

    override func compose() {
        guard let stage = layer, let look, bounds.width > 0, bounds.height > 0 else { return }
        room = bounds.size
        stage.sublayers = nil
        columns = grid()
        bars = look.shares.indices.map { i in
            let track = CALayer(), fill = CALayer()
            track.frame = columns.map { CGRect(x: $0.first + CGFloat(i) * $0.step, y: $0.top, width: $0.width, height: $0.height) } ?? bounds
            track.cornerCurve = look.upright ? .continuous : .circular
            track.cornerRadius = corner(track.bounds.size)
            track.backgroundColor = look.plate.cgColor
            fill.cornerCurve = track.cornerCurve
            // It stands on the foot of the bar, or begins at its left end.
            fill.anchorPoint = look.upright ? CGPoint(x: 0.5, y: 1) : CGPoint(x: 0, y: 0.5)
            fill.position = look.upright ? CGPoint(x: track.bounds.midX, y: track.bounds.maxY) : CGPoint(x: 0, y: track.bounds.midY)
            track.addSublayer(fill)
            stage.addSublayer(track)
            return (track, fill)
        }
        for i in bars.indices { self.fill(i, over: nil) }
        // The card gets its place and its size in the same turn, but after this.
        DispatchQueue.main.async { [weak self] in
            if let self, self.columns != self.grid() { self.rebuild() }
        }
    }

    private func grid() -> ReadingColumns? {
        guard let look, look.upright else { return nil }
        func pixel(_ point: CGPoint) -> CGPoint {
            let place = place(point)
            return CGPoint(x: place.x * density, y: place.y * density)
        }
        return ReadingColumns(look.shares.count, in: bounds.size, from: pixel(.zero), to: pixel(CGPoint(x: bounds.width, y: bounds.height)))
    }

    private func corner(_ size: CGSize) -> CGFloat {
        let round = min(size.width, size.height) / 2
        return look?.upright == true ? min(3, size.width / 3, round) : round
    }

    private func fill(_ i: Int, over duration: TimeInterval?) {
        guard let look else { return }
        let (track, fill) = bars[i], upright = look.upright, thick = track.bounds, share = look.grown ? look.shares[i] ?? 0 : 0
        let end = columns?.length(share) ?? CGFloat(share) * room.width, shown = fill.presentation() ?? fill
        let start = upright ? shown.bounds.height : shown.bounds.width, old = shown.cornerRadius
        let paint = look.paint(i), painted = fill.backgroundColor, former = shown.backgroundColor
        fill.isHidden = look.shares[i] == nil
        fill.bounds = CGRect(x: 0, y: 0, width: upright ? thick.width : end, height: upright ? end : thick.height)
        fill.cornerRadius = corner(fill.bounds.size)
        fill.backgroundColor = paint
        // A filled part that is shorter than it is wide would stick out of the round end.
        track.masksToBounds = !upright && min(start, end) < thick.height
        fill.removeAllAnimations()
        if let arrived, EndlessMotion.moment.media < arrived + CardArrival.length {
            track.masksToBounds = !upright
            BriefMotion.play(fill, upright ? "bounds.size.height" : "bounds.size.width", from: 0, to: end, over: CardLook.Pace.arrive.rawValue,
                             began: arrived + CardLook.wave(i, of: bars.count))
            return
        }
        if let duration, let former, let painted, painted != paint { BriefMotion.play(fill, "backgroundColor", from: former, to: paint, over: duration) }
        // Half a point, one pixel of a Retina display, is not seen to move.
        guard let duration, abs(end - start) * zoom > 0.6 else { return }
        BriefMotion.play(fill, upright ? "bounds.size.height" : "bounds.size.width", from: start, to: end, over: duration)
        if old != fill.cornerRadius { BriefMotion.play(fill, "cornerRadius", from: old, to: fill.cornerRadius, over: duration) }
    }
}
