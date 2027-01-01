// What each group of layers of the river costs the WindowServer. Only for a disposable Mac.
// river.sh compiles this file with the real sources of the river, once for each version.
//   river measure VERSION HOUR TURN SECONDS FILE   one turn, the second one backwards
//   river table FILE                               the means, sorted by what a group costs
import AppKit
import QuartzCore
import SwiftUI

/// The only thing that the river asks of the rest of the app.
enum ClockSolarDisplay {
    static func rounded(_ date: Date) -> Date { Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded() * 60) }
}

/// Seconds on the clock of the scene: a deer bows and the birds fly, and later it walks away.
let calm = 472.0, walk = 505.0
let cardScale: CGFloat = 0.68, plateSize = CGSize(width: 252, height: 252)
let groups = ["sky", "clouds", "birds", "mist", "herd", "land", "light on the water", "rings", "animal", "reflection", "flies", "shade"]

/// One way to show the card. Everything starts from the card as it is.
struct Row {
    let name: String
    var without: Set<String> = [], only: String?
    /// Second of the scene. Every row shows the same seconds again.
    var second = calm
    /// Changes a motion before it is played, or drops it.
    var motion: ((CALayer, String, CAAnimation) -> CAAnimation?)?
    var change: (@MainActor (Stand) -> Void)?
    var round = true
}

@MainActor final class Model: ObservableObject {
    @Published var shade = true
    @Published var round = true
}

/// The card on the desktop, with stand-ins for its words.
struct Face: View {
    @ObservedObject var model: Model
    let light: RiverLight

    var body: some View {
        ZStack {
            Color(red: 0.035, green: 0.043, blue: 0.063)
            ZStack {
                RiverScene(light: light, still: false).id(light.visitor)
                if model.shade {
                    RiverShade()
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(verbatim: "Monday").font(.system(size: 16, weight: .semibold))
                            Spacer()
                            Text(verbatim: "1 Jan").font(.system(size: 14, weight: .medium))
                        }.frame(height: 42)
                        Spacer()
                        Text(verbatim: "39%").font(.system(size: 37, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(verbatim: "14 hours left").font(.system(size: 14, weight: .medium))
                        Capsule().fill(.white.opacity(0.25)).frame(width: 216, height: 2.5).padding(.top, 8)
                    }.frame(width: 216).padding(.bottom, 14).foregroundStyle(.white)
                }
            }
            .frame(width: plateSize.width, height: plateSize.height)
            .scaleEffect(320 / plateSize.width)
            .frame(width: 320, height: 320)
            .shadow(color: .black.opacity(0), radius: 1.35, y: 1)
        }
        .frame(width: 320, height: 320)
        .clipShape(RoundedRectangle(cornerRadius: model.round ? 36 : 0, style: .continuous))
        .environment(\.colorScheme, .dark)
        .scaleEffect(cardScale)
        .frame(width: 320 * cardScale, height: 320 * cardScale)
    }
}

@MainActor final class Stand {
    private struct Saved {
        let layer: CALayer, motions: [(key: String, motion: CAAnimation)]
        let sublayers: [CALayer]?, hidden: Bool, grouped: Bool, contents: Any?, cell: CGRect
    }
    let model = Model(), window: NSWindow, host: NSHostingView<Face>, hour: Int
    /// The layers that stand directly in the plateSize of the sky and in that of the rest, with their groups.
    private(set) var sheets: [(tree: CALayer, parts: [(layer: CALayer, group: String)])] = []
    private var saved: [Saved] = [], halves: [ObjectIdentifier: CGImage] = [:], media = 0.0

    init(_ hour: Int) {
        self.hour = hour
        let screen = NSScreen.main?.frame ?? CGRect(x: 0, y: 0, width: 1024, height: 768), side = 320 * cardScale
        host = NSHostingView(rootView: Face(model: model, light: RiverLight(hour: hour, minute: 20)))
        host.sizingOptions = []
        window = NSWindow(contentRect: CGRect(x: 120, y: (screen.height - 120 - side).rounded(), width: side, height: side), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.ignoresMouseEvents = true
        // Both versions begin at the same second, whatever the clock of the Mac says.
        media = CACurrentMediaTime()
        EndlessMotion.held = .init(media: media, date: 800_000_000 - RiverVisit.clock(Date(timeIntervalSinceReferenceDate: 800_000_000)) + calm - 1)
        window.contentView = host
        host.wantsLayer = true
        window.orderFrontRegardless()
        wait(3)
        EndlessMotion.held = nil
    }

    private func stages(_ view: NSView) -> [RiverStage] { (view as? RiverStage).map { [$0] } ?? view.subviews.flatMap(stages) }

    /// Finds the group of every layer from the recording that the layers were built from.
    func sort() -> String? {
        let found = stages(host)
        guard found.count == 2 else { return "\(found.count) stages instead of 2" }
        let light = RiverLight(hour: hour, minute: 20)
        for (stage, part) in zip(found, [RiverLayers.Part.sky, .life]) {
            guard let tree = stage.layer?.sublayers?.first, !tree.isHidden, let layers = tree.sublayers else { return "the layers never came" }
            let shelf = RiverShelf()
            shelf.open(now: calm - 1, density: 1)
            let names = Self.names(RiverBrush(shelf, plateSize, light).record(part, in: plateSize), part), own = layers.filter { $0.name != "beat" }
            guard names.count == own.count else { return "\(own.count) layers for \(names.count) parts" }
            sheets.append((tree, zip(own, names).map { ($0, $1) } + layers.filter { $0.name == "beat" }.map { ($0, "beat") }))
        }
        func all(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(all) }
        saved = sheets.flatMap { all($0.tree) }.map { layer in
            Saved(layer: layer, motions: (layer.animationKeys() ?? []).compactMap { key in layer.animation(forKey: key).map { (key, $0) } },
                  sublayers: layer.sublayers, hidden: layer.isHidden, grouped: layer.allowsGroupOpacity, contents: layer.contents, cell: layer.contentsRect)
        }
        return nil
    }
    private static func names(_ reel: RiverReel, _ part: RiverLayers.Part) -> [String] {
        var place = 0
        return reel.parts.map { one in
            let period = one.reel?.period ?? 0
            func lasts(_ seconds: [Double]) -> Bool { seconds.contains { abs($0 - period) < 0.01 } }
            if part == .sky {
                if lasts([47]) { return "birds" }
                return lasts((0..<4).map { 460 / (0.9 + 0.22 * Double($0)) }) ? "clouds" : "sky"
            }
            if one.kind == .window { place = 1; return "reflection" }
            if lasts([10 * .pi]) { place = 2; return "rings" }
            switch place {
            case 0:
                if one.kind == .picture { return "land" }
                if lasts([2 * .pi / 0.83]) { return "light on the water" }
                return lasts((0..<5).map { 420 / (1.6 + 0.5 * Double($0)) }) ? "mist" : "herd"
            case 1: return "animal"
            default: return lasts([2 * .pi / 0.31]) ? "flies" : "rings"
            }
        }
    }

    func wait(_ seconds: Double) {
        let end = Date(timeIntervalSinceNow: seconds)
        while Date() < end { if !RunLoop.main.run(mode: .default, before: end) { Thread.sleep(forTimeInterval: 0.005) } }
    }

    func layers(_ wanted: (CALayer) -> Bool) -> [CALayer] { saved.map(\.layer).filter(wanted) }
    var present: [String] { groups.filter { name in name == "shade" || sheets.contains { $0.parts.contains { $0.group == name } } } }

    /// Puts everything back, then shows the card in the way of this row.
    func show(_ row: Row) {
        model.shade = row.only == nil ? !row.without.contains("shade") : row.only == "shade"
        model.round = row.round
        host.layer?.cornerCurve = .continuous
        host.layer?.cornerRadius = row.round ? 36 * cardScale : 0
        host.layer?.masksToBounds = row.round
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let begin = media + row.second - (calm - 1)
        for plateSize in sheets {
            plateSize.tree.sublayers = plateSize.parts.filter { part in
                if part.group == "beat" { return row.only == nil || row.only == "animal" }
                return row.only.map { $0 == part.group } ?? !row.without.contains(part.group)
            }.map(\.layer)
        }
        for one in saved {
            (one.layer.isHidden, one.layer.allowsGroupOpacity, one.layer.contents, one.layer.contentsRect) = (one.hidden, one.grouped, one.contents, one.cell)
            // The sheets themselves were filled above.
            let plateSize = sheets.contains { $0.tree === one.layer }
            if !plateSize, one.sublayers?.count != one.layer.sublayers?.count { one.layer.sublayers = one.sublayers }
        }
        row.change?(self)
        for one in saved {
            one.layer.removeAllAnimations()
            for (key, motion) in one.motions {
                guard let change = row.motion else { one.layer.add(motion, forKey: key); continue }
                guard let copy = motion.copy() as? CAAnimation, let next = change(one.layer, key, copy) else { continue }
                one.layer.add(next, forKey: key)
            }
        }
        // Inside of the sheets it is the second that the row wants.
        let now = CACurrentMediaTime()
        for plateSize in sheets { plateSize.tree.timeOffset = begin - now }
        CATransaction.commit()
        CATransaction.flush()
    }

    /// Every picture with half its pixels in both directions.
    func half(_ layer: CALayer) {
        guard let image = picture(layer) else { return }
        let id = ObjectIdentifier(image)
        if halves[id] == nil, let space = CGColorSpace(name: CGColorSpace.sRGB),
           let context = CGContext(data: nil, width: max(1, image.width / 2), height: max(1, image.height / 2), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
            context.draw(image, in: CGRect(x: 0, y: 0, width: context.width, height: context.height))
            halves[id] = context.makeImage()
        }
        layer.contents = halves[id] ?? image
    }
    func isEmpty(_ layer: CALayer) -> Bool {
        guard let image = picture(layer) else { return layer.isHidden }
        guard let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return false }
        return !(0..<CFDataGetLength(data)).contains { bytes[$0] != 0 }
    }
    private(set) lazy var empties: [CALayer] = layers { $0.sublayers == nil && isEmpty($0) }

    /// Layers, motions and pixels of a group, for the log.
    func count(_ group: String) -> String {
        func all(_ layer: CALayer) -> [CALayer] { [layer] + (layer.sublayers ?? []).flatMap(all) }
        let layers = sheets.flatMap { $0.parts.filter { $0.group == group } }.flatMap { all($0.layer) }
        let motions = layers.map { $0.animationKeys()?.count ?? 0 }.reduce(0, +)
        let pixels = layers.compactMap { picture($0).map { $0.width * $0.height } }.reduce(0, +)
        let strips = layers.filter { $0.animation(forKey: "contentsRect") != nil }.count, lines = layers.filter { $0 is CAShapeLayer }.count
        return "layers \(layers.count)\tmotions \(motions)\thidden \(layers.filter(\.isHidden).count)\tstrips \(strips)\tlines \(lines)\tpictures \(pixels * 4 / 1024) KB"
    }
}

func picture(_ layer: CALayer) -> CGImage? {
    guard let content = layer.contents as AnyObject?, CFGetTypeID(content) == CGImage.typeID else { return nil }
    return (content as! CGImage)
}
/// Every motion with one plain pace, and without the unseen layer.
func pace(_ frames: Float?) -> (CALayer, String, CAAnimation) -> CAAnimation? {
    { layer, _, motion in
        if layer.name == "beat" { return nil }
        motion.preferredFrameRateRange = frames.map { CAFrameRateRange(minimum: min(15, $0), maximum: $0, preferred: $0) } ?? .default
        return motion
    }
}
/// A strip that changes its whole picture instead of the part that is shown.
func separate(_ layer: CALayer, _ key: String, _ motion: CAAnimation) -> CAAnimation? {
    guard key == "contentsRect", let strip = motion as? CAKeyframeAnimation, let image = picture(layer) else { return motion }
    let next = CAKeyframeAnimation(keyPath: "contents")
    next.values = (strip.values ?? []).compactMap { value in
        (value as? NSValue).flatMap { cell in
            image.cropping(to: CGRect(x: cell.rectValue.minX * CGFloat(image.width), y: 0, width: cell.rectValue.width * CGFloat(image.width), height: CGFloat(image.height)))
        }
    }
    next.keyTimes = strip.keyTimes
    next.calculationMode = .discrete
    (next.duration, next.repeatCount, next.beginTime, next.timeOffset) = (strip.duration, strip.repeatCount, strip.beginTime, strip.timeOffset)
    next.isRemovedOnCompletion = false
    next.preferredFrameRateRange = strip.preferredFrameRateRange
    layer.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    return next
}

@MainActor func rows(_ scene: Stand, _ version: String) -> [Row] {
    var rows = [Row(name: "whole"), Row(name: "whole, while the visitor walks", second: walk), Row(name: "whole, nothing moves", motion: { _, _, _ in nil })]
    rows += scene.present.map { Row(name: "without \($0)", without: [$0]) }
    rows += scene.present.map { Row(name: "only \($0)", only: $0) }
    rows += [
        Row(name: "try: reflection without its extra pass", change: { scene in scene.layers { $0.masksToBounds }.forEach { $0.allowsGroupOpacity = false } }),
        Row(name: "try: group opacity of the sheets turned round (off in old, on in new)", change: { scene in
            scene.layers { $0.sublayers != nil && !$0.masksToBounds }.forEach { $0.allowsGroupOpacity.toggle() }
        }),
        Row(name: "try: 15 for all, no unseen layer", motion: pace(15)),
        Row(name: "try: no pace asked for, no unseen layer", motion: pace(nil)),
        Row(name: "try: strips (new) or changing lines (old) rest", motion: { _, key, motion in ["contentsRect", "path"].contains(key) ? nil : motion }),
        Row(name: "try: empty pictures taken out", change: { scene in scene.empties.forEach { $0.removeFromSuperlayer() } }),
        Row(name: "try: pictures of half the size", change: { scene in scene.layers { $0.contents != nil }.forEach(scene.half) }),
    ]
    // The old river asks for 30 anyway and has neither strips nor the unseen layer.
    if version != "old" {
        rows += [
            Row(name: "try: 30 for all, no unseen layer", motion: pace(30)),
            Row(name: "try: only the unseen layer taken out", motion: { layer, _, motion in layer.name == "beat" ? nil : motion }),
            Row(name: "try: strips as separate pictures", motion: separate),
            Row(name: "try: square corners", round: false),
        ]
    }
    return rows
}

func run(_ path: String, _ words: [String]) -> String {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = words
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return "" }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}
/// Processor seconds of a process, to a hundredth.
func spent(_ process: String) -> Double {
    run("/bin/ps", ["-o", "time=", "-p", process]).split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
}

@MainActor func measure(_ version: String, _ hour: Int, _ turn: Int, _ length: Double, _ file: String) -> Int32 {
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.finishLaunching()
    let server = run("/usr/bin/pgrep", ["-x", "WindowServer"]).split(separator: "\n").first.map(String.init) ?? ""
    let scene = Stand(hour)
    if let problem = scene.sort() { print("stopped", version, hour, problem); return 1 }
    let all = rows(scene, version)
    if turn == 1 {
        for group in scene.present + ["beat"] { print("count", version, hour, group, scene.count(group), separator: "\t") }
        print("count", version, hour, "empty pictures", scene.empties.count, separator: "\t")
    }
    guard let out = FileHandle(forWritingAtPath: file) else { print("stopped", "no file"); return 1 }
    out.seekToEndOfFile()
    for row in turn == 1 ? all : all.reversed() {
        scene.show(row)
        scene.wait(0.4)
        let before = spent(server), start = CACurrentMediaTime()
        scene.wait(length)
        let cost = (spent(server) - before) / (CACurrentMediaTime() - start) * 100, line = "\(version)\t\(hour)\t\(row.name)\t\(turn)\t\(String(format: "%.2f", cost))\n"
        out.write(Data(line.utf8))
        print("raw", line, separator: "\t", terminator: "")
        // One look at the card, so that nobody trusts numbers of a broken picture.
        if turn == 1, row.name == "whole", let folder = ProcessInfo.processInfo.environment["ORBIT_MEASURE"] {
            _ = run("/usr/sbin/screencapture", ["-x", "-R120,120,218,218", "\(folder)/river-\(version)-\(hour).png"])
        }
    }
    return 0
}

/// Means of both turns. A group costs what the card is cheaper without it.
func table(_ file: String) {
    struct Key: Hashable { let version: String, hour: String, row: String }
    var found: [Key: [Double]] = [:], order: [String] = []
    for line in (try? String(contentsOfFile: file, encoding: .utf8))?.split(separator: "\n") ?? [] {
        let parts = line.split(separator: "\t").map(String.init)
        guard parts.count == 5, let cost = Double(parts[4]) else { continue }
        found[Key(version: parts[0], hour: parts[1], row: parts[2]), default: []].append(cost)
        if !order.contains(parts[2]) { order.append(parts[2]) }
    }
    func mean(_ version: String, _ hour: String, _ row: String) -> Double? {
        found[Key(version: version, hour: hour, row: row)].map { $0.reduce(0, +) / Double($0.count) }
    }
    func text(_ value: Double?) -> String { value.map { String(format: "%.2f", $0) } ?? "-" }
    func apart(_ version: String, _ hour: String, _ row: String) -> String {
        found[Key(version: version, hour: hour, row: row)].map { String(format: "%.1f", ($0.max() ?? 0) - ($0.min() ?? 0)) } ?? "-"
    }
    for hour in Set(found.keys.map(\.hour)).sorted() {
        let old = mean("old", hour, "whole"), new = mean("new", hour, "whole")
        print("\nHOUR \(hour)\twhole river: old \(text(old)) %, new \(text(new)) % of WindowServer")
        print("group\tcosts in new\talone in new\tcosts in old\talone in old")
        func saved(_ version: String, _ group: String) -> Double? {
            guard let all = mean(version, hour, "whole"), let rest = mean(version, hour, "without \(group)") else { return nil }
            return all - rest
        }
        let present = groups.filter { saved("new", $0) != nil || saved("old", $0) != nil }
        for group in present.sorted(by: { (saved("new", $0) ?? -99) > (saved("new", $1) ?? -99) }) {
            print(group, text(saved("new", group)), text(mean("new", hour, "only \(group)")), text(saved("old", group)), text(mean("old", hour, "only \(group)")), separator: "\t")
        }
        print("way to show it\tnew\told\tturns of new apart\tturns of old apart")
        for row in order where row.hasPrefix("whole") || row.hasPrefix("try") {
            guard mean("new", hour, row) != nil || mean("old", hour, row) != nil else { continue }
            print(row, text(mean("new", hour, row)), text(mean("old", hour, row)), apart("new", hour, row), apart("old", hour, row), separator: "\t")
        }
    }
}

@main enum Probe {
    @MainActor static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let words = CommandLine.arguments
        if words.count == 3, words[1] == "table" { table(words[2]); return }
        guard words.count == 7, words[1] == "measure", let hour = Int(words[3]), let turn = Int(words[4]), let length = Double(words[5]) else {
            print("river measure VERSION HOUR TURN SECONDS FILE | river table FILE")
            exit(2)
        }
        exit(measure(words[2], hour, turn, length, words[6]))
    }
}
