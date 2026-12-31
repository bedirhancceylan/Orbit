import Foundation

enum WorkShortcut {
    static func limit(home: Bool) -> Int { home ? 6 : 12 }
    static func allowed(_ name: String, count: Int, home: Bool) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !name.contains(where: \.isNewline) && count < limit(home: home)
    }

    // The list is read only after the user confirms the named shortcut. A
    // missing or ambiguous name never falls through to running by name.
    static func identifier(for name: String, in listing: String) -> UUID? {
        var ids = [UUID]()
        for line in listing.split(whereSeparator: \.isNewline) {
            let text = String(line)
            guard text.hasSuffix(")"), let tail = text.range(of: " (", options: .backwards) else { return nil }
            let raw = String(text[tail.upperBound...].dropLast())
            guard let id = UUID(uuidString: raw) else { return nil }
            if text[..<tail.lowerBound] == name { ids.append(id) }
        }
        return ids.count == 1 ? ids.first : nil
    }

    static func find(_ name: String) async -> UUID? {
        await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["list", "--show-identifiers"]
            process.standardInput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            let pipe = Pipe()
            process.standardOutput = pipe
            do { try process.run() } catch { return nil }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 12) {
                if process.isRunning { process.terminate() }
            }
            let output = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0, let list = String(data: output, encoding: .utf8) else { return nil }
            return identifier(for: name, in: list)
        }.value
    }

    static func run(_ id: UUID) async -> Bool {
        guard !Task.isCancelled else { return false }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["run", id.uuidString]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        return await withCheckedContinuation { done in
            process.terminationHandler = { task in done.resume(returning: task.terminationStatus == 0) }
            do { try process.run() } catch { done.resume(returning: false) }
        }
    }
}

/// From the click on a tile to the answer of the shortcut. A click only asks.
/// Nothing is looked up or run before the separate press on Run.
struct WorkShortcutRun: Equatable {
    struct Answer: Equatable {
        let name: String
        let good: Bool
    }
    /// Waits for the press on Run.
    private(set) var asked: String?
    private(set) var running: String?
    private(set) var answer: Answer?

    mutating func ask(_ name: String) {
        guard running == nil else { return }
        asked = name
        answer = nil
    }
    mutating func cancel() { asked = nil }
    mutating func confirm() {
        guard running == nil, let name = asked else { return }
        asked = nil
        answer = nil
        running = name
    }
    mutating func finish(_ name: String, good: Bool) {
        guard running == name else { return }
        running = nil
        answer = Answer(name: name, good: good)
    }
    /// The message on top has gone, and the mark on the tile goes with it.
    mutating func settle() { answer = nil }
    /// Lock, sleep and a card that leaves the screen.
    mutating func clear() { self = .init() }
}
