import SwiftUI

struct InkOverlap: View {
    @ObservedObject var tile: Tile
    let visible: Bool
    @State private var cursor: OverlapCursor?
    @State private var editing: Editor?
    @State private var copied = false
    @State private var hovering = false

    private enum Editor: Int, Identifiable {
        case left, right, date
        var id: Self { self }
    }

    var body: some View {
        let pair = OverlapPair(tile.options)
        let position = cursor ?? OverlapCursor(pair: pair, date: .now)
        Arriving(ready: visible) { run in face(pair, position).environment(\.campusRun, run) }
        .onHover { hovering = $0 }
        .onChange(of: pair) { _, pair in copied = false; cursor?.update(pair) }
        .task(id: copied) {
            guard copied else { return }
            do { try await Task.sleep(for: .seconds(1.7)) } catch { return }
            copied = false
        }
        .task(id: visible && position.live) {
            if cursor == nil { cursor = position }
            guard visible, position.live else { return }
            while !Task.isCancelled {
                let now = Date()
                cursor?.refresh(now)
                let remaining = 60 - now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
                do { try await Task.sleep(for: .seconds(remaining + 0.03)) } catch { return }
            }
        }
        .onReceive(NotificationCenter.default.orbitVisits) { _ in
            if visible { cursor?.refresh(.now) }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in
            if visible { cursor?.refresh(.now) }
        }
        .popover(item: $editing) { editor in
            if editor == .date {
                OverlapMomentEditor(pair: pair, date: position.date, length: position.length) { chosen, length in
                    if let chosen {
                        var next = cursor ?? position
                        next.update(pair)
                        next.select(chosen)
                        if let length { next.find(length: length, now: .now) }
                        cursor = next
                    }
                    editing = nil
                }
            } else {
                OverlapCityEditor(tile: tile, first: editor == .left, instant: position.date) { editing = nil }
            }
        }
    }
    private func face(_ pair: OverlapPair, _ position: OverlapCursor) -> some View {
        InkOverlapFace(day: position.day, date: position.date, active: visible && hovering,
                       interactive: true, live: position.live, copied: copied,
                       selected: position.selectedSlot, noSlot: position.noSlot) { event in
            var next = cursor ?? position
            copied = false
            switch event {
            case .left: editing = .left; return
            case .right: editing = .right; return
            case .calendar: editing = .date; return
            case .previous: next.advance(-1)
            case .next: next.advance(1)
            case .select(let date): next.select(date)
            case .suggest: next.find(length: next.length, now: .now, next: next.selectedSlot != nil)
            case .tomorrow: next.tomorrow(now: .now)
            case .now: next.select(.now, live: true)
            case .swap:
                var swapped = pair
                swapped.left = pair.right
                swapped.right = pair.left
                tile.options = swapped.updating(tile.options)
                next.update(swapped)
            case .copy:
                guard next.day.pair == pair, let text = next.copyText else { return }
                let board = NSPasteboard.general
                board.clearContents()
                copied = board.setString(text, forType: .string)
            }
            cursor = next
        }
    }
}

struct InkOverlapSettings: View {
    @ObservedObject var tile: Tile
    @State private var side: Int?
    var body: some View {
        let pair = OverlapPair(tile.options)
        ForEach(0..<2, id: \.self) { n in
            let city = n == 0 ? pair.left : pair.right
            Button { side = n } label: {
                HStack {
                    Text(city.title).font(.headline).lineLimit(1)
                    Spacer()
                    Text(OverlapHours.text(city.hours.start) + " – " + OverlapHours.text(city.hours.end))
                        .monospacedDigit().foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                }.padding(.vertical, 8).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .popover(isPresented: Binding(get: { side == n }, set: { if !$0 { side = nil } })) {
                    OverlapCityEditor(tile: tile, first: n == 0) { side = nil }
                }
        }
    }
}

private struct OverlapCityEditor: View {
    @ObservedObject var tile: Tile
    let first: Bool
    let instant: Date
    let close: () -> Void
    @State private var id: String
    @State private var query = ""
    @State private var start: String
    @State private var end: String

    init(tile: Tile, first: Bool, instant: Date = .now, close: @escaping () -> Void) {
        self.tile = tile
        self.first = first
        self.instant = instant
        self.close = close
        let pair = OverlapPair(tile.options)
        let city = first ? pair.left : pair.right
        _id = State(initialValue: city.id)
        _start = State(initialValue: OverlapHours.text(city.hours.start))
        _end = State(initialValue: OverlapHours.text(city.hours.end))
    }
    private var hours: OverlapHours? {
        guard let a = OverlapHours.parse(start), let b = OverlapHours.parse(end) else { return nil }
        return OverlapHours(a, b)
    }
    private func save() {
        var pair = OverlapPair(tile.options)
        guard let hours, let city = OverlapCity(id, hours: hours), ClockTowns.zone(id) != ClockTowns.zone((first ? pair.right : pair.left).id) else { return }
        if first { pair.left = city } else { pair.right = city }
        tile.options = pair.updating(tile.options)
        close()
    }
    var body: some View {
        let pair = OverlapPair(tile.options)
        let ids = OverlapCity.matches(query, excluding: (first ? pair.right : pair.left).id)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(OverlapCity.label(id)).font(.title3.bold()).lineLimit(1)
                Spacer()
                Text(OverlapCity(id)?.offset(instant) ?? "").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            }
            TextField(orbitText("Şehir ara", "Search cities"), text: $query).textFieldStyle(.roundedBorder)
            if ids.isEmpty {
                // Two cities with one clock always overlap, so the search says that instead of leaving one out in silence.
                Text(OverlapCity.matches(query, excluding: "").isEmpty ? orbitText("Şehir bulunamadı", "No cities found") :
                        orbitText("Diğer şehirle aynı saatte", "Same clock as the other city")).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).frame(height: 147)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(ids, id: \.self) { key in
                            Button { id = key } label: {
                                HStack {
                                    Text(OverlapCity.label(key)).lineLimit(1)
                                    Spacer()
                                    if key == id {
                                        Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                                    } else {
                                        Text(OverlapCity(key)?.offset(instant) ?? "").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    }
                                }.padding(.horizontal, 9).frame(height: 27)
                                    .background(Color.accentColor.opacity(key == id ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 7))
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).help(ClockTowns.zone(key))
                        }
                    }
                }.frame(height: 147).id(query)
            }
            Divider()
            Text(orbitText("Çalışma saatleri", "Working hours")).font(.headline)
            HStack {
                TextField("09:00", text: $start).accessibilityLabel(orbitText("Başlangıç", "Start"))
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                TextField("18:00", text: $end).accessibilityLabel(orbitText("Bitiş", "End"))
            }.multilineTextAlignment(.center).monospacedDigit().textFieldStyle(.roundedBorder)
            if let hours {
                Text(hours.end < hours.start ? orbitText("Ertesi gün biter", "Ends the following day") :
                        orbitText("Her gün · Yerel saat", "Every day · Local time"))
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text(orbitText("Farklı iki saat gir. Örnek 09:30 ve 18:00.", "Enter two different times, e.g. 09:30 and 18:00."))
                    .font(.caption).foregroundStyle(.orange)
            }
            HStack {
                Button(orbitText("Vazgeç", "Cancel"), action: close).keyboardShortcut(.cancelAction)
                Spacer()
                Button(orbitText("Kaydet", "Save"), action: save).keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent).disabled(hours == nil)
            }
        }.padding(18).frame(width: 301).buttonStyle(.automatic)
    }
}

private struct OverlapMomentEditor: View {
    let pair: OverlapPair
    @State var date: Date
    @State var length: Int
    let close: (Date?, Int?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(pair.left.title).font(.title3.bold()).lineLimit(1)
            DatePicker(orbitText("Tarih ve saat", "Date and time"), selection: $date,
                       displayedComponents: [.date, .hourAndMinute]).labelsHidden()
                .datePickerStyle(.field).environment(\.timeZone, pair.left.zone)
                .environment(\.calendar, pair.left.calendar)
                .environment(\.locale, OrbitFormat.current.locale)
            HStack {
                Text(pair.left.offset(date)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Button("−1 " + orbitText("dk", "min")) { date = date - 60 }
                Button("+1 " + orbitText("dk", "min")) { date = date + 60 }
            }
            Divider()
            HStack {
                Text(pair.right.title).lineLimit(1)
                Spacer()
                Text(pair.right.dayName(date) + " · " + pair.right.time(date)).monospacedDigit()
            }
            Divider()
            Text(orbitText("İki şehrin çalışma saatlerinde", "Within both working hours"))
                .font(.callout).foregroundStyle(.secondary)
            Picker(orbitText("Süre", "Duration"), selection: $length) {
                ForEach(OverlapDay.lengths, id: \.self) { n in
                    Text(OrbitFormat.current.minutes(n)).tag(n)
                }
            }.pickerStyle(.segmented)
            Button(orbitText("Uygun saati bul", "Find a time")) { close(date, length) }
                .buttonStyle(.borderedProminent)
            HStack {
                Button(orbitText("Vazgeç", "Cancel")) { close(nil, nil) }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(orbitText("Seç", "Choose")) { close(date, nil) }
                    .keyboardShortcut(.defaultAction)
            }
        }.padding(18).frame(minWidth: 288).buttonStyle(.automatic)
    }
}
