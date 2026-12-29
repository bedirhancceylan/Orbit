import SwiftUI

/// A continuous elapsed-time axis. Bright ridges follow local work hours,
/// the shared region is highlighted across both cities. Day/night is a
/// clock metaphor centred on local noon, not a forecast of solar events.
private struct OverlapRibbon: View, Animatable {
    let day: OverlapDay
    var marker: Double
    var emphasis: Double
    var animatableData: AnimatablePair<Double,Double> {
        get { .init(marker, emphasis) }
        set { marker = newValue.first; emphasis = newValue.second }
    }

    var body: some View {
        Canvas { canvas, size in
            let width = size.width
            let axis = size.height / 2
            let steps = day.minutes.count
            func x(_ index: Int) -> Double { Double(index) / Double(steps) * width }
            let d = InkDrawing(ctx: canvas, time: 0)
            let mint = InkColor.hex(0x9cfbe2)
            for slot in day.slots {
                let begin = x(slot.lowerBound), end = x(slot.upperBound)
                canvas.fill(Path(roundedRect: CGRect(x: begin, y: 2, width: end-begin, height: size.height-4),
                                 cornerRadius: min(6, (end-begin)/2)), with: .color(mint.opacity(0.10 + emphasis*0.04)))
            }
            for first in [true, false] {
                let direction = first ? -1.0 : 1.0
                let baseline = axis + direction * 3.5
                let bright = first ? InkColor.hex(0xffd47f) : InkColor.hex(0x85eacc)
                let dusk = first ? InkColor.hex(0xe2817e) : InkColor.hex(0x6988ec)
                let dim = InkColor.hex(0x565980)
                func level(_ minute: Int) -> Double {
                    0.5 - 0.5 * cos(Double(minute) * .pi / 720)
                }
                func point(_ i: Int) -> CGPoint {
                    let m = day.minutes[min(i, steps-1)]
                    let value = level(first ? m.a : m.b)
                    return CGPoint(x: x(i), y: baseline + direction * (1.4 + 19.8 * value * value))
                }
                var ridge = Path()
                ridge.move(to: point(0))
                for i in stride(from: 4, to: steps, by: 4) { ridge.addLine(to: point(i)) }
                ridge.addLine(to: point(steps))
                var fill = ridge
                fill.addLine(to: .init(x: width, y: baseline))
                fill.addLine(to: .init(x: 0, y: baseline))
                fill.closeSubpath()
                let colors = Gradient(colors: [bright.opacity(0.65), dusk.opacity(0.37), dim.opacity(0.20)])
                canvas.fill(fill, with: .linearGradient(colors, startPoint: .init(x: 0, y: baseline + 22 * direction),
                                                       endPoint: .init(x: 0, y: baseline)))
                canvas.stroke(ridge, with: .color(dim.opacity(0.9)), style: .init(lineWidth: 1, lineCap: .round))
                // Subtle starlight appears only in the low side of each curve.
                for i in 0..<46 {
                    let u = (i * 71 + (first ? 11 : 27)) % 277
                    let p = Double(u) / 277
                    let m = day.minutes[min(steps-1, Int(p * Double(steps)))]
                    if level(first ? m.a : m.b) < 0.42 {
                        let y = baseline + direction * (9 + Double((19*i + i*i) % 12))
                        d.dot(p * width, y, i % 4 == 0 ? 0.85 : 0.55, .white.opacity(i % 3 == 0 ? 0.68 : 0.36))
                    }
                }
                var segment = Path()
                var running = false
                for i in 0..<steps {
                    let on = first ? day.minutes[i].left : day.minutes[i].right
                    if on && !running { segment.move(to: point(i)); running = true }
                    if running && (i % 4 == 0 || !on || i == steps-1) { segment.addLine(to: point(i)) }
                    if !on { running = false }
                }
                canvas.stroke(segment, with: .color(bright), style: .init(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                for i in 0..<92 {
                    let u = (Double(i)+0.5)/92
                    let index = min(steps-1, Int(u*Double(steps)))
                    let m = day.minutes[index]
                    if first ? m.left : m.right {
                        let height = abs(point(index).y - baseline) - 3
                        if height > 1 {
                            d.line(u*width, baseline, u*width, baseline + direction*height,
                                   bright.opacity(m.shared ? 0.53 : 0.21), 1.25)
                        }
                    }
                }
            }
            for i in day.minutes.indices where day.minutes[i].a % 60 == 0 {
                let major = day.minutes[i].a % 360 == 0
                d.dot(x(i), axis, major ? 1.3 : 0.64, .white.opacity(major ? 0.72 : 0.35))
            }
            for slot in day.slots {
                d.line(x(slot.lowerBound), axis, x(slot.upperBound), axis, mint.opacity(0.8), 2.5)
            }
            let cursor = min(width-1, max(1, marker*width))
            d.line(cursor, 1, cursor, size.height-1, .black.opacity(0.4), 3.5)
            d.line(cursor, 1, cursor, size.height-1, .white, 1.55)
            d.dot(cursor, axis, 6.2+emphasis, .black.opacity(0.82))
            d.dot(cursor, axis, 4.1+emphasis, .white)
        }.accessibilityHidden(true)
    }
}

struct InkOverlapFace: View {
    enum Action { case left, right, swap, previous, next, calendar, suggest, now, copy, select(Date) }
    let day: OverlapDay
    let date: Date
    var active = false
    var interactive = false
    var live = true
    var copied = false
    var action: (Action) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var dragging = false
    private static let example = Date(timeIntervalSince1970: 1_798_550_100)
    private static let exampleDay = OverlapDay(pair: OverlapPair(), at: example)
    static func sample(active: Bool) -> Self {
        Self(day: exampleDay, date: example + (active ? 3600 : 0), active: active)
    }

    private func symbol(_ city: OverlapCity, tint: Color) -> some View {
        let light = (360..<1080).contains(city.localMinute(date))
        return Image(systemName: light ? "sun.max.fill" : "moon.stars.fill")
            .font(.system(size: 13, weight: .semibold)).foregroundStyle(light ? tint : InkColor.violet)
            .symbolEffect(.breathe, options: .repeating, isActive: active && !reduced)
    }

    private func city(_ item: OverlapCity, first: Bool) -> some View {
        let tint = first ? InkColor.hex(0xffd47f) : InkColor.hex(0x85eacc)
        let offset = first ? 0 : day.pair.relativeDay(date)
        return Button { action(first ? .left : .right) } label: {
            VStack(alignment: first ? .leading : .trailing, spacing: 1) {
                HStack(spacing: 5) {
                    if first { symbol(item, tint: tint) }
                    Text(item.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint)
                        .lineLimit(1).truncationMode(.tail).minimumScaleFactor(0.82)
                    if !first { symbol(item, tint: tint) }
                }
                HStack(spacing: 5) {
                    if offset != 0 {
                        Text(offset > 0 ? "+\(offset)" : "\(offset)").font(.system(size: 11, weight: .bold))
                            .foregroundStyle(tint).accessibilityLabel(item.dayName(date))
                    }
                    Text(item.time(date)).font(.system(size: 28, weight: .semibold, design: .rounded))
                        .monospacedDigit().tracking(-0.9)
                }
            }.frame(width: 115, height: 51, alignment: first ? .leading : .trailing).contentShape(Rectangle())
        }.help(item.stamp(date) + "\n" + orbitText("Şehir ve çalışma saatlerini değiştir", "Change city and working hours"))
            .accessibilityLabel(item.stamp(date)).accessibilityHint(orbitText("Şehri düzenle", "Edit city"))
    }

    private func icon(_ symbol: String, _ title: String, _ event: Action, width: Double = 27) -> some View {
        Button { action(event) } label: {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                .frame(width: width, height: 30).contentShape(Rectangle())
        }.help(title).accessibilityLabel(title)
    }

    private var track: some View {
        OverlapRibbon(day: day, marker: day.fraction(date), emphasis: dragging || active ? 1 : 0)
            .frame(width: 276, height: 54).contentShape(Rectangle())
            .animation(reduced || dragging ? nil : .smooth(duration: 0.3), value: date)
            .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                guard interactive else { return }
                dragging = true
                action(.select(day.selected(event.location.x / 276)))
            }.onEnded { _ in dragging = false })
            .background { if interactive { Color.clear.widgetInput() } }
            .accessibilityElement()
            .accessibilityLabel(orbitText("İki şehirde saat", "Time in both cities"))
            .accessibilityValue(day.pair.copied(date))
            .accessibilityAdjustableAction { direction in action(.select(date + (direction == .increment ? 60 : -60))) }
            .help(orbitText("Saati seçmek için sürükle. Parlak eğriler çalışma saatlerini, yeşil çizgi ortak aralığı gösterir.",
                            "Drag to select a time. Bright curves mark working hours. The green line shows overlap."))
    }

    var body: some View {
        let pair = day.pair
        ZStack {
            InkColor.black
            city(pair.left, first: true).position(x: 80, y: 39)
            city(pair.right, first: false).position(x: 240, y: 39)
            icon("arrow.left.arrow.right", orbitText("Şehirleri değiştir", "Swap cities"), .swap, width: 32)
                .foregroundStyle(InkColor.gray).background(Color.white.opacity(0.07), in: Circle()).position(x: 160, y: 39)
            track.position(x: 160, y: 94)
            HStack(spacing: 0) {
                icon("chevron.left", orbitText("Önceki gün", "Previous day"), .previous, width: 22)
                Button { action(.calendar) } label: {
                    Text(pair.left.dayName(date)).font(.system(size: 12, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.75).frame(width: 45, height: 30)
                }.help(orbitText("Tarihi ve dakikayı seç", "Choose date and minute"))
                icon("chevron.right", orbitText("Sonraki gün", "Next day"), .next, width: 22)
                Spacer(minLength: 1)
                if day.slots.isEmpty {
                    Text(day.label).font(.system(size: 12, weight: .medium)).foregroundStyle(InkColor.gray)
                        .lineLimit(1).minimumScaleFactor(0.8).frame(width: 91, height: 25)
                } else {
                    Button { action(.suggest) } label: {
                        Text(day.label).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.77)
                            .foregroundStyle(InkColor.mint).padding(.horizontal, 8).frame(width: 91, height: 25)
                            .background(InkColor.mint.opacity(0.12), in: Capsule())
                    }.help(day.summary)
                        .accessibilityHint(orbitText("Ortak aralığın başına git", "Jump to the start of the overlap"))
                }
                Spacer(minLength: 1)
                Button { action(.now) } label: {
                    HStack(spacing: 4) {
                        if live { Circle().fill(InkColor.mint).frame(width: 5, height: 5) }
                        Text(orbitText("Şimdi", "Now")).font(.system(size: 12, weight: .semibold))
                    }.frame(width: 51, height: 30).foregroundStyle(live ? InkColor.gray : InkColor.white)
                }.help(orbitText("Şimdiki saate dön", "Return to now"))
                icon(copied ? "checkmark" : "doc.on.doc", copied ? orbitText("Kopyalandı", "Copied") :
                        orbitText("İki şehirdeki saati kopyala", "Copy both local times"), .copy, width: 31)
                    .foregroundStyle(copied ? InkColor.mint : InkColor.white)
            }.frame(width: 283).position(x: 159, y: 140)
        }.frame(width: 320, height: 168).foregroundStyle(InkColor.white).buttonStyle(.plain)
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
    }
}
