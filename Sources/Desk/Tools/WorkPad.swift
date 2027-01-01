import AppKit
import SwiftUI

/// What a note looks like. The numbers are places in the lists of `WorkNotePage`.
struct WorkPadLook: Equatable {
    static let designs: [(text: Font.Design, view: NSFontDescriptor.SystemDesign)] = [
        (.default, .default), (.rounded, .rounded), (.serif, .serif), (.monospaced, .monospaced)
    ]
    var ink = 0
    var font = 0
    var size = 18
    var dark = true

    private func face(_ size: Int, _ weight: NSFont.Weight) -> NSFont {
        let plain = NSFont.systemFont(ofSize: CGFloat(size), weight: weight)
        guard let descriptor = plain.fontDescriptor.withDesign(Self.designs[font].view) else { return plain }
        return NSFont(descriptor: descriptor, size: CGFloat(size)) ?? plain
    }
    private static func color(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    var appearance: NSAppearance? { NSAppearance(named: dark ? .darkAqua : .aqua) }
    var accent: NSColor {
        let pair = WorkNotePage.inks[ink]
        return Self.color(dark ? pair.dark : pair.light)
    }
    var headline: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.paragraphSpacing = 4
        return [.font: face(WorkNotePage.headline(size), .bold), .foregroundColor: accent, .paragraphStyle: paragraph]
    }
    var text: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 1
        // A fixed colour can be compared with the one in the text. The token changes with the finish.
        var white = NSColor.textColor
        appearance?.performAsCurrentDrawingAppearance { white = NSColor(WorkInk.white).usingColorSpace(.sRGB) ?? white }
        return [.font: face(size, .regular), .foregroundColor: white, .paragraphStyle: paragraph]
    }
}

/// Lets the buttons of the card start and end the writing.
@MainActor
final class WorkPadKeys {
    fileprivate weak var view: WorkPadView?
    nonisolated init() {}
    func start() {
        guard let view, let window = view.window else { return }
        window.makeKey()
        window.makeFirstResponder(view)
    }
    func stop() {
        guard let view, let window = view.window, window.firstResponder === view else { return }
        window.makeFirstResponder(nil)
    }
}

/// The text of a note. It is a native text view, because only that one gives the
/// first line its own look while a person writes, and still keeps the caret, undo
/// and every input method.
struct WorkPad: NSViewRepresentable {
    @Binding var text: String
    /// Another page starts at its top and with nothing to undo.
    let page: Int
    let look: WorkPadLook
    let label: String
    let keys: WorkPadKeys
    @Binding var editing: Bool
    @Binding var edges: WorkEdges

    func makeNSView(context: Context) -> NSScrollView {
        let room = NSSize(width: 288, height: 248)
        let scroll = NSScrollView(frame: NSRect(origin: .zero, size: room))
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.automaticallyAdjustsContentInsets = false
        let view = WorkPadView(frame: NSRect(origin: .zero, size: room))
        view.isRichText = false
        view.importsGraphics = false
        view.drawsBackground = false
        view.allowsUndo = true
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isHorizontallyResizable = false
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        // A click below the last line belongs to the text as well.
        view.minSize = NSSize(width: 0, height: room.height)
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        scroll.documentView = view
        view.watch(scroll.contentView)
        view.page = page
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? WorkPadView else { return }
        keys.view = view
        view.changed = { text = $0 }
        view.focus = { if editing != $0 { editing = $0 } }
        view.moved = { if edges != $0 { edges = $0 } }
        let enabled = context.environment.isEnabled
        if view.isSelectable != enabled || view.isEditable != enabled {
            view.isSelectable = enabled
            view.isEditable = enabled
        }
        view.setAccessibilityLabel(label)
        if view.look != look {
            view.look = look
            view.appearance = look.appearance
            view.insertionPointColor = look.accent
            view.paint(all: true)
        }
        // An input method may hold letters that the card does not know yet.
        guard view.page != page || (view.string != text && !view.hasMarkedText()) else { return }
        if view.page != page, !context.environment.workStill {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = 0.18
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            scroll.layer?.add(fade, forKey: "note")
        }
        view.page = page
        view.show(text)
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: ()) {
        guard let view = scroll.documentView as? WorkPadView else { return }
        view.changed = { _ in }
        view.focus = { _ in }
        view.moved = { _ in }
        NotificationCenter.default.removeObserver(view)
    }
}

final class WorkPadView: NSTextView {
    fileprivate(set) var page = 0
    var look: WorkPadLook?
    fileprivate var changed: (String) -> Void = { _ in }
    fileprivate var focus: (Bool) -> Void = { _ in }
    fileprivate var moved: (WorkEdges) -> Void = { _ in }
    private let history = UndoManager()
    private var measuring = false

    /// The window has one list of steps for everything in it. A note keeps its own.
    override var undoManager: UndoManager? { history }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: Text

    /// Shows another text. Its steps cannot be undone into it.
    func show(_ text: String) {
        breakUndoCoalescing()
        string = text
        history.removeAllActions()
        setSelectedRange(NSRange(location: 0, length: 0))
        paint(all: true)
        scroll(NSPoint.zero)
        measure()
    }
    override func didChangeText() {
        super.didChangeText()
        paint(all: false)
        changed(string)
        measure()
    }
    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting stillSelectingFlag: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        prepare()
    }
    /// The looks are attributes only. The text itself never changes here.
    func paint(all: Bool) {
        // An input method marks its unfinished letters. They get their look when they are done.
        guard let look, let storage = textStorage, all || !hasMarkedText() else { return }
        let head = min(WorkNotePage.headline(in: string), storage.length)
        storage.beginEditing()
        give(look.headline, to: NSRange(location: 0, length: head), in: storage)
        give(look.text, to: NSRange(location: head, length: storage.length - head), in: storage)
        storage.endEditing()
        prepare()
    }
    /// Touches only what looks different, so a long note does not move while a person writes.
    private func give(_ look: [NSAttributedString.Key: Any], to range: NSRange, in storage: NSTextStorage) {
        guard range.length > 0 else { return }
        let wanted = look as NSDictionary
        var other: [NSRange] = []
        storage.enumerateAttributes(in: range) { found, part, _ in
            if !(found as NSDictionary).isEqual(wanted) { other.append(part) }
        }
        for part in other { storage.setAttributes(look, range: part) }
    }
    /// The look of the next letter.
    private func prepare() {
        guard let look, !hasMarkedText() else { return }
        typingAttributes = WorkNotePage.writesHeadline(at: selectedRange().location, in: string) ? look.headline : look.text
    }

    // MARK: Keyboard

    /// Escape ends the writing and leaves the card open. The card knows where the keys go then.
    override func cancelOperation(_ sender: Any?) {
        if let card = window as? DeskPanel { card.cancelOperation(sender) } else { window?.makeFirstResponder(nil) }
    }
    override func becomeFirstResponder() -> Bool {
        let taken = super.becomeFirstResponder()
        if taken { focus(window?.isKeyWindow == true) }
        return taken
    }
    override func resignFirstResponder() -> Bool {
        let left = super.resignFirstResponder()
        if left { focus(false) }
        return left
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            center.removeObserver(self, name: name, object: nil)
            if let window { center.addObserver(self, selector: #selector(keyChanged), name: name, object: window) }
        }
    }
    @objc private func keyChanged() { focus(window?.isKeyWindow == true && window?.firstResponder === self) }

    // MARK: Edges

    fileprivate func watch(_ clip: NSClipView) {
        clip.postsBoundsChangedNotifications = true
        postsFrameChangedNotifications = true
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(measure), name: NSView.boundsDidChangeNotification, object: clip)
        center.addObserver(self, selector: #selector(measure), name: NSView.frameDidChangeNotification, object: self)
    }
    /// Reports after the layout. A change of the card inside its own layout is not allowed.
    @objc private func measure() {
        guard !measuring else { return }
        measuring = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            measuring = false
            guard let scroll = enclosingScrollView else { return }
            // The last line of a long note can move clear of the fade.
            let room: CGFloat = frame.height > scroll.contentView.bounds.height + 1 ? 16 : 0
            if scroll.contentInsets.bottom != room { scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: room, right: 0) }
            let seen = scroll.contentView.bounds
            moved(WorkEdges(top: seen.minY > 1, bottom: seen.maxY < frame.height - 1))
        }
    }
}
