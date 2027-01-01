import SwiftUI
import XCTest
@testable import Desk

final class RiverSceneTests: XCTestCase {
    private func day(_ stamp: String, zone: String = "UTC", place: ForecastPlace? = nil) throws -> PersonalDateModel {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: stamp))
        return PersonalDateModel(date: date, preview: false, options: ["pZone": zone], place: place, english: false)
    }

    func testEachHourHasAVisitor() {
        let sequence = (0..<24).map { RiverLight(hour: $0, minute: 0).visitor }
        XCTAssertEqual(Set(sequence).count, 24)
        XCTAssertEqual(sequence[9], .stag)
        XCTAssertEqual(sequence[11], .lions)
        XCTAssertEqual(sequence[12], .hippo)
        XCTAssertEqual(sequence[20], .eagleOwl)
        XCTAssertEqual(sequence[0], .crocodile)
        XCTAssertEqual(sequence[3], .owl)
    }

    func testLocalHourSelectsTheVisitorAndTheFallbackLight() throws {
        let utc = try day("2026-12-30T06:00:00Z")
        let morning = try day("2026-12-30T06:00:00Z", zone: "Europe/Istanbul")
        let evening = try day("2026-12-30T06:00:00Z", zone: "America/New_York")
        XCTAssertEqual(utc.riverLight.visitor, .crane)
        XCTAssertEqual(morning.riverLight.visitor, .stag)
        XCTAssertEqual(morning.riverLight.daylight, 1)
        XCTAssertEqual(evening.riverLight.visitor, .lynx)
        XCTAssertEqual(evening.riverLight.daylight, 0)
        XCTAssertLessThan(morning.riverLight.lightX, 126)
        let after = RiverLight(hour: 15, minute: 0)
        XCTAssertGreaterThan(after.lightX, 126)
        XCTAssertEqual(after.shadow, -morning.riverLight.shadow, accuracy: 0.0001)
    }

    func testDayLengthAndLocationAreIndependent() throws {
        let stamp = "2026-12-30T09:00:00Z"
        let day = try day(stamp)
        let night = try self.day(stamp, place: ForecastPlace(name: "", latitude: 0, longitude: -162))
        XCTAssertEqual(day.riverLight.visitor, night.riverLight.visitor)
        XCTAssertEqual(night.riverLight.daylight, 0)
        XCTAssertEqual(day.progress, night.progress)
        XCTAssertEqual(day.elapsedDay, night.elapsedDay)
        XCTAssertEqual(day.remainingText, night.remainingText)
        XCTAssertEqual(try self.day(stamp, place: ForecastPlace(name: "", latitude: 92, longitude: 22)).riverLight, day.riverLight)
    }

    func testNoSunriseAndPolarDay() throws {
        let north = ForecastPlace(name: "", latitude: 89, longitude: 15)
        let summer = try day("2026-06-21T00:00:00Z", place: north)
        let winter = try day("2026-12-21T12:00:00Z", place: north)
        XCTAssertEqual(summer.riverLight.daylight, 1)
        XCTAssertEqual(winter.riverLight.daylight, 0)
        XCTAssertTrue(summer.riverLight.lightY.isFinite)
        XCTAssertTrue(winter.riverLight.lightY.isFinite)
    }

    func testDaylightSavingAndMidnight() throws {
        let spring = try day("2026-03-08T13:00:00Z", zone: "America/New_York")
        let fall = try day("2026-11-01T14:00:00Z", zone: "America/New_York")
        XCTAssertEqual(spring.riverLight.visitor, .stag)
        XCTAssertEqual(fall.riverLight.visitor, .stag)
        XCTAssertEqual(spring.progress, 8.0 / 23, accuracy: 0.0001)
        XCTAssertEqual(fall.progress, 10.0 / 25, accuracy: 0.0001)
        XCTAssertEqual(try day("2026-12-31T23:59:59Z").percent, 99)
        XCTAssertEqual(try day("2027-01-01T00:00:00Z").percent, 0)
    }

    func testPreviewIsStableAndNeverUsesAProfileLocation() {
        let model = PersonalDateModel(date: .distantPast, preview: true, options: [:],
                                      place: ForecastPlace(name: "", latitude: 0, longitude: -162))
        XCTAssertEqual(model.riverLight, RiverLight(hour: 9, minute: 20))
    }

    func testACoveredDayCardGetsNoMinutes() {
        let start = Date(timeIntervalSince1970: 1_798_609_177)
        XCTAssertEqual(Array(DayMinutes(running: false).entries(from: start, mode: .normal)), [start])
        let minutes = Array(DayMinutes(running: true).entries(from: start, mode: .normal).prefix(3)).map(\.timeIntervalSince1970)
        XCTAssertEqual(minutes, [1_798_609_140, 1_798_609_200, 1_798_609_260])
    }

    func testHourAndSolarChangesAcrossMidnight() throws {
        let sequence: [RiverLight.Visitor] = (0..<24).map { RiverLight.visit(hour: $0, dark: true) }
        XCTAssertEqual(sequence, [.crocodile, .lynx, .wolf, .owl, .fox, .caracal,
                                  .crocodile, .owl, .wolf, .stag, .lynx, .lions,
                                  .caiman, .eagleOwl, .panther, .crocodile, .owl, .cheetah,
                                  .jaguar, .leopard, .eagleOwl, .panther, .caiman, .jackal])
        XCTAssertEqual(RiverLight.visit(hour: 5, dark: false), .hare)
        XCTAssertEqual(RiverLight.visit(hour: 18, dark: false), .elk)
        let moments = try ["08:59", "09:00", "09:59", "10:00"].map { try day("2026-12-28T" + $0 + ":00Z").riverLight.visitor }
        XCTAssertEqual(moments, [.zebra, .stag, .stag, .giraffe])
    }

    func testRiseAndSetUseDisplayedMinuteAndHandleOneOrNoEvent() throws {
        let now = try day("2026-12-30T16:42:00Z").date
        let rise = now.addingTimeInterval(-36000), set = now.addingTimeInterval(28)
        XCTAssertFalse(RiverLight.night(at: now - 60, rise: rise, set: set, elevation: -1))
        XCTAssertTrue(RiverLight.night(at: now, rise: rise, set: set, elevation: -1))
        XCTAssertEqual(RiverLight(hour: 16, minute: 41, night: false).visitor, .flamingo)
        XCTAssertEqual(RiverLight(hour: 16, minute: 42, night: true).visitor, .owl)
        XCTAssertFalse(RiverLight.night(at: now, rise: set, set: rise, elevation: -1))
        XCTAssertTrue(RiverLight.night(at: now - 60, rise: set, set: rise, elevation: -1))
        XCTAssertTrue(RiverLight.night(at: now, rise: nil, set: set, elevation: -1))
        XCTAssertFalse(RiverLight.night(at: now, rise: rise, set: nil, elevation: 3))
        XCTAssertFalse(RiverLight.night(at: now, rise: nil, set: nil, elevation: 4))
        XCTAssertTrue(RiverLight.night(at: now, rise: nil, set: nil, elevation: -3))
    }

    func testDifferentLocationsMayHaveDifferentVisitorsAtTheSameLocalTime() throws {
        let stamp = "2026-03-20T18:15:00Z"
        let west = try day(stamp, place: ForecastPlace(name: "West", latitude: 0, longitude: -37))
        let east = try day(stamp, place: ForecastPlace(name: "East", latitude: 0, longitude: 21))
        XCTAssertEqual(west.riverLight.visitor, .elk)
        XCTAssertEqual(east.riverLight.visitor, .jaguar)
        XCTAssertEqual(west.progress, east.progress)
        XCTAssertEqual(west.remainingText, east.remainingText)
    }

    func testDaySampleTextAndSpokenDescription() throws {
        let sample = try day("2026-12-28T09:00:00Z")
        XCTAssertEqual(sample.percent, 38)
        XCTAssertEqual(sample.minutesLeft, 900)
        XCTAssertTrue(sample.riverLight.description(english: false).contains("Geyik"))
        XCTAssertTrue(sample.riverLight.description(english: true).contains("deer"))
        XCTAssertEqual(try day("2026-12-28T09:20:00Z").percent, 39)
        XCTAssertEqual(try day("2026-12-28T09:20:00Z").minutesLeft, 880)
    }

    func testMuzzleMeetsWaterAndMovesSmoothly() {
        let sip = RiverPose(time: 0)
        XCTAssertEqual(sip.nose.y, 166, accuracy: 0.5)
        XCTAssertGreaterThan(sip.nose.x, 154)
        XCTAssertLessThan(RiverPose(time: 6.4).nose.y, 112)
        var last = sip.nose
        for frame in 1...600 {
            let pose = RiverPose(time: Double(frame) / 60)
            XCTAssertLessThan(hypot(last.x - pose.nose.x, last.y - pose.nose.y), 0.5)
            XCTAssertLessThan(pose.nose.y, 166.5)
            XCTAssertTrue((0...1).contains(pose.blink))
            last = pose.nose
        }
    }

    /// The layers show fifteen moments of a second. On a card of the usual size a body, a muzzle
    /// and a beak move by about one and a half points of the display between two of them.
    func testNobodyLeapsFromFrameToFrame() {
        let frame = 1.0 / 15, most = 1.6 / (320.0 / 252 * 0.68)
        for way in [RiverVisit.Way.walk, .swim, .sink] {
            for i in 0..<Int(RiverVisit.round * 15) {
                let a = RiverVisit(Double(i) * frame, way), b = RiverVisit(Double(i + 1) * frame, way)
                // Out of sight a visitor changes its side.
                if a.away && b.away { continue }
                XCTAssertLessThan(abs(a.offset - b.offset), most, "\(way) at \(Double(i) * frame)")
                // A diver goes down by 66 points.
                XCTAssertLessThan(abs(a.depth - b.depth) * (way == .sink ? 66 : 11), most, "\(way) at \(Double(i) * frame)")
            }
        }
        for i in 0..<Int(RiverVisit.round * 15) {
            func pose(_ i: Int) -> RiverPose { RiverPose(time: Double(i) * frame, RiverVisit(Double(i) * frame, .walk)) }
            let a = pose(i), b = pose(i + 1)
            XCTAssertLessThan(hypot(a.nose.x - b.nose.x, a.nose.y - b.nose.y), most, "A muzzle at \(a.time)")
            // The beak of a wading bird stands 70 points from its shoulder and turns by 120 degrees.
            XCTAssertLessThan(abs(a.dip - b.dip) * 120 * .pi / 180 * 70, most, "A beak at \(a.time)")
            XCTAssertLessThan(abs(a.crouch - b.crouch) * 62 * .pi / 180 * 45, most, "A throat at \(a.time)")
        }
        // Nobody is still bowing when it is time to turn around.
        XCTAssertLessThan(RiverPose(time: RiverVisit.turn - 1.6).sip, 0.01)
    }

    func testAVisitorComesDrinksAndLeavesWithoutJumping() {
        for visitor in RiverLight.Visitor.allCases {
            let way = visitor.way
            var last = RiverVisit(0, way)
            XCTAssertEqual(last.offset, 0)
            XCTAssertEqual(last.calm, 1)
            var left = false, wasAway = false
            for frame in 1...Int(RiverVisit.round * 60) {
                let now = RiverVisit(Double(frame) / 60, way)
                // Off the picture a body may change sides.
                if !(now.away && last.away) {
                    XCTAssertLessThan(abs(now.offset - last.offset), 0.75, "\(visitor) at frame \(frame)")
                    XCTAssertLessThan(abs(now.facing - last.facing), 0.06)
                    XCTAssertLessThan(abs(now.depth - last.depth), 0.05)
                }
                XCTAssertLessThan(abs(now.calm - last.calm), 0.05)
                if abs(now.offset) > 1 { XCTAssertEqual(now.calm, 0, accuracy: 0.001) }
                left = left || abs(now.offset) > 1 || now.depth > 0.5
                wasAway = wasAway || now.away || now.depth == 1
                last = now
            }
            XCTAssertEqual(left, way != .stay)
            XCTAssertEqual(wasAway, way != .stay)
            XCTAssertEqual(last, RiverVisit(0, way))
        }
    }

    /// The next visitor of the hour arrives at an empty bank in every time zone.
    func testTheBankIsEmptyWhenAnHourEnds() throws {
        for zone in [0.0, 5.5, 5.75, 8.75, 12.75, -3.5] {
            for hour in stride(from: 0.0, to: 48, by: 1) {
                let end = Date(timeIntervalSinceReferenceDate: 820_454_400 + (hour - zone) * 3600)
                for offset in [-1.0, 0, 1] {
                    let time = RiverVisit.clock(end + offset)
                    XCTAssertTrue(RiverVisit(time, .walk).away)
                    XCTAssertTrue(RiverVisit(time - 1.7, .walk).away, "A young one follows later")
                    XCTAssertTrue(RiverVisit(time, .swim).away)
                    XCTAssertGreaterThan(RiverVisit(time, .sink).depth, 0.999)
                }
            }
        }
        XCTAssertGreaterThanOrEqual(RiverVisit.clock(.distantPast), -3600)
        XCTAssertEqual(RiverVisit(.nan, .walk), RiverVisit(0, .walk))
        XCTAssertEqual(RiverVisit(-1, .walk), RiverVisit(RiverVisit.round - 1, .walk))
    }

    func testFeetCarryTheBody() {
        // While a foot stands on the ground it moves back as fast as the body moves on.
        let leg = 38.0, reach = 15 * Double.pi / 180
        let travel = 2 * leg * sin(reach)
        XCTAssertEqual(travel, RiverVisit.pace / 2, accuracy: 0.4)
        let pose = RiverPose(time: 0, calm: 0, gait: 1, stride: 0)
        XCTAssertEqual(pose.lift(0), 1)
        XCTAssertEqual(pose.lift(.pi), 0)
        XCTAssertEqual(RiverPose(time: 9).swing(1), 0)
        XCTAssertEqual(RiverPose(time: 0, calm: 0).sip, 0)
    }

    func testMistBelongsToTheMorning() {
        XCTAssertGreaterThan(RiverLight(hour: 5, minute: 30).mist, 0.9)
        XCTAssertEqual(RiverLight(hour: 11, minute: 0).mist, 0)
        XCTAssertEqual(RiverLight(hour: 18, minute: 30).mist, 0)
    }

    /// A day at 1440 times its speed. Light and shade never jump.
    func testLightChangesEvenlyThroughTheDay() {
        var last = RiverLight(hour: 23, minute: 59)
        for minute in 0..<1440 {
            let now = RiverLight(hour: minute / 60, minute: minute % 60)
            XCTAssertLessThan(abs(now.daylight - last.daylight), 0.025)
            XCTAssertLessThan(abs(now.highSun - last.highSun), 0.012)
            XCTAssertLessThan(abs(now.lightStrength - last.lightStrength), 0.08)
            XCTAssertLessThan(abs(now.mist - last.mist), 0.06)
            if min(now.lightStrength, last.lightStrength) > 0.05 {
                XCTAssertLessThan(abs(now.lightX - last.lightX), 1)
                XCTAssertLessThan(abs(now.shadow - last.shadow), 3)
            }
            last = now
        }
    }

    @MainActor func testStillIsRepeatableAndLivePoseChanges() throws {
        for hour in [0, 9, 11, 20] {
            let light = RiverLight(hour: hour, minute: 0)
            @MainActor func render(_ phase: Double?) throws -> Data {
                let scene = RiverScene(light: light, still: true, phase: phase)
                let output = ImageRenderer(content: scene.frame(width: 252, height: 252))
                return try XCTUnwrap(output.cgImage?.dataProvider?.data) as Data
            }
            let still = try render(nil)
            XCTAssertEqual(try render(0), still)
            XCTAssertNotEqual(try render(2.5), still)
        }
    }

    @MainActor func testAllHoursRenderAtNativeSquareAndWidePreview() throws {
        for hour in 0..<24 {
            let scene = RiverScene(light: RiverLight(hour: hour, minute: 0), still: true)
            for night in [false,true] {
                let light = RiverLight(hour: hour, minute: 0, night: night)
                let variant = RiverScene(light: light, still: true, phase: 2.6)
                let image = ImageRenderer(content: variant.frame(width: 320, height: 320))
                XCTAssertEqual(try XCTUnwrap(image.cgImage).width, 320)
            }
            let square = ImageRenderer(content: scene.frame(width: 252, height: 252))
            let wide = ImageRenderer(content: scene.frame(width: 320, height: 168))
            XCTAssertEqual(try XCTUnwrap(square.cgImage).height, 252)
            XCTAssertEqual(try XCTUnwrap(wide.cgImage).width, 320)
        }
    }
}
