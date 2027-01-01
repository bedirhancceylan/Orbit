import SwiftUI

/// Twenty cells and one boundary between charged and empty that travels. Interpolating twenty independent widths
/// would partially illuminate every crossed cell at the same time.
struct BatteryCells: View, Animatable {
    var level: Double
    /// Where the arrival stands. The charged cells fill one after the other.
    var run = 1.0
    /// Paints the light that runs through the charged cells at one moment, from 0 to 1. While the battery charges
    /// `BatterySweep` moves it on a card.
    var sweep = 0.0
    var tint = InkColor.hex(CardLook.accent)
    let empty: Color
    /// Only the light is drawn here. The cells move by themselves.
    var animatableData: Double {
        get { sweep }
        set { sweep = newValue }
    }

    nonisolated static func fraction(at index: Int, level: Double) -> Double {
        min(1, max(0, level * 20 - Double(index)))
    }
    nonisolated static func box(_ index: Int, in size: CGSize) -> CGRect {
        let gap = 4.0, width = (size.width - 19 * gap) / 20
        return CGRect(x: Double(index) * (width + gap), y: 0, width: width, height: size.height)
    }
    nonisolated static func corner(_ width: Double) -> Double { min(3, width / 3) }
    /// The light starts before the first cell and leaves after the last charged one.
    nonisolated static func light(_ index: Int, level: Double, sweep: Double) -> Double {
        guard sweep > 0, sweep < 1 else { return 0 }
        let distance = Double(index) - (-4 + sweep * (level * 20 + 8)), light = 0.8 * exp(-distance * distance / 5)
        return light > 0.01 ? light : 0
    }

    struct Row: Shape {
        var level: Double
        var run = 1.0
        var animatableData: AnimatablePair<Double, Double> {
            get { .init(level, run) }
            set { (level, run) = (newValue.first, newValue.second) }
        }
        func path(in rect: CGRect) -> Path {
            var path = Path()
            for index in 0..<20 {
                let share = BatteryCells.fraction(at: index, level: level) * CardArrival.share(run, index, of: 20)
                guard share > 0 else { continue }
                let box = BatteryCells.box(index, in: rect.size), cell = Path(roundedRect: box, cornerRadius: BatteryCells.corner(box.width))
                path.addPath(share < 1 ? cell.intersection(Path(CGRect(x: box.minX, y: 0, width: box.width * share, height: box.height))) : cell)
            }
            return path
        }
    }

    var body: some View {
        ZStack {
            Row(level: 1).fill(empty)
            Row(level: level, run: run).fill(tint)
            if sweep > 0, sweep < 1 {
                Canvas { context, size in
                    for index in 0..<20 {
                        let box = Self.box(index, in: size), fraction = Self.fraction(at: index, level: level), light = Self.light(index, level: level, sweep: sweep)
                        guard fraction > 0, light > 0 else { continue }
                        var inner = context
                        inner.clip(to: Path(roundedRect: box, cornerRadius: Self.corner(box.width)))
                        inner.fill(Path(CGRect(x: box.minX, y: 0, width: box.width * fraction, height: size.height)), with: .color(.white.opacity(light)))
                    }
                }
            }
        }.accessibilityHidden(true)
    }
}

/// The black battery card: what it is, how full, what happens now, and twenty cells.
struct BatteryFace: View {
    let source: SystemReadings.Power
    /// False for examples and hidden cards. They never move by themselves.
    let live: Bool
    @State private var sweep = 0.0
    @State private var check = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var mood: BatteryMood { source.mood }

    /// Mint as long as nothing is wrong. Amber and red follow the words that the card shows.
    nonisolated static func tint(_ mood: BatteryMood) -> Int {
        switch mood {
        case .calm: CardLook.accent
        case .low: CardLook.caution
        case .urgent, .closing: CardLook.critical
        }
    }
    nonisolated static func full(_ level: Double?) -> Bool { (level ?? 0) >= 1 }

    var body: some View {
        Arriving(ready: source.level != nil) { run in
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(orbitText("Pil", "Battery")).cardText(.label)
                        hero(run)
                    }
                    Spacer(minLength: 0)
                    if source.level != nil { state }
                }
                Spacer(minLength: 0)
                cells(run).frame(height: 44)
            }.cardInset()
        }
        // Once, at the moment in which it becomes full. A card that comes to the desktop full shows nothing special.
        .onChange(of: Self.full(source.level)) { _, full in
            guard full, live else { (sweep, check) = (0, 0); return }
            guard !reduced else { check = 1; return }
            withAnimation(.timingCurve(0.77, 0, 0.175, 1, duration: 0.7)) { sweep = 1 }
            withAnimation(CardLook.motion(.arrive, reduced: false)?.delay(0.45)) { check = 1 }
        }
    }

    @ViewBuilder private func hero(_ run: Double) -> some View {
        if let level = source.level {
            CardNumber(run: run, value: level * 100, unit: "%", unitFirst: !OrbitFormat.current.english,
                       color: mood >= .urgent ? InkColor.hex(Self.tint(mood)) : nil) { OrbitFormat.current.number($0) }
                .animation(CardLook.motion(.change, reduced: reduced), value: mood)
                .accessibilityElement(children: .ignore).accessibilityLabel(SystemText.percent(level))
        } else {
            Text(source.hasBattery == false ? orbitText("Pil bulunamadı", "No battery found") : SystemText.unavailable).cardText(.title).frame(height: 44)
        }
    }
    private var state: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text(mood.call ?? source.statusLabel).cardText(.label, mood >= .urgent ? InkColor.hex(Self.tint(mood)) : nil)
                .overlay(alignment: .leading) {
                    // Draws itself when the battery becomes full and stays until it is used again.
                    CheckMark().trim(from: 0, to: check).stroke(InkColor.hex(CardLook.accent), style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(width: 11, height: 9).offset(x: -17).accessibilityHidden(true)
                }
            let time = source.remainingLabel, plug = mood == .closing ? orbitText("Şimdi adaptöre tak", "Plug it in now") : nil
            let note = [plug, time].compactMap { $0 }.joined(separator: " · ")
            if !note.isEmpty { Text(note).cardText(.note) }
        }
    }
    private func cells(_ run: Double) -> some View {
        let level = source.level ?? 0, charges = source.charging && level < 1
        return BatteryCells(level: level, run: run, sweep: sweep, tint: InkColor.hex(Self.tint(mood)), empty: InkColor.hex(CardLook.track))
            .animation(CardLook.travel(reduced: reduced), value: level)
            .animation(CardLook.motion(.change, reduced: reduced), value: mood)
            .overlay { if live, !reduced, charges, run >= 1 { BatterySweep(level: level) } }
    }
}

/// Two strokes that can draw themselves.
struct CheckMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .init(x: rect.minX, y: rect.minY + rect.height * 0.55))
        path.addLine(to: .init(x: rect.minX + rect.width * 0.36, y: rect.maxY))
        path.addLine(to: .init(x: rect.maxX, y: rect.minY))
        return path
    }
}
