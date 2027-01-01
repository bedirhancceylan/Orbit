import Foundation
import ImageIO
import XCTest
@testable import Desk

/// What the weather, air, pollen and radar cards make of an answer. The rules
/// stand in types without a view, so no picture is needed to check them.
final class PlaceCardTests: XCTestCase {
    private let tr = OrbitFormat(choice: .turkish)
    private let en = OrbitFormat(choice: .english, region: Locale(identifier: "en_US"))
    private func day(_ text: String) throws -> Date { try XCTUnwrap(SourceFormatting.day(text)) }

    override func setUp() {
        super.setUp()
        OrbitLanguage.snapshot = tr
    }
    override func tearDown() {
        OrbitLanguage.english = false
        super.tearDown()
    }

    // MARK: The city and its day

    func testDaysFollowTheCityAndNotTheMac() throws {
        let first = try day("2026-12-29"), next = first.addingTimeInterval(86400), third = next.addingTimeInterval(86400)
        // The city is 14 hours ahead, so its day ends at ten in the morning in London.
        let zone = try XCTUnwrap(PlaceDay.zone(["utc_offset_seconds": 14 * 3600]))
        let before = first.addingTimeInterval(9.5 * 3600), after = first.addingTimeInterval(10.5 * 3600)
        XCTAssertEqual(PlaceDay.today(before, in: zone), first)
        XCTAssertEqual(PlaceDay.today(after, in: zone), next)
        XCTAssertNil(PlaceDay.today(after, in: nil))
        let today = PlaceDay.today(before, in: zone)
        XCTAssertEqual([first, next, third].map { PlaceDay.name($0, first: first, today: today, format: tr) }, ["Bugün", "Yarın", "Per"])
        XCTAssertEqual([first, next, third].map { PlaceDay.name($0, first: first, today: today, format: en) }, ["Today", "Tomorrow", "Thu"])
        // After midnight in the city the answer belongs to yesterday.
        let later = PlaceDay.today(after, in: zone)
        XCTAssertFalse(PlaceDay.fresh(first, today: later))
        XCTAssertEqual([first, next].map { PlaceDay.name($0, first: first, today: later, format: tr) }, ["Sal", "Çar"])
        XCTAssertEqual(PlaceDay.name(third, first: first, today: today, long: true, format: tr), "Perşembe")
        XCTAssertEqual(PlaceDay.name(nil, first: first, today: today, format: tr), "–")
        XCTAssertEqual(PlaceDay.zone(["timezone": "Europe/Berlin", "utc_offset_seconds": 0])?.identifier, "Europe/Berlin")
        XCTAssertEqual(PlaceDay.zone(["timezone": "Nowhere/Town", "utc_offset_seconds": -3600])?.secondsFromGMT(), -3600)
        XCTAssertNil(PlaceDay.zone([:]))
    }

    func testDegreesHoursAndAmounts() {
        XCTAssertEqual(PlaceText.degrees(-12.5, format: tr), "−13°")
        XCTAssertEqual(PlaceText.degrees(28.4, format: en), "28°")
        XCTAssertEqual(PlaceText.degrees(-0.3, format: tr), "0°")
        XCTAssertEqual(PlaceText.degrees(nil, format: tr), "–")
        XCTAssertEqual(PlaceText.hour("13:00", format: tr), "13:00")
        XCTAssertEqual(PlaceText.hour("13:00", format: en), "1 PM")
        XCTAssertEqual(PlaceText.amount(0.04, format: tr), "0,04")
        XCTAssertEqual(PlaceText.amount(12.34, format: en), "12.3")
        XCTAssertEqual(PlaceText.amount(1234.5, format: en), "1234")
        XCTAssertEqual(PlaceText.amount(0, format: tr), "0")
        let english = PlaceText.parts("9:40 AM"), turkish = PlaceText.parts("ÖS 9:40"), plain = PlaceText.parts("09:40")
        XCTAssertEqual([english.before, english.figures, english.after], [nil, "9:40", "AM"])
        XCTAssertEqual([turkish.before, turkish.figures, turkish.after], ["ÖS", "9:40", nil])
        XCTAssertEqual([plain.before, plain.figures, plain.after], [nil, "09:40", nil])
    }

    // MARK: Weather

    private func weather(times: [String], temperatures: String, current: String = "2026-12-29T10:15") throws -> Reading {
        let clock = times.map { "\"\($0)\"" }.joined(separator: ",")
        let body = """
        {"timezone":"Europe/Istanbul","current":{"time":"\(current)","weather_code":61,"temperature_2m":12.1,"apparent_temperature":10},
        "daily":{"time":["2026-12-29","2026-12-30","2026-12-31"],"temperature_2m_min":[5,6,-7.6],"temperature_2m_max":[16,17,2],"precipitation_probability_max":[30,null]},
        "hourly":{"time":[\(clock)],"temperature_2m":\(temperatures)}}
        """
        return try Feed.parse(.weather, input: "41,29", Data(body.utf8))
    }

    func testWeatherKeepsTwelveHoursAndEveryDay() throws {
        let times = (0..<24).map { String(format: "2026-12-29T%02d:00", $0) }
        let values = (0..<24).map { $0 == 12 ? "null" : String($0) }.joined(separator: ",")
        let reading = try weather(times: times, temperatures: "[\(values)]")
        XCTAssertEqual(reading.forecastHours.map(\.hour), (11..<23).map { String(format: "%02d:00", $0) })
        XCTAssertEqual(reading.forecastHours.map(\.temp).prefix(3), [11, nil, 13])
        XCTAssertEqual(reading.observedHour, "10:15")
        XCTAssertEqual(reading.celsius, 12.1)
        XCTAssertEqual(reading.feels, 10)
        XCTAssertEqual(reading.zone?.identifier, "Europe/Istanbul")
        XCTAssertEqual(reading.outlook, [DayOutlook(day: try day("2026-12-29"), low: 5, high: 16, rain: 30),
                                         DayOutlook(day: try day("2026-12-30"), low: 6, high: 17, rain: nil),
                                         DayOutlook(day: try day("2026-12-31"), low: -7.6, high: 2, rain: nil)])
        XCTAssertThrowsError(try weather(times: times, temperatures: "[1,2,3]"))
    }

    func testSkyWordsMatchTheHourlyCard() {
        let codes = [0, 2, 3, 45, 61, 71, 95]
        XCTAssertEqual(codes.map { ForecastLabels.sky($0) }, ["Açık", "Parçalı bulutlu", "Kapalı", "Sis", "Yağmur", "Kar", "Gök gürültülü"])
        OrbitLanguage.english = true
        XCTAssertEqual(codes.map { ForecastLabels.sky($0) }, ["Clear sky", "Partly cloudy", "Overcast", "Fog", "Rain", "Snow", "Thunderstorms"])
        XCTAssertEqual(ForecastLabels.sky(nil), "–")
        XCTAssertEqual(ForecastLabels.sky(40), "–")
    }

    func testCurveKeepsGapsAndStaysQuietOnAQuietDay() throws {
        let plot = HourPlot([10, 11, nil, 10, 11], left: 16, step: 20, top: 32, bottom: 64, floor: 74, span: 4)
        XCTAssertEqual(plot.runs.map(\.count), [2, 2])
        XCTAssertNil(plot.points[2])
        let heights = plot.points.compactMap { $0?.y }
        XCTAssertEqual((heights.max() ?? 0) - (heights.min() ?? 0), 8, accuracy: 0.001)
        XCTAssertEqual(plot.nearest(-50), 0)
        XCTAssertEqual(plot.nearest(57), 2, "An hour without a value can be asked too")
        XCTAssertEqual(plot.nearest(900), 4)
        XCTAssertNil(HourPlot([], left: 0, step: 20, top: 0, bottom: 10, floor: 12, span: 4).nearest(3))
        let wide = HourPlot([-10, 30], left: 0, step: 20, top: 32, bottom: 64, floor: 74, span: 4)
        XCTAssertEqual(wide.points.compactMap { $0?.y }, [64, 32])
        XCTAssertEqual(HourPlot(fromZero: [0, 0], step: 5, height: 17, floor: 22).points.compactMap { $0?.y }, [22, 22])
        XCTAssertEqual(HourPlot(fromZero: [5, 10], step: 5, height: 17, floor: 22).points.compactMap { $0?.y }, [13.5, 5])
    }

    // MARK: Air

    private func air(_ hourly: String) throws -> [PollutantSeries] {
        let body = #"{"current":{"time":"2026-04-22T12:30","european_aqi":34,"pm2_5":10,"ozone":71,"uv_index":0},"hourly":"# + hourly + "}"
        return try Feed.parse(.air, input: "41,29", Data(body.utf8)).pollutants
    }

    func testAirSeriesStartsAtTheMeasuredHour() throws {
        let times = (0..<72).map { String(format: "\"2026-04-%02dT%02d:00\"", 22 + $0 / 24, $0 % 24) }.joined(separator: ",")
        let values = (0..<72).map { $0 == 14 ? "null" : String($0) }.joined(separator: ",")
        let list = try air("{\"time\":[\(times)],\"pm2_5\":[\(values)],\"ozone\":[1,2,3]}")
        XCTAssertEqual(list.map(\.substance), PollutantSeries.Substance.allCases)
        XCTAssertEqual(list[0].hours.count, 24)
        XCTAssertEqual(list[0].hours.first, PlaceHour(hour: "12:00", value: 12))
        XCTAssertNil(list[0].hours[2].value)
        XCTAssertEqual(list[0].hours.last, PlaceHour(hour: "11:00", value: 35))
        XCTAssertNil(list[1].value, "A missing value is not zero")
        XCTAssertEqual(list[2].value, 71)
        XCTAssertTrue(list[2].hours.isEmpty, "A list of another length only leaves out its curve")
        XCTAssertTrue(try air("{}").allSatisfy { $0.hours.isEmpty })
    }

    func testPeakIsTheFirstOfTheHighestHours() {
        func series(_ values: [Double?]) -> PollutantSeries {
            PollutantSeries(substance: .ozone, value: values.first ?? nil, hours: values.enumerated().map { PlaceHour(hour: String(format: "%02d:00", $0.offset + 10), value: $0.element) })
        }
        XCTAssertEqual(series([1, nil, 9, 9]).peak, 2)
        XCTAssertNil(series([0, 0]).peak)
        XCTAssertNil(series([]).peak)
        XCTAssertEqual(AirWords.peak(series([71, 94, 90]), name: "Ozon", format: tr), "Ozon · en yüksek 11:00")
        XCTAssertEqual(AirWords.peak(series([71, 94, 90]), name: "Ozone", format: en), "Ozone · peak at 11:00 AM")
        XCTAssertEqual(AirWords.peak(series([94, 71]), name: "Ozon", format: tr), "Ozon · en yüksek şu an")
        XCTAssertEqual(AirWords.peak(series([94, 71]), name: "Ozon", old: true, format: tr), "Ozon · en yüksek 10:00")
        XCTAssertEqual(AirWords.spoken(series([71, 94]), format: tr), "Ozon, metreküpte 71 mikrogram, en yüksek 94, saat 11:00")
        XCTAssertEqual(AirWords.spoken(series([nil, 94]), format: en), "Ozone, no value")
    }

    func testMarkerStandsInItsStep() throws {
        XCTAssertEqual([0, 20, 21, 34, 60, 80, 100, 101, 250].map { AirScale.level($0) }, [0, 0, 1, 1, 2, 3, 4, 4, 4])
        let places = try [0, 20, 21, 34, 100, 250].map { try XCTUnwrap(AirScale.position($0)) }
        XCTAssertEqual(places.first, 5)
        XCTAssertEqual(places[1], AirScale.step, accuracy: 0.01)
        XCTAssertGreaterThan(places[2], AirScale.step + AirScale.gap)
        XCTAssertEqual(places[3], AirScale.step * 1.7 + AirScale.gap, accuracy: 0.01)
        XCTAssertEqual(places[4], 283, accuracy: 0.01)
        XCTAssertEqual(places[5], 283, accuracy: 0.01)
        XCTAssertNil(AirScale.position(nil))
        XCTAssertNil(AirScale.position(.nan))
        XCTAssertEqual(AirScale.word(180), "Extremely poor")
    }

    // MARK: Pollen

    private func plant(_ name: String, _ amounts: Double?...) -> PlantForecast { PlantForecast(labelTR: name, labelEN: name, amounts: amounts) }

    func testPlantsStandInTheOrderOfTheirHighestDay() {
        let plants = [plant("Kızılağaç", 0, 0, 0), plant("Huş", 38, 34, 22), plant("Ot", nil, nil, nil), plant("Pelin", 2, nil, 5), plant("Zeytin", 5, 3, 5)]
        XCTAssertEqual(PollenTable.order(plants), [1, 3, 4, 0, 2])
        XCTAssertEqual(PollenTable.largest(plants), 38)
        XCTAssertEqual(PollenTable.day(0, plants), .top([1], 38))
        XCTAssertEqual(PollenTable.day(2, [plant("A", 1, 1, 5), plant("B", 9, 1, 5)]), .top([1, 0], 5))
        XCTAssertEqual(PollenTable.day(0, [plant("A", 0), plant("B", 0)]), .none)
        XCTAssertEqual(PollenTable.day(0, [plant("A", 0), plant("B", nil)]), .partly)
        XCTAssertEqual(PollenTable.day(1, [plant("A", 3)]), .unknown)
        XCTAssertEqual(PollenTable.peak(plants[4])?.column, 0)
        XCTAssertNil(PollenTable.peak(plants[2]))
    }

    func testPollenSentences() throws {
        let days = [try day("2026-12-25"), try day("2026-12-26"), try day("2026-12-27")], today = days[0]
        let plants = try XCTUnwrap(SourceExamples.reading(.pollen)).plants
        func answer(_ column: Int, _ list: [PlantForecast]? = nil, today other: Date? = nil, in format: OrbitFormat) -> PollenAnswer {
            PollenAnswer.day(column, plants: list ?? plants, days: days, today: other ?? today, format: format)
        }
        XCTAssertEqual([answer(0, in: tr).caption, answer(0, in: tr).name, answer(0, in: tr).amount], ["Bugün en yüksek", "Huş", "38"])
        XCTAssertEqual([answer(1, in: en).caption, answer(2, in: en).caption], ["Highest tomorrow", "Highest on Sunday"])
        XCTAssertEqual(answer(2, in: tr).caption, "Pazar en yüksek")
        XCTAssertEqual(answer(0, today: days[1], in: tr).caption, "Cuma en yüksek", "An old answer has no today")
        XCTAssertEqual(answer(0, [plant("A", 0, 0, 0)], in: tr).words, "Polen görülmüyor")
        XCTAssertEqual([answer(0, [plant("A", 0), plant("B", nil)], in: tr).name, answer(0, [plant("A", 0), plant("B", nil)], in: tr).amount], ["En yüksek", "0"])
        XCTAssertEqual(answer(0, [plant("A", nil)], in: tr).words, "–")
        XCTAssertEqual(answer(0, [plant("A", 5), plant("B", 5)], in: tr).help, "A, B")
        let ragweed = PollenAnswer.plant(plants[5], days: days, today: today, format: tr)
        XCTAssertEqual([ragweed.caption, ragweed.name, ragweed.amount], ["Ambrosia · üç günün en yükseği", "Pazar", "12"])
        XCTAssertNil(PollenAnswer.plant(plants[2], days: days, today: today, format: en).name, "Zero on every day has no peak day")
        XCTAssertEqual(PollenTable.column(days, today: days[1]), 1)
        XCTAssertEqual(PollenTable.column(days, today: days[2].addingTimeInterval(86400)), 0)
        XCTAssertEqual(PollenTable.column(days, today: nil), 0)
    }

    /// The number on its cell, on a dark and on the light finish, by the formula of WCAG.
    func testStrongestCellKeepsItsNumberReadable() {
        XCTAssertEqual(PollenTable.strength(0, largest: 38), 0)
        XCTAssertEqual(PollenTable.strength(nil, largest: 38), 0)
        XCTAssertEqual(PollenTable.strength(5, largest: 0), 0)
        XCTAssertLessThan(PollenTable.strength(1, largest: 38), PollenTable.strength(2, largest: 38))
        let most = PollenTable.strength(38, largest: 38)
        func parts(_ hex: Int) -> [Double] { [hex >> 16, hex >> 8 & 255, hex & 255].map { Double($0) / 255 } }
        func light(_ color: [Double]) -> Double {
            let linear = color.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        for (ground, ice, number) in [(CardLook.ground, CardLook.accent, CardLook.text), (0xFFFFFF, 0x096B58, 0x151920)] {
            let cell = light(zip(parts(ground), parts(ice)).map { $0 * (1 - most) + $1 * most }), text = light(parts(number))
            XCTAssertGreaterThan((max(cell, text) + 0.05) / (min(cell, text) + 0.05), 4.5)
        }
    }

    // MARK: Radar

    func testRingsFitTheFieldAtEveryLatitude() {
        for latitude in [0.0, 41, 48, -48, 60, 75, 84] {
            let rings = RadarScale.rings(latitude)
            XCTAssertTrue((1...2).contains(rings.count), "\(latitude)")
            XCTAssertTrue(rings.allSatisfy { (20...76).contains($0.radius) }, "\(latitude)")
            XCTAssertEqual(rings.map(\.radius), rings.map(\.radius).sorted())
        }
        XCTAssertEqual(RadarScale.rings(48.14).map(\.kilometers), [25, 50])
        XCTAssertTrue(RadarScale.covers(ForecastPlace(name: "", latitude: -84.9, longitude: 0)))
        XCTAssertFalse(RadarScale.covers(ForecastPlace(name: "", latitude: 85, longitude: 0)))
    }

    func testTimelineSkipsMissingPictures() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let track = RadarTrack([true, false, true, true, true, false].enumerated().map { (time: start.addingTimeInterval(Double($0.offset) * 600), available: $0.element) })
        XCTAssertEqual([track.first, track.last, track.after(0), track.before(2), track.after(4), track.before(0)], [0, 4, 2, 0, nil, nil])
        XCTAssertEqual(track.count, 4)
        XCTAssertEqual([track.shown(nil), track.shown(2), track.shown(1), track.shown(9)], [4, 2, 4, 4])
        XCTAssertNil(RadarTrack([]).shown(nil))
        XCTAssertEqual(track.relation(4, format: tr), ["Son görüntü"])
        XCTAssertEqual(track.relation(2, format: tr).first, "Sondan 20 dk önce")
        XCTAssertEqual(track.relation(2, format: en).first, "20 min earlier")
    }

    func testATimeThatTheSourceLeavesOutIsAGap() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func track(_ slots: [Double]) -> RadarTrack { RadarTrack(slots.map { (time: start.addingTimeInterval($0 * 600), available: true) }) }
        let hole = track([0, 1, 2, 4, 5])
        XCTAssertEqual(hole.steps.map(\.available), [true, true, true, false, true, true])
        XCTAssertEqual(hole.steps[3].time, start.addingTimeInterval(1800))
        XCTAssertEqual([hole.after(2), hole.before(4), hole.shown(3)], [4, 2, 5])
        XCTAssertEqual(hole.count, 5)
        XCTAssertEqual(track([0, 1, 2]).steps.count, 3)
        // A stamp a little off the clock is no gap, and a long one does not fill the row.
        XCTAssertEqual(track([0, 1.2, 2]).steps.count, 3)
        XCTAssertEqual(track([0, 500]).steps.count, 8)
    }

    func testEmptyPictureIsNotCalledUnreadable() throws {
        func picture(_ pixel: Bool) throws -> RadarPicture {
            let context = try XCTUnwrap(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32, space: CGColorSpaceCreateDeviceRGB(),
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.clear(CGRect(x: 0, y: 0, width: 8, height: 8))
            if pixel {
                context.setFillColor(CGColor(srgbRed: 0, green: 0.5, blue: 1, alpha: 1))
                context.fill(CGRect(x: 7, y: 0, width: 1, height: 1))
            }
            let file = NSMutableData(), target = try XCTUnwrap(CGImageDestinationCreateWithData(file, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(target, try XCTUnwrap(context.makeImage()), nil)
            XCTAssertTrue(CGImageDestinationFinalize(target))
            return RadarPicture(file as Data)
        }
        let empty = try picture(false), wet = try picture(true), broken = RadarPicture(Data("no picture".utf8))
        XCTAssertNotNil(empty.image)
        XCTAssertFalse(empty.wet)
        XCTAssertTrue(wet.wet)
        XCTAssertNil(broken.image)
    }

    // MARK: The start

    func testStartSaysWhatHelps() {
        let place = ForecastPlace(name: "İzmir", latitude: 38.42, longitude: 27.14), pole = ForecastPlace(name: "Kutup", latitude: 89, longitude: 0)
        func start(kind: Kind = .air, _ place: ForecastPlace?, busy: Bool = false, _ issue: SourceIssue? = nil) -> PlaceStart { PlaceStart(kind, place: place, busy: busy, issue: issue) }
        XCTAssertNil(start(nil).button)
        XCTAssertEqual(start(place).button, "Bağlan")
        XCTAssertTrue(start(place).text.contains("CAMS · Open-Meteo"))
        XCTAssertEqual(start(place, busy: true).step, .loading)
        let offline = start(place, .service(.offline))
        XCTAssertTrue(offline.offline)
        XCTAssertEqual(offline.button, "Tekrar dene")
        XCTAssertEqual(start(kind: .pollen, place, .input(.noForecast)).button, "Başka şehir seç")
        XCTAssertEqual(start(kind: .radar, pole).step, .outside)
        XCTAssertEqual(start(kind: .air, pole).step, .ready)
        // Codes and formats mean nothing to the reader.
        for issue in [OrbitNetworkError.server(503), .status(404), .malformed, .tooLarge] {
            XCTAssertEqual(start(place, .service(issue)).text, "Kaynak şu anda kullanılamıyor.")
        }
    }

    func testCreditsAreFixedPages() {
        for kind in [Kind.weather, .air, .pollen, .radar] {
            for short in [false, true] {
                let credit = PlaceSource.credit(kind, short: short)
                XCTAssertNil(credit.url.query)
                XCTAssertTrue(PlaceSource.links(kind).contains { $0.url == credit.url })
            }
        }
        XCTAssertEqual(PlaceSource.credit(.radar, short: false).title, "RainViewer")
    }

    func testExamplesFillTheWholeCard() throws {
        for kind in [Kind.weather, .air, .pollen, .radar] {
            let reading = try XCTUnwrap(SourceExamples.reading(kind)), today = PlaceDay.today(PlaceExample.moment, in: reading.zone)
            switch kind {
            case .weather:
                XCTAssertEqual(reading.forecastHours.count, 12)
                XCTAssertEqual(reading.outlook.map { PlaceDay.name($0.day, first: reading.outlook.first?.day, today: today, format: tr) }, ["Bugün", "Yarın", "Per"])
            case .air:
                XCTAssertTrue(reading.pollutants.allSatisfy { $0.hours.count == 24 && $0.value == $0.hours[0].value })
                XCTAssertEqual(reading.pollutants.map(\.value), [10, 16, 71, 14, 4.2])
            case .pollen:
                XCTAssertEqual(PollenTable.column(reading.plantDays, today: today), 0)
                XCTAssertEqual(reading.plantDays, SourceExamples.reading(.weather)?.outlook.compactMap(\.day), "Both cards of the city stand on one day")
                XCTAssertEqual(PollenTable.order(reading.plants).map { reading.plants[$0].labelEN }, ["Birch", "Ragweed", "Grass", "Olive", "Mugwort", "Alder"])
            default:
                XCTAssertEqual(RadarTrack(reading.radarSlots).count, 6)
            }
        }
    }
}
