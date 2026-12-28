import XCTest
import Engine
@testable import Desk

final class CountdownTests: XCTestCase {
    let t = Date(timeIntervalSince1970: 1000000)
    func testAllPresetsAndNinety() {
        for m in Countdown.presets + [90, 120] {
            var c = Countdown()
            c.start(minutes: m, at: t)
            XCTAssertTrue(c.running)
            XCTAssertEqual(c.display(at: t), "\(m):00")
            XCTAssertEqual(c.display(at: t+1.05), "\(m-1):59")
            XCTAssertEqual(c.fraction(at: t + Double(m*30)), 0.5)
            XCTAssertEqual(c.display(at: t + Double(m*60) - 0.001), "0:01")
        }
        XCTAssertEqual(Countdown(minutes: -11).minutes, 1)
        XCTAssertEqual(Countdown(minutes: 999).minutes, 120)
    }
    func testPauseAndConfiguration() throws {
        var c = Countdown(minutes: 90)
        c.toggle(at: t)
        c.toggle(at: t+1.25)
        c.configure(minutes: 2)
        XCTAssertEqual(c.remaining(at: t+9000), 5398.75)
        XCTAssertEqual(c.activeMinutes, 90)
        c = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(c))
        c.toggle(at: t+9000)
        XCTAssertEqual(c.remaining(at: t+9010), 5388.75)
        c.reset()
        XCTAssertEqual(c.display(at: t+9020), "2:00")
    }
    func testResumeAndLateAlarm() throws {
        var c = Countdown(minutes: 90)
        c.toggle(at: t)
        let data = try JSONEncoder().encode(c)
        var restored = try JSONDecoder().decode(Countdown.self, from: data)
        restored.update(at: t+1800, restoring: true)
        XCTAssertEqual(restored.display(at: t+1800), "60:00")
        restored.update(at: t+5415, restoring: true)
        XCTAssertTrue(restored.ringing)
        restored.update(at: t+5416, restoring: true)
        XCTAssertEqual(restored.phase, .finished)
        c.update(at: t+5461)
        XCTAssertEqual(c.phase, .finished)
    }
    func testAlarmsAndIndependentCounters() {
        for ring in RingLength.allCases {
            var a = Countdown(minutes: 1)
            var b = Countdown(minutes: 3)
            a.length = ring
            a.toggle(at: t); b.toggle(at: t)
            a.update(at: t+60)
            XCTAssertTrue(a.ringing)
            XCTAssertEqual(b.display(at: t+60), "2:00")
            if let seconds = ring.seconds {
                a.update(at: t+60+seconds-0.1)
                XCTAssertTrue(a.ringing)
                a.update(at: t+60+seconds)
                XCTAssertEqual(a.phase, .finished)
            } else {
                a.update(at: t+999)
                XCTAssertTrue(a.ringing)
                a.toggle(at: t+999)
                XCTAssertEqual(a.phase, .finished)
            }
        }
    }
    func testOffAndReset() {
        var c = Countdown(minutes: 1)
        c.tone = .silent; c.length = .continuous
        c.toggle(at: t)
        c.update(at: t+60); c.update(at: t+63)
        XCTAssertEqual(c.phase, .finished)
        c.start(minutes: 5, at: t+70)
        XCTAssertEqual(c.display(at: t+71), "4:59")
    }
    func testLayoutRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = LayoutFile(url: dir.appendingPathComponent("data.json"))
        var a = Record(kind: .timer)
        a.origin = .init(x: -522, y: 820); a.label = "Ders"; a.compact = true
        a.timer.length = .thirty; a.timer.tone = .submarine; a.timer.start(minutes: 90, at: t)
        try file.save([a, Record(kind: .timer)])
        let result = try file.read()
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result[0].timer, a.timer)
        XCTAssertEqual(result[0].timer.display(at: t+60), "89:00")
        XCTAssertEqual(result[0].origin, a.origin)
        XCTAssertTrue(result[0].compact)
        XCTAssertNotEqual(result[1].id, a.id)
        XCTAssertThrowsError(try file.save([a,a]))
        XCTAssertEqual(try file.read().count,2)
        let corrupt=try JSONEncoder().encode(LayoutFile.Archive(items:[a,a],preferences:nil,board:OrbitBoard([a,a]),focus:FocusArchive()))
        try corrupt.write(to:file.url)
        XCTAssertThrowsError(try file.read())
    }
    func testMultiDisplayClamp() {
        let frame = CGRect(x: -1000, y: 50, width: 1000, height: 700)
        XCTAssertEqual(constrained(.init(x: -20, y: -50), size: CGSize(width: 300, height: 130), to: frame), .init(x: -300, y: 50))
    }
}
