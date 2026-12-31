import Foundation

/// What one check of a website means, in words that need no knowledge of HTTP.
/// The code stays in the second line for those who work with it.
struct SiteAnswer: Equatable {
    /// `unchecked` is a check that this Mac could not send. It says nothing about the site.
    enum Tone { case good, caution, bad, unchecked }
    private enum Group { case fine, moved, locked, missing, unsupported, often, refused, broken, late, offline, silent }

    let sample: DevSiteHistory.Sample
    private let group: Group

    init(_ sample: DevSiteHistory.Sample) {
        self.sample = sample
        guard let code = sample.code else {
            group = sample.failure == .timeout ? .late : sample.failure == .offline ? .offline : .silent
            return
        }
        switch code {
        case 200...299: group = .fine
        case 300...399: group = .moved
        case 401, 403: group = .locked
        case 404, 410: group = .missing
        case 405: group = .unsupported
        case 429: group = .often
        case 400...499: group = .refused
        case 500...599: group = .broken
        default: group = .silent
        }
    }

    var tone: Tone {
        switch group {
        case .fine: return .good
        case .moved, .locked, .unsupported, .often, .refused: return .caution
        case .missing, .broken, .late, .silent: return .bad
        case .offline: return .unchecked
        }
    }
    var word: String {
        switch group {
        case .fine: return orbitText("Yanıt veriyor", "Responding")
        case .moved: return orbitText("Yönlendiriyor", "Redirects")
        case .locked: return orbitText("İzin istiyor", "Needs access")
        case .missing: return orbitText("Sayfa bulunamadı", "Page not found")
        case .unsupported: return orbitText("Kontrol edilemiyor", "Can’t be checked")
        case .often: return orbitText("Çok sık soruldu", "Asked too often")
        case .refused: return orbitText("İsteği reddetti", "Request refused")
        case .broken: return orbitText("Sunucu hatası", "Server error")
        case .late: return orbitText("Zamanında yanıt yok", "No answer in time")
        case .offline: return orbitText("Mac çevrimdışı", "Mac is offline")
        case .silent: return orbitText("Yanıt yok", "No answer")
        }
    }

    /// The line under the word. `good` is the last answer without a problem.
    func detail(good: Date?, now: Date = .now) -> String {
        let last = good.map { WorkWhen.short($0, now: now) }
        let code = sample.code.map { orbitText("Kod \($0)", "Code \($0)") }
        switch group {
        case .fine:
            guard let time = sample.latency.map(Self.duration) else { return code ?? "" }
            return orbitText("\(time) içinde yanıtladı", "Answered in \(time)")
        case .moved: return orbitText("Başka bir adrese gönderiyor", "Sends visitors elsewhere") + (sample.code.map { orbitText(" · kod \($0)", " · code \($0)") } ?? "")
        case .unsupported: return orbitText("Site bu kontrolü kabul etmiyor", "The site refuses this check") + orbitText(" · kod 405", " · code 405")
        case .offline: return orbitText("Site kontrol edilemedi", "The site was not checked")
        default:
            if let code { return code + (last.map { orbitText(" · son sağlam yanıt \($0)", " · last OK \($0)") } ?? "") }
            return last.map { orbitText("Son sağlam yanıt \($0)", "Last OK \($0)") } ?? orbitText("Adresi ve bağlantını kontrol et", "Check the address and your connection")
        }
    }

    /// 18:40 · 142 ms and 18:45 · Sunucu hatası · kod 503, for one bar of the chart.
    func brief(_ format: OrbitFormat = .current) -> String {
        let time = format.time(sample.date)
        if group == .fine, let latency = sample.latency { return time + " · " + Self.duration(latency) }
        return time + " · " + word + (sample.code.map { orbitText(" · kod \($0)", " · code \($0)") } ?? "")
    }

    /// 120 ms, from one second on 1,2 sn.
    static func duration(_ milliseconds: Int) -> String {
        if milliseconds < 1000 { return "\(milliseconds) ms" }
        let seconds = (Double(milliseconds) / 100).rounded() / 10
        return OrbitFormat.current.number(seconds, digits: seconds == seconds.rounded() ? 0 : 1) + orbitText(" sn", " s")
    }
}

/// The checks that are still in sight and the scale of their response times.
struct SiteChecks {
    static let slots = 24
    static let periods = [1, 5, 15]
    static let barWidth: CGFloat = 9
    /// The first bar starts at the left edge, the last one ends at the right edge.
    static let gap = (288 - barWidth * CGFloat(slots)) / CGFloat(slots - 1)

    let samples: [DevSiteHistory.Sample?]
    private let good: [Int]

    init(_ history: DevSiteHistory) {
        samples = history.samples
        good = history.samples.compactMap { $0 }.filter(\.success).compactMap(\.latency)
    }

    /// A check that this Mac could not send is no check of the site.
    private var answers: [SiteAnswer] { samples.compactMap { $0.map(SiteAnswer.init) }.filter { $0.tone != .unchecked } }
    var count: Int { answers.count }
    var failed: Int { answers.filter { $0.tone == .bad }.count }
    var lastGood: Date? { samples.compactMap { $0 }.last(where: \.success)?.date }

    /// The usual time, from three answers on.
    var usual: Int? { good.count < 3 ? nil : Self.median(good) }
    var ceiling: Double { Self.ceiling(good) }

    static func median(_ values: [Int]) -> Int? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted(), middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
    /// One very slow answer fills its bar and leaves the others readable.
    static func ceiling(_ values: [Int]) -> Double {
        guard let largest = values.max(), let middle = median(values) else { return 50 }
        return max(50, 1.1 * min(Double(largest), 4 * Double(middle)))
    }
    func height(_ milliseconds: Int) -> CGFloat { CGFloat(8 + 90 * min(1, Double(milliseconds) / ceiling)) }

    /// The bar under the pointer.
    static func slot(at x: CGFloat) -> Int { min(slots - 1, max(0, Int(x / (barWidth + gap)))) }
    /// The next check for the arrow keys. Gaps are skipped.
    func step(from slot: Int?, by way: Int) -> Int? {
        guard let slot else { return samples.lastIndex { $0 != nil } }
        var next = slot + way
        while samples.indices.contains(next) {
            if samples[next] != nil { return next }
            next += way
        }
        return slot
    }

    // MARK: Words

    /// 22 kontrol, 1 hata.
    var summary: String {
        guard count > 0 else { return "" }
        let failures = failed == 0 ? orbitText("hata yok", "none failed") : orbitText("\(failed) hata", "\(failed) failed")
        return orbitText("\(count) kontrol", count == 1 ? "1 check" : "\(count) checks") + ", " + failures
    }
    /// 5 dk’da bir.
    static func every(_ period: Int) -> String {
        orbitText("\(period) dk’da bir", period == 1 ? "Every minute" : "Every \(period) min")
    }
    /// How long before the last check the left edge of the chart lies.
    static func start(_ period: Int) -> String {
        let span = OrbitFormat.current.duration(minutes: period * (slots - 1))
        return orbitText("\(span) önce", "\(span) earlier")
    }
}
