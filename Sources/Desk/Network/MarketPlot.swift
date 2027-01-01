import Foundation

/// Where every mark of a price chart stands. The line inside the plot and the
/// labels beside it take their places from here, so they cannot disagree.
struct MarketPlot {
    struct Label: Equatable {
        let text: String
        let y: CGFloat
        /// The previous close, which has its own line.
        var strong = false
    }
    struct Piece: Equatable {
        let points: [CGPoint]
        /// Before the time that the percent speaks of.
        let quiet: Bool
    }
    /// Room for the last dot and its ring.
    static let left: CGFloat = 4, right: CGFloat = 6, edge: CGFloat = 6
    static let labelHeight: CGFloat = 14

    let size: CGSize
    let samples: [PriceSample]
    private(set) var points: [CGPoint]
    /// The first sample of the 24 hours that a crypto percent covers.
    let start: Int?
    /// Height of the previous close.
    let reference: CGFloat?
    /// Without dates the samples only have an order.
    let dated: Bool
    private let previous: Double?
    private let places: [Double]
    /// How far from a sample the pointer still means it.
    private let reach: Double

    init(_ data: Reading, crypto: Bool, size: CGSize) {
        self.size = size
        samples = data.ticks
        // Never mix seconds with sequence numbers.
        let timed = !data.ticks.isEmpty && data.ticks.allSatisfy { $0.date != nil }
        let places = data.ticks.map { sample in timed ? sample.date?.timeIntervalSince1970 ?? 0 : Double(sample.id) }
        let previous = crypto ? nil : data.previousPrice
        let prices = data.ticks.map(\.price) + [previous].compactMap(\.self)
        let low = prices.min() ?? 0, high = prices.max() ?? 0
        let room = max(0, size.height - 2 * Self.edge)
        func height(_ price: Double) -> CGFloat { high > low ? Self.edge + room * CGFloat((high - price) / (high - low)) : size.height / 2 }
        let first = places.first ?? 0, span = (places.last ?? 0) - first
        let width = max(0, size.width - Self.left - Self.right)
        points = zip(places, data.ticks).map { place, sample in
            CGPoint(x: span > 0 ? Self.left + width * CGFloat((place - first) / span) : size.width / 2, y: height(sample.price))
        }
        reference = previous.map(height)
        self.previous = previous
        self.places = places
        dated = timed
        reach = timed ? (crypto ? 1800 : 150) : 0.5
        start = crypto && data.marketChange != nil ? data.comparisonTime.flatMap { time in data.ticks.firstIndex { $0.date == time } } : nil
    }

    /// A line whose places are already known. It moves like the others.
    init(_ runs: [[CGPoint]], size: CGSize) {
        self.size = size
        samples = runs.enumerated().flatMap { segment, run in run.map { PriceSample(id: segment, segment: segment, price: Double($0.y), date: nil) } }
        points = runs.flatMap { $0 }
        places = points.map { Double($0.x) }
        start = nil
        reference = nil
        previous = nil
        dated = false
        reach = 0
    }

    /// Samples that belong together. A gap stays a gap.
    var runs: [Range<Int>] {
        var runs = [Range<Int>]()
        for index in samples.indices {
            if let last = runs.last, samples[last.lowerBound].segment == samples[index].segment { runs[runs.count - 1] = last.lowerBound..<index + 1 }
            else { runs.append(index..<index + 1) }
        }
        return runs
    }
    /// What is drawn as a line. Every piece ends where its samples end.
    var pieces: [Piece] {
        runs.flatMap { run -> [Piece] in
            guard run.count > 1 else { return [] }
            guard let start, run.lowerBound < start else { return [Piece(points: Array(points[run]), quiet: false)] }
            guard run.upperBound - 1 > start else { return [Piece(points: Array(points[run]), quiet: true)] }
            return [Piece(points: Array(points[run.lowerBound...start]), quiet: true), Piece(points: Array(points[start..<run.upperBound]), quiet: false)]
        }
    }
    /// Samples without a neighbour, except the last one, which has its own dot.
    var alone: [CGPoint] { runs.filter { $0.count == 1 && $0.lowerBound != points.count - 1 }.map { points[$0.lowerBound] } }

    /// The nearest real sample. Between two of them that lie apart there is none.
    func nearest(_ x: CGFloat) -> Int? {
        guard let first = places.first, let last = places.last, !points.isEmpty else { return nil }
        guard last > first else { return abs(x - size.width / 2) <= 12 ? 0 : nil }
        let place = first + Double((x - Self.left) / max(1, size.width - Self.left - Self.right)) * (last - first)
        guard let index = places.indices.min(by: { abs(places[$0] - place) < abs(places[$1] - place) }), abs(places[index] - place) <= reach else { return nil }
        return index
    }
    /// The sample before or after, for the arrow keys. Starts at the last one.
    func step(_ index: Int?, _ way: Int) -> Int? {
        guard !points.isEmpty else { return nil }
        guard let index else { return points.count - 1 }
        return min(points.count - 1, max(0, index + way))
    }

    // MARK: Motion

    /// The height of the line at a place on the card. A gap has none.
    func height(at x: CGFloat) -> CGFloat? {
        for run in runs {
            guard let after = run.first(where: { points[$0].x >= x }) else { continue }
            let end = points[after]
            if end.x == x { return end.y }
            guard after > run.lowerBound else { return nil }
            let begin = points[after - 1]
            return begin.y + (end.y - begin.y) * (x - begin.x) / (end.x - begin.x)
        }
        return nil
    }
    /// The end of the line while it draws itself, from 0 at the first sample to 1 at the last. Nothing above a gap.
    func tip(_ share: Double) -> CGPoint? {
        guard let first = points.first, let last = points.last else { return nil }
        guard share < 1 else { return last }
        let x = first.x + (last.x - first.x) * CGFloat(max(0, share))
        return height(at: x).map { CGPoint(x: x, y: $0) }
    }
    /// The last price stands above every other one.
    var peaks: Bool {
        guard points.count > 1, let last = points.last else { return false }
        return points.dropLast().allSatisfy { $0.y > last.y }
    }
    /// The same samples on their way from the heights of another line. Only heights travel, so no sample ever stands at
    /// another time, and one that had nothing behind it begins at its goal.
    func coming(from former: [CGFloat?], _ share: Double) -> MarketPlot {
        guard share < 1, former.count == points.count else { return self }
        var plot = self
        for (index, y) in former.enumerated() {
            if let y { plot.points[index].y = y + (points[index].y - y) * CGFloat(share) }
        }
        return plot
    }

    /// Highest, lowest and the previous close. A label that would touch the
    /// previous close gives way to it.
    func prices(_ format: OrbitFormat = .current) -> [Label] {
        guard let high = samples.indices.max(by: { samples[$0].price < samples[$1].price }),
              let low = samples.indices.min(by: { samples[$0].price < samples[$1].price }) else { return [] }
        let texts = MoneyText.axis([samples[high].price, samples[low].price] + [previous].compactMap(\.self), format)
        func free(_ y: CGFloat, _ other: CGFloat?) -> Bool { other.map { abs($0 - y) >= Self.labelHeight } ?? true }
        var labels = [Label]()
        let top = points[high].y, bottom = points[low].y
        if free(top, reference) { labels.append(Label(text: texts[0], y: top)) }
        if bottom > top, free(bottom, reference), free(bottom, labels.first?.y) { labels.append(Label(text: texts[1], y: bottom)) }
        if let reference { labels.append(Label(text: texts[2], y: reference, strong: true)) }
        return labels
    }

    /// One, two or three moments of the axis: the first, the middle and the last.
    func times(_ zone: TimeZone, _ format: OrbitFormat = .current) -> [String] {
        guard dated, let first = samples.first?.date, let last = samples.last?.date else { return [] }
        guard last > first else { return [format.time(first, zone: zone)] }
        let middle = first + last.timeIntervalSince(first) / 2
        func day(_ date: Date) -> String { format.date(date, zone: zone, template: "d MMM") }
        if sameDay(zone) {
            let texts = [first, middle, last].map { format.time($0, zone: zone) }
            return Set(texts).count == 3 ? texts : [texts[0], texts[2]]
        }
        if last.timeIntervalSince(first) <= 48 * 3600 {
            return [first, last].map { day($0) + (format.english ? ", " : " ") + format.time($0, zone: zone) }
        }
        return [first, middle, last].map(day)
    }
    /// One measured moment with its price, for the pointer and for VoiceOver.
    func readout(_ index: Int, unit: String?, zone: TimeZone, _ format: OrbitFormat = .current) -> String {
        let sample = samples[index]
        let price = MoneyText.price(sample.price, format) + (unit.map { " " + $0 } ?? "")
        guard let date = sample.date else { return price }
        let day = sameDay(zone) ? "" : format.date(date, zone: zone, template: "d MMM") + (format.english ? ", " : " ")
        return day + format.time(date, zone: zone) + " · " + price
    }
    private func sameDay(_ zone: TimeZone) -> Bool {
        guard let first = samples.first?.date, let last = samples.last?.date else { return true }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.isDate(first, inSameDayAs: last)
    }
}
