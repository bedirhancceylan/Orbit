import Foundation

/// Looks at the files of one card, never twice at the same time. A network share that has gone away
/// can hold a look for minutes and nothing ends it from outside. A second look would only hang
/// beside it, so whoever comes later waits for the first one.
@MainActor final class ShelfLook {
    typealias Reader = @Sendable (_ path: String, _ known: ShelfFacts?, _ atHand: Bool) -> ShelfFacts

    /// What one look has found so far. Its queue writes, the card reads.
    private final class Round: @unchecked Sendable {
        private let lock = NSLock()
        private var facts = [String: ShelfFacts](), path: String?, since = ProcessInfo.processInfo.systemUptime, over = false

        func begin(_ file: String) { lock.withLock { path = file; since = ProcessInfo.processInfo.systemUptime } }
        func end(_ file: String, _ found: ShelfFacts) { lock.withLock { facts[file] = found; path = nil } }
        func finish() { lock.withLock { over = true } }

        var done: Bool { lock.withLock { over } }
        var found: [String: ShelfFacts] { lock.withLock { facts } }
        /// Seconds that the present file has taken. The time that the Mac sleeps does not count.
        var held: TimeInterval { lock.withLock { ProcessInfo.processInfo.systemUptime - since } }
        /// The file that gives no answer cannot be reached. Nobody has looked at the ones behind it.
        func answers(_ files: [String], _ known: [String: ShelfFacts]) -> [String: ShelfFacts] {
            let (found, stuck) = lock.withLock { (facts, path) }
            var all = [String: ShelfFacts]()
            for file in files {
                all[file] = found[file] ?? ShelfFacts.unanswered(file, known: known[file], file == stuck ? .unreachable : .waiting)
            }
            return all
        }
    }
    private let queue = DispatchQueue(label: "Orbit.shelf", qos: .utility)
    private let patience: TimeInterval
    private let reader: Reader
    private var round: Round?

    /// A disk or a server that sleeps needs some seconds to wake up. After that it counts as out of reach.
    init(patience: TimeInterval = 10, reader: @escaping Reader = { ShelfFacts.read($0, known: $1, atHand: $2) }) {
        self.patience = patience
        self.reader = reader
    }

    /// What is known about the files now. Not complete while a look still hangs. The person has just put
    /// the `given` files there, so their first look needs nobody at the card.
    func facts(_ files: [String], known: [String: ShelfFacts], atHand: Bool, given: Set<String> = []) async -> (facts: [String: ShelfFacts], complete: Bool) {
        var known = known
        // A look that runs may have begun before the person came. It ends first, then this one goes on from there.
        while let round {
            await settle(round)
            guard round.done, !Task.isCancelled else { return (round.answers(files, known), false) }
            known.merge(round.found) { $1 }
            if self.round === round { self.round = nil }
        }
        let round = Round(), before = known, reader = reader
        self.round = round
        queue.async {
            for file in Self.order(files, before) {
                round.begin(file)
                round.end(file, reader(file, before[file], atHand || given.contains(file) && before[file]?.opened == nil))
            }
            round.finish()
        }
        await settle(round)
        guard round.done else { return (round.answers(files, known), false) }
        if self.round === round { self.round = nil }
        return (round.found, true)
    }
    /// Until the look is over, hangs or nobody asks any more.
    private func settle(_ round: Round) async {
        var pause = 2
        while !round.done, round.held < patience, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(pause))
            pause = min(pause * 2, 250)
        }
    }
    /// Files on this Mac come first. Behind a share that hangs they would get no answer.
    nonisolated static func order(_ files: [String], _ known: [String: ShelfFacts]) -> [String] {
        func rank(_ file: String) -> Int { known[file]?.state == .unreachable ? 2 : file.hasPrefix("/Volumes/") ? 1 : 0 }
        return (0...2).flatMap { place in files.filter { rank($0) == place } }
    }
}
