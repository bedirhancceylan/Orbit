import SwiftUI

/// A shared, elapsed-time axis. Each city has its track, including gaps and both occurrences
/// of a repeated local hour. A track is pale where its city works. Where both do, they grow together into one bright block.
struct OverlapRibbon: View, Animatable {
    static let size = CGSize(width: WidgetSize.width - 2 * CardLook.inset, height: 50)
    let day: OverlapDay
    let date: Date
    let selection: DateInterval?
    let sample: Bool
    let pulse: CGFloat
    let emphasis: Bool
    /// Stands in the place of the hours.
    var note: String?
    /// Both edges of the mark, in points. Without a chosen time they are one.
    var left: Double
    var right: Double
    /// Where the arrival of the card stands.
    var run = 1.0
    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, Double> {
        get { .init(.init(left, right), run) }
        set { (left, right, run) = (newValue.first.first, newValue.first.second, newValue.second) }
    }

    init(day: OverlapDay, date: Date, selection: DateInterval?, sample: Bool, pulse: CGFloat, emphasis: Bool, note: String?, run: Double) {
        (self.day, self.date, self.selection, self.sample) = (day, date, selection, sample)
        (self.pulse, self.emphasis, self.note, self.run) = (pulse, emphasis, note, run)
        let shown = Self.shown(day, date, sample: sample)
        func place(_ minute: Int) -> Double { Double(minute - shown.lowerBound) / Double(shown.count) * Double(Self.size.width) }
        if let selection {
            let first = day.index(selection.start)
            left = place(first)
            right = place(first + Int(selection.duration / 60))
        } else {
            left = min(Double(Self.size.width) - 1, max(1, place(day.index(date))))
            right = left
        }
    }
    private static func shown(_ day: OverlapDay, _ date: Date, sample: Bool) -> Range<Int> {
        let count = day.minutes.count
        guard sample else { return 0..<count }
        let start = max(0, min(count - 120, day.index(date) - 45))
        return start..<min(count, start + 120)
    }
    private var shown: Range<Int> { Self.shown(day, date, sample: sample) }
    private func x(_ minute: Int) -> CGFloat { CGFloat(minute - shown.lowerBound) / CGFloat(shown.count) * Self.size.width }

    var body: some View {
        ZStack(alignment: .topLeading) {
            drawing
            if let note {
                Text(verbatim: note).cardText(.label, InkColor.white).position(x: Self.size.width / 2, y: 43)
            } else {
                let marks = day.marks(shown, every: sample ? 30 : 360)
                ForEach(marks, id: \.self) { minute in
                    let text = sample ? day.pair.left.time(day.instant(minute)) : RainWindow.tick(OverlapHours.text(day.minutes[minute].a))
                    label(text, at: x(minute))
                }
                if !sample { label(OrbitFormat.current.twelveHour ? RainWindow.tick("00:00") : "24", at: Self.size.width) }
            }
        }.frame(width: Self.size.width, height: Self.size.height).accessibilityHidden(true)
    }
    /// The first and the last hour stay inside the card.
    private func label(_ text: String, at x: CGFloat) -> some View {
        let edge: Alignment = x < 20 ? .leading : x > Self.size.width - 20 ? .trailing : .center
        return Text(verbatim: text).cardText(.note).fixedSize()
            .frame(width: 0, alignment: edge).position(x: x, y: 43)
    }

    private var drawing: some View {
        Canvas { canvas, size in
            let range = shown, mint = InkColor.mint, grown = CGFloat(CardArrival.share(run, 1, of: 2))
            func bar(_ from: Int, _ to: Int, _ y: CGFloat, _ color: Color, _ height: CGFloat = 11) {
                let rect = CGRect(x: x(from), y: y, width: max(1, x(to) - x(from) - (to < range.upperBound ? 1 : 0)), height: height)
                canvas.fill(Path(roundedRect: rect, cornerRadius: min(4, rect.width / 2)), with: .color(color))
            }
            for upper in [true, false] {
                let y: CGFloat = upper ? 5 : 19
                let tint = upper ? InkColor.hex(0xffd47f) : InkColor.hex(0x85eacc)
                canvas.fill(Path(roundedRect: CGRect(x: 0, y: y, width: size.width, height: 11), cornerRadius: 4), with: .color(.white.opacity(0.1)))
                var from = range.lowerBound
                while from < range.upperBound {
                    let first = day.minutes[from], open = upper ? first.left : first.right
                    var to = from + 1
                    while to < range.upperBound, (upper ? day.minutes[to].left : day.minutes[to].right) == open, day.minutes[to].shared == first.shared { to += 1 }
                    if open { bar(from, to, y, tint.opacity(0.34)) }
                    // The block grows out of the gap between both tracks until it covers them.
                    if open, first.shared, upper { bar(from, to, 17.5 - 12.5 * grown, mint.opacity(Double(grown)), 25 * grown) }
                    from = to
                }
            }
            if selection != nil {
                let box = CGRect(x: left, y: 1, width: max(3, right - left), height: 33)
                let shape = Path(roundedRect: box, cornerRadius: min(5, box.width / 2))
                canvas.fill(shape, with: .color(.white.opacity(0.2 + 0.2 * Double(pulse))))
                canvas.stroke(shape, with: .color(.white), lineWidth: 1.6 + pulse)
            } else {
                let cursor = left, drawing = InkDrawing(ctx: canvas, time: 0)
                drawing.line(cursor, 0, cursor, 35, .black.opacity(0.4), 3.5)
                drawing.line(cursor, 0, cursor, 35, .white, 1.8)
                drawing.dot(cursor, 17.5, emphasis ? 5.5 : 4.5, .white)
            }
        }
    }
}

extension OverlapDay {
    /// The minutes that carry an hour below the ribbon, in the time of the first city.
    /// An hour that comes twice has its name once.
    func marks(_ shown: Range<Int>, every step: Int) -> [Int] {
        var named = Set<Int>()
        return shown.filter { minutes[$0].a % step == 0 && named.insert(minutes[$0].a).inserted }
    }
}

extension OverlapCity {
    /// The date of this city, only where it is not the one that stands between the arrows.
    func note(_ start: Date, _ end: Date, shown: String) -> String? {
        let first = dayName(start), last = dayName(end)
        guard first != shown || last != first else { return nil }
        return first + (last == first ? "" : "–" + last)
    }
    /// What a city says beside its name and beside one time: another day, and which of the two it is
    /// when the clocks go back and an hour comes twice. Both can be true at once.
    func remarks(_ date: Date, shown: String) -> (day: String?, offset: String?) {
        (note(date, date, shown: shown), repeated(date) ? offset(date) : nil)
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
    @Environment(\.campusRun) private var run
    @Environment(\.accessibilityReduceMotion) private var reduced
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

    private func city(_ item: OverlapCity, first: Bool) -> some View {
        let tint = first ? InkColor.hex(0xffd47f) : InkColor.hex(0x85eacc)
        let text = localLabel(item)
        let shown = day.pair.left.dayName(date), now = item.remarks(date, shown: shown)
        let note = selected.map { item.note($0.start, $0.end, shown: shown) } ?? now.day
        return Button { action(first ? .left : .right) } label: {
            VStack(alignment: first ? .leading : .trailing, spacing: 0) {
                HStack(spacing: 4) {
                    Text(item.title).foregroundStyle(tint).truncationMode(.tail)
                    if let note { Text("· " + note).foregroundStyle(InkColor.gray).fixedSize() }
                }.font(CardLook.Role.label.font).frame(height: 17)
                Group {
                    if let selected, item.needsOffsets(selected) {
                        VStack(alignment: first ? .leading : .trailing, spacing: 0) {
                            ForEach([selected.start, selected.end], id: \.self) { instant in
                                Text(item.time(instant) + " " + item.offset(instant)).font(.system(size: 12, weight: .medium))
                            }
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(selected.map { item.timeRange($0) } ?? item.time(date))
                                .font(.system(size: selected == nil ? 26 : 19, weight: .medium)).contentTransition(.number)
                                .animation(dragging ? nil : CardLook.motion(.change, reduced: reduced), value: date)
                            if selected == nil, let offset = now.offset {
                                Text(offset).font(.system(size: 12, weight: .medium)).foregroundStyle(InkColor.gray).fixedSize()
                            }
                        }
                    }
                }.minimumScaleFactor(0.55).frame(height: 30)
            }.lineLimit(1).monospacedDigit().frame(width: 124, height: 47, alignment: first ? .topLeading : .topTrailing)
                .contentShape(Rectangle())
        }.help(text + "\n" + orbitText("Şehir ve çalışma saatlerini değiştir", "Change city and working hours"))
            .accessibilityLabel(text).accessibilityHint(orbitText("Şehri düzenle", "Edit city"))
    }

    /// Takes both times along, so it stands between them.
    private var copyButton: some View {
        let title = copied ? orbitText("Kopyalandı", "Copied") : orbitText("İki şehirdeki saati kopyala", "Copy both local times")
        return Button { action(.copy) } label: {
            Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: 13, weight: .medium))
                .foregroundStyle(copied ? InkColor.mint : InkColor.white).frame(width: 30, height: 30)
                .background(Color.white.opacity(0.08), in: Circle()).contentShape(Circle())
        }.help(title).accessibilityLabel(title).opacity(noSlot ? 0 : 1).disabled(noSlot).accessibilityHidden(noSlot)
    }

    private var track: some View {
        OverlapRibbon(day: day, date: date, selection: selected, sample: !interactive,
                      pulse: interactive ? 0 : pulse, emphasis: dragging || active,
                      note: noSlot ? orbitText("Bugün sığmıyor", "No slot today") : nil, run: run)
            // The mark travels to a time that was found. Under the pointer it is where the pointer is.
            .animation(dragging ? nil : CardLook.travel(reduced: reduced), value: selected?.start ?? date)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                guard interactive else { return }
                dragging = true
                action(.select(day.selected(event.location.x / OverlapRibbon.size.width)))
            }.onEnded { _ in dragging = false })
            .background { if interactive { Color.clear.widgetInput() } }
            .accessibilityElement()
            .accessibilityLabel(orbitText("İki şehirde saat", "Time in both cities"))
            .accessibilityValue((selected.map(day.pair.copied) ?? day.pair.copied(date)) + "\n" + day.label)
            .accessibilityAdjustableAction { direction in action(.select(date + (direction == .increment ? 60 : -60))) }
            .help(orbitText("Saati seçmek için sürükle. Parlak bölümde iki şehirde de çalışma saati var. Alttaki saatler \(day.pair.left.title) saatidir.",
                            "Drag to select a time. Both cities are at work in the bright part. The hours below are those of \(day.pair.left.title)."))
    }

    private func arrow(_ symbol: String, _ title: String, _ event: Action) -> some View {
        Button { action(event) } label: {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).frame(width: 25, height: 30).contentShape(Rectangle())
        }.help(title).accessibilityLabel(title)
    }

    /// The day on the left, what to look for on the right. Swapping the cities is rare.
    private var controls: some View {
        HStack(spacing: 0) {
            arrow("chevron.left", orbitText("Önceki gün", "Previous day"), .previous).padding(.leading, -7)
            arrow("chevron.right", orbitText("Sonraki gün", "Next day"), .next)
            Button { action(.calendar) } label: {
                Text(day.pair.left.dayName(date)).lineLimit(1).fixedSize().frame(height: 30).contentShape(Rectangle())
            }.help(orbitText("Tarihi ve süreyi seç", "Choose date and duration")).padding(.leading, 3)
            if !live {
                Button { action(.now) } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.uturn.backward").font(.system(size: 10, weight: .medium))
                        Text(orbitText("Şimdi", "Now")).font(.system(size: 12, weight: .medium))
                    }.foregroundStyle(InkColor.mint).frame(height: 30).contentShape(Rectangle())
                }.help(orbitText("Şimdiki saate dön", "Return to now")).fixedSize().padding(.leading, 8)
            }
            Spacer(minLength: 4)
            if noSlot {
                find(orbitText("Yarına bak", "Try tomorrow"), .tomorrow, help: "")
            } else if day.total == 0 {
                Text(day.label).foregroundStyle(InkColor.gray).lineLimit(1).minimumScaleFactor(0.8)
            } else {
                find(selected != nil ? orbitText("Sonraki", "Next") : orbitText("Saat bul", "Find a time"), .suggest,
                     help: orbitText("Uygun saati bul", "Find a time") + " · " + day.label + "\n" + day.summary)
            }
            WorkMenu(orbitText("Seçenekler", "Options"), size: .small, [
                WorkCommand(orbitText("Tarihi ve süreyi seç…", "Choose date and duration…"), "calendar") { action(.calendar) },
                WorkCommand(orbitText("\(day.pair.left.title) ve çalışma saatleri…", "\(day.pair.left.title) and its working hours…"), "clock") { action(.left) },
                WorkCommand(orbitText("\(day.pair.right.title) ve çalışma saatleri…", "\(day.pair.right.title) and its working hours…"), "clock") { action(.right) },
                WorkCommand(orbitText("Şehirlerin yerini değiştir", "Swap cities"), "arrow.left.arrow.right", separated: true) { action(.swap) }
            ]).padding(.leading, 6).padding(.trailing, -2)
        }.font(CardLook.Role.label.font).frame(width: OverlapRibbon.size.width, height: 30)
    }
    private func find(_ title: String, _ event: Action, help: String) -> some View {
        Button { action(event) } label: {
            Text(title).font(CardLook.Role.label.font).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(InkColor.mint)
                .padding(.horizontal, 11).frame(height: 28)
                .background(InkColor.mint.opacity(0.16), in: RoundedRectangle(cornerRadius: 9, style: .continuous)).contentShape(Rectangle())
        }.help(help.isEmpty ? title : help)
    }

    var body: some View {
        ZStack {
            InkColor.black
            city(day.pair.left, first: true).position(x: 82, y: 40)
            city(day.pair.right, first: false).position(x: 238, y: 40)
            copyButton.position(x: 160, y: 41)
            track.position(x: 160, y: 90)
            controls.position(x: 160, y: 134)
        }.frame(width: 320, height: 168).foregroundStyle(InkColor.white).buttonStyle(CardPress())
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .allowsHitTesting(interactive)
    }
}
