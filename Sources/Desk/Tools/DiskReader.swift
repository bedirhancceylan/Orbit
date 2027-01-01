import Foundation

/// Reads from a disk away from the main thread. A network share that has gone away can hold a read for
/// minutes and nothing ends it from outside. A disk gets one read at a time, so a card that comes back
/// into sight joins the one that is on its way, and a card that turns its pages lines up no more of them.
@MainActor final class DiskReader<Value> {
    /// Carries a value from the queue to the card. Only one of them has it at a time.
    private struct Parcel: @unchecked Sendable { let value: Value }

    private final class Round {
        let place: String, began = ProcessInfo.processInfo.systemUptime
        var value: Value?
        var waiting = [UUID: CheckedContinuation<Void, Never>]()
        init(_ place: String) { self.place = place }
        /// The time that the Mac sleeps does not count.
        var age: TimeInterval { ProcessInfo.processInfo.systemUptime - began }
    }
    private let queue = DispatchQueue(label: "Orbit.reader", qos: .utility, attributes: .concurrent)
    private let reader: @Sendable (_ place: String) -> Value
    private var rounds = [String: Round]()

    init(_ reader: @escaping @Sendable (_ place: String) -> Value) { self.reader = reader }

    /// What lies at this place, or nil when nobody waits for it any more.
    func read(_ place: String) async -> Value? {
        let disk = FileReach.disk(place)
        while !Task.isCancelled {
            let round = rounds[disk] ?? start(place, on: disk)
            await wait(round)
            if !Task.isCancelled, round.place == place { return round.value }
        }
        return nil
    }
    private func start(_ place: String, on disk: String) -> Round {
        let round = Round(place), reader = reader
        rounds[disk] = round
        queue.async {
            let parcel = Parcel(value: reader(place))
            Task { @MainActor in self.finish(disk, parcel.value) }
        }
        return round
    }
    private func finish(_ disk: String, _ value: Value) {
        guard let round = rounds.removeValue(forKey: disk) else { return }
        round.value = value
        let waiting = round.waiting.values
        round.waiting = [:]
        waiting.forEach { $0.resume() }
    }
    /// Ends with the read or when the card does not ask any more. The read itself cannot be called back.
    private func wait(_ round: Round) async {
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { done in
                if round.value != nil || Task.isCancelled { done.resume() } else { round.waiting[id] = done }
            }
        } onCancel: {
            Task { @MainActor in round.waiting.removeValue(forKey: id)?.resume() }
        }
    }
}
