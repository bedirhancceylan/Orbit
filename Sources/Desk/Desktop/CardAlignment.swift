import AppKit

/// Lines and distances that a moving card can share with the cards around it.
/// Works on finished positions only, so a card is free everywhere else.
struct CardAlignment {
    /// How close an edge has to come before it takes the shared line.
    static let reach: CGFloat = 9
    /// The usual distance between two cards, and to the edge of the screen.
    static let gap: CGFloat = 12

    struct Guide: Equatable {
        enum Kind { case edge, distance }
        let kind: Kind
        let from: CGPoint
        let to: CGPoint

        /// A card that slides along a line makes it longer or shorter, and it is still the same line.
        func continues(_ other: Guide) -> Bool {
            let upright = from.x == to.x
            guard kind == other.kind, upright == (other.from.x == other.to.x) else { return false }
            switch kind {
            case .edge: return upright ? from.x == other.from.x : from.y == other.from.y
            case .distance: return upright ? from.y == other.from.y && to.y == other.to.y : from.x == other.from.x && to.x == other.to.x
            }
        }
    }
    struct Result: Equatable {
        let origin: CGPoint
        let guides: [Guide]
    }
    let cards: [CGRect]
    let area: CGRect

    private struct Match {
        let position: CGFloat
        let weight: CGFloat
        let guides: (CGRect) -> [Guide]
    }

    func align(_ frame: CGRect) -> Result {
        guard !frame.isEmpty, !area.isEmpty, frame.minX.isFinite, frame.minY.isFinite else { return .init(origin: frame.origin, guides: []) }
        // One axis after the other. The second one sees where the first ended.
        let across = best(columns(frame), near: frame.minX)
        var next = frame
        if let across { next.origin.x = across.position }
        let along = best(rows(next), near: next.minY)
        if let along { next.origin.y = along.position }
        return .init(origin: next.origin, guides: (across?.guides(next) ?? []) + (along?.guides(next) ?? []))
    }

    private func best(_ matches: [Match], near value: CGFloat) -> Match? {
        matches.filter { abs($0.position - value) <= Self.reach }
            .min { (abs($0.position - value), $0.weight) < (abs($1.position - value), $1.weight) }
    }

    /// The same rule serves both axes. A transposed card swaps its sides.
    private func columns(_ frame: CGRect) -> [Match] { matches(frame, cards, area) { $0 } }
    private func rows(_ frame: CGRect) -> [Match] {
        matches(frame.transposed, cards.map(\.transposed), area.transposed) { guide in
            .init(kind: guide.kind, from: .init(x: guide.from.y, y: guide.from.x), to: .init(x: guide.to.y, y: guide.to.x))
        }
    }

    private func matches(_ frame: CGRect, _ cards: [CGRect], _ area: CGRect, _ turn: @escaping (Guide) -> Guide) -> [Match] {
        let size = frame.width, turned = turn(.init(kind: .edge, from: .init(x: 1, y: 0), to: .zero)).from.y == 1
        func upright(_ moved: CGRect) -> CGRect { turned ? moved.transposed : moved }
        func edge(_ x: CGFloat, _ card: CGRect) -> (CGRect) -> [Guide] {
            { moved in
                let own = upright(moved)
                return [turn(.init(kind: .edge, from: .init(x: x, y: min(own.minY, card.minY)), to: .init(x: x, y: max(own.maxY, card.maxY))))]
            }
        }
        func space(_ left: CGFloat, _ right: CGFloat, _ card: CGRect) -> (CGRect) -> [Guide] {
            { moved in
                let own = upright(moved), y = (max(own.minY, card.minY) + min(own.maxY, card.maxY)) / 2
                return [turn(.init(kind: .distance, from: .init(x: left, y: y), to: .init(x: right, y: y)))]
            }
        }
        var result: [Match] = [
            .init(position: area.minX + Self.gap, weight: 9000) { _ in [] },
            .init(position: area.maxX - Self.gap - size, weight: 9000) { _ in [] }
        ]
        for card in cards where !card.isEmpty {
            // Cards on the far side of the screen do not pull.
            let away = max(0, max(card.minY - frame.maxY, frame.minY - card.maxY)) + max(0, max(card.minX - frame.maxX, frame.minX - card.maxX))
            guard away < 700 else { continue }
            result.append(.init(position: card.minX, weight: away, guides: edge(card.minX, card)))
            result.append(.init(position: card.maxX - size, weight: away, guides: edge(card.maxX, card)))
            if abs(card.width - size) > 1 { result.append(.init(position: card.midX - size / 2, weight: away + 1, guides: edge(card.midX, card))) }
            guard card.maxY > frame.minY, card.minY < frame.maxY else { continue }
            // In the same row the distance counts too: the usual one, or the
            // one that two neighbours already keep.
            var gaps: Set<CGFloat> = [Self.gap]
            for other in cards where other != card && other.maxY > card.minY && other.minY < card.maxY {
                for distance in [other.minX - card.maxX, card.minX - other.maxX] where distance >= 6 && distance <= 60 { gaps.insert(distance) }
            }
            for distance in gaps {
                let extra: CGFloat = distance == Self.gap ? 2 : 3
                result.append(.init(position: card.maxX + distance, weight: away + extra, guides: space(card.maxX, card.maxX + distance, card)))
                result.append(.init(position: card.minX - distance - size, weight: away + extra, guides: space(card.minX - distance, card.minX, card)))
            }
        }
        return result
    }
}

private extension CGRect {
    var transposed: CGRect { .init(x: minY, y: minX, width: height, height: width) }
}

/// Thin lines above the desktop while a card moves. Never takes a click.
@MainActor final class AlignmentOverlay {
    private struct Line {
        let guide: CardAlignment.Guide
        let layer: CAShapeLayer
    }
    private var panel: NSPanel?
    private var shown: [Line] = []

    /// A new line draws itself and lights up once. One that is already there only follows the card.
    func show(_ guides: [CardAlignment.Guide], in area: CGRect) {
        guard !guides.isEmpty || !shown.isEmpty, guides != shown.map(\.guide) || panel?.frame != area else { return }
        let panel = self.panel ?? make()
        self.panel = panel
        if !guides.isEmpty, panel.frame != area {
            // Another display has lines of its own.
            shown.forEach { $0.layer.removeFromSuperlayer() }
            shown = []
            panel.setFrame(area, display: false)
        }
        let before = shown
        shown = guides.map { guide in
            let old = before.first { $0.guide.continues(guide) }?.layer, layer = old ?? make(guide.kind)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.path = Self.path(guide, area)
            if old == nil {
                layer.contentsScale = panel.backingScaleFactor
                panel.contentView?.layer?.addSublayer(layer)
            }
            CATransaction.commit()
            if old == nil { draw(layer, guide.kind) }
            return Line(guide: guide, layer: layer)
        }
        let left = before.filter { line in !shown.contains { $0.layer === line.layer } }
        left.forEach { fade($0.layer) }
        if guides.isEmpty { leave(panel) { [weak self] in self?.shown.isEmpty != false } }
        else if !panel.isVisible { panel.orderFrontRegardless() }
        // A trackpad ticks once when the card takes the line.
        if shown.contains(where: { line in !before.contains { $0.layer === line.layer } }) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .drawCompleted)
        }
    }
    func close() {
        guard let panel else { return }
        self.panel = nil
        let left = shown
        shown = []
        left.forEach { fade($0.layer) }
        leave(panel, for: left.isEmpty) { true }
    }

    /// The window goes with the last of its lines, unless the card has taken another one until then.
    private func leave(_ panel: NSPanel, for good: Bool = false, _ empty: @escaping @MainActor () -> Bool) {
        guard CardHand.moves(), !good else {
            panel.orderOut(nil)
            if self.panel !== panel { panel.close() }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + CardLook.Pace.press.rawValue) { [weak self] in
            MainActor.assumeIsolated {
                guard empty() else { return }
                panel.orderOut(nil)
                if self?.panel !== panel { panel.close() }
            }
        }
    }
    private func draw(_ layer: CAShapeLayer, _ kind: CardAlignment.Guide.Kind) {
        guard CardHand.moves() else { return }
        guard !CardHand.reduced() else {
            CardHand.play(CardHand.change("opacity", .press), on: layer, from: 0, to: 1)
            return
        }
        // An edge grows to both cards. A distance is measured from one end to the other.
        if kind == .edge { CardHand.play(CardHand.change("strokeStart", .change), on: layer, from: 0.5, to: 0) }
        CardHand.play(CardHand.change("strokeEnd", .change), on: layer, from: kind == .edge ? 0.5 : 0, to: 1)
        CardHand.play(CardHand.change("lineWidth", .arrive), on: layer, from: 4, to: layer.lineWidth)
    }
    private func fade(_ layer: CAShapeLayer) {
        guard CardHand.moves() else { layer.removeFromSuperlayer(); return }
        let now = layer.presentation()?.opacity ?? 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = 0
        CATransaction.commit()
        CardHand.play(CardHand.change("opacity", .press), on: layer, from: now, to: 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + CardLook.Pace.press.rawValue) {
            MainActor.assumeIsolated { layer.removeFromSuperlayer() }
        }
    }

    private func make() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let view = NSView()
        view.wantsLayer = true
        panel.contentView = view
        return panel
    }
    private func make(_ kind: CardAlignment.Guide.Kind) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.strokeColor = InkColor.hex(kind == .edge ? 0x65E7E1 : 0xFFC872).cgColor ?? .white
        layer.fillColor = nil
        layer.lineWidth = 1.5
        layer.lineCap = .round
        layer.shadowColor = .black
        layer.shadowOpacity = 0.5
        layer.shadowRadius = 1
        layer.shadowOffset = .zero
        return layer
    }
    /// A distance is one stroke after the other: the mark at its first end, the way, the mark at the other end.
    private static func path(_ guide: CardAlignment.Guide, _ area: CGRect) -> CGPath {
        let path = CGMutablePath()
        let a = CGPoint(x: guide.from.x - area.minX, y: guide.from.y - area.minY), b = CGPoint(x: guide.to.x - area.minX, y: guide.to.y - area.minY)
        let side: CGPoint = a.y == b.y ? .init(x: 0, y: 5) : .init(x: 5, y: 0)
        func mark(_ point: CGPoint) {
            path.move(to: .init(x: point.x - side.x, y: point.y - side.y))
            path.addLine(to: .init(x: point.x + side.x, y: point.y + side.y))
        }
        if guide.kind == .distance { mark(a) }
        path.move(to: a)
        path.addLine(to: b)
        if guide.kind == .distance { mark(b) }
        return path
    }
}

extension Desktop {
    var alignsCards: Bool { preferences.alignCards != false }
    func setAlignsCards(_ enabled: Bool) {
        guard writable, enabled != alignsCards else { return }
        preferences.alignCards = enabled ? nil : false
        save()
    }
}

extension PlacementMap {
    /// The aligned place, when nothing is in its way. ⌘ holds the lines back.
    mutating func destination(cursor: CGPoint, grab: CGPoint, beside cards: [CGRect], free: Bool) -> (origin: CGPoint?, guides: [CardAlignment.Guide], area: CGRect) {
        let loose = destination(cursor: cursor, grab: grab)
        guard !free, let loose, let area = usable else { return (loose, [], .zero) }
        let aligned = CardAlignment(cards: cards.filter { $0.intersects(area) }, area: area).align(CGRect(origin: loose, size: size))
        guard aligned.origin != loose else { return (loose, aligned.guides, area) }
        let shifted = CGPoint(x: cursor.x - aligned.origin.x, y: cursor.y - aligned.origin.y)
        guard let next = destination(cursor: cursor, grab: shifted), hypot(next.x - aligned.origin.x, next.y - aligned.origin.y) < 0.6 else { return (loose, [], area) }
        return (next, aligned.guides, area)
    }
}
