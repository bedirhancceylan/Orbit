import AppKit
import SwiftUI
import XCTest
@testable import Desk

/// The edges of the hourly weather card, its living picture and its line.
@MainActor final class WeatherCardLookTests: XCTestCase {
    private static let codes = [0, 2, 3, 45, 61, 71, 95]
    override func tearDown() async throws { EndlessMotion.held = nil }

    private func sheet(_ page: ForecastPage, age: WorkAge = WorkAge(date: .now)) -> some View {
        ForecastSheet(place: "Ankara", age: age, sources: PlaceSource.links(.weather)) {
            ForecastWeather(model: ForecastExamples.weather, live: true, page: .constant(page))
        }
    }

    func testLettersAndShapesStandTwentyPointsFromTheEdge() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for choice in [OrbitLanguageChoice.turkish, .english] {
            OrbitLanguage.snapshot = OrbitFormat(choice: choice)
            for page in ForecastPage.allCases {
                let box = try CardInk.bounds(sheet(page), WidgetSize.square.size)
                XCTAssertEqual(box.minX, CardLook.inset, accuracy: 1.5, page.rawValue)
                XCTAssertEqual(box.minY, CardLook.inset, accuracy: 1.5, page.rawValue)
                XCTAssertEqual(box.maxX, WidgetSize.width - CardLook.inset, accuracy: 1.5, page.rawValue)
                // The last line stands there. Its p goes three points below it.
                XCTAssertTrue((298.5...304).contains(box.maxY), "\(page) \(box.maxY)")
            }
        }
    }

    func testTheAirCardKeepsTheSameDistance() throws {
        for page in AirPage.allCases {
            let card = ForecastSheet(place: "Ankara", age: WorkAge(date: .now), sources: PlaceSource.links(.weather)) {
                ForecastAtmosphere(model: ForecastExamples.air, live: true, page: .constant(page))
            }
            let box = try CardInk.bounds(card, WidgetSize.square.size)
            XCTAssertEqual(box.minX, CardLook.inset, accuracy: 1.5, page.rawValue)
            XCTAssertEqual(box.minY, CardLook.inset, accuracy: 1.5, page.rawValue)
            XCTAssertEqual(box.maxX, WidgetSize.width - CardLook.inset, accuracy: 1.5, page.rawValue)
            XCTAssertTrue((298.5...304).contains(box.maxY), "\(page) \(box.maxY)")
        }
    }

    func testTheFirstAirHourStartsAtTheInsetWithoutClipping() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let us = Locale(identifier: "en_US")
        let formats = [OrbitFormat(choice: .english, region: us), OrbitFormat(choice: .turkish),
                       OrbitFormat(choice: .system, languages: ["tr"], region: us)]
        // Isolate the bottom row with one hour so neither the columns nor another label can hide a clipped digit.
        let strip = CGSize(width: WidgetSize.width, height: 16)
        var model = ForecastExamples.air
        model.hours = [("10:00", 10)]
        for format in formats {
            OrbitLanguage.snapshot = format
            let label = RainWindow.tick(model.hours[0].hour)
            let reference = Text(verbatim: label).workType(11, WorkInk.gray).monospacedDigit().fixedSize()
                .padding(.leading, CardLook.inset).frame(width: strip.width, alignment: .leading)
            let expected = try CardInk.bounds(reference, strip)
            for live in [true, false] {
                let track = AirTrack(model: model, live: live, selected: .constant(nil))
                    .frame(width: strip.width, height: strip.height, alignment: .bottom)
                let box = try CardInk.bounds(track, strip)
                XCTAssertEqual(box.minX, expected.minX, accuracy: 0.5, "\(label) live=\(live)")
                XCTAssertEqual(box.maxX, expected.maxX, accuracy: 0.5, "\(label) live=\(live)")
            }
        }
    }

    /// On the light finish every part of the picture still stands out from the white card.
    func testTheSkyIsSeenOnALightCard() {
        func light(_ hex: Int) -> Double {
            func part(_ shift: Int) -> Double {
                let value = Double(hex >> shift & 255) / 255
                return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            let red = part(16) * 0.2126, green = part(8) * 0.7152, blue = part(0) * 0.0722
            return red + green + blue
        }
        for code in Self.codes {
            for night in [false, true] {
                let parts = SkyScene(code, night: night, light: true).parts
                XCTAssertEqual(parts.count, SkyScene(code, night: night).parts.count)
                for part in parts { XCTAssertGreaterThan(1.05 / (light(part.tint) + 0.05), 1.8, String(part.tint, radix: 16)) }
            }
        }
    }

    func testTheRainCardKeepsTheSameDistance() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let hours = (10...20).map { "\($0):00" }, wet: [Double?] = [1.2, 2.1, 3.2, 1.8, 1.1, 0.5, 0, 0, 0.4, 1.4, 62]
        for choice in [OrbitLanguageChoice.turkish, .english] {
            OrbitLanguage.snapshot = OrbitFormat(choice: choice)
            for values in [wet, Array(repeating: 0, count: 11)] {
                let box = try CardInk.bounds(InkSurface(state: .rain(hours, values, selected: 0, calm: RainCalm.hour(values))))
                XCTAssertEqual(box.minX, CardLook.inset, accuracy: 1.5)
                XCTAssertEqual(box.minY, CardLook.inset, accuracy: 1.5)
                XCTAssertEqual(box.maxX, WidgetSize.width - CardLook.inset, accuracy: 1.5)
                XCTAssertTrue((146.5...152).contains(box.maxY), "\(box.maxY)")
            }
        }
    }

    func testTheSkyFollowsTheCodesOfTheForecast() {
        let kinds: [(ClosedRange<Int>, SkyScene.Kind)] = [(0...0, .clear), (1...2, .few), (3...3, .cloudy), (45...45, .fog), (51...67, .rain), (71...77, .snow),
                                                          (80...82, .rain), (85...86, .snow), (95...99, .storm)]
        for (codes, kind) in kinds {
            for code in codes { XCTAssertEqual(SkyScene(code, night: false).kind, kind, "\(code)") }
        }
        XCTAssertEqual(SkyScene(10, night: false).kind, .cloudy, "An unknown code promises no rain")
        XCTAssertNotEqual(SkyScene(0, night: true), SkyScene(0, night: false))
    }

    /// Everything stays inside the place of the picture at every moment, so nothing is cut off.
    func testNoPartLeavesThePicture() {
        let room = CGRect(origin: .zero, size: SkyScene.size).insetBy(dx: -1.5, dy: -1.5)
        for code in Self.codes {
            for night in [false, true] {
                for part in SkyScene(code, night: night).parts {
                    for step in 0...40 {
                        let state = part.way.state(Double(step) / 40)
                        XCTAssertTrue((0...1).contains(state.light))
                        guard state.light > 0.05 else { continue }
                        let box = part.path.boundingBoxOfPath.offsetBy(dx: state.shift.width, dy: state.shift.height)
                        XCTAssertTrue(room.contains(box), "\(code) \(box)")
                    }
                }
            }
        }
    }

    func testTheMovingSkyLooksLikeThePaintedOne() throws {
        func picture<V: View>(_ view: V) throws -> NSBitmapImageRep {
            try CardSheetTests.image(view.background(Color.black), SkyScene.size, scale: 2, settle: 0.02)
        }
        for code in Self.codes {
            for night in [false, true] {
                let moment = EndlessMotion.Moment(), scene = SkyScene(code, night: night)
                EndlessMotion.held = moment
                let moving = try picture(SkyLayers(scene: scene, paused: false)), painted = try picture(SkyStill(scene: scene, time: moment.media))
                let a = try XCTUnwrap(moving.bitmapData), b = try XCTUnwrap(painted.bitmapData)
                var sum = 0, ink = 0
                for y in 0..<painted.pixelsHigh {
                    for x in 0..<painted.pixelsWide {
                        let i = y * moving.bytesPerRow + x * 4, j = y * painted.bytesPerRow + x * 4
                        sum += abs(Int(a[i]) - Int(b[j]))
                        ink += Int(b[j])
                    }
                }
                let count = Double(painted.pixelsWide * painted.pixelsHigh * 255)
                XCTAssertGreaterThan(Double(ink) / count, 0.03, "\(code)")
                XCTAssertLessThan(Double(sum) / count, 0.015, "\(code) \(night)")
            }
        }
    }

    /// Clouds, snow and the sun need few frames. Only what falls fast or flickers gets more, and covered nothing runs.
    func testTheSkyRestsWhileItIsCovered() throws {
        Cadence.held = false
        defer { Cadence.held = nil }
        for code in Self.codes {
            let stage = SkyStage(frame: CGRect(origin: .zero, size: SkyScene.size)), scene = SkyScene(code, night: false)
            stage.show(scene, paused: false)
            let sheet = try XCTUnwrap(stage.layer?.sublayers?.first), plates = try XCTUnwrap(sheet.sublayers)
            XCTAssertEqual(plates.count, scene.parts.count)
            XCTAssertEqual(sheet.speed, 1)
            for (plate, part) in zip(plates, scene.parts) {
                let motions = (plate.animationKeys() ?? []).compactMap(plate.animation)
                XCTAssertEqual(motions.isEmpty, part.way == .still)
                let quick = scene.kind == .rain && plate !== plates.last || scene.kind == .storm && part.way != scene.parts[2].way
                for motion in motions {
                    XCTAssertEqual(motion.preferredFrameRateRange.maximum, quick ? 30 : 15, "\(code)")
                    XCTAssertFalse(motion.isRemovedOnCompletion)
                }
            }
            stage.show(scene, paused: true)
            XCTAssertEqual(sheet.speed, 0)
            stage.show(scene, paused: false)
            XCTAssertEqual(sheet.speed, 1)
            XCTAssertEqual(sheet.timeOffset, 0)
            XCTAssertTrue(try XCTUnwrap(sheet.sublayers?.first) === plates[0], "An uncovered card builds nothing anew")
        }
    }

    /// The menu offers to stop a card only while something on it goes on moving, and then also the way back.
    func testTheMotionOfACardCanBePaused() {
        let tile = Tile(PanelID.weather.record())
        XCTAssertFalse(tile.canPauseMotion, "Nothing moves before there is a forecast")
        tile.motionAvailable = true
        XCTAssertTrue(tile.canPauseMotion)
        tile.motionPaused = true
        tile.motionAvailable = false
        XCTAssertTrue(tile.canPauseMotion)
        XCTAssertTrue(Tile(Record(kind: .speedTest)).canPauseMotion)
        XCTAssertFalse(Tile(Record(kind: .calculator)).canPauseMotion)
        XCTAssertFalse(Tile(Record(kind: .speedTest), preview: true).canPauseMotion)
    }

    /// A line that overshoots would show a temperature that nobody forecast.
    func testTheLineStaysBetweenTwoHours() {
        for degrees in [[12, 14, 15, 15, 14, 13, 12, 12, 12, 12, 12], [-40, 40, -40, 40], [0, 0, 1, 30, 31, 31], [5]] {
            let run = ForecastTrack.plot(degrees, wet: false).points.compactMap { $0 }, turns = HourPlot.turns(run)
            XCTAssertEqual(turns.count, run.count - 1)
            for (index, turn) in turns.enumerated() {
                let low = min(run[index].y, run[index + 1].y) - 0.001, high = max(run[index].y, run[index + 1].y) + 0.001
                XCTAssertTrue((low...high).contains(turn.0.y) && (low...high).contains(turn.1.y), "\(degrees) \(index)")
            }
        }
    }

    /// Half way between two readings the line is between them, also when a new goal comes meanwhile.
    func testALineBendsToTheNextReading() {
        let old = HourHeights(list: [30, 40, 50]), new = HourHeights(list: [50, 40, 30])
        var way = new - old
        way.scale(by: 0.5)
        XCTAssertEqual((old + way).list, [40, 40, 40])
        XCTAssertEqual(old + .zero, old)
        XCTAssertEqual((old - old).magnitudeSquared, 0)
    }

    func testAColdDayHasAMinusAndNoHyphen() {
        XCTAssertEqual([-12, 0, 28].map(ForecastWeather.degrees), ["−12°", "0°", "28°"])
    }
}
