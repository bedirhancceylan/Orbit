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

/// One liquid for both providers. Only its hue tells them apart.
struct QuotaPalette {
    let edge: Color
    let crest: Color
    let body: Color
    let foot: Color
    let rear: Color
    let well: Color

    init(_ provider: LimitProvider) {
        if provider == .claude {
            edge = InkColor.hex(0xF6A47D)
            crest = InkColor.hex(0xDE7848)
            body = InkColor.hex(0x9A4420)
            foot = InkColor.hex(0x552310)
            rear = InkColor.hex(0xB85B30)
            well = InkColor.hex(0x29170F)
        } else {
            edge = InkColor.hex(0xE47793)
            crest = InkColor.hex(0xCE4169)
            body = InkColor.hex(0x8B1E3F)
            foot = InkColor.hex(0x501226)
            rear = InkColor.hex(0xA83458)
            well = InkColor.hex(0x29101B)
        }
    }
}

enum QuotaWave {
    static let diameter = 104.0
    static let duration = 0.9
    /// After a new reading the surface tilts and comes to rest.
    static let rest = 2.4
    /// Every layer completes whole periods here, so nothing ever jumps.
    static let loop = 45.6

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

    static func flows(_ level: Double, live: Bool) -> Bool {
        live && level > 0 && level < 1
    }

    var running: Bool { live && rings.contains { $0.busy || Self.flows($0.level ?? 0, live: live) } }

    var body: some View {
        ZStack {
            ForEach(rings.indices, id: \.self) { i in
                QuotaBezel(provider: rings[i].provider)
                    .frame(width: 112, height: 112)
                    .position(x: QuotaRing.center(i, count: rings.count), y: y)
            }
            QuotaFlow(water: self)
            ForEach(rings.indices, id: \.self) { i in
                if rings[i].provider.live {
                    QuotaGlass(edge: QuotaPalette(rings[i].provider).edge)
                        .frame(width: 104, height: 104)
                        .position(x: QuotaRing.center(i, count: rings.count), y: y)
                }
            }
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
                            .frame(width: 104, height: 104)
                            .position(x: QuotaRing.center(i, count: water.rings.count), y: water.y)
                            .id(ring.period)
                    } else if let target = ring.level {
                        let level = running ? change?.value(i, target: target, at: now) ?? target : target
                        let tilt = running ? change?.tilt(i, target: target, at: now) ?? 0 : 0
                        QuotaLiquid(provider: ring.provider, level: level, time: QuotaWater.flows(level, live: running) ? now : water.time,
                                    right: i == 1, tilt: tilt)
                            .equatable()
                            .frame(width: 104, height: 104)
                            .position(x: QuotaRing.center(i, count: water.rings.count), y: water.y)
                            .id(ring.period)
                    }
                    if ring.busy {
                        QuotaSweep(edge: QuotaPalette(ring.provider).edge, turn: running ? now / 1.6 : 0.05)
                            .frame(width: 112, height: 112)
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
        }
        .onChange(of: water.live) { _, _ in change = nil }
    }
}

private struct QuotaBezel: View {
    let provider: LimitProvider

    var body: some View {
        let tint = provider.ringTint
        let palette = QuotaPalette(provider)
        let edge = provider.live ? palette.edge : tint
        let base = provider.live ? palette.well : tint.opacity(0.08)
        Circle()
            .fill(LinearGradient(colors: [base, InkColor.hex(0x100E13)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay {
                Circle().strokeBorder(
                    AngularGradient(colors: [edge.opacity(0.48), edge.opacity(0.96), edge.opacity(0.48),
                                             edge.opacity(0.38), edge.opacity(0.92), edge.opacity(0.48)],
                                    center: .center, angle: .degrees(-16)), lineWidth: 1.65)
                Circle().inset(by: 3.5).strokeBorder(edge.opacity(0.16), lineWidth: 0.75)
            }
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

/// The glass in front of the liquid. It stays still and costs one drawing.
private struct QuotaGlass: View {
    let edge: Color
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [.clear, .black.opacity(0.34)], center: .center, startRadius: 34, endRadius: 53))
            Circle().inset(by: 5.5).trim(from: 0.565, to: 0.70)
                .stroke(LinearGradient(colors: [.white.opacity(0.04), .white.opacity(0.42), .white.opacity(0.05)],
                                       startPoint: .bottomLeading, endPoint: .topTrailing), style: .init(lineWidth: 3, lineCap: .round))
                .blur(radius: 0.7)
            Circle().inset(by: 4).trim(from: 0.08, to: 0.20)
                .stroke(edge.opacity(0.42), style: .init(lineWidth: 1.4, lineCap: .round)).blur(radius: 0.5)
        }
    }
}

private struct QuotaLiquid: View, Equatable {
    let provider: LimitProvider
    let level: Double
    let time: Double
    let right: Bool
    var tilt = 0.0

    var body: some View {
        Canvas { context, size in
            guard level > 0 else { return }
            let palette = QuotaPalette(provider), bounds = CGRect(origin: .zero, size: size)
            context.clip(to: Path(ellipseIn: bounds))
            if level >= 1 {
                context.fill(Path(bounds), with: .linearGradient(Gradient(colors: [palette.body, palette.foot]),
                             startPoint: .zero, endPoint: .init(x: 0, y: size.height)))
                bubbles(&context, size: size, surface: 0, tint: palette.edge)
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
                let body = Gradient(stops: [.init(color: palette.crest, location: 0), .init(color: palette.body, location: 0.42),
                                            .init(color: palette.foot, location: 1)])
                context.fill(shape, with: .linearGradient(body, startPoint: .init(x: 0, y: surface - 5), endPoint: .init(x: 0, y: size.height)))
                // Light that falls through the surface and wanders slowly.
                let drift = sin(2 * .pi * time.truncatingRemainder(dividingBy: QuotaWave.loop) / (QuotaWave.loop / 2) + (right ? 1.9 : 0))
                let spot = CGPoint(x: size.width * (0.5 + 0.24 * drift), y: surface + 13)
                context.drawLayer { light in
                    light.clip(to: shape)
                    light.scaleBy(x: 1, y: 0.62)
                    light.fill(Path(ellipseIn: CGRect(x: spot.x - 40, y: spot.y / 0.62 - 40, width: 80, height: 80)),
                               with: .radialGradient(Gradient(colors: [palette.edge.opacity(0.34), .clear]),
                                                     center: .init(x: spot.x, y: spot.y / 0.62), startRadius: 0, endRadius: 40))
                }
                bubbles(&context, size: size, surface: surface + 6, tint: palette.edge)
                context.stroke(line, with: .color(palette.edge), lineWidth: 1.5)
                context.stroke(line, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.55), .clear]),
                               startPoint: .init(x: spot.x - 34, y: 0), endPoint: .init(x: spot.x + 34, y: 0)), lineWidth: 0.7)
            }
        }
    }

    /// Four small bubbles. Each one rises in a whole share of the loop.
    private func bubbles(_ context: inout GraphicsContext, size: CGSize, surface: Double, tint: Color) {
        let depth = size.height - surface
        guard depth > 16 else { return }
        for (index, count) in [7.0, 5, 8, 6].enumerated() {
            let share = (time / (QuotaWave.loop / count) + Double(index) * 0.29 + (right ? 0.13 : 0)).truncatingRemainder(dividingBy: 1)
            let start = size.width * [0.36, 0.62, 0.50, 0.70][index]
            let x = start + 2.4 * sin(2 * .pi * (2 * share + Double(index) * 0.3)), y = size.height - 5 - share * (depth - 8)
            let radius = [1.5, 1.0, 1.9, 1.2][index] * (0.75 + 0.25 * share)
            context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)),
                         with: .color(tint.opacity(0.34 * sin(.pi * share))))
        }
    }
}

/// A soft central scrim leaves the two ends of the waterline unobscured.
struct QuotaLegibility: View {
    var detail = false
    var heading = false
    var body: some View {
        ZStack {
            RadialGradient(colors: [.black.opacity(detail ? 0.82 : 0.51), .clear],
                           center: .center, startRadius: 35, endRadius: 70)
            if heading {
                RadialGradient(colors: [.black.opacity(0.65), .clear],
                               center: .center, startRadius: 14, endRadius: 20)
                    .frame(width: 40, height: 40).scaleEffect(x: 1.95, y: 1)
                    .offset(y: -31)
            }
        }
        .frame(width: 104, height: 104).clipShape(Circle())
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Takes the place of the percentage while the pointer rests on a ring.
struct QuotaDetail: View {
    let remaining: Double?
    let renewal: String?
    let session: String?
    let age: String?

    static func used(_ remaining: Double?) -> String? {
        guard let remaining, remaining.isFinite, (0...100).contains(remaining) else { return nil }
        let share = LimitWindowDisplay.percentage(100 - remaining)
        return orbitText("\(share) kullanıldı", "\(share) used")
    }
    var body: some View {
        VStack(spacing: 2) {
            Text(orbitText("\(LimitWindowDisplay.percentage(remaining)) kaldı", "\(LimitWindowDisplay.percentage(remaining)) left"))
                .font(.system(size: 14, weight: .bold, design: .rounded))
            if let used = Self.used(remaining) { Text(used).font(.system(size: 11, weight: .semibold)).opacity(0.86) }
            if let renewal {
                Text(renewal.replacingOccurrences(of: " · ", with: "\n")).font(.system(size: 10.5, weight: .medium))
                    .lineLimit(2).multilineTextAlignment(.center)
            }
            if let session { Text(session).font(.system(size: 10.5, weight: .medium)).opacity(0.86) }
            if let age { Text(age).font(.system(size: 10, weight: .medium)).opacity(0.74) }
        }.monospacedDigit().frame(width: 88).foregroundStyle(InkColor.white)
    }
}
