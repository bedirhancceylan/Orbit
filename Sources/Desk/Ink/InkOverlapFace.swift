import SwiftUI

/// A shared, elapsed-time axis. The two tracks follow actual available minutes
/// in each city, including gaps and both occurrences of a repeated local hour.
private struct OverlapRibbon: View {
    let day: OverlapDay
    let date: Date
    let selection: DateInterval?
    let sample: Bool
    let pulse: CGFloat
    let emphasis: Bool

    var body: some View {
        Canvas { canvas, size in
            let n = day.minutes.count
            let width = size.width
            let axis = size.height / 2
            let start = sample ? max(0, min(n - 120, day.index(date) - 45)) : 0
            let stop = sample ? min(n, start + 120) : n
            let length = Double(stop - start)
            let mint = InkColor.mint
            func x(_ i: Int) -> CGFloat {
                CGFloat(i - start) / length * width
            }
            func bar(_ range: Range<Int>, _ y: CGFloat, _ height: CGFloat, _ color: Color) {
                let lo = max(start, range.lowerBound), hi = min(stop, range.upperBound)
                guard lo < hi else { return }
                let rect = CGRect(x: x(lo), y: y-height/2, width: x(hi)-x(lo), height: height)
                canvas.fill(Path(roundedRect: rect, cornerRadius: min(4, rect.width/2, height/2)), with: .color(color))
            }
            for upper in [true, false] {
                let y = axis + (upper ? -10.0 : 10.0)
                let tint = upper ? InkColor.hex(0xffd47f) : InkColor.hex(0x85eacc)
                bar(start..<stop, y, 12, .white.opacity(0.1))
                var begin: Int?
                for i in start...stop {
                    let open = i < stop && (upper ? day.minutes[i].left : day.minutes[i].right)
                    if open && begin == nil { begin = i }
                    if !open, let first = begin {
                        bar(first..<i, y, 12, tint.opacity(0.70))
                        begin = nil
                    }
                }
            }
            let step = sample ? 15 : 60
            for i in start..<stop where day.minutes[i].a % step == 0 {
                let r = day.minutes[i].a % (step * 3) == 0 ? 1.25 : 0.7
                let dot = CGRect(x: x(i)-r, y: axis-r, width: 2*r, height: 2*r)
                canvas.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.53)))
            }
            for slot in day.slots {
                bar(slot, axis, 3, mint.opacity(0.86))
            }
            if let selection {
                let left = x(day.index(selection.start))
                let right = x(day.index(selection.start) + Int(selection.duration / 60))
                let box = CGRect(x: left, y: 2, width: right-left, height: size.height-4)
                let shape = Path(roundedRect: box, cornerRadius: min(5, box.width/2))
                canvas.fill(shape, with: .color(mint.opacity(0.20 + 0.24 * Double(pulse))))
                canvas.stroke(shape, with: .color(.white.opacity(0.73 + 0.27 * Double(pulse))), lineWidth: 1.5 + pulse)
            } else {
                let cursor = min(width-1, max(1, x(day.index(date))))
                let drawing = InkDrawing(ctx: canvas, time: 0)
                drawing.line(cursor, 1, cursor, size.height-1, .black.opacity(0.4), 3.5)
                drawing.line(cursor, 1, cursor, size.height-1, .white, 1.55)
                drawing.dot(cursor, axis, emphasis ? 5.5 : 4.5, .white)
            }
        }.accessibilityHidden(true)
    }
}

struct InkOverlapFace: View {
    enum Action { case left, right, swap, previous, next, calendar, suggest, tomorrow, now, copy, select(Date) }
    let day: OverlapDay
    let date: Date
    var active = false
    var interactive = false
    var live = true
    var copied = false
    var selected: DateInterval?
    var noSlot = false
    var action: (Action) -> Void = { _ in }
    @Environment(\.catalogPulse) private var pulse
    @State private var dragging = false

    private static let example = Date(timeIntervalSince1970: 1_798_554_600)
    private static let exampleDay = OverlapDay(pair: OverlapPair(), at: example)
    private static let previewSlot = exampleDay.firstSlot(length: 30, now: example)
    static func sample(active: Bool) -> Self {
        Self(day: exampleDay, date: example, live: false, selected: previewSlot)
    }

    private func localLabel(_ city: OverlapCity) -> String {
        if let selected { return city.localRange(selected) }
        return city.stamp(date)
    }

    @ViewBuilder private func span(_ item: OverlapCity, _ slot: DateInterval) -> some View {
        let changesDay = !item.calendar.isDate(slot.start, inSameDayAs: slot.end)
        if item.needsOffsets(slot) {
            ForEach([slot.start, slot.end], id: \.self) { instant in
                Text(item.time(instant) + " " + item.offset(instant))
                    .font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
            }
        } else {
            Text(item.timeRange(slot)).font(.system(size: 19, weight: .semibold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.55)
        }
        let suffix = changesDay ? "–" + item.dayName(slot.end) : ""
        Text(item.dayName(slot.start) + suffix)
            .font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(InkColor.gray)
    }

    private func city(_ item: OverlapCity, first: Bool) -> some View {
        let tint = first ? InkColor.hex(0xffd47f) : InkColor.hex(0x85eacc)
        let text = localLabel(item)
        return Button { action(first ? .left : .right) } label: {
            VStack(alignment: first ? .leading : .trailing, spacing: 1) {
                Text(item.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint)
                    .lineLimit(1).truncationMode(.tail).minimumScaleFactor(0.82)
                if let selected {
                    span(item, selected)
                } else {
                    Text(item.time(date)).font(.system(size: 24, weight: .semibold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.76)
                    let suffix = item.repeated(date) ? " · " + item.offset(date) : ""
                    Text(item.dayName(date) + suffix)
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(InkColor.gray)
                        .lineLimit(1).minimumScaleFactor(0.76)
                }
            }.monospacedDigit().frame(width: 119, height: 60, alignment: first ? .leading : .trailing)
                .contentShape(Rectangle())
        }.help(text + "\n" + orbitText("Şehir ve çalışma saatlerini değiştir", "Change city and working hours"))
            .accessibilityLabel(text).accessibilityHint(orbitText("Şehri düzenle", "Edit city"))
    }

    private func icon(_ symbol: String, _ title: String, _ event: Action, width: Double = 27) -> some View {
        Button { action(event) } label: {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                .frame(width: width, height: 30).contentShape(Rectangle())
        }.help(title).accessibilityLabel(title)
    }

    private var track: some View {
        OverlapRibbon(day: day, date: date, selection: selected, sample: !interactive,
                      pulse: interactive ? 0 : pulse, emphasis: dragging || active)
            .frame(width: 276, height: 46).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                guard interactive else { return }
                dragging = true
                action(.select(day.selected(event.location.x / 276)))
            }.onEnded { _ in dragging = false })
            .background { if interactive { Color.clear.widgetInput() } }
            .accessibilityElement()
            .accessibilityLabel(orbitText("İki şehirde saat", "Time in both cities"))
            .accessibilityValue(selected.map(day.pair.copied) ?? day.pair.copied(date))
            .accessibilityAdjustableAction { direction in action(.select(date + (direction == .increment ? 60 : -60))) }
            .help(orbitText("Saati seçmek için sürükle. İki şerit çalışma saatlerini, yeşil çizgi ortak aralığı gösterir.",
                            "Drag to select a time. The tracks show working hours. The green line shows overlap."))
    }

    private var controls: some View {
        HStack(spacing: 0) {
            icon("chevron.left", orbitText("Önceki gün", "Previous day"), .previous, width: 22)
            Button { action(.calendar) } label: {
                Text(day.pair.left.dayName(date)).lineLimit(1).minimumScaleFactor(0.75).frame(width: 45, height: 30)
            }.help(orbitText("Tarihi ve süreyi seç", "Choose date and duration"))
            icon("chevron.right", orbitText("Sonraki gün", "Next day"), .next, width: 22)
            Spacer(minLength: 1)
            if noSlot {
                Button(orbitText("Yarına bak", "Check tomorrow")) { action(.tomorrow) }
                    .foregroundStyle(InkColor.mint).lineLimit(1).minimumScaleFactor(0.8)
            } else {
                Button { action(.suggest) } label: {
                    Text(selected != nil ? orbitText("Sonraki", "Next") : day.label)
                        .lineLimit(1).minimumScaleFactor(0.76).foregroundStyle(InkColor.mint)
                        .padding(.horizontal, 6).frame(width: 91, height: 25)
                        .background(InkColor.mint.opacity(0.12), in: Capsule())
                }.help(orbitText("Uygun saati bul", "Find a time") + "\n" + day.summary)
            }
            Spacer(minLength: 1)
            Button { action(.now) } label: {
                HStack(spacing: 4) {
                    if live { Circle().fill(InkColor.mint).frame(width: 5, height: 5) }
                    Text(orbitText("Şimdi", "Now")).lineLimit(1).minimumScaleFactor(0.8)
                }.frame(width: 51, height: 30).foregroundStyle(live ? InkColor.gray : InkColor.white)
            }.help(orbitText("Şimdiki saate dön", "Return to now"))
            if !noSlot {
                icon(copied ? "checkmark" : "doc.on.doc", copied ? orbitText("Kopyalandı", "Copied") :
                        orbitText("İki şehirdeki saati kopyala", "Copy both local times"), .copy, width: 31)
                    .foregroundStyle(copied ? InkColor.mint : InkColor.white)
            }
        }.font(.system(size: 12, weight: .semibold)).frame(width: 283)
    }

    var body: some View {
        ZStack {
            InkColor.black
            city(day.pair.left, first: true).position(x: 80, y: 41)
            city(day.pair.right, first: false).position(x: 240, y: 41)
            icon("arrow.left.arrow.right", orbitText("Şehirleri değiştir", "Swap cities"), .swap, width: 30)
                .foregroundStyle(InkColor.gray).background(Color.white.opacity(0.07), in: Circle()).position(x: 160, y: 40)
            if noSlot {
                Text(orbitText("Bugün sığmıyor", "No slot today"))
                    .font(.system(size: 14, weight: .medium)).position(x: 160, y: 97)
            } else {
                track.position(x: 160, y: 97)
            }
            controls.position(x: 159, y: 140)
        }.frame(width: 320, height: 168).foregroundStyle(InkColor.white).buttonStyle(.plain)
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .allowsHitTesting(interactive)
    }
}
