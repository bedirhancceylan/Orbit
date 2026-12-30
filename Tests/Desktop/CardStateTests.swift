import XCTest
import SwiftUI
import AppKit
@testable import Desk

/// States that the catalog does not show, side by side for review. Runs only
/// with ORBIT_CARD_SHEETS. Every value comes from an example.
final class CardStateTests: XCTestCase {
    @MainActor private func export(_ name: String, columns: Int, cell: CGSize, _ faces: [(String, AnyView)]) throws {
        guard let path = ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"] else {
            throw XCTSkip("Set ORBIT_CARD_SHEETS to export card states.")
        }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let rows = (faces.count + columns - 1) / columns
        let size = CGSize(width: CGFloat(columns) * (cell.width + 16) + 16, height: CGFloat(rows) * (cell.height + 36) + 8)
        let grid = VStack(alignment: .leading, spacing: 8) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 16) {
                    ForEach(row * columns..<min((row + 1) * columns, faces.count), id: \.self) { i in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(faces[i].0).font(.system(size: 13, weight: .semibold)).frame(height: 20)
                            faces[i].1.frame(width: cell.width, height: cell.height)
                                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                        }.foregroundStyle(.white)
                    }
                }
            }
        }.padding(16).frame(width: size.width, height: size.height, alignment: .topLeading).background(Color(white: 0.3))
        let bitmap = try CardSheetTests.image(grid, size, scale: 2, settle: 0.4)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: folder.appendingPathComponent("states-\(name).png"))
    }

    @MainActor func testNovaMirrorsOtherCounters() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        let colors = GapPalette(dark: true), now = Date(timeIntervalSince1970: 1_798_609_140)
        @MainActor func face(_ kind: Kind, _ options: [String: String], minutes: Double, label: String = "") throws -> AnyView {
            let tile = Tile(Record(kind: kind))
            tile.options = options
            tile.options["anchor"] = String(now.timeIntervalSince1970 - minutes * 60)
            tile.label = label
            let counter = try XCTUnwrap(GapConflict(tile, at: now))
            return AnyView(ZStack(alignment: .topLeading) {
                colors.card
                GapCounterStrip(counter: counter, now: now, colors: colors, visible: false, reduced: true).position(x: 160, y: 46)
                GapHourRow(origin: CounterTimeline(counter, now: now).origin, colors: colors, twelveHour: nil).position(x: 160, y: 96)
            }.frame(width: 320, height: 168).foregroundStyle(colors.text))
        }
        let plan = ["focus": "48", "rest": "5", "long": "15", "rounds": "4"]
        for english in [false, true] {
            OrbitLanguage.english = english
            try export("nova-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 320, height: 168), [
                ("Pomodoro, 16 min in", face(.pomodoro, plan, minutes: 16)),
                ("Pomodoro with a topic", face(.pomodoro, plan, minutes: 41, label: "Diferansiyel denklemler")),
                ("Pomodoro on a break", face(.pomodoro, plan, minutes: 50)),
                ("Before the long break", face(.pomodoro, plan, minutes: 48 * 3 + 15 + 30)),
                ("Stopwatch", face(.stopwatch, ["laps": "300,1500"], minutes: 38)),
                ("Long stopwatch", face(.stopwatch, [:], minutes: 200))
            ])
        }
    }

    @MainActor func testTemperatureStates() throws {
        let previous = OrbitLanguage.snapshot
        defer { OrbitLanguage.snapshot = previous }
        func face(_ choice: String = "", light: Bool = false, _ change: (inout MeterReadings) -> Void = { _ in }) -> AnyView {
            var data = SystemPreview.sample
            change(&data)
            return AnyView(SensorTool(kind: .temperature, data: data, heat: .constant(choice), refresh: {})
                .frame(width: 344, height: 176).background(light ? Color.white : Color(red: 0.035, green: 0.043, blue: 0.063))
                .environment(\.colorScheme, light ? .light : .dark))
        }
        for english in [false, true] {
            OrbitLanguage.english = english
            try export("temperature-" + (english ? "en" : "tr"), columns: 3, cell: .init(width: 344, height: 176), [
                ("Battery", face()), ("CPU", face("cpu")), ("GPU", face("gpu")),
                ("Battery, light", face(light: true)), ("CPU, light", face("cpu", light: true)),
                ("Critical", face("cpu") { $0.powerSource?.thermal = .critical; $0.heat?.cpu = .init(value: 103.4, warmest: 108, count: 12) }),
                ("GPU asleep", face("gpu") { $0.heat?.gpu = nil }),
                ("Battery only", face { $0.heat = nil }),
                ("No sensor, nominal", face { $0.heat = nil; $0.powerSource?.celsius = nil }),
                ("No sensor, fair", face { $0.heat = nil; $0.powerSource?.celsius = nil; $0.powerSource?.thermal = .fair }),
                ("No sensor, serious", face { $0.heat = nil; $0.powerSource?.celsius = nil; $0.powerSource?.thermal = .serious }),
                ("No sensor, critical", face { $0.heat = nil; $0.powerSource?.celsius = nil; $0.powerSource?.thermal = .critical })
            ])
        }
        // What the Mac that runs this test really has. A virtual Mac has no controller.
        let start = ContinuousClock.now
        let reading = HeatSensors.shared.read()
        let first = start.duration(to: .now), again = ContinuousClock.now
        _ = HeatSensors.shared.read()
        let line = "SENSORS \(String(describing: reading)) first \(first) next \(again.duration(to: .now))\n"
        let folder = try XCTUnwrap(ProcessInfo.processInfo.environment["ORBIT_CARD_SHEETS"])
        try line.write(toFile: folder + "/sensors.txt", atomically: true, encoding: .utf8)
    }
}
