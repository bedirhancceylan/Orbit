import Foundation

/// One SI unit per pair. Choose it from the larger *unrounded* rate.
struct NetworkRatePair: Equatable {
    let down: MeterReadings.Rate
    let up: MeterReadings.Rate
    private var factor = 1.0, point = "."

    /// Another speed in the unit of this pair, for a number that counts up to its value.
    func number(_ value: Double) -> String { Self.write(value * factor, point) }

    init(_ sample: NetworkTrafficFrame.Reading?, bits: Bool, english: Bool? = nil,
         detail: Bool = false) {
        // Every card writes its numbers like this Mac does. The language of the words does not decide that.
        let point = english.map { $0 ? "." : "," } ?? OrbitFormat.current.numberLocale.decimalSeparator ?? "."
        guard let sample, sample.down.isFinite, sample.up.isFinite, min(sample.down, sample.up) >= 0 else {
            down = .init(number: "—", unit: "")
            up = down
            return
        }
        let unit: String, factor: Double
        if bits {
            switch sample.peak {
            case 1000...: unit = "Gbps"; factor = 0.001
            case let peak where peak > 0 && peak < 1: unit = "kbps"; factor = 1000
            default: unit = "Mbps"; factor = 1
            }
        } else {
            switch sample.peak * 125_000 {
            case 1_000_000_000...: unit = "GB/s"; factor = 0.000125
            case 1_000_000...: unit = "MB/s"; factor = 0.125
            case 1000...: unit = "kB/s"; factor = 125
            default: unit = "B/s"; factor = 125_000
            }
        }
        down = .init(number: Self.write(sample.down * factor, point, detail: detail), unit: unit)
        up = .init(number: Self.write(sample.up * factor, point, detail: detail), unit: unit)
        self.factor = factor
        self.point = point
    }

    private static func write(_ scaled: Double, _ point: String, detail: Bool = false) -> String {
        // Keep the front at one decimal. In details preserve fractional
        // byte units, e.g. 10 Mbps is 1.25 MB/s and 2 Mbps is 0.25 MB/s.
        let precision = detail ? 1_000.0 : 10.0
        let rounded = (scaled * precision).rounded() / precision
        var text: String
        if scaled > 0 && scaled < 1 / precision {
            text = detail ? "<0.001" : "<0.1"
        } else {
            text = String(format: detail ? "%.3f" : "%.1f", locale: Locale(identifier: "en_US_POSIX"), rounded)
            while text.last == "0" { text.removeLast() }
            if text.last == "." { text.removeLast() }
        }
        return text.replacingOccurrences(of: ".", with: point)
    }
}

/// How this Mac reaches the network. Read from the interfaces themselves,
/// without a name of a network, an address or a test connection.
struct NetworkLink: Equatable {
    enum Medium: Int, Comparable {
        case ethernet, wifi, mobile, other
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
        var name: String {
            switch self {
            case .ethernet: return "Ethernet"
            case .wifi: return "Wi‑Fi"
            case .mobile: return orbitText("Hücresel", "Cellular")
            case .other: return orbitText("Ağ", "Network")
            }
        }
    }
    var media: [Medium]
    var vpn = false
    var label: String? {
        guard !media.isEmpty else { return nil }
        return (media.map(\.name) + (vpn ? ["VPN"] : [])).joined(separator: " + ")
    }
}

/// The upper half of the wide tool card: how this Mac is connected and its
/// address there. An address without an explanation says nothing to most people.
struct NetworkHeadline: Equatable {
    let symbol: String
    let name: String
    /// What the large text is.
    var note: String?
    let value: String
    /// Only an address can be copied.
    var copies = false
    /// Nothing is connected or nothing could be read.
    var quiet = false

    init(status: NetworkTrafficFrame.Status, link: NetworkLink?, address: String?, medium: NetworkLink.Medium?) {
        let unknown = orbitText("Ağ", "Network")
        switch status {
        case .disconnected:
            symbol = "wifi.slash"
            name = orbitText("Bağlantı yok", "Not connected")
            value = orbitText("Etkin ağ yok", "No active network")
            quiet = true
        case .unavailable:
            symbol = "network"
            name = link?.label ?? unknown
            value = orbitText("Ölçülemedi", "Reading unavailable")
            quiet = true
        default:
            symbol = Self.symbol(link?.media.first)
            if let address {
                name = link?.label ?? unknown
                value = address
                copies = true
                // With several connections the address belongs to only one of them.
                if let link, link.media.count > 1 || link.vpn, let medium { note = Self.owner(medium) }
                else { note = orbitText("Bu Mac’in ağ adresi", "This Mac’s network address") }
            } else if let label = link?.label {
                name = orbitText("Bağlı", "Connected")
                value = label
                note = orbitText("IPv4 adresi yok", "No IPv4 address")
            } else {
                name = unknown
                value = orbitText("Ölçülüyor…", "Measuring…")
                quiet = true
            }
        }
    }

    static func symbol(_ medium: NetworkLink.Medium?) -> String {
        switch medium {
        case .wifi: return "wifi"
        case .ethernet: return "cable.connector"
        case .mobile: return "antenna.radiowaves.left.and.right"
        case .other, nil: return "network"
        }
    }
    private static func owner(_ medium: NetworkLink.Medium) -> String {
        switch medium {
        case .wifi: return orbitText("Wi‑Fi adresi", "Wi‑Fi address")
        case .ethernet: return orbitText("Ethernet adresi", "Ethernet address")
        case .mobile: return orbitText("Hücresel ağ adresi", "Cellular address")
        case .other: return orbitText("Ağ adresi", "Network address")
        }
    }
}

struct NetworkTrafficFrame: Equatable {
    enum Status { case warming, unavailable, disconnected, quiet, active }
    struct Reading: Equatable {
        let end: TimeInterval
        let span: TimeInterval
        let down: Double // Decimal Mbps in both directions, never a formatted value.
        let up: Double
        var start: TimeInterval { end - span }
        var peak: Double { max(down, up) }
        func follows(_ previous: Reading) -> Bool { abs(start - previous.end) < 0.000_001 }
    }

    static let seconds: TimeInterval = 30
    static let longest: TimeInterval = 60
    static let warming = Self()
    /// The visible time. The readings of the full minute travel along, so a
    /// change of the window never asks the hardware again.
    let window: TimeInterval
    let minute: [Reading]
    let link: NetworkLink?
    private let minuteScale: Scale?
    let samples: [Reading]
    let now: TimeInterval
    let status: Status
    let scale: Scale
    let previousScale: Scale
    var ceiling: Double { scale.ceiling }

    /// One shared, zero-based axis. The live band is linear, so e.g. 400
    /// and 200 kbps retain a 2:1 ratio. A brief outlier can use the top
    /// band without flattening the rest of the 30-second recording.
    struct Scale: Equatable {
        let ceiling: Double
        let knee: Double?
        init(_ samples: [Reading], fixed: Double? = nil) {
            if let fixed, fixed.isFinite, fixed > 0 {
                ceiling = fixed
                knee = nil
                return
            }
            let peak = samples.lazy.map(\.peak).max() ?? 0
            ceiling = NetworkTrafficFrame.tier(peak)
            guard peak > 0 else { knee = nil; return }
            let recent = samples.lazy.map(\.peak).filter { $0 > 0 }.suffix(6).sorted()
            guard !recent.isEmpty else { knee = nil; return }
            // Ignore brief spikes, but give a sustained transfer
            // the whole graph once it takes over the recent window.
            let normal = recent[(recent.count - 1) / 2]
            let limit = NetworkTrafficFrame.tier(normal)
            knee = limit * 2 < ceiling ? limit : nil
        }

        func fraction(_ rate: Double) -> Double {
            guard rate > 0 else { return 0 }
            guard let knee else { return min(1, rate / ceiling) }
            if rate <= knee { return 0.76 * rate / knee }
            return 0.76 + 0.24 * min(1, log(rate / knee) / log(ceiling / knee))
        }
    }
    var last: Reading? { status == .active || status == .quiet ? samples.last : nil }
    var hasActivity: Bool { samples.contains { $0.peak > 0 } }
    var hasHistory: Bool { samples.contains { $0.span > 0 } }
    /// Keep the window selector available while either period has a measurement.
    var hasHistoryInEitherWindow: Bool { hasHistory || minute.contains { $0.span > 0 } }

    init(samples: [Reading] = [], now: TimeInterval = 0, status: Status = .warming,
         ceiling: Double? = nil, previousScale: Scale? = nil, window: TimeInterval = Self.seconds,
         minute: [Reading] = [], minuteScale: Scale? = nil, link: NetworkLink? = nil) {
        self.window = window
        self.minute = minute
        self.minuteScale = minuteScale
        self.link = link
        self.samples = samples
        self.now = now
        self.status = status
        scale = Scale(samples, fixed: ceiling)
        self.previousScale = previousScale ?? Scale(Array(samples.dropLast()))
    }

    /// The same measurements over sixty seconds.
    var extended: Self {
        guard window < Self.longest else { return self }
        return Self(samples: minute.isEmpty ? samples : minute, now: now, status: status,
                    previousScale: minuteScale, window: Self.longest, minute: minute, link: link)
    }

    /// A little headroom and a small set of stable steps per decade. There
    /// is no Mbps floor: a measured few bytes per second can still be seen.
    static func tier(_ speed: Double) -> Double {
        guard speed.isFinite, speed > 0 else { return 10 }
        let decade = pow(10.0, floor(log10(speed)))
        for step in [1.25, 1.6, 2, 2.5, 3.2, 4, 5, 6.3, 8, 10, 12.5] {
            let bound = step * decade
            if bound >= speed * 1.08 { return bound }
        }
        return speed
    }

    struct Summary {
        let coverage: Double
        var window = NetworkTrafficFrame.seconds
        let average: Reading
        let peak: Reading
        var coverageLabel: String? {
            guard coverage < window - 0.000_001 else { return nil }
            let n = coverage < 1 ? "<1" : String(Int(coverage + 0.000_001))
            return orbitText("\(n) sn ölçüldü", "\(n) s measured")
        }
    }

    /// Clip partially visible intervals before weighting. A missing interval
    /// contributes neither traffic nor seconds to either average.
    var summary: Summary? {
        let start = now - window
        var elapsed = 0.0, download = 0.0, upload = 0.0, peakDown = 0.0, peakUp = 0.0
        for sample in samples {
            let span = min(sample.span, sample.end - start)
            guard span > 0 else { continue }
            elapsed += span
            download += sample.down * span
            upload += sample.up * span
            peakDown = max(peakDown, sample.down)
            peakUp = max(peakUp, sample.up)
        }
        guard elapsed > 0 else { return nil }
        return Summary(coverage: elapsed, window: window,
                       average: Reading(end: now, span: elapsed, down: download / elapsed, up: upload / elapsed),
                       peak: Reading(end: now, span: elapsed, down: peakDown, up: peakUp))
    }

    // Explicit gallery data only. Never used while waiting for a live reading.
    static let example: Self = {
        let down: [Double] = [0.7,0.62,1.6,2.1,4.05,3.5,3.1,1,1.2,0.55,0.6,1.6,3.2,7.5,7.3,6.8,6.9,5.9,3,2.7,3.7,2.9,1.4,2.2,2.3,5,6.5,7.2,7,8]
        let up: [Double] = [0.1,0,0.28,0.45,0.68,0.4,0.3,0.3,0.49,0.3,0.39,1.2,1.4,0.9,0.7,1.1,2.7,2.5,2.3,1.3,1,1.36,1.1,0.5,0.7,0.8,1.2,1.7,1.2,2]
        let readings = down.indices.map { Reading(end: Double($0 + 1), span: 1, down: down[$0], up: up[$0]) }
        return Self(samples: readings, now: 30, status: .active, link: .init(media: [.wifi]))
    }()
}

struct NetworkTrafficSampler {
    private var baseline: SystemReadings.Network?
    private var history: [NetworkTrafficFrame.Reading]
    private var previousScale: NetworkTrafficFrame.Scale?
    private var previousMinute: NetworkTrafficFrame.Scale?
    private var previousTime: TimeInterval?

    /// Resume a visible history without retaining any previous counters,
    /// interface names or addresses while hidden.
    init(keeping previous: NetworkTrafficFrame? = nil) {
        history = previous.map { $0.minute.isEmpty ? $0.samples : $0.minute } ?? []
        previousScale = previous?.scale
        previousTime = previous?.now
    }

    mutating func consume(_ sample: SystemReadings.Network) -> NetworkTrafficFrame {
        typealias Frame = NetworkTrafficFrame
        let now = sample.when
        guard now.isFinite else {
            baseline = nil
            let edge = previousTime ?? 0
            return Frame(samples: history.filter { $0.end > edge - Frame.seconds }, now: edge, status: .unavailable, minute: history)
        }
        if let previousTime, now < previousTime {
            history.removeAll(keepingCapacity: true)
            baseline = nil
        }
        previousTime = now
        history.removeAll { $0.end <= now - Frame.longest }
        if history.isEmpty { previousMinute = nil }
        if !history.contains(where: { $0.end > now - Frame.seconds }) { previousScale = nil }

        let status: Frame.Status
        if sample.failed || sample.interfaces.isEmpty {
            baseline = nil
            status = sample.failed ? .unavailable : .disconnected
        } else {
            if let before = baseline, before.interfaces.keys == sample.interfaces.keys,
               let dt = sample.elapsed(since: before), dt < 2.5,
               let rate = sample.rate(since: before) {
                let point = Frame.Reading(end: now, span: now - before.when,
                                          down: rate.down / 125_000, up: rate.up / 125_000)
                history.append(point)
                if history.count > 120 { history.removeFirst(history.count - 120) }
                status = point.peak == 0 ? .quiet : .active
            } else {
                status = .warming
            }
            baseline = sample
        }
        let recent = history.filter { $0.end > now - Frame.seconds }
        let frame = Frame(samples: recent, now: now, status: status, previousScale: previousScale,
                          minute: history, minuteScale: previousMinute, link: sample.link)
        previousScale = frame.scale
        previousMinute = history.count == recent.count ? frame.scale : Frame.Scale(history)
        return frame
    }
}
