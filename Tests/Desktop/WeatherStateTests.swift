import SwiftUI
import XCTest
@testable import Desk

/// Weather, air, pollen and radar with an answer of today, an old one, a failed
/// refresh, gaps and long names. Every value comes from an example.
extension CardStateTests {
    @MainActor func testWeatherCardStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        for english in [false, true] {
            OrbitLanguage.snapshot = OrbitFormat(choice: english ? .english : .turkish, region: Locale(identifier: "en_US"))
            let scene = WeatherScene(), sheet = StateSheet(), language = english ? "en" : "tr", cell = WidgetSize.square.size
            @MainActor func weather(_ change: (inout Reading) -> Void = { _ in }) throws -> Reading { try scene.reading(.weather, change) }
            @MainActor func air(_ change: (inout Reading) -> Void = { _ in }) throws -> Reading { try scene.reading(.air, change) }
            @MainActor func pollen(_ change: (inout Reading) -> Void = { _ in }) throws -> Reading { try scene.reading(.pollen, change) }
            @MainActor func radar(_ change: (inout Reading) -> Void = { _ in }) throws -> Reading { try scene.reading(.radar, change) }
            let long = ForecastPlace(name: "Llanfairpwllgwyngyllgogerychwyrndrobwllllantysiliogogogoch", latitude: 53.2, longitude: -4.2)

            try sheet.add("Example", scene.example(.weather))
            try sheet.add("Fresh", scene.card(.weather, weather()))
            try sheet.add("Refreshing by itself", scene.card(.weather, weather(), busy: true, automatic: true))
            let cold = try weather {
                $0.celsius = -12.4
                $0.feels = -19
                $0.weatherCode = 71
                $0.outlook[0] = DayOutlook(day: scene.today, low: -21, high: -11, rain: 100)
            }
            sheet.add("Below zero", scene.card(.weather, cold))
            try sheet.add("Partly cloudy, long city", scene.card(.weather, weather { $0.weatherCode = 2 }, place: long))
            try sheet.add("Hour chosen", scene.face(WeatherFace(reading: weather { $0.weatherCode = 95 }, place: scene.place, now: scene.now, old: false, chosen: 7)))
            try sheet.add("Refresh failed", scene.card(.weather, weather(), scene.age(hours: 0.2, failed: true)))
            try sheet.add("Two hours old", scene.card(.weather, weather(), scene.age(hours: 2)))
            try sheet.add("Answer of yesterday", scene.card(.weather, scene.reading(.weather, day: -1), scene.age(hours: 24)))
            let gaps = try weather {
                $0.forecastHours[4].temp = nil
                $0.forecastHours[5].temp = nil
                $0.outlook[1].rain = nil
                $0.feels = nil
            }
            sheet.add("Missing hours and rain", scene.card(.weather, gaps))
            let days = try weather {
                $0.forecastHours = []
                $0.outlook = [18.0, 19, 20, 21, 22, 23, 24].enumerated().map { (index: Int, low: Double) -> DayOutlook in
                    let day = scene.today.addingTimeInterval(Double(index) * 86400)
                    return DayOutlook(day: day, low: low, high: low + 9, rain: Double(index) * 15)
                }
            }
            sheet.add("No hours", scene.card(.weather, days))
            try sheet.add("One day, light", scene.card(.weather, weather { $0.outlook = Array($0.outlook.prefix(1)) }, finish: .pearl))
            try export("weather-" + language, columns: 4, cell: cell, sheet.take())

            try sheet.add("Example", scene.example(.air))
            try sheet.add("Fresh", scene.card(.air, air()))
            try sheet.add("Extremely poor", scene.card(.air, air { $0.aqi = 180 }))
            try sheet.add("Substance chosen", scene.face(AirFace(reading: air(), old: false, chosen: .coarse)))
            let falling = try air { $0.pollutants[2] = PollutantSeries(substance: .ozone, value: 99, hours: [PlaceHour(hour: "10:00", value: 99), PlaceHour(hour: "11:00", value: 40)]) }
            sheet.add("Peak now", scene.face(AirFace(reading: falling, old: false, chosen: .ozone)))
            try sheet.add("Refresh failed", scene.card(.air, air(), scene.age(hours: 0.2, failed: true)))
            try sheet.add("Two hours old, long city", scene.card(.air, air(), scene.age(hours: 2), place: long))
            let unknown = try air {
                $0.aqi = nil
                $0.pollutants[3] = PollutantSeries(substance: .nitrogen, value: nil)
            }
            sheet.add("Unknown index", scene.card(.air, unknown))
            let flat = try air { $0.pollutants = PollutantSeries.Substance.allCases.map { PollutantSeries(substance: $0, value: $0 == .fine ? 1234.5 : 11) } }
            sheet.add("No curves, large amount", scene.card(.air, flat))
            let night = (0..<24).map { PlaceHour(hour: "\($0):00", value: 0) }
            let broken = (0..<24).map { PlaceHour(hour: "\($0):00", value: (9...12).contains($0) ? nil : Double(8 + $0 % 7)) }
            let odd = try air {
                $0.pollutants[4] = PollutantSeries(substance: .ultraviolet, value: 0, hours: night)
                $0.pollutants[0] = PollutantSeries(substance: .fine, value: 8, hours: broken)
            }
            sheet.add("Zero and a gap", scene.card(.air, odd))
            try sheet.add("Light", scene.card(.air, air(), finish: .pearl))
            try sheet.add("Glass", scene.card(.air, air(), finish: .glass))
            try export("weather-air-" + language, columns: 4, cell: cell, sheet.take())

            try sheet.add("Example", scene.example(.pollen))
            try sheet.add("Fresh", scene.card(.pollen, pollen()))
            try sheet.add("Tomorrow", scene.face(PollenFace(reading: pollen(), now: scene.now, day: scene.today.addingTimeInterval(86400))))
            try sheet.add("Plant chosen", scene.face(PollenFace(reading: pollen(), now: scene.now, plant: "Ragweed")))
            @MainActor func plants(_ amounts: [Double?], _ count: Int = 6) throws -> Reading {
                try pollen { $0.plants = $0.plants.prefix(count).map { PlantForecast(labelTR: $0.labelTR, labelEN: $0.labelEN, amounts: amounts) } }
            }
            try sheet.add("Large amount", scene.card(.pollen, pollen { $0.plants[2] = PlantForecast(labelTR: "Kızılağaç", labelEN: "Alder", amounts: [1234, 0.4, 99.5]) }))
            try sheet.add("Nothing in the air", scene.card(.pollen, plants([0, 0, 0])))
            try sheet.add("Today unknown", scene.card(.pollen, plants([nil, 3, 12])))
            var short = try plants([5, 3, nil], 2)
            short.plantDays.removeLast()
            sheet.add("Two plants, two days", scene.card(.pollen, short))
            try sheet.add("Refresh failed", scene.card(.pollen, pollen(), scene.age(hours: 0.2, failed: true)))
            try sheet.add("Answer of yesterday", scene.card(.pollen, scene.reading(.pollen, day: -1), scene.age(hours: 24)))
            try sheet.add("Light", scene.card(.pollen, pollen(), finish: .pearl))
            try sheet.add("Glass", scene.card(.pollen, pollen(), finish: .glass))
            try export("weather-pollen-" + language, columns: 4, cell: cell, sheet.take())

            try sheet.add("Example", scene.example(.radar))
            try sheet.add("Fresh", scene.card(.radar, radar()))
            try sheet.add("Earlier picture", scene.face(RadarFace(reading: radar(), place: scene.place, tint: scene.tint, chosen: 1)))
            try sheet.add("No rain", scene.card(.radar, radar { $0.radarPictures = $0.radarPictures.mapValues { _ in RadarPicture(image: RadarTerrain.band, wet: false) } }))
            try sheet.add("Not readable", scene.card(.radar, radar { $0.radarPictures = [:] }))
            let holes = try radar {
                $0.radarSlots[1].available = false
                $0.radarSlots[5].available = false
            }
            sheet.add("Missing pictures", scene.card(.radar, holes))
            try sheet.add("One picture", scene.card(.radar, radar { for index in 0..<5 { $0.radarSlots[index].available = false } }))
            try sheet.add("Half an hour old", scene.card(.radar, radar(), scene.age(hours: 0.5, limit: 1200)))
            try sheet.add("Offline", scene.card(.radar, radar(), scene.age(hours: 0.1, limit: 1200, failed: true)))
            try sheet.add("Far north", scene.card(.radar, radar(), place: .init(name: "Longyearbyen", latitude: 78.2, longitude: 15.6)))
            try sheet.add("Light, long city", scene.card(.radar, radar(), place: long, finish: .pearl))
            try sheet.add("Glass", scene.card(.radar, radar(), finish: .glass))
            try export("weather-radar-" + language, columns: 4, cell: cell, sheet.take())

            sheet.add("No city", scene.start(.weather, nil))
            sheet.add("City chosen", scene.start(.air, scene.place))
            sheet.add("Long city", scene.start(.pollen, long))
            sheet.add("First answer on its way", scene.start(.radar, scene.place, busy: true))
            sheet.add("Offline", scene.start(.weather, scene.place, .service(.offline)))
            sheet.add("Source down", scene.start(.air, scene.place, .service(.server(503))))
            sheet.add("No pollen forecast", scene.start(.pollen, scene.place, .input(.noForecast)))
            sheet.add("Too far north for radar", scene.start(.radar, .init(name: "Alert", latitude: 86, longitude: -62)))
            sheet.add("Too many requests", scene.start(.radar, scene.place, .service(.limited)))
            sheet.add("Light", scene.start(.weather, scene.place, finish: .pearl))
            sheet.add("Light, failed", scene.start(.pollen, scene.place, .service(.timeout), finish: .pearl))
            try sheet.add("Link did not open", scene.card(.air, air(), notice: .failed(SourceCredit.failure(english: english))))
            try export("weather-start-" + language, columns: 4, cell: cell, sheet.take())
        }
        // Turkish words beside a clock with twelve hours are the longest times.
        OrbitLanguage.snapshot = OrbitFormat(choice: .system, languages: ["tr"], region: Locale(identifier: "en_US"))
        let scene = WeatherScene(), sheet = StateSheet()
        try sheet.add("Weather, old", scene.card(.weather, scene.reading(.weather), scene.age(hours: 2)))
        try sheet.add("Air, old", scene.card(.air, scene.reading(.air), scene.age(hours: 2)))
        try sheet.add("Substance chosen", scene.face(AirFace(reading: scene.reading(.air), old: false, chosen: .coarse)))
        try sheet.add("Radar", scene.face(RadarFace(reading: scene.reading(.radar), place: scene.place, tint: scene.tint, chosen: 2)))
        try export("weather-clock-tr", columns: 4, cell: WidgetSize.square.size, sheet.take())
    }
}

/// One cell per statement keeps the type checker fast.
@MainActor private final class StateSheet {
    private var cells: [(String, AnyView)] = []
    func add(_ name: String, _ view: AnyView) { cells.append((name, view)) }
    func take() -> [(String, AnyView)] {
        defer { cells = [] }
        return cells
    }
}

/// The examples moved to the present day, because the age of an answer is
/// measured with the clock of this Mac.
@MainActor private struct WeatherScene {
    let now = Date.now
    let place = ForecastPlace(name: "İzmir", latitude: 38.42, longitude: 27.14)
    let tint = Color.rgb(0x65E7E1)
    var today: Date { Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 86400).rounded(.down) * 86400) }

    func reading(_ kind: Kind, day: Double = 0, _ change: (inout Reading) -> Void = { _ in }) throws -> Reading {
        var reading = try XCTUnwrap(SourceExamples.reading(kind))
        let first = today.addingTimeInterval(day * 86400)
        for index in reading.outlook.indices {
            let old = reading.outlook[index]
            reading.outlook[index] = DayOutlook(day: first.addingTimeInterval(Double(index) * 86400), low: old.low, high: old.high, rain: old.rain)
        }
        reading.plantDays = reading.plantDays.indices.map { first.addingTimeInterval(Double($0) * 86400) }
        if kind == .radar {
            reading.radarSlots = (0..<6).map { (now.addingTimeInterval(Double($0 - 5) * 600), true) }
            for slot in reading.radarSlots { reading.radarPictures[slot.time] = RadarPicture(image: RadarTerrain.band, wet: true) }
        }
        change(&reading)
        return reading
    }
    func age(hours: Double = 0, limit: TimeInterval = 3600, failed: Bool = false) -> WorkAge {
        WorkAge(date: now.addingTimeInterval(-hours * 3600), limit: limit, failed: failed, offline: failed)
    }

    func example(_ kind: Kind) throws -> AnyView {
        let reading = try XCTUnwrap(SourceExamples.reading(kind))
        return surface(.dusk, PlaceCard(kind: kind, reading: reading, place: PlaceExample.place(kind), tint: tint, age: WorkAge(example: true),
                                        preview: true, moment: PlaceExample.moment(kind)))
    }
    func card(_ kind: Kind, _ reading: Reading, _ age: WorkAge? = nil, place: ForecastPlace? = nil, busy: Bool = false, automatic: Bool = false,
              notice: WorkNotice? = nil, finish: Finish = .dusk) -> AnyView {
        surface(finish, PlaceCard(kind: kind, reading: reading, place: place ?? self.place, tint: tint, age: age ?? self.age(), busy: busy, automatic: automatic,
                                  moment: now, notice: .constant(notice)))
    }
    /// A choice inside a face, at the place where the card shows it.
    func face<Face: View>(_ face: Face) -> AnyView {
        surface(.dusk, face.padding(.top, 40).frame(width: 288, height: 288, alignment: .top))
    }
    func start(_ kind: Kind, _ place: ForecastPlace?, _ issue: SourceIssue? = nil, busy: Bool = false, finish: Finish = .dusk) -> AnyView {
        surface(finish, PlaceIntro(kind: kind, place: place, tint: tint, busy: busy, issue: issue, browsing: .constant(false), choose: { _ in }, connect: {}))
    }
    private func surface<Content: View>(_ finish: Finish, _ content: Content) -> AnyView {
        AnyView(content.frame(width: 288, height: 288).padding(WidgetSize.inset).background { GlassFinish(style: finish, demo: true) }
            .environment(\.colorScheme, finish == .pearl ? .light : .dark))
    }
}
