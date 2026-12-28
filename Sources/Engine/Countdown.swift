import Foundation

public enum Tone: String, Codable, CaseIterable {
    case basso = "Basso", blow = "Blow", bottle = "Bottle", frog = "Frog", funk = "Funk", morse = "Morse", pop = "Pop", sosumi = "Sosumi"
    case glass = "Glass", ping = "Ping", tink = "Tink", submarine = "Submarine", hero = "Hero", purr = "Purr", silent = "Sessiz"
}

public enum RingLength: String, Codable, CaseIterable {
    case once = "Bir kez", ten = "10 sn", thirty = "30 sn", continuous = "Durdurana dek"

    public var seconds: Double? {
        switch self {
        case .once: return 3
        case .ten: return 10
        case .thirty: return 30
        case .continuous: return nil
        }
    }
}

/// Wall deadlines survive restarts. The process host reconciles them against ContinuousClock.
public struct Countdown: Codable, Equatable {
    public enum Phase: Codable, Equatable {
        case ready, running(until: Date), paused(remaining: Double), ringing(since: Date), finished
    }
    public static let presets = [1, 3, 5, 10, 25]
    public static let lateLimit: TimeInterval = 60
    public private(set) var minutes = 5
    public private(set) var activeMinutes = 5
    private var preciseSeconds: Int?
    private var preciseActive: Int?
    public var duration: Int { preciseSeconds ?? minutes * 60 }
    public var activeDuration: Int { preciseActive ?? activeMinutes * 60 }
    public private(set) var phase = Phase.ready
    // Optional for the v1 schema. Every new run has its own id, retained through pause.
    public private(set) var runID: UUID?
    public var validForStorage: Bool {
        let minutesRange = 0...(DurationText.limit / 60)
        guard minutesRange.contains(minutes), minutesRange.contains(activeMinutes),
              (1...DurationText.limit).contains(duration),
              (1...DurationText.limit).contains(activeDuration),
              minutes == duration / 60, activeMinutes == activeDuration / 60 else { return false }
        switch phase {
        case .paused(let remaining): return remaining.isFinite && remaining > 0 && remaining <= Double(activeDuration)
        case .running(let date), .ringing(let date): return date.timeIntervalSinceReferenceDate.isFinite
        default: return true
        }
    }
    public var tone = Tone.glass
    public var length = RingLength.once

    public init(minutes: Int = 5) { configure(minutes: minutes) }

    public var running: Bool { if case .running = phase { return true }; return false }
    public var ringing: Bool { if case .ringing = phase { return true }; return false }
    public var paused: Bool { if case .paused = phase { return true }; return false }

    public mutating func configure(minutes value: Int) {
        configure(seconds: min(120, max(1, value)) * 60)
    }

    public mutating func configure(seconds value: Int) {
        guard value > 0 else { return }
        let bounded = min(DurationText.limit, value)
        minutes = bounded / 60
        preciseSeconds = bounded % 60 == 0 ? nil : bounded
        if phase == .ready || phase == .finished { syncDuration() }
    }

    private mutating func syncDuration() {
        activeMinutes = minutes
        preciseActive = preciseSeconds
    }

    public func remaining(at now: Date) -> Double {
        let full = Double(activeDuration)
        switch phase {
        case .ready: return full
        case .running(let end): return max(0, min(full, end.timeIntervalSince(now)))
        case .paused(let left): return left
        case .finished, .ringing: return 0
        }
    }

    public func fraction(at now: Date) -> Double { remaining(at: now) / Double(max(1, activeDuration)) }

    public func display(at now: Date) -> String {
        let total = Int(ceil(remaining(at: now)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    public mutating func reset() { phase = .ready; runID = nil; syncDuration() }

    public mutating func identifyLegacyRun() {
        if runID == nil && (running || paused || ringing) { runID = UUID() }
    }
    /// Re-anchor after a time change without changing the session id.
    public mutating func align(at now: Date, secondsLeft: TimeInterval) {
        guard running, now.timeIntervalSinceReferenceDate.isFinite, secondsLeft.isFinite else { return }
        phase = .running(until: now + min(Double(activeDuration),max(-lateFloor,secondsLeft)))
    }
    private var lateFloor: TimeInterval { Self.lateLimit + 1 }

    public mutating func checkpoint(remaining: Double) {
        guard (running || paused), remaining.isFinite, remaining > 0 else { return }
        phase = .paused(remaining:min(Double(activeDuration), remaining))
    }

    public mutating func start(minutes value: Int, at now: Date) {
        guard value > 0, now.timeIntervalSinceReferenceDate.isFinite else { return }
        configure(minutes: value)
        reset()
        runID = UUID()
        phase = .running(until: now.addingTimeInterval(Double(activeDuration)))
    }

    public mutating func toggle(at now: Date) {
        guard now.timeIntervalSinceReferenceDate.isFinite else { return }
        switch phase {
        case .ready, .finished:
            reset()
            runID = UUID()
            phase = .running(until: now.addingTimeInterval(Double(activeDuration)))
        case .paused(let left): phase = .running(until: now.addingTimeInterval(left))
        case .running:
            let left = remaining(at: now)
            if left > 0 { phase = .paused(remaining: left) } else { update(at: now) }
        case .ringing: silence()
        }
    }

    public mutating func silence() { phase = .finished; syncDuration() }

    /// A recent deadline may sound on wake. A previously delivered alarm never replays on launch.
    public mutating func update(at now: Date, restoring: Bool = false) {
        switch phase {
        case .running(let deadline) where now >= deadline:
            if now.timeIntervalSince(deadline) <= Self.lateLimit {
                phase = .ringing(since: now)
            } else { silence() }
        case .ringing(let start):
            let elapsed = now.timeIntervalSince(start)
            if restoring || elapsed < 0 || elapsed >= (tone == .silent ? 3 : length.seconds ?? .infinity) {
                silence()
            }
        default: break
        }
    }
}
