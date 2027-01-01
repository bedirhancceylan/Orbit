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
        /// How long the disk took in the end.
        var took: TimeInterval = 0
        var waiting = [UUID: CheckedContinuation<Void, Never>]()
        init(_ place: String) { self.place = place }
        /// The time that the Mac sleeps does not count.
        var age: TimeInterval { ProcessInfo.processInfo.systemUptime - began }
    }
    private let queue = DispatchQueue(label: "Orbit.reader", qos: .utility, attributes: .concurrent)
    private let reader: @Sendable (_ place: String) -> Value
    private let patience: TimeInterval
    private let gate: (_ place: String) -> String
    private var rounds = [String: Round]()

    /// A disk that sleeps needs some seconds to wake up. After that it counts as out of reach.
    /// Places with the same `gate` are read one after another, which is the disk if nothing else is said.
    init(patience: TimeInterval = 10, gate: @escaping (_ place: String) -> String = FileReach.disk, _ reader: @escaping @Sendable (_ place: String) -> Value) {
        self.patience = patience
        self.gate = gate
        self.reader = reader
    }

    /// What lies at this place, or nil when nobody waits for it any more.
    func read(_ place: String) async -> Value? { await look(place, late: {})?.value }
    /// The same for something that was there before. `late` comes when the disk holds the read for too long. The read
    /// goes on waiting, so its answer is also the sign that the disk is back. When it held the read and then had
    /// nothing, it may have come back only now and is asked again. No clock asks a disk that is gone.
    func readWhenBack(_ place: String, late: @escaping @MainActor () -> Void, empty: (Value) -> Bool) async -> Value? {
        // A queued read and all of its retries are one wait for this caller.
        // Separate cards sharing the disk still each receive their own notice.
        var notified = false
        let notifyOnce: @MainActor () -> Void = {
            guard !notified else { return }
            notified = true
            late()
        }
        while let round = await look(place, late: notifyOnce), let value = round.value {
            if round.took < patience || !empty(value) { return value }
        }
        return nil
    }
    private func look(_ place: String, late: @escaping @MainActor () -> Void) async -> Round? {
        let disk = gate(place)
        while !Task.isCancelled {
            let round = rounds[disk] ?? start(place, on: disk), rest = patience - round.age
            let alarm = Task {
                // The time that the Mac sleeps does not count here either.
                try await Task.sleep(for: .seconds(max(0, rest)), clock: .suspending)
                try Task.checkCancellation()
                late()
            }
            await wait(round)
            alarm.cancel()
            if !Task.isCancelled, round.place == place { return round }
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
        round.took = round.age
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
