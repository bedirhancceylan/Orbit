import XCTest
@testable import Desk

final class StarFieldTests: XCTestCase {
    func testStarsKeepTheirDistance() {
        let sky = StarField.night
        XCTAssertEqual([sky.small.count, sky.medium.count, sky.bright.count], [96, 24, 7])
        let stars = sky.all, large = sky.bright + sky.medium
        for (i, star) in stars.enumerated() {
            XCTAssertGreaterThanOrEqual(StarField.depth(star.x, star.y), 8, "No star is cut by the edge of the card")
            for other in stars[(i + 1)...] { XCTAssertGreaterThanOrEqual(hypot(star.x - other.x, star.y - other.y), 7) }
        }
        for (i, star) in large.enumerated() {
            for other in large[(i + 1)...] { XCTAssertGreaterThanOrEqual(hypot(star.x - other.x, star.y - other.y), 22) }
        }
        XCTAssertEqual(StarField().all, stars, "The sky is the same at every start")
    }

    /// The seven bright ones lead. All others follow by their light, and none is left out.
    func testTheBrightestStarsComeOutFirst() {
        let sky = StarField.night, light = sky.calm.map(\.light)
        XCTAssertEqual(light, light.sorted(by: >))
        XCTAssertEqual(sky.calm.count, sky.small.count + sky.medium.count)
        XCTAssertTrue((sky.small + sky.medium).allSatisfy { sky.calm.contains($0) })
        XCTAssertTrue(sky.bright.allSatisfy { $0.light > light[0] })
    }

    func testDepthFollowsTheRoundedCard() {
        XCTAssertEqual(StarField.depth(160, 0), 0, accuracy: 0.001)
        XCTAssertEqual(StarField.depth(160, 84), 84, accuracy: 0.001)
        XCTAssertLessThan(StarField.depth(2, 2), 0)
        XCTAssertGreaterThan(StarField.depth(20, 20), 8)
    }

    func testOnlyBrightStarsGlimmer() {
        for star in StarField.night.bright {
            XCTAssertTrue((5...9).contains(star.period))
            for time in 0..<40 { XCTAssertTrue((0.649...1.001).contains(star.glimmer(at: Double(time) / 3))) }
        }
        XCTAssertTrue((StarField.night.small + StarField.night.medium).allSatisfy { $0.glimmer(at: 3) == $0.light })
    }

    func testShootingStarRests() {
        var flight = StarFlight()
        XCTAssertNil(flight.progress(at: 0))
        XCTAssertTrue(flight.begin(at: 10))
        XCTAssertEqual(flight.progress(at: 10.55) ?? 0, 0.5, accuracy: 0.001)
        XCTAssertNil(flight.progress(at: 11.2))
        XCTAssertFalse(flight.begin(at: 17.9))
        XCTAssertTrue(flight.begin(at: 18))
    }
}

final class SimpleClockTests: XCTestCase {
    func testDayPeriodStandsBesideTheDigits() {
        XCTAssertEqual(ClockDigits("19:11"), reading("19:11"))
        XCTAssertEqual(ClockDigits("7:11 PM"), reading("7:11", after: "PM"))
        XCTAssertEqual(ClockDigits("ÖS 7:11"), reading("7:11", before: "ÖS"))
        XCTAssertEqual(ClockDigits("—").digits, "—")
    }
    private func reading(_ digits: String, before: String? = nil, after: String? = nil) -> ClockDigits {
        var value = ClockDigits(digits)
        value.before = before
        value.after = after
        return value
    }

    func testSizeNeverDependsOnTheHour() {
        for index in 0..<16 {
            XCTAssertLessThan(ClockTypeChoice.size(index, twelveHour: true), ClockTypeChoice.size(index, twelveHour: false))
        }
        XCTAssertEqual(ClockTypeChoice.size(0, twelveHour: false), 101)
        XCTAssertEqual(ClockTypeChoice.size(0, twelveHour: true), 92)
    }

    func testArrowsStayInTheGrid() {
        XCTAssertEqual(ClockTypeChoice.moved(0, .left), 0)
        XCTAssertEqual(ClockTypeChoice.moved(3, .right), 3)
        XCTAssertEqual(ClockTypeChoice.moved(3, .down), 7)
        XCTAssertEqual(ClockTypeChoice.moved(2, .up), 2)
        XCTAssertEqual(ClockTypeChoice.moved(15, .down), 15)
        XCTAssertEqual(ClockTypeChoice.moved(6, .left), 5)
        XCTAssertEqual(Set((0..<16).map(ClockTypeChoice.title)).count, 16)
    }
}
