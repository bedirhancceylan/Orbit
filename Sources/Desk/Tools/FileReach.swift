import Foundation

/// Asks a disk about a file, never on the main thread. A network share that has gone away can hold
/// a question for minutes, and on the main thread the whole desk would stand still with it. A disk
/// gets one question at a time, so pressing again never lines up more of them.
@MainActor final class FileReach {
    enum Answer: Sendable {
        case yes, no
        /// The disk gave no answer in time. A late one is not used, because nobody waits for it any more.
        case silent
    }
    typealias Check = @Sendable (_ path: String) -> Bool

    static let shared = FileReach()
    nonisolated static let exists: Check = { FileManager.default.fileExists(atPath: $0) }
    nonisolated static let readable: Check = { FileManager.default.isReadableFile(atPath: $0) }

    private final class Question: @unchecked Sendable {
        private let lock = NSLock(), began = ProcessInfo.processInfo.systemUptime
        private var found: Bool?
        var answer: Bool? { lock.withLock { found } }
        /// The time that the Mac sleeps does not count.
        var held: TimeInterval { ProcessInfo.processInfo.systemUptime - began }
        func take(_ answer: Bool) { lock.withLock { found = answer } }
    }
    private let queue = DispatchQueue(label: "Orbit.reach", qos: .userInitiated, attributes: .concurrent)
    private let patience: TimeInterval, hint: TimeInterval
    private let first: Check
    private var questions = [String: Question]()
    private var pressed = Set<String>()

    /// A disk that sleeps needs some seconds to wake up. `first` runs before each check, for the tests.
    init(patience: TimeInterval = 10, hint: TimeInterval = 1, first: @escaping Check = { _ in true }) {
        self.patience = patience
        self.hint = hint
        self.first = first
    }

    /// One press on a file of a card. The same press again does nothing until this one has its answer.
    /// `slow` comes once when the disk takes long enough to say so. Neither of them comes for a card that
    /// is not `shown` any more, because nobody expects a file to open from it.
    func press(_ path: String, on card: UUID, shown: @escaping @MainActor () -> Bool = { true }, _ check: @escaping Check = FileReach.exists,
               slow: @escaping @MainActor () -> Void = {}, then: @escaping @MainActor (Answer) -> Void) {
        let key = card.uuidString + path
        guard pressed.insert(key).inserted else { return }
        Task {
            let wait = Task {
                try await Task.sleep(for: .seconds(hint))
                try Task.checkCancellation()
                if shown() { slow() }
            }
            let answer = await ask(path, check)
            wait.cancel()
            pressed.remove(key)
            if shown() { then(answer) }
        }
    }
    func ask(_ path: String, _ check: @escaping Check) async -> Answer {
        let disk = Self.disk(path)
        // A question that hangs is joined. Behind it nobody would get an answer either.
        while let before = questions[disk] {
            await settle(before)
            guard before.answer != nil, !Task.isCancelled else { return .silent }
            if questions[disk] === before { questions[disk] = nil }
        }
        let question = Question(), first = first
        questions[disk] = question
        queue.async { question.take(first(path) && check(path)) }
        await settle(question)
        guard let answer = question.answer else { return .silent }
        if questions[disk] === question { questions[disk] = nil }
        return answer ? .yes : .no
    }
    private func settle(_ question: Question) async {
        await Self.settle(patience, done: { question.answer != nil }, held: { question.held })
    }

    /// Until something is done, hangs or nobody asks any more.
    static func settle(_ patience: TimeInterval, done: () -> Bool, held: () -> TimeInterval) async {
        var pause = 2
        while !done(), held() < patience, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(pause))
            pause = min(pause * 2, 250)
        }
    }
    /// A share is one disk. Everything else stands for itself, so it never waits behind a share.
    nonisolated static func disk(_ path: String) -> String {
        let parts = path.split(separator: "/", maxSplits: 3)
        return parts.count > 2 && parts[0] == "Volumes" ? "/Volumes/" + parts[1] : path
    }
}
