import AppKit
import SwiftUI

extension EnvironmentValues {
    /// The card is on the desktop. Its readings can then live in layers. An example, and the
    /// picture that is dragged, are painted, because their renderer cannot draw a view of AppKit.
    @Entry var cardIsLive = false
}

/// Bars that find their new length with every reading. The card is painted once for it, and
/// Core Animation plays the short way.
struct ReadingBars: NSViewRepresentable {
    /// Filled share of each bar. Nothing where there is no reading.
    let shares: [Double?]
    /// From the top of the filled part to its foot.
    let colors: [Color]
    let plate: Color
    /// Bars side by side that grow up, or one that grows to the right.
    var upright = false
    let duration: TimeInterval

    func makeNSView(context: Context) -> ReadingBarStage { ReadingBarStage(frame: .zero) }
    func updateNSView(_ view: ReadingBarStage, context: Context) {
        view.show(.init(shares: shares.map { $0.map { min(1, max(0, $0)) } }, colors: colors.map { $0.resolve(in: context.environment) },
                        plate: plate.resolve(in: context.environment), upright: upright), over: duration)
    }
}

@MainActor final class ReadingBarStage: LayerStage {
    struct Look: Equatable {
        let shares: [Double?], colors: [Color.Resolved], plate: Color.Resolved, upright: Bool
        /// Everything but the lengths.
        func matches(_ other: Look) -> Bool {
            (colors, plate) == (other.colors, other.plate) && upright == other.upright && shares.count == other.shares.count
        }
    }
    private var look: Look?, room = CGSize.zero
    private var bars: [(track: CALayer, fill: CAGradientLayer)] = []

    func show(_ next: Look, over duration: TimeInterval) {
        guard next != look else { return }
        let old = look
        look = next
        guard let old, old.matches(next), room == bounds.size, !bars.isEmpty else { rebuild(); return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for i in next.shares.indices where next.shares[i] != old.shares[i] { fill(i, over: old.shares[i] == nil ? nil : duration) }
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
        let step = bounds.width / CGFloat(max(1, look.shares.count)), width = look.upright ? max(1, step * 0.78) : bounds.width
        bars = look.shares.indices.map { i in
            let track = CALayer(), fill = CAGradientLayer()
            track.frame = CGRect(x: CGFloat(i) * max(step, width), y: 0, width: width, height: bounds.height)
            track.cornerCurve = look.upright ? .continuous : .circular
            track.cornerRadius = corner(track.bounds.size)
            track.backgroundColor = look.plate.cgColor
            fill.cornerCurve = track.cornerCurve
            // It stands on the foot of the bar, or begins at its left end.
            fill.anchorPoint = look.upright ? CGPoint(x: 0.5, y: 1) : CGPoint(x: 0, y: 0.5)
            fill.position = look.upright ? CGPoint(x: width / 2, y: bounds.height) : CGPoint(x: 0, y: bounds.height / 2)
            if look.colors.count > 1 { fill.colors = look.colors.map(\.cgColor) } else { fill.backgroundColor = look.colors.first?.cgColor }
            track.addSublayer(fill)
            stage.addSublayer(track)
            return (track, fill)
        }
        for i in bars.indices { self.fill(i, over: nil) }
    }

    private func corner(_ size: CGSize) -> CGFloat {
        let round = min(size.width, size.height) / 2
        return look?.upright == true ? min(4, size.width / 3, round) : round
    }

    private func fill(_ i: Int, over duration: TimeInterval?) {
        guard let look else { return }
        let (track, fill) = bars[i], upright = look.upright, length = upright ? room.height : room.width, thick = track.bounds
        let share = look.shares[i], end = CGFloat(share ?? 0) * length, shown = fill.presentation() ?? fill
        let start = upright ? shown.bounds.height : shown.bounds.width, old = shown.cornerRadius
        fill.isHidden = share == nil
        fill.bounds = CGRect(x: 0, y: 0, width: upright ? thick.width : end, height: upright ? end : thick.height)
        fill.cornerRadius = corner(fill.bounds.size)
        // A filled part that is shorter than it is wide would stick out of the round end.
        track.masksToBounds = !upright && min(start, end) < thick.height
        fill.removeAllAnimations()
        // Less than half a point is not seen to move.
        guard let duration, abs(end - start) * zoom >= 0.5 else { return }
        BriefMotion.play(fill, upright ? "bounds.size.height" : "bounds.size.width", from: start, to: end, over: duration)
        if old != fill.cornerRadius { BriefMotion.play(fill, "cornerRadius", from: old, to: fill.cornerRadius, over: duration) }
    }
}
