// What the same forty moving pictures cost the WindowServer, by the way they are asked to move.
// Only for a disposable Mac. It shows one small window and films the screen with screencapture.
//   swiftc -swift-version 5 -O grid.swift -o /tmp/grid && /tmp/grid [seconds of one turn] [names of rows]
// Every row is measured in two turns, the second one backwards, and filmed once. With the
// default of 4 seconds all rows take about three minutes.
import AppKit
import AVFoundation
import QuartzCore

setvbuf(stdout, nil, _IOLBF, 0)
let side: CGFloat = 218, count = 40, filmed = 3

/// How one row asks for its motions. `grid` are the begin times: each its own, each its own but
/// rounded to whole frames of media time, or one for all.
struct Row {
    enum Begin { case own, grid, shared }
    let name: String, note: String
    var frames = 30.0
    /// Another rate for every second picture, like water beside an animal.
    var others: Double?
    var most: Double?
    var leaps = false, hint = true, beat = false, moves = true
    var begin = Begin.own
}
let rows = [
    Row(name: "rest", note: "nothing moves", moves: false),
    Row(name: "a", note: "as today: linear, 30, each its own begin"),
    Row(name: "b", note: "discrete on a common grid of 15", frames: 15, leaps: true, begin: .grid),
    Row(name: "c", note: "discrete on a common grid of 30", leaps: true, begin: .grid),
    Row(name: "d", note: "linear, 30, one shared begin", begin: .shared),
    Row(name: "e", note: "linear, 30, own begins rounded to the grid of 30", begin: .grid),
    Row(name: "f", note: "linear, 15, own begins rounded to the grid of 15", frames: 15, begin: .grid),
    Row(name: "g", note: "linear, 15, each its own begin", frames: 15),
    Row(name: "h", note: "discrete on a common grid of 15, no frame rate asked for", frames: 15, leaps: true, hint: false, begin: .grid),
    Row(name: "i", note: "linear, 15 and 30 mixed, begins rounded to the grid of 15", others: 15, begin: .grid),
    Row(name: "j", note: "the river not taken, calm: linear, 15 and up to 30, own begins", frames: 15, most: 30),
    Row(name: "k", note: "the river not taken, quick: the same and an unseen layer that asks for 30", frames: 15, most: 30, beat: true),
]

@MainActor final class Scene {
    let window: NSWindow, stage = CALayer(), beat = CALayer()
    private var parts: [CALayer] = []

    init() {
        let screen = NSScreen.main?.frame ?? CGRect(x: 0, y: 0, width: 1024, height: 768)
        window = NSWindow(contentRect: CGRect(x: 120, y: screen.height - 120 - side, width: side, height: side), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.ignoresMouseEvents = true
        let view = NSView(frame: CGRect(x: 0, y: 0, width: side, height: side))
        view.wantsLayer = true
        window.contentView = view
        let box = CGRect(x: 0, y: 0, width: side, height: side)
        stage.frame = box
        stage.cornerRadius = 24
        stage.masksToBounds = true
        // A card has a whole picture below its moving parts and a shade above them.
        let ground = CALayer(), shade = CAGradientLayer()
        ground.frame = box
        ground.contents = Self.picture(box.size) { context in
            for i in 0..<Int(side) {
                context.setFillColor(CGColor(srgbRed: 0.1, green: 0.25 + 0.3 * CGFloat(i) / side, blue: 0.5, alpha: 1))
                context.fill([CGRect(x: 0, y: CGFloat(i), width: side, height: 1)])
            }
        }
        shade.frame = box
        shade.colors = [CGColor(gray: 0, alpha: 0.6), CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 0.6)]
        stage.addSublayer(ground)
        let mark = Self.picture(CGSize(width: 16, height: 8)) { context in
            context.setFillColor(CGColor(srgbRed: 1, green: 0.95, blue: 0.7, alpha: 0.9))
            context.fillEllipse(in: CGRect(x: 1, y: 1, width: 14, height: 6))
        }
        parts = (0..<count).map { i in
            let part = CALayer()
            part.bounds = CGRect(x: 0, y: 0, width: 16, height: 8)
            part.position = Self.place(i)
            part.contents = mark
            stage.addSublayer(part)
            return part
        }
        beat.frame = CGRect(x: side / 2, y: 1, width: 1, height: 1)
        beat.backgroundColor = CGColor(gray: 0, alpha: 0.01)
        stage.addSublayer(beat)
        stage.addSublayer(shade)
        view.layer?.addSublayer(stage)
        window.orderFrontRegardless()
    }

    private static func place(_ i: Int) -> CGPoint { CGPoint(x: 30 + CGFloat(i % 8) * 22, y: 40 + CGFloat(i / 8) * 30) }
    private static func picture(_ size: CGSize, _ draw: (CGContext) -> Void) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.width * 2), height: Int(size.height * 2), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        context.scaleBy(x: 2, y: 2)
        draw(context)
        return context.makeImage()
    }

    /// The ways are the same in every row: to and fro by five points, each picture in another time.
    /// Every round lasts a whole number of frames at 15 a second.
    func play(_ row: Row) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit(); CATransaction.flush() }
        (parts + [beat]).forEach { $0.removeAllAnimations() }
        guard row.moves else { return }
        let now = CACurrentMediaTime()
        for (i, part) in parts.enumerated() {
            let frames = i % 2 == 1 ? row.others ?? row.frames : row.frames, home = Self.place(i).x
            let period = Double(45 + 3 * (i * 7 % count)) / 15, motion = CAKeyframeAnimation(keyPath: "position.x")
            func x(_ share: Double) -> CGFloat { home + 5 * CGFloat(sin(2 * .pi * (share + Double(i) * 0.37))) }
            if row.leaps {
                let steps = Int((period * frames).rounded())
                motion.values = (0..<steps).map { x((Double($0) + 0.5) / Double(steps)) }
                // One more time than values: each stays until the next begins.
                motion.keyTimes = (0...steps).map { NSNumber(value: Double($0) / Double(steps)) }
                motion.calculationMode = .discrete
            } else {
                motion.values = (0...24).map { x(Double($0) / 24) }
            }
            motion.duration = period
            motion.repeatCount = .infinity
            motion.isRemovedOnCompletion = false
            // Some time of the last round, a different one for each picture.
            let own = now - period * (Double(i) * 0.618).truncatingRemainder(dividingBy: 1)
            switch row.begin {
            case .own: motion.beginTime = own
            case .shared: motion.beginTime = now
            case .grid: motion.beginTime = (own * min(frames, row.others ?? frames)).rounded(.down) / min(frames, row.others ?? frames)
            }
            if row.hint { motion.preferredFrameRateRange = Self.range(frames, row.most) }
            part.add(motion, forKey: "way")
        }
        if row.beat {
            let motion = CABasicAnimation(keyPath: "opacity")
            motion.fromValue = 0
            motion.toValue = 1
            motion.duration = 60
            motion.beginTime = now
            motion.preferredFrameRateRange = Self.range(30, nil)
            beat.add(motion, forKey: "beat")
        }
    }
    private static func range(_ frames: Double, _ most: Double?) -> CAFrameRateRange {
        CAFrameRateRange(minimum: Float(min(15, frames)), maximum: Float(most ?? frames), preferred: Float(frames))
    }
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

/// How many pictures a second differ from the one before, and after how many sixtieths of a second the next change came.
func changes(_ path: String, _ share: CGRect) -> String {
    final class Answer: @unchecked Sendable { var text = "no film" }
    let gate = DispatchSemaphore(value: 0), answer = Answer()
    Task.detached {
        defer { gate.signal() }
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        guard let track = try? await asset.loadTracks(withMediaType: .video).first, let reader = try? AVAssetReader(asset: asset) else { return }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        reader.add(output)
        reader.startReading()
        var last: [UInt8] = [], all = 0, changed = 0, first: Double?, end = 0.0, moved: Double?, waits: [Int: Int] = [:]
        while let sample = output.copyNextSampleBuffer() {
            guard let image = CMSampleBufferGetImageBuffer(sample) else { continue }
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            CVPixelBufferLockBaseAddress(image, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
            guard let start = CVPixelBufferGetBaseAddress(image) else { continue }
            let base = start.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRow(image)
            let wide = Double(CVPixelBufferGetWidth(image)), high = Double(CVPixelBufferGetHeight(image))
            var now: [UInt8] = []
            for y in Int(share.minY * high)..<Int(share.maxY * high) { for x in Int(share.minX * wide)..<Int(share.maxX * wide) { now.append(base[y * row + x * 4 + 1]) } }
            if first == nil { first = time }
            (all, end) = (all + 1, time)
            if last.count == now.count {
                var different = 0
                for i in now.indices where abs(Int(now[i]) - Int(last[i])) > 2 { different += 1 }
                if different > 3 {
                    changed += 1
                    if let moved { waits[Int(((time - moved) * 60).rounded()), default: 0] += 1 }
                    moved = time
                }
            }
            last = now
        }
        let length = max(0.1, end - (first ?? 0))
        let steps = waits.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: " ")
        answer.text = String(format: "%.0f of %.0f pictures a second changed, sixtieths between two changes %@", Double(changed) / length, Double(all) / length, steps as NSString)
    }
    gate.wait()
    return answer.text
}

@MainActor func measure() {
    let words = Array(CommandLine.arguments.dropFirst()), length = words.first.flatMap(Double.init) ?? 4
    let wanted = words.filter { Double($0) == nil }, chosen = rows.filter { wanted.isEmpty || wanted.contains($0.name) }
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.finishLaunching()
    let server = run("/usr/bin/pgrep", ["-x", "WindowServer"]).split(separator: "\n").first.map(String.init) ?? "", own = String(ProcessInfo.processInfo.processIdentifier)
    let scene = Scene(), screen = NSScreen.main?.frame.size ?? CGSize(width: 1024, height: 768)
    print("screen \(Int(screen.width)) x \(Int(screen.height)) at \(NSScreen.main?.maximumFramesPerSecond ?? 0) Hz, \(NSScreen.main?.backingScaleFactor ?? 0) pixels a point, \(count) pictures, \(length) s a turn")
    func wait(_ seconds: Double) {
        let end = Date(timeIntervalSinceNow: seconds)
        while Date() < end { if !RunLoop.main.run(mode: .default, before: end) { Thread.sleep(forTimeInterval: 0.01) } }
    }
    wait(3)
    var costs: [String: [Double]] = [:], owns: [String: [Double]] = [:], films: [String: String] = [:]
    for turn in 0..<2 {
        for row in turn == 0 ? chosen : chosen.reversed() {
            scene.play(row)
            wait(0.8)
            let before = spent(server), mine = spent(own), start = CACurrentMediaTime()
            wait(length)
            let after = spent(server), ours = spent(own), passed = CACurrentMediaTime() - start
            costs[row.name, default: []].append((after - before) / passed * 100)
            owns[row.name, default: []].append((ours - mine) / passed * 100)
            guard turn == 1 else { continue }
            let path = NSTemporaryDirectory() + "grid-\(row.name).mov"
            try? FileManager.default.removeItem(atPath: path)
            _ = run("/usr/sbin/screencapture", ["-x", "-V", String(filmed), path])
            films[row.name] = path
        }
    }
    scene.play(rows[0])
    let window = CGRect(x: 120 / screen.width, y: 120 / screen.height, width: side / screen.width, height: side / screen.height)
    print("row\tWindowServer %\tturn 1\tturn 2\town %\twhat")
    for row in chosen {
        let cost = costs[row.name] ?? [], mean = cost.reduce(0, +) / Double(max(1, cost.count)), mine = (owns[row.name] ?? []).max() ?? 0
        print(row.name, String(format: "%.2f", mean), cost.map { String(format: "%.2f", $0) }.joined(separator: "\t"), String(format: "%.2f", mine), row.note, separator: "\t")
    }
    for row in chosen {
        guard let path = films[row.name] else { continue }
        print("film", row.name, changes(path, window), separator: "\t")
        try? FileManager.default.removeItem(atPath: path)
    }
}
MainActor.assumeIsolated { measure() }
