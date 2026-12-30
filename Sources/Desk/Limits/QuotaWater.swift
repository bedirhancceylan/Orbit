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

    init(provider: LimitProvider, fraction: Double?, slot: Int, name: String, reset: Date?) {
        self.provider = provider
        if provider.live, let fraction, fraction.isFinite, (0...1).contains(fraction) {
            level = fraction
        } else {
            level = nil
        }
        period = Period(slot: slot, name: name, reset: provider.live ? reset : nil, measured: level != nil)
    }

    init(_ quota: InkQuota, index: Int) {
        self.init(provider: quota.provider, fraction: quota.readableFraction, slot: quota.window ?? index,
                  name: quota.label, reset: quota.cycleEnd)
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
    static let duration = 0.22
    static let loop = 45.6  // 19 front periods and 12 rear periods.
    static let front = 2.4
    static let rear = 3.8

    static func baseline(_ level: Double) -> Double { (1 - level) * diameter }

    static func amplitude(_ level: Double) -> Double {
        min(4.1, min(level, 1 - level) * diameter * 0.7)
    }

    static func phase(_ seconds: Double, rear: Bool, right: Bool) -> Double {
        let t = seconds.truncatingRemainder(dividingBy: loop)
        let speed = rear ? -Self.rear : front
        return (right ? 1.4 : 0) + (rear ? 1.1 : 0) + t * 2 * .pi / speed
    }

    // Both harmonics have zero mean over the bore. Varying phase cannot
    // move the average waterline or push a crest past either endpoint.
    static func sample(_ angle: Double) -> Double {
        sin(angle) + 0.18 * sin(2 * angle - 0.68)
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

    var running: Bool { rings.contains { Self.flows($0.level ?? 0, live: live) } }

    var body: some View {
        ZStack {
            ForEach(rings.indices, id: \.self) { i in
                QuotaBezel(provider: rings[i].provider)
                    .frame(width: 112, height: 112)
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

    func finished(at time: Double) -> Bool { time >= start + QuotaWave.duration }

    func value(_ index: Int, target: Double, at time: Double) -> Double {
        guard origins.indices.contains(index), let from = origins[index], !finished(at: time) else { return target }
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
        let running = water.running || (water.live && change != nil)
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !running)) { tick in
            let now = running ? tick.date.timeIntervalSinceReferenceDate : water.time
            let done = change?.finished(at: now) == true
            ZStack {
                ForEach(water.rings.indices, id: \.self) { i in
                    let ring = water.rings[i]
                    if let target = ring.level {
                        let level = running ? change?.value(i, target: target, at: now) ?? target : target
                        QuotaLiquid(provider: ring.provider, level: level, time: QuotaWater.flows(level, live: running) ? now : water.time,
                                    right: i == 1)
                            .equatable()
                            .frame(width: 104, height: 104)
                            .position(x: QuotaRing.center(i, count: water.rings.count), y: water.y)
                            .id(ring.period)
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

private struct QuotaLiquid: View, Equatable {
    let provider: LimitProvider
    let level: Double
    let time: Double
    let right: Bool

    var body: some View {
        Canvas { context, size in
            guard level > 0 else { return }
            let center = QuotaWave.baseline(level)
            let strength = QuotaWave.amplitude(level)
            let palette = QuotaPalette(provider)
            let edge = palette.edge, body = palette.body, foot = palette.foot
            let bounds = CGRect(origin: .zero, size: size)
            context.clip(to: Path(ellipseIn: bounds))
            if level >= 1 {
                context.fill(Path(bounds), with: .linearGradient(Gradient(colors: [body, foot]),
                             startPoint: .zero, endPoint: .init(x: 0, y: size.height)))
                return
            }
            for rear in [true, false] {
                let phase = QuotaWave.phase(time, rear: rear, right: right)
                let amplitude = strength * (rear ? 0.81 : 1)
                var line = Path()
                for j in 0...64 {
                    let u = Double(j) / 64
                    let wave = QuotaWave.sample(u * 2 * .pi + phase)
                    let point = CGPoint(x: u * size.width, y: center + amplitude * wave)
                    if j == 0 { line.move(to: point) } else { line.addLine(to: point) }
                }
                var shape = line
                shape.addLine(to: CGPoint(x: size.width, y: size.height))
                shape.addLine(to: CGPoint(x: 0, y: size.height))
                shape.closeSubpath()
                if rear {
                    context.fill(shape, with: .color(palette.rear.opacity(0.68)))
                    context.stroke(line, with: .color(edge.opacity(0.6)), lineWidth: 0.9)
                } else {
                    let sheen = Gradient(stops: [
                        .init(color: palette.crest, location: 0),
                        .init(color: body, location: 0.4),
                        .init(color: foot, location: 1)
                    ])
                    context.fill(shape, with: .linearGradient(sheen, startPoint: .init(x: 0, y: center - amplitude),
                                                             endPoint: .init(x: 0, y: size.height)))
                    context.stroke(line, with: .color(edge), lineWidth: 1.4)
                    context.stroke(line, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.40), .clear]),
                                      startPoint: .init(x: 8, y: 0), endPoint: .init(x: 96, y: 0)), lineWidth: 0.55)
                }
            }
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
