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

    func testOnlyVisibleDesktopUsesAFrameClock() {
        for visible in [true, false] {
            for preview in [true, false] {
                for reduced in [true, false] {
                    let enabled = RiverScene.animates(visible: visible, preview: preview, reduced: reduced)
                    XCTAssertEqual(enabled, visible && !preview && !reduced)
                }
            }
        }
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
        XCTAssertLessThan(RiverPose(time: 3.5).nose.y, 112)
        var last = sip.nose
        for frame in 1...600 {
            let pose = RiverPose(time: Double(frame) / 60)
            XCTAssertLessThan(hypot(last.x - pose.nose.x, last.y - pose.nose.y), 2.6)
            XCTAssertLessThan(pose.nose.y, 166.5)
            XCTAssertTrue((0...1).contains(pose.blink))
            last = pose.nose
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
