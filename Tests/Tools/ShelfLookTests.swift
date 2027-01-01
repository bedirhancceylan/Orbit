import XCTest
@testable import Desk

/// One look at a time, also when the disk of a file never answers.
final class ShelfLookTests: XCTestCase {
    /// A disk for the tests. The gate holds every file on the share until somebody opens it.
    private final class Disk: @unchecked Sendable {
        private let lock = NSLock(), gate = DispatchSemaphore(value: 0)
        private var held = true, now = 0, most = 0, files = [String]()
        var calls: [String] { lock.withLock { files } }
        /// How many looks went on at the same time.
        var peak: Int { lock.withLock { most } }

        func read(_ path: String, _ known: ShelfFacts?, _ atHand: Bool) -> ShelfFacts {
            let wait = lock.withLock { () -> Bool in
                files.append(path)
                now += 1
                most = max(most, now)
                return held && path.hasPrefix("/Volumes/Okul/")
            }
            if wait { gate.wait() }
            lock.withLock { now -= 1 }
            return ShelfFacts(state: atHand ? .read : .waiting, ending: "pdf", size: 5, inside: .known(["pdf"]), opened: atHand ? 7 : known?.opened)
        }
        func answer() {
            lock.withLock { held = false }
            gate.signal()
        }
    }
    private let share = "/Volumes/Okul/Rapor.pdf", behind = "/Volumes/Okul/Kapak.pdf", here = "/Ders/Ek.pdf"

    func testALookThatHangsIsJoinedAndNeverDoubled() async {
        let disk = Disk(), files = [share, behind, here]
        let look = await ShelfLook(patience: 0.1) { disk.read($0, $1, $2) }
        let known = [share: ShelfFacts(state: .read, ending: "pdf", size: 5, opened: 7)]
        let first = await look.facts(files, known: known, atHand: false)
        XCTAssertFalse(first.complete)
        XCTAssertEqual(first.facts[share]?.state, .unreachable)
        XCTAssertNil(first.facts[share]?.size, "An old size is not the size of now")
        XCTAssertEqual(first.facts[share]?.opened, 7, "When it comes back it is still the same file")
        XCTAssertEqual(first.facts[behind]?.state, .waiting)
        XCTAssertEqual(first.facts[here]?.size, 5, "Files on this Mac do not wait behind it")
        // The pointer comes, goes and comes again, and another file is dropped.
        for _ in 0..<4 {
            let later = await look.facts(files + ["/Ders/Yeni.pdf"], known: first.facts, atHand: true, given: ["/Ders/Yeni.pdf"])
            XCTAssertFalse(later.complete)
            XCTAssertEqual(later.facts[share]?.state, .unreachable)
            XCTAssertEqual(later.facts["/Ders/Yeni.pdf"]?.state, .waiting)
        }
        XCTAssertEqual(disk.calls, [here, share])
        disk.answer()
        var last = first
        for _ in 0..<200 where !last.complete {
            last = await look.facts(files, known: last.facts, atHand: true)
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(last.complete)
        XCTAssertEqual(files.map { last.facts[$0]?.state }, [.read, .read, .read])
        XCTAssertEqual(disk.peak, 1)
        // The first look and the last one. None of the four in between waited in a line.
        XCTAssertLessThan(disk.calls.filter { $0 == share }.count, 5)
    }
    func testALookThatNobodyWaitsForAnyMoreIsJoinedToo() async {
        let disk = Disk(), share = share
        let look = await ShelfLook(patience: 60) { disk.read($0, $1, $2) }
        let gone = Task { await look.facts([share], known: [:], atHand: false) }
        while disk.calls.isEmpty { try? await Task.sleep(for: .milliseconds(5)) }
        gone.cancel()
        let left = await gone.value
        XCTAssertFalse(left.complete)
        let next = Task { await look.facts([share], known: [:], atHand: true) }
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(disk.calls.count, 1)
        disk.answer()
        let found = await next.value
        XCTAssertTrue(found.complete)
        XCTAssertEqual(found.facts[share]?.state, .read, "The first look knew of no person, the second one does")
        XCTAssertEqual(disk.peak, 1)
    }
    func testADroppedFileIsCheckedAtOnce() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        func file(_ name: String, _ text: String) throws -> String {
            let url = root.appendingPathComponent(name)
            try Data(text.utf8).write(to: url)
            return url.path
        }
        let old = try file("Eski.pdf", "%PDF-1.7\n"), new = try file("Yeni.pdf", "%PDF-1.7\n"), look = await ShelfLook()
        let first = await look.facts([old, new], known: [:], atHand: false, given: [new])
        XCTAssertTrue(first.complete)
        XCTAssertEqual([old, new].map { first.facts[$0]?.state }, [.waiting, .read])
        // Another file under its name was not dropped.
        XCTAssertEqual(rename(try file("Başka.pdf", "%PDF-1.7\nbaşka"), new), 0)
        let second = await look.facts([old, new], known: first.facts, atHand: false, given: [new])
        XCTAssertEqual([old, new].map { second.facts[$0]?.state }, [.waiting, .replaced])
    }
    func testFilesThatAnswerComeFirst() {
        let known = ["/Volumes/A/1": ShelfFacts(state: .unreachable, ending: "")]
        XCTAssertEqual(ShelfLook.order(["/Volumes/A/1", "/Volumes/B/2", "/Ders/3", "/Volumes/A/4", "/Ders/5"], known),
                       ["/Ders/3", "/Ders/5", "/Volumes/B/2", "/Volumes/A/4", "/Volumes/A/1"])
        XCTAssertTrue([ETIMEDOUT, EHOSTDOWN, ENOTCONN, ESTALE].allSatisfy(ShelfFacts.isGone))
        XCTAssertFalse([ENOENT, EACCES, EPERM, EIO].contains(where: ShelfFacts.isGone))
    }
}
