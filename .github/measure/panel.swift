import AppKit
import AVFoundation
import SwiftUI

// An app without a Dock icon and one panel on the level of the desktop, built like a card of Orbit. It tries what
// gives the keys back to the app in front. For a disposable Mac only.
//   panel serve              reads commands from the standard input and answers each with one line of JSON:
//                            names | state | config ONLY NEEDS | way NUMBER | mark ON | quit
//   panel film MOVIE CARD MARKER   CARD and MARKER are X,Y,W,H on the screen. One line for every time the marker was white.

func say(_ value: Any) {
    let data = (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])) ?? Data("{}".utf8)
    print(String(decoding: data, as: UTF8.self))
    fflush(stdout)
}

// MARK: The card

@MainActor final class Counts: ObservableObject {
    @Published var presses = 0
    @Published var arrows = 0
    @Published var text = ""
}
struct Face: View {
    @ObservedObject var counts: Counts
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("quiet").frame(height: 60)
            Button { counts.presses += 1 } label: { Text("button").frame(width: 120, height: 40).background(.gray) }
            TextField("field", text: $counts.text).textFieldStyle(.plain).frame(width: 120, height: 30).background(.gray)
            Color.gray.frame(width: 120, height: 40).contentShape(Rectangle())
                .focusable(true, interactions: .edit).focusEffectDisabled()
                .onKeyPress(.rightArrow) { counts.arrows += 1; return .handled }
                .accessibilityElement().accessibilityLabel("bar")
            Spacer()
        }
        .buttonStyle(.plain).foregroundStyle(.white).padding(20)
        .frame(width: 320, height: 320, alignment: .topLeading)
        // The bright half is watched in the film. A card that leaves the screen for a moment is dark or white there.
        .background { HStack(spacing: 0) { Color.black; Color(red: 0.2, green: 0.8, blue: 0.6) } }
    }
}
final class Host: NSHostingView<Face> {
    static var needs = false
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { Host.needs }
}
final class Card: NSPanel {
    /// Where the card itself wants the keys, here the bar that listens to the arrows.
    static var asks = false
    static var closed = false
    var seen = ["esc sent": 0, "esc keyDown": 0, "esc cancel": 0]
    override var canBecomeKey: Bool { !Card.closed }
    override var canBecomeMain: Bool { false }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53 { seen["esc sent", default: 0] += 1 }
        if event.type == .leftMouseDown {
            let y = frame.height - event.locationInWindow.y
            Host.needs = Card.asks && (210...250).contains(y)
        }
        super.sendEvent(event)
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { seen["esc keyDown", default: 0] += 1 }
        super.keyDown(with: event)
    }
    override func cancelOperation(_ sender: Any?) { seen["esc cancel", default: 0] += 1 }
}
final class Taker: NSPanel { override var canBecomeKey: Bool { true } }

@MainActor final class Stage {
    let counts = Counts(), card: Card, marker: NSPanel
    private var taker: NSPanel?
    init() {
        let top = NSScreen.screens[0].frame.maxY
        card = Card(contentRect: CGRect(x: 700, y: top - 660, width: 320, height: 320), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        marker = NSPanel(contentRect: CGRect(x: 1200, y: top - 200, width: 80, height: 80), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        for panel in [card, marker] {
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.animationBehavior = .none
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        }
        card.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        card.contentView = Host(rootView: Face(counts: counts))
        marker.level = .floating
        marker.ignoresMouseEvents = true
        marker.backgroundColor = .black
        card.orderFrontRegardless()
        marker.orderFrontRegardless()
    }
    func state() -> [String: Any] {
        ["key": card.isKeyWindow, "active": NSApp.isActive, "keyWindow": NSApp.keyWindow.map { String(describing: type(of: $0)) } ?? "none",
         "responder": card.firstResponder.map { String(describing: type(of: $0)) } ?? "none", "visible": card.isVisible,
         "presses": counts.presses, "arrows": counts.arrows, "text": counts.text, "seen": card.seen]
    }

    // MARK: Ways. Each leaves the card on the screen.

    private func empty(_ level: NSWindow.Level) -> NSPanel {
        let panel = Taker(contentRect: CGRect(x: 0, y: 0, width: 1, height: 1), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.alphaValue = 0
        panel.level = level
        panel.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle]
        return panel
    }
    private func outAndIn() {
        card.orderOut(nil)
        card.orderFrontRegardless()
    }
    private func later(_ seconds: Double, _ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { work() } }
    }
    lazy var ways: [(name: String, run: @MainActor () -> Void)] = [
        ("nothing, to compare", {}),
        ("activate the app in front", { NSWorkspace.shared.frontmostApplication?.activate(options: []) }),
        ("activate the app in front from this one", { NSWorkspace.shared.frontmostApplication?.activate(from: .current, options: []) }),
        ("yield to the app in front and activate it", {
            guard let front = NSWorkspace.shared.frontmostApplication else { return }
            NSApp.yieldActivation(to: front)
            front.activate(options: [])
        }),
        ("deactivate this app", { NSApp.deactivate() }),
        ("resignKey of the card", { [card] in card.resignKey() }),
        ("an empty panel takes them and goes at once", { [unowned self] in
            let panel = empty(.normal)
            panel.makeKeyAndOrderFront(nil)
            panel.orderOut(nil)
        }),
        ("an empty panel takes them and goes a moment later", { [unowned self] in
            let panel = empty(.normal)
            taker = panel
            panel.makeKeyAndOrderFront(nil)
            later(0.05) { [unowned self] in panel.orderOut(nil); taker = nil }
        }),
        ("the same while no card may take them", { [unowned self] in
            let panel = empty(.normal)
            taker = panel
            panel.makeKeyAndOrderFront(nil)
            Card.closed = true
            later(0.05) { [unowned self] in panel.orderOut(nil); taker = nil; Card.closed = false }
        }),
        ("out and in again", { [unowned self] in outAndIn() }),
        ("out and in again in one transaction", { [unowned self] in
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            outAndIn()
            CATransaction.commit()
        }),
        ("out and in again while the card may not take them", { [unowned self] in
            Card.closed = true
            outAndIn()
            later(0.05) { Card.closed = false }
        }),
        ("out and in again behind a picture of the card", { [unowned self] in
            // The picture stands there for the moment in which the card itself is gone.
            guard let view = card.contentView, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: image)
            let cover = NSPanel(contentRect: card.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false), picture = NSImageView(frame: view.bounds)
            picture.image = NSImage(size: view.bounds.size)
            picture.image?.addRepresentation(image)
            cover.contentView = picture
            cover.isReleasedWhenClosed = false
            cover.hidesOnDeactivate = false
            cover.ignoresMouseEvents = true
            cover.animationBehavior = .none
            cover.level = card.level
            taker = cover
            cover.orderFrontRegardless()
            later(0.05) { [unowned self] in outAndIn() }
            later(0.2) { [unowned self] in cover.orderOut(nil); taker = nil }
        }),
        ("another level and back", { [card] in
            let level = card.level
            card.level = .init(rawValue: level.rawValue - 2)
            card.level = level
        }),
        ("hide this app without its cards", { [card, marker] in
            card.canHide = false
            marker.canHide = false
            NSApp.hide(nil)
            self.later(0.05) { NSApp.unhideWithoutActivation() }
        }),
        ("becomesKeyOnlyIfNeeded and resignKey", { [card] in
            card.becomesKeyOnlyIfNeeded = true
            card.resignKey()
            card.becomesKeyOnlyIfNeeded = false
        }),
        ("another policy and back", { [unowned self] in
            NSApp.setActivationPolicy(.prohibited)
            later(0.05) { NSApp.setActivationPolicy(.accessory) }
        })
    ]
}

@MainActor func answer(_ line: String, _ stage: Stage) {
    let words = line.split(separator: " ").map(String.init)
    switch words.first ?? "" {
    case "names": say(stage.ways.map(\.name))
    case "config":
        stage.card.becomesKeyOnlyIfNeeded = words[1] == "1"
        Card.asks = words[2] == "1"
        say(stage.state())
    case "way":
        stage.ways[Int(words[1])!].run()
        say(stage.state())
    case "mark":
        stage.marker.backgroundColor = words[1] == "1" ? .white : .black
        stage.marker.display()
        say([:] as [String: Any])
    case "quit":
        say([:] as [String: Any])
        exit(0)
    default: say(stage.state())
    }
}

// MARK: The film

/// The share of the bright half that had its colour in the worst picture, and in how many pictures it did not.
func film(_ path: String, _ card: CGRect, _ marker: CGRect) async {
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    guard let track = try? await asset.loadTracks(withMediaType: .video).first, let reader = try? AVAssetReader(asset: asset) else { return say([] as [Any]) }
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    reader.add(output)
    reader.startReading()
    var rows: [[String: Any]] = [], inside = false, pictures = 0, without = 0, worst = 1.0
    while let sample = output.copyNextSampleBuffer() {
        guard let image = CMSampleBufferGetImageBuffer(sample) else { continue }
        CVPixelBufferLockBaseAddress(image, .readOnly)
        let base = CVPixelBufferGetBaseAddress(image)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRow(image)
        let scale = Double(CVPixelBufferGetWidth(image)) / 1920
        func pixel(_ x: Double, _ y: Double) -> (b: Int, g: Int, r: Int) {
            let at = Int(y * scale) * row + Int(x * scale) * 4
            return (Int(base[at]), Int(base[at + 1]), Int(base[at + 2]))
        }
        let light = pixel(marker.midX, marker.midY).g > 200
        var good = 0, all = 0
        for i in 1..<10 {
            for j in 1..<20 {
                let p = pixel(card.midX + card.width / 2 * Double(i) / 10, card.minY + card.height * Double(j) / 20)
                all += 1
                if p.g > p.r + 60, p.g > 120 { good += 1 }
            }
        }
        CVPixelBufferUnlockBaseAddress(image, .readOnly)
        if light {
            pictures += 1
            let share = Double(good) / Double(all)
            worst = min(worst, share)
            if share < 0.9 { without += 1 }
        } else if inside {
            rows.append(["pictures": pictures, "without": without, "worst": Int(worst * 100)])
            (pictures, without, worst) = (0, 0, 1)
        }
        inside = light
    }
    say(rows)
}
func box(_ text: String) -> CGRect {
    let n = text.split(separator: ",").compactMap { Double($0) }
    return CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
}

func watch(_ movie: String, _ card: CGRect, _ marker: CGRect) {
    let gate = DispatchSemaphore(value: 0)
    Task.detached {
        await film(movie, card, marker)
        gate.signal()
    }
    gate.wait()
}
@MainActor func serve() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let stage = Stage()
    Thread.detachNewThread {
        while let line = readLine() { DispatchQueue.main.async { MainActor.assumeIsolated { answer(line, stage) } } }
        exit(0)
    }
    app.run()
}

let words = CommandLine.arguments
if words.count == 5, words[1] == "film" {
    watch(words[2], box(words[3]), box(words[4]))
} else if words.count == 2, words[1] == "serve" {
    MainActor.assumeIsolated { serve() }
} else {
    exit(2)
}
