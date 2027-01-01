import XCTest
@testable import Desk

/// Reads in the background, also from a disk that never answers.
final class DiskReaderTests: XCTestCase {
    /// A disk for the tests. The gate holds every read on the share until it is opened.
    private final class Disk: @unchecked Sendable {
        private let lock = NSLock(), gate = DispatchSemaphore(value: 0)
        private var held = true, now = 0, most = 0, places = [String](), main = false
        var reads: [String] { lock.withLock { places } }
        /// How many reads the share held at the same time.
        var peak: Int { lock.withLock { most } }
        var readOnMain: Bool { lock.withLock { main } }
        func read(_ place: String) -> String? {
            let wait = lock.withLock { () -> Bool in
                places.append(place)
                main = main || Thread.isMainThread
                guard place.hasPrefix("/Volumes/Okul") else { return false }
                now += 1
                most = max(most, now)
                return held
            }
            if wait { gate.wait() }
            return lock.withLock {
                if place.hasPrefix("/Volumes/Okul") { now -= 1 }
                return place.hasSuffix("yok") ? nil : place + " \(places.count)"
            }
        }
        func answer() {
            let waiting = lock.withLock { () -> Int in
                held = false
                return now
            }
            for _ in 0..<waiting { gate.signal() }
        }
        func begun() async { while reads.isEmpty { try? await Task.sleep(for: .milliseconds(5)) } }
    }
    private let share = "/Volumes/Okul/Ders"

    func testACardThatComesBackIntoSightTakesTheReadThatIsOnItsWay() async {
        let disk = Disk(), reader = await DiskReader { disk.read($0) }, share = share
        // Out of sight and back again, five times.
        for _ in 0..<5 {
            let look = Task { await reader.read(share) }
            await disk.begun()
            try? await Task.sleep(for: .milliseconds(10))
            look.cancel()
            let left = await look.value
            XCTAssertNil(left as String??, "A card that is gone does not wait for the disk")
        }
        XCTAssertEqual(disk.reads, [share])
        let back = Task { await reader.read(share) }, other = Task { await reader.read(share) }
        try? await Task.sleep(for: .milliseconds(20))
        disk.answer()
        let found = [await back.value, await other.value]
        XCTAssertEqual(found, [share + " 1", share + " 1"], "Both cards take the one result")
        XCTAssertEqual(disk.reads, [share])
        // What was read before is not kept. The next look reads again.
        let next = await reader.read(share)
        XCTAssertEqual(next, share + " 2")
        XCTAssertFalse(disk.readOnMain)
    }
    /// A slide show that goes on while the share is gone.
    func testTurningPagesOnADeadShareLinesUpNothing() async {
        let disk = Disk(), reader = await DiskReader { disk.read($0) }, share = share
        var looks = [Task<String??, Never>]()
        for page in 0..<20 {
            looks.last?.cancel()
            looks.append(Task { await reader.read(share + "/\(page)") })
            try? await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertEqual(disk.reads, [share + "/0"])
        // Other disks do not wait behind it.
        let here = await reader.read("/Ders"), stick = await reader.read("/Volumes/USB/Ders")
        XCTAssertEqual([here, stick], ["/Ders 2", "/Volumes/USB/Ders 3"])
        disk.answer()
        let last = await looks[19].value
        XCTAssertEqual(last, share + "/19 4", "Only the page that is in sight is read")
        XCTAssertEqual(disk.peak, 1)
    }
    func testNothingToReadIsAnAnswerToo() async {
        let disk = Disk(), reader = await DiskReader { disk.read($0) }
        let found = await reader.read("/yok")
        XCTAssertEqual(found, .some(nil))
    }
    /// The one photo of a card. Nothing else would ask for it again.
    func testWhatWasOutOfReachComesBackWithTheAnswerOfTheDisk() async {
        let disk = Disk(), reader = await DiskReader(patience: 0.1) { disk.read($0) }, share = share, late = await Late()
        let photo = Task { await reader.readWhenBack(share, late: { late.count += 1 }, empty: { $0 == nil }) }
        for _ in 0..<500 where await late.count == 0 { try? await Task.sleep(for: .milliseconds(10)) }
        try? await Task.sleep(for: .milliseconds(300))
        let said = await late.count
        XCTAssertEqual(said, 1)
        XCTAssertEqual(disk.reads, [share], "One read waits and no clock asks again")
        disk.answer()
        let found = await photo.value
        XCTAssertEqual(found, share + " 1")
    }
    /// macOS gives up on a share after a while. The next read finds out whether it is back.
    func testADiskThatLetsGoWithNothingIsAskedAgain() async {
        let tries = Tries(), reader = await DiskReader(patience: 0.05) { _ in tries.next() }
        let late = await Late()
        let found = await reader.readWhenBack("/Volumes/Okul/Kapak.jpg", late: { late.count += 1 }, empty: { $0 == nil })
        let count = await late.count
        XCTAssertEqual(count, 1, "Multiple slow replies belong to the same wait")
        XCTAssertEqual(found, "3", "Held twice, then there")
        XCTAssertEqual(tries.count, 3)
        // A quick no is a no.
        let gone = await reader.readWhenBack("/yok", late: {}, empty: { $0 == nil })
        XCTAssertEqual(gone, .some(nil))
        XCTAssertEqual(tries.count, 4)
    }
    @MainActor private final class Late { var count = 0 }
    private final class Tries: @unchecked Sendable {
        private let lock = NSLock()
        private var number = 0
        var count: Int { lock.withLock { number } }
        func next() -> String? {
            let now = lock.withLock { () -> Int in
                number += 1
                return number
            }
            if now < 3 { Thread.sleep(forTimeInterval: 0.1) }
            return now == 3 ? "3" : nil
        }
    }
}
