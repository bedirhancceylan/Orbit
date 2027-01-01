import SwiftUI

/// A card has at most two 104 pt wells. Codex and Claude supply measured levels.
struct QuotaRing: Equatable {
    struct Period: Hashable {
        let slot: Int
        let name: String
        let reset: Date?
        let measured: Bool
    }

    let provider: LimitProvider
    let level: Double?
    let period: Period
    /// A request to the provider is on its way. The last level stays visible.
    let busy: Bool

    init(provider: LimitProvider, fraction: Double?, slot: Int, name: String, reset: Date?, busy: Bool = false) {
        self.provider = provider
        self.busy = busy && provider.live
        if provider.live, let fraction, fraction.isFinite, (0...1).contains(fraction) {
            level = fraction
        } else {
            level = nil
        }
        period = Period(slot: slot, name: name, reset: provider.live ? reset : nil, measured: level != nil)
    }

    init(_ quota: InkQuota, index: Int) {
        self.init(provider: quota.provider, fraction: quota.readableFraction, slot: quota.window ?? index,
                  name: quota.label, reset: quota.cycleEnd, busy: quota.busy)
    }

    static func center(_ index: Int, count: Int) -> CGFloat {
        count == 1 ? 160 : 85 + 150 * CGFloat(index)
    }
}

/// One liquid for both providers. Only its hue tells them apart. It is dark enough for the number in front of it.
/// Almost empty it warns, whoever the provider is: amber first, and red at the very end.
struct QuotaPalette {
    let edge: Color
    let crest: Color
    let body: Color
    let foot: Color
    let rear: Color

    /// The colour of a level that runs out. Nothing while enough is left.
    static func alarm(_ level: Double?) -> Int? {
        guard let level, level < 0.15 else { return nil }
        return level < 0.05 ? CardLook.critical : CardLook.caution
    }

    init(_ provider: LimitProvider, level: Double? = nil) {
        let tones: [Int]
        switch Self.alarm(level) {
        case CardLook.critical: tones = [CardLook.critical, 0x94463C, 0x66302A, 0x3C201D, 0x70362F]
        case CardLook.caution: tones = [CardLook.caution, 0x8F6538, 0x60452A, 0x3A2B1D, 0x6E4F2E]
        default: tones = provider == .claude ? [0xE39A74, 0x94593C, 0x653C28, 0x3C261B, 0x70452F] : [0xD9748F, 0x8A4259, 0x5F2C3E, 0x3A1D28, 0x6B3548]
        }
        edge = InkColor.hex(tones[0])
        crest = InkColor.hex(tones[1])
        body = InkColor.hex(tones[2])
        foot = InkColor.hex(tones[3])
        rear = InkColor.hex(tones[4])
    }
}

enum QuotaWave {
    static let diameter = 104.0
    static let duration = 0.9
    /// After a new reading the surface tilts and comes to rest.
    static let rest = 2.4
    /// Every layer completes whole periods here, so nothing ever jumps.
    static let loop = 45.6
    /// The water down to here has one colour. No wave is deeper.
    static let skin = 5.0

    /// One surface. A negative period flows to the left.
    struct Layer: Equatable {
        let period: Double
        let size: Double
        let ripple: Double
        let shift: Double
    }
    /// From the back to the front. The two providers never share a rhythm, so
    /// two wells side by side do not look like copies of one another.
    static func layers(_ provider: LimitProvider) -> [Layer] {
        provider == .claude
            ? [.init(period: -7.6, size: 0.66, ripple: 0.24, shift: 0.4), .init(period: 4.56, size: 0.78, ripple: 0.30, shift: 2.6),
               .init(period: -3.04, size: 1, ripple: 0.22, shift: 1.7)]
            : [.init(period: 5.7, size: 0.62, ripple: 0.30, shift: 2.1), .init(period: -3.8, size: 0.81, ripple: 0.18, shift: 1.1),
               .init(period: 2.4, size: 1, ripple: 0.18, shift: 0)]
    }

    static func baseline(_ level: Double) -> Double { (1 - level) * diameter }

    static func amplitude(_ level: Double) -> Double {
        min(4.1, min(level, 1 - level) * diameter * 0.7)
    }

    static func phase(_ seconds: Double, layer: Layer, right: Bool) -> Double {
        let t = seconds.truncatingRemainder(dividingBy: loop)
        return (right ? 1.4 : 0) + layer.shift + t * 2 * .pi / layer.period
    }

    // Both harmonics have zero mean over the bore. Varying phase cannot
    // move the average waterline or push a crest past either endpoint.
    static func sample(_ angle: Double, ripple: Double) -> Double {
        sin(angle) + ripple * sin(2 * angle - 0.68)
    }

    /// Height of the surface at a share of the width, from the top of the well.
    static func height(_ unit: Double, level: Double, layer: Layer, phase: Double, tilt: Double) -> Double {
        baseline(level) + amplitude(level) * layer.size * sample(unit * 2 * .pi + phase, ripple: layer.ripple) + tilt * (2 * unit - 1)
    }

    /// The largest tilt that keeps both ends of the surface inside the well.
    static func tilt(_ wanted: Double, level: Double) -> Double {
        let room = min(7, min(level, 1 - level) * diameter * 0.12)
        return min(room, max(-room, wanted))
    }
}

/// The bezel, labels and hit areas never read a display tick. The entire
/// card shares one display schedule, independent of the provider's clock.
struct QuotaWater: View, Equatable {
    let rings: [QuotaRing]
    let y: CGFloat
    let time: Double
    let live: Bool
    /// The water is made for a well of 104 points. A card can show it smaller.
    var zoom: CGFloat = 1
    /// The first reading of a card on the desktop fills its wells from the bottom.
    var fills = false

    static func flows(_ level: Double, live: Bool) -> Bool {
        live && level > 0 && level < 1
    }

    var running: Bool { live && rings.contains { $0.busy || Self.flows($0.level ?? 0, live: live) } }

    var body: some View {
        ZStack {
            ForEach(rings.indices, id: \.self) { i in
                QuotaBezel(provider: rings[i].provider, level: rings[i].level)
                    .frame(width: 112, height: 112).scaleEffect(zoom)
                    .position(x: QuotaRing.center(i, count: rings.count), y: y)
            }
            QuotaFlow(water: self)
        }
        .frame(width: 320, height: 168)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Interpolate only the same reported period. When a second measurement
/// arrives mid-transition, start from the level currently on screen.
struct QuotaLevelChange {
    let start: Double
    private let origins: [Double?]

    /// The first reading fills the wells from the bottom.
    init?(filling rings: [QuotaRing], at time: Double) {
        guard rings.contains(where: { $0.level ?? 0 > 0 }) else { return nil }
        start = time
        origins = rings.map { $0.level == nil ? nil : 0 }
    }

    init?(from old: [QuotaRing], to new: [QuotaRing], previous: Self?, at time: Double) {
        guard old.count == new.count else { return nil }
        start = time
        origins = old.indices.map { i -> Double? in
            guard old[i].period == new[i].period, let a = old[i].level, let b = new[i].level else { return nil }
            let visible = previous?.value(i, target: a, at: time) ?? a
            return visible == b ? nil : visible
        }
        if !origins.contains(where: { $0 != nil }) { return nil }
    }

    func finished(at time: Double) -> Bool { time >= start + QuotaWave.rest }

    /// The liquid follows its new level a little late, like in a glass that
    /// was just moved.
    func tilt(_ index: Int, target: Double, at time: Double) -> Double {
        guard origins.indices.contains(index), let from = origins[index], !finished(at: time) else { return 0 }
        let t = max(0, time - start), fade = 1 - t / QuotaWave.rest
        return (target - from) * 24 * exp(-1.9 * t) * fade * sin(2 * .pi * 1.25 * t)
    }

    func value(_ index: Int, target: Double, at time: Double) -> Double {
        guard origins.indices.contains(index), let from = origins[index], time < start + QuotaWave.duration else { return target }
        let t = max(0, (time - start) / QuotaWave.duration)
        let rest = 1 - t
        return target + (from - target) * rest * rest * rest
    }
}

/// Horizontal phase and level changes use the very same display frame.
/// Once the last level reaches an endpoint, the schedule pauses.
private struct QuotaFlow: View {
    let water: QuotaWater
    @State private var change: QuotaLevelChange?
    /// The wells were filled once. A window that goes away does not fill them again.
    @State private var filled = false
    /// The card remembers it too, for a way into one provider and back builds these wells anew.
    @Environment(\.cardArrival) private var memory

    var body: some View {
        // Only a new level and a request paint frames. The water at rest moves by itself.
        let running = water.live && (change != nil || water.rings.contains(where: \.busy))
        TimelineView(.animation(minimumInterval: Cadence.interval(Cadence.scene), paused: !running)) { tick in
            let now = running ? tick.date.timeIntervalSinceReferenceDate : water.time
            let done = change?.finished(at: now) == true
            ZStack {
                ForEach(water.rings.indices, id: \.self) { i in
                    let ring = water.rings[i]
                    if let target = ring.level, change == nil, QuotaWater.flows(target, live: water.live) {
                        QuotaLiquidLayers(provider: ring.provider, level: target, right: i == 1)
                            .equatable()
                            .frame(width: 104, height: 104).scaleEffect(water.zoom)
                            .position(x: QuotaRing.center(i, count: water.rings.count), y: water.y)
                            .id(ring.period)
                    } else if let target = ring.level {
                        let level = running ? change?.value(i, target: target, at: now) ?? target : target
                        let tilt = running ? change?.tilt(i, target: target, at: now) ?? 0 : 0
                        QuotaLiquid(provider: ring.provider, level: level, time: QuotaWater.flows(level, live: running) ? now : water.time,
                                    right: i == 1, tilt: tilt, goal: target)
                            .equatable()
                            .frame(width: 104, height: 104).scaleEffect(water.zoom)
                            .position(x: QuotaRing.center(i, count: water.rings.count), y: water.y)
                            .id(ring.period)
                    }
                    if ring.busy {
                        QuotaSweep(edge: QuotaPalette(ring.provider, level: ring.level).edge, turn: running ? now / 1.6 : 0.05)
                            .frame(width: 112, height: 112).scaleEffect(water.zoom)
                            .position(x: QuotaRing.center(i, count: water.rings.count), y: water.y)
                    }
                }
            }
            .frame(width: 320, height: 168)
            .onChange(of: done, initial: true) { _, finished in
                if finished { change = nil }
            }
        }
        .onChange(of: water.rings) { old, new in
            change = water.live ? QuotaLevelChange(from: old, to: new, previous: change,
                                                   at: Date.timeIntervalSinceReferenceDate) : nil
            fill()
        }
        .onChange(of: water.live, initial: true) { _, _ in
            change = nil
            fill()
        }
    }

    @MainActor private func fill() {
        guard water.fills, water.live, !filled, let first = QuotaLevelChange(filling: water.rings, at: Date.timeIntervalSinceReferenceDate) else { return }
        filled = true
        guard memory?.joins(at: EndlessMotion.moment.media) ?? true else { return }
        // A reading that changed the level just now is a better beginning.
        if change == nil { change = first }
    }
}

private struct QuotaBezel: View {
    let provider: LimitProvider
    let level: Double?

    var body: some View {
        let edge = provider.live ? QuotaPalette(provider, level: level).edge : provider.ringTint
        Circle().fill(InkColor.hex(0x131417))
            .overlay { Circle().strokeBorder(edge.opacity(0.6), lineWidth: 2) }
    }
}

/// A light runs once around the rim while the provider answers.
private struct QuotaSweep: View {
    let edge: Color
    let turn: Double
    var body: some View {
        Circle().inset(by: 1).trim(from: 0, to: 0.24)
            .stroke(AngularGradient(colors: [edge.opacity(0), .white.opacity(0.95)], center: .center,
                                    startAngle: .zero, endAngle: .degrees(86)),
                    style: .init(lineWidth: 2.4, lineCap: .round))
            .rotationEffect(.degrees(turn.truncatingRemainder(dividingBy: 1) * 360 - 90))
    }
}

private struct QuotaLiquid: View, Equatable {
    let provider: LimitProvider
    let level: Double
    let time: Double
    let right: Bool
    var tilt = 0.0
    /// Where a level on its way is going. The colour belongs to that one, or a well that fills would warn first.
    var goal: Double?

    var body: some View {
        Canvas { context, size in
            guard level > 0 else { return }
            let palette = QuotaPalette(provider, level: goal ?? level), bounds = CGRect(origin: .zero, size: size)
            context.clip(to: Path(ellipseIn: bounds))
            if level >= 1 {
                context.fill(Path(bounds), with: .linearGradient(Gradient(colors: [palette.body, palette.foot]),
                             startPoint: .zero, endPoint: .init(x: 0, y: size.height)))
                return
            }
            let surface = QuotaWave.baseline(level), slope = QuotaWave.tilt(tilt, level: level)
            let layers = QuotaWave.layers(provider)
            for (index, layer) in layers.enumerated() {
                let phase = QuotaWave.phase(time, layer: layer, right: right)
                var line = Path()
                for step in 0...52 {
                    let unit = Double(step) / 52
                    let point = CGPoint(x: unit * size.width,
                                        y: QuotaWave.height(unit, level: level, layer: layer, phase: phase, tilt: slope * (0.7 + 0.15 * Double(index))))
                    if step == 0 { line.move(to: point) } else { line.addLine(to: point) }
                }
                var shape = line
                shape.addLine(to: CGPoint(x: size.width, y: size.height))
                shape.addLine(to: CGPoint(x: 0, y: size.height))
                shape.closeSubpath()
                guard index == layers.count - 1 else {
                    context.fill(shape, with: .color(palette.rear.opacity(index == 0 ? 0.42 : 0.62)))
                    context.stroke(line, with: .color(palette.edge.opacity(index == 0 ? 0.34 : 0.55)), lineWidth: 0.9)
                    continue
                }
                context.fill(shape, with: .color(palette.crest))
                let depth = Gradient(stops: [.init(color: palette.body.opacity(0), location: 0), .init(color: palette.body, location: 0.42),
                                             .init(color: palette.foot, location: 1)])
                let top = surface + QuotaWave.skin
                if top < size.height {
                    context.drawLayer { under in
                        under.clip(to: shape)
                        under.fill(Path(CGRect(x: 0, y: top, width: size.width, height: size.height - top)),
                                   with: .linearGradient(depth, startPoint: .init(x: 0, y: top), endPoint: .init(x: 0, y: size.height)))
                    }
                }
                context.stroke(line, with: .color(palette.edge.opacity(0.8)), lineWidth: 1.5)
            }
        }
    }
}

/// A soft central scrim leaves the two ends of the waterline unobscured.
struct QuotaLegibility: View {
    var detail = false
    var body: some View {
        RadialGradient(colors: [.black.opacity(detail ? 0.82 : 0.51), .clear],
                       center: .center, startRadius: 35, endRadius: 70)
        .frame(width: 104, height: 104).clipShape(Circle())
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Takes the place of the percentage while the pointer rests on a ring: the moment of the
/// reset and the share that is gone. How old the reading is stands in the help.
struct QuotaDetail: View {
    let remaining: Double?
    let renewal: String?

    static func used(_ remaining: Double?) -> String? {
        guard let remaining, remaining.isFinite, (0...100).contains(remaining) else { return nil }
        let share = LimitWindowDisplay.percentage(100 - remaining)
        return orbitText("\(share) kullanıldı", "\(share) used")
    }
    var body: some View {
        VStack(spacing: 3) {
            if let renewal {
                Text(orbitText("Yenilenir", "Resets")).font(.system(size: 12, weight: .semibold)).opacity(0.84)
                Text(renewal.replacingOccurrences(of: " · ", with: " ")).font(.system(size: 15, weight: .bold, design: .rounded))
            }
            if let used = Self.used(remaining) { Text(used).font(.system(size: 12, weight: .semibold)).opacity(0.84) }
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.74).frame(width: 94).foregroundStyle(InkColor.white)
    }
}
