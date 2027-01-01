import Foundation

/// Anonymous chart data only. Never retains process names, addresses, mount
/// points, application usage or hardware identifiers through a lock.
struct MeterHistory {
    var network: NetworkTrafficFrame?
    var observations = SensorTimeline()
}

struct SensorTimeline {
    struct Point {
        var time: TimeInterval
        var span: TimeInterval
        var values: [String: Double]
    }
    private(set) var points: [Point] = []
    private(set) var window: TimeInterval = 60
    private var previous: TimeInterval?
    mutating func interrupt() { previous = nil }

    mutating func append(_ values: [String: Double], at time: TimeInterval,
                         window: TimeInterval = 60, maximumGap: TimeInterval = 2.5) {
        if let last = points.last, time < last.time { points = []; previous = nil }
        let delta = previous.map { time - $0 } ?? 0
        let span = delta > 0 && delta < maximumGap ? delta : 0
        self.window = window
        points.removeAll { $0.time <= time - window }
        points.append(.init(time: time, span: span, values: values.filter { $0.value.isFinite }))
        if points.count > 96 { points.removeFirst(points.count - 96) }
        previous = time
    }

    /// The same readings over a shorter time.
    func recent(_ seconds: TimeInterval) -> Self {
        guard seconds < window, let now = points.last?.time else { return self }
        var copy = self
        copy.window = seconds
        copy.points.removeAll { $0.time <= now - seconds }
        return copy
    }

    func runs(_ key: String) -> [[Point]] {
        var result: [[Point]] = []
        var connected = false
        for point in points {
            guard point.values[key] != nil else { connected = false; continue }
            if !connected || point.span == 0 { result.append([]) }
            result[result.count - 1].append(point)
            connected = true
        }
        return result
    }

    /// The newest reading of one source that is still in the window, and its age.
    func latest(_ key: String) -> (value: Double, age: TimeInterval)? {
        guard let now = points.last?.time, let point = points.last(where: { $0.values[key] != nil }), let value = point.values[key] else { return nil }
        return (value, now - point.time)
    }

    func measured(_ key: String) -> Int {
        guard let now = points.last?.time else { return 0 }
        let duration = points.reduce(0.0) { elapsed, point in
            guard point.values[key] != nil else { return elapsed }
            return elapsed + min(point.span, point.time - now + window)
        }
        return Int(max(0, duration + 0.000_001))
    }
}

struct SensorPrivacy {
    struct Signal {
        var active: Bool?
        var seconds: TimeInterval = 0

        mutating func update(_ state: Bool?, elapsed: TimeInterval) {
            if state == true && active == true && (0..<2.5).contains(elapsed) { seconds += elapsed }
            else { seconds = 0 }
            active = state
        }
    }
    var camera = Signal()
    var microphone = Signal()
    var last: TimeInterval?

    mutating func update(camera state: Bool?, microphone input: Bool?, at now: TimeInterval) {
        let elapsed = now - (last ?? now)
        camera.update(state, elapsed: elapsed)
        microphone.update(input, elapsed: elapsed)
        last = now
    }
}

/// Match displayed device names and type with multiplicity. A changing free
/// space value or a different IOKit enumeration order is not a new device.
struct DeviceSequence {
    typealias Row = MeterReadings.Device
    private var previous: [Row]?
    mutating func order(_ current: [Row]) -> [Row] {
        guard let old = previous else { previous = current; return current }
        var new = current
        var stable: [Row] = []
        for row in old {
            if let i = new.firstIndex(where: { $0.name == row.name && $0.icon == row.icon && $0.service == row.service }) {
                var match = new.remove(at: i)
                match.fresh = false
                stable.append(match)
            }
        }
        for i in new.indices { new[i].fresh = true }
        let result = new + stable
        previous = result
        return result
    }
}
