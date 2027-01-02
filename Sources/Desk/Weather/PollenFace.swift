import SwiftUI

/// One sentence with the strongest plant, then all plants for three days. The
/// sentence follows the day or the plant that is chosen in the table.
struct PollenFace: View {
    let reading: Reading
    let now: Date
    var preview = false
    @State private var day: Date?
    /// The English name, so the choice stays when the rows change their order.
    @State private var plant: String?
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    init(reading: Reading, now: Date, preview: Bool = false, day: Date? = nil, plant: String? = nil) {
        self.reading = reading
        self.now = now
        self.preview = preview
        _day = State(initialValue: day)
        _plant = State(initialValue: plant)
    }
    private var today: Date? { PlaceDay.today(now, in: reading.zone) }
    private var days: [Date] { reading.plantDays }
    private var chosen: PlantForecast? { reading.plants.first { $0.labelEN == plant } }
    /// The chosen day, otherwise the real one in the city.
    private var column: Int { day.flatMap { days.firstIndex(of: $0) } ?? PollenTable.column(days, today: today) }

    var body: some View {
        Arriving(ready: true) { run in card(run) }
            .onExitCommand(perform: plant == nil ? nil : { plant = nil })
    }
    private func card(_ run: Double) -> some View {
        let order = PollenTable.order(reading.plants), largest = PollenTable.largest(reading.plants)
        let answer = chosen.map { PollenAnswer.plant($0, days: days, today: today) } ?? PollenAnswer.day(column, plants: reading.plants, days: days, today: today)
        // The head follows the sentence, also while it speaks about one plant.
        let shown = chosen.map { PollenTable.peak($0)?.column ?? column } ?? column
        return VStack(alignment: .leading, spacing: 0) {
            PollenSentence(answer: answer).frame(height: 48, alignment: .top)
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { head($0, selected: $0 == shown) }
            }.frame(height: 22).background(alignment: .leading) { plate(shown) }.padding(.leading, PollenRow.name).padding(.top, 6)
            VStack(spacing: 0) {
                ForEach(order.prefix(6), id: \.self) { index in
                    row(reading.plants[index], leads: leader == index, largest: largest).arrives(run, order.firstIndex(of: index) ?? 0, of: min(6, order.count))
                }
            }.padding(.top, 4)
        }
        .frame(width: 288, alignment: .leading)
    }
    private func row(_ forecast: PlantForecast, leads: Bool, largest: Double) -> some View {
        let name = forecast.labelEN
        return PollenRow(plant: forecast, days: days, today: today, largest: largest, named: chosen.map { $0.labelEN == name } ?? leads,
                         chosen: plant == name, preview: preview) { plant = plant == name ? nil : name }
    }
    /// The plate of the chosen day. It slides under its word and can change its way at any time.
    private func plate(_ column: Int) -> some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous).fill(WorkInk.track).frame(width: PollenRow.cell, height: 22)
            .offset(x: CGFloat(column) * (PollenRow.cell + 3)).opacity(days.indices.contains(column) ? 1 : 0)
            .animation(CardLook.travel(reduced: still || reduced), value: column).accessibilityHidden(true)
    }
    /// The plant that the sentence names for the chosen day.
    private var leader: Int? {
        if case .top(let rows, _) = PollenTable.day(column, reading.plants) { return rows.first }
        return nil
    }
    @ViewBuilder private func head(_ index: Int, selected: Bool) -> some View {
        if days.indices.contains(index) {
            let title = PlaceDay.name(days[index], first: days.first, today: today)
            ForecastSelection(preview: preview) {
                day = days[index]
                plant = nil
            } label: {
                Text(verbatim: title).workType(12, selected ? WorkInk.white : WorkInk.gray, minimum: 0.92)
                    .frame(width: PollenRow.cell, height: 22).contentShape(Rectangle()).workChange(selected)
            }
            .buttonStyle(CardPress(dims: true))
            .accessibilityLabel(PlaceDay.name(days[index], first: days.first, today: today, long: true)).accessibilityAddTraits(selected ? .isSelected : [])
        } else {
            Text(verbatim: "–").workType(12, WorkInk.gray).frame(width: PollenRow.cell, height: 22)
        }
    }
}

private struct PollenSentence: View {
    let answer: PollenAnswer
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: answer.caption).cardText(.label, WorkInk.gray, minimum: 0.86).workReading(answer.caption, numeric: false).frame(height: 16)
            Group {
                if let words = answer.words {
                    Text(verbatim: words).cardText(.figure, WorkInk.white, minimum: 1).workReading(words, numeric: false)
                } else {
                    // A long weekday beside a large amount becomes its short form, never a smaller one.
                    ViewThatFits(in: .horizontal) {
                        line(answer.name)
                        line(answer.short ?? answer.name)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 32)
        }
        .help(answer.help ?? "")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(answer.caption)
        .accessibilityValue(answer.words ?? [answer.help ?? answer.name, answer.amount].compactMap(\.self).joined(separator: " ") + ", " + PollenRow.spokenUnit)
    }
    private func line(_ name: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let name { Text(verbatim: name).cardText(.figure, WorkInk.white, minimum: 1).workReading(name, numeric: false) }
                Text(verbatim: answer.amount ?? "–").cardText(.figure, WorkInk.white, minimum: 1).workReading(answer.amount)
            }
            Text(verbatim: PollenRow.unit).cardText(.label, WorkInk.gray, minimum: 1)
        }
    }
}

/// One plant. The cells grow stronger with the amount, zero and unknown stay empty.
private struct PollenRow: View {
    static let name: CGFloat = 102, cell: CGFloat = 60
    static var unit: String { orbitText("tane/m³", "grains/m³") }
    static var spokenUnit: String { orbitText("metreküp başına tane", "grains per cubic meter") }
    let plant: PlantForecast
    let days: [Date]
    let today: Date?
    let largest: Double
    /// Named in the sentence above.
    let named: Bool
    let chosen: Bool
    let preview: Bool
    let select: () -> Void
    @State private var over = false

    private var label: String { PollenAnswer.name(plant, .current) }

    var body: some View {
        ForecastSelection(preview: preview, action: select) {
            HStack(spacing: 3) {
                Text(verbatim: label).cardText(.label, named ? WorkInk.white : WorkInk.gray, minimum: 0.85).frame(width: Self.name - 3, alignment: .leading)
                ForEach(0..<3, id: \.self) { cell($0) }
            }.frame(width: 288, height: 24, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(CardPress(dims: true))
        .background { if chosen { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(WorkInk.ice.opacity(0.12)).padding(.horizontal, -6) } }
        .workHover($over).workChange(chosen)
        .accessibilityLabel(spoken).accessibilityAddTraits(chosen ? .isSelected : [])
    }
    private func amount(_ index: Int) -> Double? { plant.amounts.indices.contains(index) ? plant.amounts[index] : nil }

    private func cell(_ index: Int) -> some View {
        let value = amount(index), strength = PollenTable.strength(value, largest: largest)
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return Text(verbatim: value.map { PlaceText.amount($0) } ?? "–")
            .cardText(.label, strength > 0 ? WorkInk.white : WorkInk.gray, minimum: 0.85)
            .frame(width: Self.cell, height: 22)
            // A solid ground keeps the number readable, also on glass.
            .background { if strength > 0 { shape.fill(WorkInk.black).overlay { shape.fill(WorkInk.ice.opacity(strength)) } } }
            .help(help(index))
    }
    /// The day inside a sentence. Only an English weekday keeps its capital letter.
    private func day(_ index: Int) -> String? {
        guard days.indices.contains(index) else { return nil }
        let name = PlaceDay.name(days[index], first: days.first, today: today, long: true)
        if !OrbitLanguage.english { return name.lowercased(with: Locale(identifier: "tr_TR")) }
        return ["Today", "Tomorrow"].contains(name) ? name.lowercased() : name
    }
    private func help(_ index: Int) -> String {
        let when = day(index)
        guard let value = amount(index) else { return [label, when, orbitText("bilinmiyor", "unknown")].compactMap(\.self).joined(separator: ", ") }
        let number = PlaceText.amount(value) + " " + Self.unit
        if !OrbitLanguage.english { return label + ", " + (when.map { $0 + " " } ?? "") + "en yüksek " + number }
        return label + ", peak " + number + (when.map { ["today", "tomorrow"].contains($0) ? " " + $0 : " on " + $0 } ?? "")
    }
    private var spoken: String {
        let values = plant.amounts.indices.map { index in
            [day(index), amount(index).map { PlaceText.amount($0) } ?? orbitText("bilinmiyor", "unknown")].compactMap(\.self).joined(separator: " ")
        }
        return ([label] + values + [Self.spokenUnit]).joined(separator: ", ")
    }
}
