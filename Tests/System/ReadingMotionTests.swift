import XCTest
@testable import Desk

final class ReadingMotionTests: XCTestCase {
    func testEdgeRevealsOnlyTheNewestConfirmedSegmentWithoutOvershoot() {
        let edge = ReadingEdge(now: 17, previous: 15)
        XCTAssertEqual(edge.time(at: -1), 15)
        XCTAssertEqual(edge.time(at: 99), 17)
        XCTAssertEqual(edge.time(at: .nan), 17)
        XCTAssertEqual(edge.reveal(0, from: 92, at: 15), 92)
        XCTAssertEqual(edge.reveal(0, from: 92, at: 16), 46)
        XCTAssertEqual(edge.reveal(0, from: 92, at: 17), 0)
        XCTAssertEqual(edge.reveal(92, from: 0, at: 18), 92)
        XCTAssertEqual(edge.reveal(92, from: nil, at: 15), 92)
        XCTAssertNil(ReadingEdge(now: 15, previous: 15).previous)
        XCTAssertNil(ReadingEdge(now: 15, previous: 16).previous)
    }

    func testHistoryBreaksAtMissingSensorSleepAndClockReset() {
        var history = SensorTimeline()
        XCTAssertNil(history.edge(for: "CPU").previous)
        history.append(["CPU": 0.0], at: 7)
        XCTAssertNil(history.edge(for: "CPU").previous)
        history.append(["CPU": 1], at: 8)
        XCTAssertEqual(history.edge(for: "CPU").previous, 7)
        history.append(["CPU": 0.0], at: 9)
        XCTAssertEqual(history.edge(for: "CPU").previous, 8)
        XCTAssertEqual(history.runs("CPU").first?.compactMap { $0.values["CPU"] }, [0, 1, 0])
        history.append(["temperature": 25], at: 10)
        XCTAssertNil(history.edge(for: "CPU").previous)
        history.append(["CPU": 0.8], at: 11)
        XCTAssertNil(history.edge(for: "CPU").previous)
        history.interrupt()
        history.append(["CPU": 1], at: 12)
        XCTAssertNil(history.edge(for: "CPU").previous)
        history.append(["CPU": 0.5], at: 16)
        XCTAssertNil(history.edge(for: "CPU").previous)
        history.append(["CPU": 0.5], at: 3)
        XCTAssertNil(history.edge(for: "CPU").previous)
        XCTAssertEqual(history.points.count, 1)
    }

    func testTrafficStaysStillWhileIdleAndNeverJoinsAfterReconnect() {
        typealias Frame = NetworkTrafficFrame
        func sample(_ end: Double, _ down: Double) -> Frame.Reading {
            .init(end: end, span: 1, down: down, up: 0)
        }
        let quiet = [sample(1, 0), sample(2, 0)]
        let crossing = [sample(2, 0), sample(3, 8)]
        let settling = crossing + [sample(4, 0)]
        XCTAssertNil(Frame(samples: quiet, now: 2, status: .quiet).historyEdge.previous)
        XCTAssertEqual(Frame(samples: crossing, now: 3, status: .active).historyEdge.previous, 2)
        XCTAssertEqual(Frame(samples: settling, now: 4, status: .quiet).historyEdge.previous, 3)
        for state: Frame.Status in [.disconnected, .warming, .unavailable] {
            XCTAssertNil(Frame(samples: crossing, now: 3, status: state).historyEdge.previous)
        }
        let resumed = Frame(samples: crossing + [sample(6, 3)], now: 6, status: .active)
        XCTAssertNil(resumed.historyEdge.previous)
        XCTAssertEqual(resumed.runs.count, 2)
        XCTAssertEqual(resumed.samples.map(\.down), [0, 8, 3])
    }

    @MainActor func testBatteryHasAtMostOnePartiallyFilledCell() {
        for step in 0...200 {
            let level = Double(step) / 200
            let cells = (0..<20).map { BatteryCells.fraction(at: $0, level: level) }
            XCTAssertLessThanOrEqual(cells.filter { $0 > 0 && $0 < 1 }.count, 1)
            XCTAssertEqual(cells.reduce(0, +), level * 20, accuracy: 0.000_000_1)
        }
    }

    @MainActor func testClockOnlySweepsOneForwardSecond() {
        XCTAssertTrue(PersonalTick.advances(from: 59, to: 60))
        XCTAssertTrue(PersonalTick.advances(from: 86399, to: 86400))
        XCTAssertFalse(PersonalTick.advances(from: nil, to: 4))
        XCTAssertFalse(PersonalTick.advances(from: 800, to: 740))
        XCTAssertFalse(PersonalTick.advances(from: 1, to: 60))
        XCTAssertFalse(PersonalTick.advances(from: 1, to: 1))
    }

    func testShuttleUsesLeaveTimeNotDepartureOrVehiclePosition() {
        let instant = CampusPlan.exampleMoment
        let window = CampusPlan.example.window(at: instant)
        XCTAssertEqual(window.departureProgress(at: instant) ?? -1, 0.8, accuracy: 0.0001)
        XCTAssertEqual(window.departureProgress(at: instant.addingTimeInterval(720)), 1)
        XCTAssertNil(window.departureProgress(at: instant.addingTimeInterval(-3600)))
        XCTAssertNil(CampusPlan.Window(state: .expired).departureProgress(at: instant))
    }
}
