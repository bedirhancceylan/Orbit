import Foundation

/// One mailbox for one isolated App Server. The child owns the blocking
/// stdio loop. UI refreshes only set a bit, so reads cannot overlap.
final class LimitStream: @unchecked Sendable {
    enum Event {
        case reading(LimitReading, reply:Bool)
        case verify
        case accountChanged
    }

    private let receive: @MainActor (Event) -> Void
    private let lock = NSLock()
    private var requested = false

    init(receive: @escaping @MainActor (Event) -> Void) { self.receive = receive }

    func request() { lock.withLock { requested = true } }

    func takeRequest() -> Bool {
        lock.withLock {
            defer { requested = false }
            return requested
        }
    }

    /// Called by the detached transport. Preserve packet order at EOF,
    /// including a sign-out immediately following the last measurement.
    func publish(_ event:Event) {
        if Thread.isMainThread { MainActor.assumeIsolated { receive(event) } }
        else { DispatchQueue.main.sync { receive(event) } }
    }
}

/// A notification may concern just one quota period. Merge only windows
/// belonging to this Codex connection, never another bucket or a past reset.
struct LimitSync {
    typealias Object = LimitsRPC.Object
    private(set) var latest: LimitReading?
    private var protected = [Int:LimitWindow]()

    enum Push {
        case unchanged, verify
        case updated(LimitReading)
    }

    private func slots(_ reading:LimitReading?) -> [Int:LimitWindow] {
        guard let reading else { return [:] }
        var result = [Int:LimitWindow]()
        for (i,window) in reading.windows.enumerated() {
            var copy = window
            copy.measuredAt = window.measuredAt ?? reading.date
            result[reading.firstIndex + i] = copy
        }
        return result
    }

    private func position(_ value:LimitWindow, in windows:[Int:LimitWindow], fallback:Int) -> Int {
        if let minutes = value.minutes,
           let found = windows.first(where: { $0.value.minutes == minutes }) {
            return found.key
        }
        return fallback
    }

    private func snapshot(_ values:[Int:LimitWindow], missing:LimitReading.Unmeasured?) -> LimitReading {
        let indices = values.keys.sorted()
        let ordered = indices.compactMap { values[$0] }
        // Every accepted packet contains at least one measured window.
        guard let first = indices.first, let newest = ordered.compactMap(\.measuredAt).max() else {
            preconditionFailure("A validated limit packet must contain a measurement")
        }
        return LimitReading(windows:ordered, date:newest,
                            unmeasured:missing.flatMap { values[$0.index] == nil ? $0 : nil },
                            firstIndex:first)
    }

    mutating func notification(_ params:Object, duringRead:Bool, now:Date) -> Push {
        let groups = params["rateLimitsByLimitId"] as? Object
        if let groups, !groups.isEmpty && groups["codex"] == nil { return .unchanged }
        let bucket = (groups?["codex"] ?? params["rateLimits"]) as? Object
        if let id = bucket?["limitId"] as? String, id != "codex" { return .unchanged }
        guard groups?["codex"] != nil || bucket?["limitId"] as? String == "codex",
              let incoming = try? LimitReading.parse(params,now:now),
              incoming.unmeasured == nil else { return .verify }
        var values = slots(latest)
        var changes = [Int:LimitWindow]()
        for (index,value) in slots(incoming) {
            let slot = position(value,in:values,fallback:index)
            if let old = values[slot] {
                guard old.minutes == value.minutes || incoming.windows.count == 2 else { return .verify }
                if let previous = old.reset {
                    guard let reset = value.reset else { return .verify }
                    if reset < previous { continue }
                }
            }
            values[slot] = value
            changes[slot] = value
        }
        guard !changes.isEmpty else { return .unchanged }
        if duringRead { protected.merge(changes) { _, new in new } }
        let result = snapshot(values,missing:latest?.unmeasured)
        latest = result
        return .updated(result)
    }

    /// A read that was already in flight cannot roll back newer push data.
    /// A new period is independently allowed to increase the remaining quota.
    mutating func response(_ result:LimitReading) -> LimitReading {
        defer { protected.removeAll() }
        var windows = slots(result)
        for (index,value) in slots(latest) {
            let target = position(value,in:windows,fallback:index)
            let incoming = windows[target]
            let later = incoming?.reset.flatMap { next in value.reset.map { next > $0 } } ?? false
            let earlier = incoming?.reset.flatMap { next in value.reset.map { next < $0 } } ?? false
            if (protected[index] != nil && !later) || (incoming?.minutes == value.minutes && earlier) {
                if let incoming, incoming.minutes != value.minutes {
                    if windows[1-target] == nil { windows[1-target] = value }
                } else {
                    windows[target] = value
                }
            }
        }
        let fresh = snapshot(windows,missing:result.unmeasured)
        latest = fresh
        return fresh
    }

    static func retryDelay(_ error:Any?) -> TimeInterval? {
        guard let root = error as? Object else { return nil }
        for source in [root, root["data"] as? Object ?? [:]] {
            for key in ["retryAfterSeconds","retryAfter","retry_after","retryAfterMs","retry_after_ms"] {
                guard let raw = source[key], !(raw is NSNull) else { continue }
                let value = Double(String(describing:raw))
                if let value, value.isFinite, value > 0 {
                    return key.lowercased().hasSuffix("ms") ? value/1000 : value
                }
            }
        }
        return nil
    }
}
