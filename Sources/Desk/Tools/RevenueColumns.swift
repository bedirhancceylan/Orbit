import Foundation

extension LocalRevenue {
    /// The money of one currency over time, in equal steps without a hole.
    struct Columns: Equatable {
        struct Slot: Equatable {
            let start: Date
            var sales: Decimal = 0
            var refunds: Decimal = 0
            var isEmpty: Bool { sales == 0 && refunds == 0 }
        }
        /// .day, .month or .year
        let unit: Calendar.Component
        var slots: [Slot]
        var highest: Decimal { slots.map(\.sales).max() ?? 0 }
        var lowest: Decimal { slots.map(\.refunds).max() ?? 0 }
        /// The same steps, so a column may change its height instead of its place.
        func matches(_ other: Columns) -> Bool { unit == other.unit && slots.map(\.start) == other.slots.map(\.start) }

        /// The next step with an entry, for the arrow keys. Starts at the last one.
        func step(_ index: Int?, _ way: Int) -> Int? {
            let filled = slots.indices.filter { !slots[$0].isEmpty }
            guard let index else { return filled.last }
            return way < 0 ? filled.last { $0 < index } ?? index : filled.first { $0 > index } ?? index
        }
    }

    /// Up to 31 days stand as days, up to 24 months as months, a longer time as
    /// years. Entries without a date have no place here. Nil when none has one.
    func columns(_ currency: String, period: Calendar.Component? = nil, now: Date = .now, calendar: Calendar = .current) -> Columns? {
        let window = period.flatMap { calendar.dateInterval(of: $0, for: now) }
        let rows = entries.compactMap { row -> (date: Date, amount: Decimal)? in
            guard row.currency == currency, let date = row.date else { return nil }
            if let window, date < window.start || date >= window.end { return nil }
            return (date, row.amount)
        }
        guard let first = rows.map(\.date).min(), let last = rows.map(\.date).max() else { return nil }
        let unit = Self.step(from: first, to: last, calendar: calendar)
        var slots = [Columns.Slot]()
        // The end of one step is the start of the next, also where a day begins
        // at one o’clock because the clocks change at midnight.
        var next = calendar.dateInterval(of: unit, for: first)
        while let interval = next, interval.start <= last {
            slots.append(.init(start: interval.start))
            next = interval.end > interval.start ? calendar.dateInterval(of: unit, for: interval.end) : nil
        }
        guard !slots.isEmpty else { return nil }
        for row in rows {
            // The last step that has begun. A calendar would be slow for 100,000 rows.
            var low = 0, high = slots.count
            while high - low > 1 {
                let middle = (low + high) / 2
                if slots[middle].start <= row.date { low = middle } else { high = middle }
            }
            if row.amount >= 0 { slots[low].sales += row.amount } else { slots[low].refunds -= row.amount }
        }
        return Columns(unit: unit, slots: slots)
    }

    private static func step(from first: Date, to last: Date, calendar: Calendar) -> Calendar.Component {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: first), to: calendar.startOfDay(for: last)).day ?? 0
        if days < 31 { return .day }
        let start = calendar.dateComponents([.year, .month], from: first), end = calendar.dateComponents([.year, .month], from: last)
        let months = ((end.year ?? 0) - (start.year ?? 0)) * 12 + (end.month ?? 0) - (start.month ?? 0)
        return months < 24 ? .month : .year
    }
}

/// Where the columns stand. Gross rises from the zero line, refunds hang below
/// it, and both share one scale.
struct RevenuePlot {
    let size: CGSize
    let zero: CGFloat
    private let scale: CGFloat
    let slot: CGFloat
    let width: CGFloat

    init(_ columns: LocalRevenue.Columns, size: CGSize) {
        self.size = size
        let up = CGFloat(NSDecimalNumber(decimal: columns.highest).doubleValue), down = CGFloat(NSDecimalNumber(decimal: columns.lowest).doubleValue)
        let total = up + down
        scale = total > 0 ? size.height / total : 0
        zero = total > 0 ? up * scale : size.height / 2
        slot = size.width / CGFloat(max(1, columns.slots.count))
        width = slot >= 8 ? min(24, slot - 4) : max(1, slot * 0.6)
    }
    /// An amount that is not zero stays visible beside a very large one.
    func height(_ amount: Decimal) -> CGFloat {
        amount == 0 ? 0 : max(2, CGFloat(NSDecimalNumber(decimal: amount).doubleValue) * scale)
    }
    func center(_ index: Int) -> CGFloat { (CGFloat(index) + 0.5) * slot }
    func index(at x: CGFloat, count: Int) -> Int? {
        guard x >= 0, x < size.width, count > 0 else { return nil }
        return min(count - 1, Int(x / max(0.01, slot)))
    }
}
