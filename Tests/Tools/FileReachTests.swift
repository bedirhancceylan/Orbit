import XCTest
@testable import Desk

/// A press on a file whose disk may never answer.
final class FileReachTests: XCTestCase {
    /// A disk for the tests. The gate holds everything on the share until it is opened.
    private final class Disk: @unchecked Sendable {
        private let lock = NSLock(), gate = DispatchSemaphore(value: 0)
        private var held = true, files = [String](), main = false
        var calls: [String] { lock.withLock { files } }
        var askedOnMain: Bool { lock.withLock { main } }
        func read(_ path: String) -> Bool {
            let wait = lock.withLock { () -> Bool in
                files.append(path)
                main = main || Thread.isMainThread
                return held && path.hasPrefix("/Volumes/Okul/")
            }
            if wait { gate.wait() }
            return !path.hasSuffix("yok.pdf")
        }
        func answer() {
            lock.withLock { held = false }
            gate.signal()
        }
    }
    @MainActor private final class Log {
        var answers = [FileReach.Answer](), slow = 0, shown = true
        func leave() { shown = false }
        func wait(for count: Int) async {
            for _ in 0..<500 where answers.count < count { try? await Task.sleep(for: .milliseconds(10)) }
        }
    }
    private let share = "/Volumes/Okul/Rapor.pdf", card = UUID()

    func testADiskIsNeverAskedOnTheMainThread() async {
        let disk = Disk(), reach = await FileReach(patience: 5, hint: 5), log = await Log(), card = card
        for path in ["/Ders/a.pdf", "/Ders/yok.pdf"] {
            await reach.press(path, on: card, { disk.read($0) }, slow: { log.slow += 1 }, then: { log.answers.append($0) })
        }
        await log.wait(for: 2)
        let answers = await log.answers, slow = await log.slow
        XCTAssertEqual(Set(answers), [.yes, .no])
        XCTAssertEqual(slow, 0, "A healthy disk has no message")
        XCTAssertFalse(disk.askedOnMain)
    }
    func testAShareThatIsGoneIsSaidAndPressingAgainAsksNothing() async {
        let disk = Disk(), reach = await FileReach(patience: 0.2, hint: 0.05), log = await Log(), card = card, share = share
        // Three presses while the first one waits.
        for _ in 0..<3 {
            await reach.press(share, on: card, { disk.read($0) }, slow: { log.slow += 1 }, then: { log.answers.append($0) })
        }
        await log.wait(for: 1)
        var answers = await log.answers
        let slow = await log.slow
        XCTAssertEqual(answers, [.silent])
        XCTAssertEqual(slow, 1)
        // Later presses say it again, also for another file there and from another card.
        for path in [share, "/Volumes/Okul/Kapak.pdf"] {
            let again = await reach.ask(path) { disk.read($0) }
            XCTAssertEqual(again, .silent)
        }
        XCTAssertEqual(disk.calls, [share])
        // Files elsewhere do not wait behind it.
        let here = await reach.ask("/Ders/a.pdf") { disk.read($0) }, other = await reach.ask("/Volumes/USB/a.pdf") { disk.read($0) }
        XCTAssertEqual([here, other], [.yes, .yes])
        // The share is back. The late answer opens nothing, the next press does.
        disk.answer()
        try? await Task.sleep(for: .milliseconds(100))
        answers = await log.answers
        XCTAssertEqual(answers, [.silent])
        let back = await reach.ask(share) { disk.read($0) }
        XCTAssertEqual(back, .yes)
    }
    func testADiskThatOnlySleptStillOpensTheFile() async {
        let disk = Disk(), reach = await FileReach(patience: 30, hint: 0.02), log = await Log(), card = card, share = share
        await reach.press(share, on: card, { disk.read($0) }, slow: { log.slow += 1 }, then: { log.answers.append($0) })
        for _ in 0..<500 where await log.slow == 0 { try? await Task.sleep(for: .milliseconds(10)) }
        disk.answer()
        await log.wait(for: 1)
        let answers = await log.answers, slow = await log.slow
        XCTAssertEqual(answers, [.yes])
        XCTAssertEqual(slow, 1)
    }
    /// The card was taken off the desk while its disk was silent.
    func testALateAnswerDoesNothingForACardThatIsGone() async {
        let disk = Disk(), reach = await FileReach(patience: 30, hint: 0.1), log = await Log(), card = card, share = share
        await reach.press(share, on: card, shown: { log.shown }, { disk.read($0) }, slow: { log.slow += 1 }, then: { log.answers.append($0) })
        await log.leave()
        try? await Task.sleep(for: .milliseconds(200))
        disk.answer()
        // The same file from a card that is still there, as a sign that the first answer has come.
        await reach.press(share, on: UUID(), { disk.read($0) }, then: { log.answers.append($0) })
        await log.wait(for: 1)
        try? await Task.sleep(for: .milliseconds(50))
        let answers = await log.answers, slow = await log.slow
        XCTAssertEqual(answers, [.yes], "Only the card that is there")
        XCTAssertEqual(slow, 0)
    }
    func testAShareIsOneDisk() {
        XCTAssertEqual(FileReach.disk("/Volumes/Okul/a/b.pdf"), FileReach.disk("/Volumes/Okul/c.pdf"))
        XCTAssertNotEqual(FileReach.disk("/Volumes/Okul/c.pdf"), FileReach.disk("/Volumes/USB/c.pdf"))
        XCTAssertEqual(FileReach.disk("/Ders/a.pdf"), "/Ders/a.pdf")
        XCTAssertEqual(FileReach.disk("/Volumes/Okul"), "/Volumes/Okul")
    }
}
