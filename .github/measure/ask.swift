import AppKit
import SwiftUI

// An app without a Dock icon and one panel on the level of the desktop, built like a card of Orbit. It opens questions
// and panels for files over another app, and a field after a press. For a disposable Mac only.
// Reads commands from the standard input and answers each with one line of JSON:
//   names | state | ask KIND OPENING CLOSING | field WAY HELD | catalog ON | only ON | end | quit

func say(_ value: Any) {
    let data = (try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])) ?? Data("{}".utf8)
    print(String(decoding: data, as: UTF8.self))
    fflush(stdout)
}

// MARK: The card

@MainActor final class Model: ObservableObject {
    @Published var typing = false
    @Published var text = ""
    var way = 0
    var ask: () -> Void = {}
    weak var card: Card?
    static let ways = ["keys and focus when it appears, as now", "both one turn later", "keys at once, focus one turn later", "both in a task", "both after 0.1 s",
                       "AppKit makes the field the first responder one turn later", "keys with the press, focus when it appears"]
    func plus() {
        if way == 6 { card?.makeKey() }
        typing = true
    }
    func field(_ view: NSView?) -> NSTextField? {
        guard let view else { return nil }
        if let field = view as? NSTextField, field.isEditable { return field }
        return view.subviews.lazy.compactMap { self.field($0) }.first
    }
}
struct Line: View {
    @ObservedObject var model: Model
    @FocusState private var focused: Bool
    private func both() {
        model.card?.makeKey()
        focused = true
    }
    var body: some View {
        HStack {
            TextField("field", text: $model.text).textFieldStyle(.plain).focused($focused).frame(height: 30).background(.gray)
                .onAppear {
                    switch model.way {
                    case 0: both()
                    case 1: DispatchQueue.main.async { both() }
                    case 2:
                        model.card?.makeKey()
                        DispatchQueue.main.async { focused = true }
                    case 4: DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { both() }
                    case 5:
                        DispatchQueue.main.async {
                            model.card?.makeKey()
                            if let field = model.field(model.card?.contentView) { model.card?.makeFirstResponder(field) }
                        }
                    case 6: focused = true
                    default: break
                    }
                }
                .task { if model.way == 3 { both() } }
            Button("x") { model.typing = false }.keyboardShortcut(.cancelAction)
        }
    }
}
struct Face: View {
    @ObservedObject var model: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Button { model.ask() } label: { Text("ask").frame(width: 120, height: 40).background(.gray) }
            Button { model.plus() } label: { Text("plus").frame(width: 120, height: 40).background(.gray) }
            ZStack {
                if model.typing { Line(model: model).transition(.opacity) } else { Text("header").transition(.opacity) }
            }.frame(height: 40).animation(.easeOut(duration: 0.18), value: model.typing)
            Spacer()
        }
        .buttonStyle(.plain).foregroundStyle(.white).padding(20).frame(width: 320, height: 320, alignment: .topLeading).background(.black)
    }
}
final class Host: NSHostingView<Face> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
final class Card: NSPanel {
    /// A card that can be moved keeps a press until the button is released, and then hands on both parts at once.
    var held = false
    private var down: NSEvent?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) {}
    override func sendEvent(_ event: NSEvent) {
        if held, event.type == .leftMouseDown { down = event; return }
        if held, event.type == .leftMouseUp, let first = down {
            down = nil
            NSApp.postEvent(event, atStart: true)
            super.sendEvent(first)
            if let pending = NSApp.nextEvent(matching: .leftMouseUp, until: .distantPast, inMode: .default, dequeue: true) { super.sendEvent(pending) }
            return
        }
        super.sendEvent(event)
    }
}

// MARK: Questions

@MainActor final class Stage {
    static let openings = ["nothing first", "the card gets the keys", "the card gets the keys, then a moment until this app is active", "this app is activated",
                           "this app is activated without force", "this app is activated, then a moment until it is active", "a question that does not activate",
                           "the card gets the keys, and a question that does not activate"]
    static let closings = ["nothing after", "deactivate", "activate the former app", "activate the former app, or deactivate if it is in front"]
    let model = Model(), card: Card, catalog: NSWindow
    var kind = "alert", opening = 0, closing = 0, answers: [String] = []
    private var former: NSRunningApplication?

    init() {
        let top = NSScreen.screens[0].frame.maxY
        card = Card(contentRect: CGRect(x: 700, y: top - 660, width: 320, height: 320), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        card.isReleasedWhenClosed = false
        card.hidesOnDeactivate = false
        card.animationBehavior = .none
        card.becomesKeyOnlyIfNeeded = true
        card.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        card.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        // Stands for the catalog: an ordinary window of this app that lies half under the window of the other one.
        catalog = NSWindow(contentRect: CGRect(x: 300, y: top - 560, width: 510, height: 290), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        catalog.isReleasedWhenClosed = false
        model.card = card
        card.contentView = Host(rootView: Face(model: model))
        model.ask = { [unowned self] in press() }
        card.orderFrontRegardless()
    }

    private func press() {
        former = NSWorkspace.shared.frontmostApplication
        switch opening {
        case 1: card.makeKey(); ask()
        case 2: card.makeKey(); soon()
        case 3: NSApp.activate(ignoringOtherApps: true); ask()
        case 4: NSApp.activate(); ask()
        case 5: NSApp.activate(ignoringOtherApps: true); soon()
        case 6: ask(quiet: true)
        case 7: card.makeKey(); ask(quiet: true)
        default: ask()
        }
    }
    /// A timer and no block on the main queue, because that queue would stand still while the question is open.
    private func soon() {
        let start = Date()
        Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { timer in
            MainActor.assumeIsolated {
                guard NSApp.isActive || Date().timeIntervalSince(start) > 0.6 else { return }
                timer.invalidate()
                self.answers.append("waited \(Int(Date().timeIntervalSince(start) * 1000)) ms, active \(NSApp.isActive)")
                self.ask()
            }
        }
    }
    private func ask(quiet: Bool = false) {
        let result: NSApplication.ModalResponse
        if kind == "alert" {
            let alert = NSAlert()
            alert.messageText = "Question"
            alert.addButton(withTitle: "Keep").keyEquivalent = "\r"
            alert.addButton(withTitle: "Remove").keyEquivalent = ""
            if quiet { alert.window.styleMask.insert(.nonactivatingPanel) }
            result = alert.runModal()
        } else {
            let panel = kind == "files" ? NSOpenPanel() : NSSavePanel()
            if quiet { panel.styleMask.insert(.nonactivatingPanel) }
            result = panel.runModal()
        }
        answers.append("answer \(result.rawValue)")
        let front = NSWorkspace.shared.frontmostApplication
        switch closing {
        case 1: NSApp.deactivate()
        case 2: former?.activate(options: [])
        case 3: if let front, front.processIdentifier == former?.processIdentifier { NSApp.deactivate() } else { former?.activate(options: []) }
        default: break
        }
    }
    func end() {
        if let panel = NSApp.modalWindow as? NSSavePanel { panel.cancel(nil) } else if NSApp.modalWindow != nil { NSApp.abortModal() }
        // The loop of a question looks up only after an event.
        if let event = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0) {
            NSApp.postEvent(event, atStart: false)
        }
        model.typing = false
        model.text = ""
    }

    /// The windows from front to back, without the cards on the desktop.
    private func order() -> [String] {
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return all.compactMap { row in
            guard let layer = row[kCGWindowLayer as String] as? Int, (0..<25).contains(layer), let owner = row[kCGWindowOwnerName as String] as? String else { return nil }
            if owner == "TextEdit" { return "TextEdit" }
            if owner.contains("Open and Save Panel") { return "question" }
            guard row[kCGWindowOwnerPID as String] as? Int == Int(ProcessInfo.processInfo.processIdentifier) else { return nil }
            return row[kCGWindowNumber as String] as? Int == catalog.windowNumber ? "catalog" : "question"
        }
    }
    func state() -> [String: Any] {
        ["active": NSApp.isActive, "front": NSWorkspace.shared.frontmostApplication?.localizedName ?? "none", "modal": NSApp.modalWindow != nil,
         "modalKey": NSApp.modalWindow?.isKeyWindow ?? false, "card": card.isKeyWindow, "order": order(), "answers": answers, "text": model.text, "typing": model.typing,
         "responder": card.firstResponder.map { String(describing: type(of: $0)) } ?? "none"]
    }
}

@MainActor func answer(_ line: String, _ stage: Stage) {
    let words = line.split(separator: " ").map(String.init)
    switch words.first ?? "" {
    case "names": return say(["openings": Stage.openings, "closings": Stage.closings, "fields": Model.ways])
    case "ask":
        (stage.kind, stage.opening, stage.closing, stage.answers) = (words[1], Int(words[2])!, Int(words[3])!, [])
    case "field":
        stage.model.way = Int(words[1])!
        stage.card.held = words[2] == "1"
    case "only": stage.card.becomesKeyOnlyIfNeeded = words[1] == "1"
    case "catalog":
        // Orbit has a Dock icon only while its catalog is open.
        NSApp.setActivationPolicy(words[1] == "1" ? .regular : .accessory)
        if words[1] == "1" { stage.catalog.orderFront(nil) } else { stage.catalog.orderOut(nil) }
    case "end": stage.end()
    case "quit":
        say([:] as [String: Any])
        exit(0)
    default: break
    }
    say(stage.state())
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let stage = Stage()
    Thread.detachNewThread {
        while let line = readLine() { DispatchQueue.main.async { MainActor.assumeIsolated { answer(line, stage) } } }
        exit(0)
    }
    app.run()
}
