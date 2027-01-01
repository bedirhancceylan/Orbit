import AppKit
import SwiftUI
import XCTest
@testable import Desk

/// Opens every card of the catalog as the real window of the desktop on the screen of a
/// disposable Mac and measures what the window server has: the window, the card that is
/// visible in it, what is left in the corners, the same card after a new start and the
/// same card from an old layout. Runs only with ORBIT_RULER, the folder for the results.
final class CardRulerTests: XCTestCase {
    private struct Shot {
        var visible = CGRect.zero, scale: CGFloat = 1, residue = 0, radii: [CGFloat] = []
    }
    /// The picture of one window alone, with its transparency.
    @MainActor private func shot(_ window: NSWindow, radius: CGFloat, to url: URL) throws -> Shot {
        // The shadow is a window of its own that hangs on the card, and the picture would hold both.
        let others = window.childWindows ?? []
        others.forEach { window.removeChildWindow($0); $0.orderOut(nil) }
        defer { others.forEach { window.addChildWindow($0, ordered: .below) } }
        RunLoop.main.run(until: .now + 0.05)
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        tool.arguments = ["-x", "-o", "-l", String(window.windowNumber), url.path]
        try tool.run()
        tool.waitUntilExit()
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: url)), "No picture of the window")
        let wide = bitmap.pixelsWide, high = bitmap.pixelsHigh, scale = CGFloat(wide) / window.frame.width
        XCTAssertEqual(scale, window.backingScaleFactor, accuracy: 0.02, "The picture holds more than the window")
        func alpha(_ x: Int, _ y: Int) -> CGFloat { bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0 }
        var result = Shot(scale: scale), left = wide, right = -1, top = high, bottom = -1
        let r = radius * scale, edge = 1.5
        for y in 0..<high {
            for x in 0..<wide where x < Int(r) || x >= wide - Int(r) || y < 3 || y >= high - 3 || y % 8 == 0 {
                let a = alpha(x, y)
                guard a > 0.04 else { continue }
                left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y)
                // Outside of the round corner nothing may be left.
                let dx = max(r - CGFloat(x) - 0.5, CGFloat(x) + 0.5 - (CGFloat(wide) - r), 0), dy = max(r - CGFloat(y) - 0.5, CGFloat(y) + 0.5 - (CGFloat(high) - r), 0)
                if dx > 0, dy > 0, hypot(dx, dy) > r + edge * scale { result.residue += 1 }
            }
        }
        result.visible = CGRect(x: CGFloat(left) / scale, y: CGFloat(top) / scale, width: CGFloat(right - left + 1) / scale, height: CGFloat(bottom - top + 1) / scale)
        // How far the card begins from each corner on the diagonal says how round it is.
        for (sx, sy) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
            let far = (0..<Int(r)).first { alpha(sx == 0 ? $0 : wide - 1 - $0, sy == 0 ? $0 : high - 1 - $0) > 0.5 } ?? Int(r)
            result.radii.append((CGFloat(far) * 2.0.squareRoot() / (2.0.squareRoot() - 1) / scale * 10).rounded() / 10)
        }
        return result
    }
    @MainActor private func open(_ url: URL) throws -> (Desktop, DeskPanel) {
        let desk = Desktop(file: LayoutFile(url: url))
        desk.restore()
        RunLoop.main.run(until: .now + 0.05)
        XCTAssertNil(desk.failure)
        return (desk, try XCTUnwrap(desk.panels.values.first, "The card has no window"))
    }
    @MainActor private func close(_ desk: Desktop) {
        desk.flush()
        desk.hasStarted = false
        desk.panels.values.forEach { $0.dispose() }
        desk.panels.removeAll()
    }
    /// An application that runs reads its events all the time, a test never does. Until the first look at
    /// them the window server reports no window as visible, and no card on the desktop takes a reading.
    @MainActor private func takeEvents(for time: TimeInterval = 0) {
        let end = Date.now + time
        repeat {
            let pause: Date = min(end, Date.now + 0.1)
            if let event = NSApp.nextEvent(matching: .any, until: pause, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
        } while Date.now < end
    }
    private func words(_ size: CGSize) -> String { "\((size.width * 10).rounded() / 10)×\((size.height * 10).rounded() / 10)" }

    @MainActor func testEveryCardAsARealWindow() throws {
        guard let path = ProcessInfo.processInfo.environment["ORBIT_RULER"] else { throw XCTSkip("Set ORBIT_RULER to measure every card on a disposable Mac.") }
        let folder = URL(fileURLWithPath: path, isDirectory: true), files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = NSApplication.shared.setActivationPolicy(.accessory)
        let helper = Process(), second = ProcessInfo.processInfo.environment["ORBIT_SECOND_DISPLAY"]
        if let second {
            helper.executableURL = URL(fileURLWithPath: second)
            try helper.run()
            let end = Date.now + 8
            while NSScreen.screens.count < 2, Date.now < end { RunLoop.main.run(until: .now + 0.1) }
        }
        defer { if helper.isRunning { helper.terminate() } }
        takeEvents()
        let screens = NSScreen.screens
        var rows = ["screen\tpoints per pixel\tcard\twindow\tseen by macOS\tvisible\tcorner residue\troundness\tafter a new start\tfrom an old layout"]
        func note() { try? rows.joined(separator: "\n").write(to: folder.appendingPathComponent("ruler.tsv"), atomically: true, encoding: .utf8) }
        let shelf = Desktop(file: LayoutFile(url: files.temporaryDirectory.appendingPathComponent(UUID().uuidString))), entries = shelf.catalog("", group: .all)
        for (n, screen) in screens.enumerated() {
            for entry in entries {
                try autoreleasepool {
                    let home = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try files.createDirectory(at: home, withIntermediateDirectories: true)
                    defer { try? files.removeItem(at: home) }
                    let url = home.appendingPathComponent("layout.json"), room = screen.visibleFrame
                    var record = entry.draft(in: shelf).record
                    record.id = UUID()
                    record.locked = false
                    record.origin = CGPoint(x: room.minX + 120, y: room.minY + 160)
                    try LayoutFile(url: url).save([record], preferences: .init())
                    let (desk, panel) = try open(url)
                    RunLoop.main.run(until: .now + 0.35)
                    let name = "\(n + 1)-\(entry.dragKey)", frame = panel.frame
                    let info = (CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(panel.windowNumber)) as? [[String: Any]])?.first
                    let server = (info?[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } ?? .zero
                    let picture = try shot(panel, radius: panel.tile.cardRadius * panel.tile.scale, to: folder.appendingPathComponent(name + ".png"))
                    XCTAssertEqual(server.size, frame.size, name)
                    XCTAssertEqual(picture.visible.size.width, frame.width, accuracy: 1, "\(name) fills its window")
                    XCTAssertEqual(picture.visible.size.height, frame.height, accuracy: 1, "\(name) fills its window")
                    XCTAssertEqual(picture.residue, 0, "\(name) leaves nothing in the corners")
                    XCTAssertTrue([168, 320].contains((frame.height / panel.tile.scale).rounded()) && (frame.width / panel.tile.scale).rounded() == 320, "\(name) \(frame.size)")
                    XCTAssertEqual(panel.screen, screen, "\(name) is on its screen")
                    close(desk)
                    var again = "–", old = "–"
                    if n == 0 {
                        let (next, copy) = try open(url)
                        again = copy.frame == frame ? "same" : "\(copy.frame)"
                        XCTAssertEqual(copy.frame, frame, "\(name) after a new start")
                        close(next)
                        // Written the way a version did that knew small cards and no screens.
                        var row = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? [String: Any])
                        for key in ["spot", "followsStyle", "followsScale"] { row[key] = nil }
                        row["compact"] = true
                        row["scale"] = 0.68
                        try? files.removeItem(at: url)
                        try JSONSerialization.data(withJSONObject: ["version": 1, "items": [row]]).write(to: url)
                        let (past, small) = try open(url)
                        old = words(small.frame.size)
                        XCTAssertEqual(small.frame.width, 320 * small.tile.scale, accuracy: 0.6, "\(name) from an old layout")
                        XCTAssertEqual(small.frame.height, frame.height / panel.tile.scale * small.tile.scale, accuracy: 0.6, "\(name) from an old layout")
                        close(past)
                    }
                    rows.append([String(n + 1), String(format: "%.0f", picture.scale), entry.dragKey, words(frame.size), words(server.size), words(picture.visible.size),
                                 String(picture.residue), picture.radii.map { "\($0)" }.joined(separator: " "), again, old].joined(separator: "\t"))
                    note()
                }
            }
        }
        print("RULER \(screens.count) screens, \(rows.count - 1) windows, scales \(screens.map(\.backingScaleFactor))")
        guard second != nil else { return }
        XCTAssertEqual(screens.count, 2, "The second display never appeared")
        guard screens.count == 2 else { return }
        try leaveAndReturn(helper, folder: folder)
    }

    /// The usage card on "Now" and on "Last minute", above a neighbour at the usual distance.
    @MainActor func testBothTabsOfTheUsageCardKeepTheWindowAndTheNeighbour() throws {
        guard let path = ProcessInfo.processInfo.environment["ORBIT_RULER"] else { throw XCTSkip("Set ORBIT_RULER to measure every card on a disposable Mac.") }
        let folder = URL(fileURLWithPath: path, isDirectory: true), files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = NSApplication.shared.setActivationPolicy(.accessory)
        let home = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: home) }
        let url = home.appendingPathComponent("layout.json"), room = try XCTUnwrap(NSScreen.screens.first).visibleFrame
        let above = Record(kind: .system, origin: CGPoint(x: room.minX + 120, y: room.minY + 160 + 180), locked: false)
        let under = Record(kind: .clock, origin: CGPoint(x: room.minX + 120, y: room.minY + 160), locked: false)
        try LayoutFile(url: url).save([above, under], preferences: .init())
        let desk = Desktop(file: LayoutFile(url: url))
        desk.restore()
        defer { close(desk) }
        let usage = try XCTUnwrap(desk.panels[above.id]), neighbour = try XCTUnwrap(desk.panels[under.id])
        let frame = usage.frame, other = neighbour.frame, zoom = frame.width / 320
        /// Presses the card, in points of its usual size from the top left corner.
        @MainActor func press(_ x: CGFloat, _ y: CGFloat) throws {
            let place = CGPoint(x: x * zoom, y: frame.height - y * zoom)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                usage.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(with: type, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                                 windowNumber: usage.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
            }
        }
        @MainActor func measured() -> Bool { usage.tile.meterSession.snapshot?.system.contains { $0.number != nil } == true }
        // On the tab that is chosen already. A card takes its first reading once its window has read an event.
        try press(191, 33)
        let end = Date.now + 10
        while !measured(), Date.now < end { takeEvents(for: 0.1) }
        XCTAssertTrue(measured(), "The card never got a reading")
        XCTAssertEqual(frame.minX, other.minX)
        XCTAssertEqual(frame.minY - other.maxY, 12, accuracy: 0.5)
        var rows = ["tab\twindow\tvisible\tcorner residue\troundness\tneighbour"]
        for (name, x) in [("now", CGFloat(191)), ("minute", CGFloat(256))] {
            // The middle of one half of the switch at the top of the card.
            try press(x, 33)
            takeEvents(for: 0.5)
            let file = folder.appendingPathComponent("usage-" + name + ".png")
            let picture = try shot(usage, radius: usage.tile.cardRadius * usage.tile.scale, to: file)
            // The selected plate is brighter than the track in both finishes.
            // Sample both plates above the glyphs. Their widths follow the language.
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: file)))
            func plate(_ centre: Int) throws -> CGFloat {
                let readings = try (-5...5).map { offset -> CGFloat in
                    let px = Int(CGFloat(centre + offset) * zoom * picture.scale)
                    return try XCTUnwrap(bitmap.colorAt(x: px, y: Int(24 * zoom * picture.scale))?.usingColorSpace(.sRGB)).brightnessComponent
                }
                return readings.sorted()[readings.count / 2]
            }
            let now = try plate(191), minute = try plate(256)
            XCTAssertGreaterThan(name == "minute" ? minute - now : now - minute, 0.025,
                                 "Wrong selected plate on \(name), now \(now), minute \(minute)")
            XCTAssertEqual(usage.frame, frame, name)
            XCTAssertEqual(neighbour.frame, other, name)
            XCTAssertEqual(picture.visible.size.width, frame.width, accuracy: 1, name)
            XCTAssertEqual(picture.visible.size.height, frame.height, accuracy: 1, name)
            XCTAssertEqual(picture.residue, 0, name)
            rows.append([name, words(usage.frame.size), words(picture.visible.size), String(picture.residue), picture.radii.map { "\($0)" }.joined(separator: " "),
                         words(neighbour.frame.size)].joined(separator: "\t"))
        }
        try rows.joined(separator: "\n").write(to: folder.appendingPathComponent("usage.tsv"), atomically: true, encoding: .utf8)
    }

    /// The fields of an example in the catalog against those of the card, both in real windows and on a light
    /// and a dark Mac. A prompt of the system looks like this only here: a picture drawn beside the
    /// screen leaves out that it is dimmed.
    @MainActor func testFieldsOfAnExampleLookLikeTheOnesOnTheDesktop() throws {
        guard let path = ProcessInfo.processInfo.environment["ORBIT_RULER"] else { throw XCTSkip("Set ORBIT_RULER to measure every card on a disposable Mac.") }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = NSApplication.shared.setActivationPolicy(.accessory)
        let desk = Desktop(file: LayoutFile(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        let room = try XCTUnwrap(NSScreen.screens.first).visibleFrame
        defer { NSApp.appearance = nil }
        /// The brightest point of an area of the card, which is 320 points wide and high.
        @MainActor func brightest(_ view: AnyView, _ area: CGRect, _ name: String) throws -> Double {
            let window = NSWindow(contentRect: CGRect(x: room.minX + 120, y: room.minY + 160, width: 320, height: 320), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.contentView = NSHostingView(rootView: view)
            defer { window.contentView = nil; window.close() }
            window.orderFrontRegardless()
            takeEvents(for: 0.4)
            let file = folder.appendingPathComponent(name + ".png"), scale = try shot(window, radius: 36, to: file).scale
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: file)))
            var top: CGFloat = 0
            for y in Int(area.minY * scale)..<Int(area.maxY * scale) {
                for x in Int(area.minX * scale)..<Int(area.maxX * scale) { top = max(top, bitmap.colorAt(x: x, y: y)?.brightnessComponent ?? 0) }
            }
            return Double(top) * 255
        }
        for (look, name) in [(NSAppearance.Name.aqua, "light"), (NSAppearance.Name.darkAqua, "dark")] {
            NSApp.appearance = NSAppearance(named: look)
            for (kind, area) in [(Kind.convert, CGRect(x: 284, y: 74, width: 20, height: 32)), (Kind.calendar, CGRect(x: 70, y: 270, width: 60, height: 24))] {
                let example = try brightest(AnyView(CatalogArtwork(tile: CatalogEntry.tool(kind).draft(in: desk))), area, "field-\(kind.rawValue)-\(name)-catalog")
                let card = try brightest(AnyView(DesktopFace(tile: Tile(Record(kind: kind)), desk: desk, chrome: PanelChrome())), area, "field-\(kind.rawValue)-\(name)-desktop")
                XCTAssertEqual(example, card, accuracy: 12, "\(kind.rawValue) on a \(name) Mac")
            }
        }
    }

    /// A card on the second display when that display is unplugged and comes back.
    @MainActor private func leaveAndReturn(_ helper: Process, folder: URL) throws {
        let files = FileManager.default, home = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: home) }
        let url = home.appendingPathComponent("layout.json"), main = NSScreen.screens[0], other = NSScreen.screens[1]
        let items = [main, other].enumerated().map { n, screen in
            Record(kind: n == 0 ? .moon : .clock, origin: CGPoint(x: screen.visibleFrame.minX + 200, y: screen.visibleFrame.minY + 200), locked: false)
        }
        try LayoutFile(url: url).save(items, preferences: .init())
        let desk = Desktop(file: LayoutFile(url: url))
        desk.restore()
        RunLoop.main.run(until: .now + 0.3)
        let stays = try XCTUnwrap(desk.panels[items[0].id]), travels = try XCTUnwrap(desk.panels[items[1].id])
        let before = (stays.frame, travels.frame)
        XCTAssertTrue(other.frame.contains(before.1))
        helper.terminate()
        var end = Date.now + 8
        while NSScreen.screens.count > 1, Date.now < end { RunLoop.main.run(until: .now + 0.1) }
        desk.displays()
        RunLoop.main.run(until: .now + 2)
        let alone = NSScreen.screens[0].visibleFrame
        XCTAssertEqual(stays.frame, before.0, "A card on the other display stays where it is")
        XCTAssertTrue(alone.contains(travels.frame) && travels.isVisible, "The card of the lost display is in sight: \(travels.frame)")
        XCTAssertFalse(travels.frame.intersects(stays.frame))
        let back = Process()
        back.executableURL = helper.executableURL
        try back.run()
        defer { back.terminate() }
        end = Date.now + 8
        while NSScreen.screens.count < 2, Date.now < end { RunLoop.main.run(until: .now + 0.1) }
        desk.displays()
        RunLoop.main.run(until: .now + 2)
        let result = "before \(before.1)\nalone \(travels.frame)\nscreens \(NSScreen.screens.map(\.frame))"
        try result.write(to: folder.appendingPathComponent("displays.txt"), atomically: true, encoding: .utf8)
        print("RULER display left and came back: \(travels.frame == before.1 ? "same place" : "\(travels.frame), was \(before.1)")")
        XCTAssertEqual(stays.frame, before.0)
        close(desk)
    }
}
