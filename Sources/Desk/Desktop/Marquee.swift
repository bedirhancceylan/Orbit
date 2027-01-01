import AppKit
import QuartzCore

/// Native Finder selection is observed, never intercepted. An input surface
/// exists only while the user is explicitly arranging Orbit's desktop.
@preconcurrency @MainActor final class DesktopMarquee {
    private weak var desktop: Desktop?
    private var monitor: Any?
    private var overlays = [MarqueePanel]()
    private var gesture: Gesture?
    private var desktopPress=false
    private var desktopDrag=false

    private struct Gesture {
        let panel: MarqueePanel?
        let area: CGRect
        let start: CGPoint
        let initial: Set<UUID>
        let extending: Bool
        var box: CGRect?
    }

    func start(_ desk: Desktop) {
        guard desktop !== desk else { return }
        stop()
        desktop = desk
        guard Bundle.main.bundleIdentifier == "local.kiyi.desktop", desk.writable else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) {
            [weak self] event in self?.observeFinder(event)
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        editing(false)
        desktop = nil
    }

    func editing(_ on: Bool) {
        cancel()
        for panel in overlays {
            panel.orderOut(nil)
            panel.owner = nil
            panel.close()
        }
        overlays.removeAll()
        guard on, let desk = available, desk.arranging else {
            desktop?.selectWidgets([])
            return
        }
        for screen in NSScreen.screens where !screen.visibleFrame.isEmpty {
            let panel = MarqueePanel(area: screen.visibleFrame, owner: self)
            overlays.append(panel)
            // Back of the widget level, exactly one level above Finder icons.
            panel.order(.below, relativeTo: 0)
        }
        for widget in desk.panels.values where widget.canFit {widget.orderFrontRegardless()}
    }

    func displaysChanged() {
        if desktop?.arranging==true {editing(true)} else {cancel()}
    }

    func cancel() {
        guard let current = gesture else { return }
        gesture = nil
        current.panel?.drawBox(nil)
        if current.box != nil { desktop?.selectWidgets(current.initial) }
    }

    private var available: Desktop? {
        guard let desk = desktop, !desk.quitting, desk.writable, !desk.isDesktopIdle,
              !desk.preferences.hidden, desk.placement == nil, desk.admissionWindow == nil else { return nil }
        return desk
    }

    /// A desktop gesture may be routed through WindowManager or the
    /// wallpaper surface. The event's target PID need not own the icon layer.
    /// Reject regular app windows, including ordinary Finder windows.
    static func desktopHit(owner:String?,level:Int32)->Bool {
        let icon=CGWindowLevelForKey(.desktopIconWindow)
        guard level<=icon,level>=CGWindowLevelForKey(.desktopWindow)-4 else{return false}
        return ["com.apple.finder","com.apple.WindowManager","com.apple.wallpaper.agent","com.apple.dock"].contains(owner ?? "")
    }

    private func hitsFinderDesktop(_ event:CGEvent?,at point:CGPoint)->Bool {
        let recorded=event?.getIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent) ?? 0
        func resolve(_ number:Int64)->Bool? {
            guard number>0,let id=CGWindowID(exactly:number),
                  let list=CGWindowListCopyWindowInfo(.optionIncludingWindow,id) as? [NSDictionary],
                  let window=list.first,
                  let level=(window[kCGWindowLayer] as? NSNumber)?.int32Value,
                  let pid=(window[kCGWindowOwnerPID] as? NSNumber)?.int32Value else{return nil}
            guard level<=CGWindowLevelForKey(.desktopIconWindow) else{return false}
            return Self.desktopHit(owner:NSRunningApplication(processIdentifier:pid)?.bundleIdentifier,level:level)
        }
        if let result=resolve(recorded) {return result}
        if let result=resolve(Int64(NSWindow.windowNumber(at:point,belowWindowWithWindowNumber:0))) {return result}
        // A Finder desktop click can have no associated window number.
        guard let finder=NSWorkspace.shared.frontmostApplication,finder.bundleIdentifier=="com.apple.finder" else{return false}
        let target=event?.getIntegerValueField(.eventTargetUnixProcessID) ?? 0
        return target==Int64(finder.processIdentifier)
    }

    private func observeFinder(_ event: NSEvent) {
        if event.type == .leftMouseDown {desktopPress=false;desktopDrag=false}
        else if desktopPress {
            if event.type == .leftMouseDragged && !desktopDrag {
                desktopDrag=true
                // Discard both the pre-drag candidate and any outstanding
                // Apple Event. The release schedules fresh observations.
                desktop?.iconProtection.resetStability()
            }
            if event.type == .leftMouseUp {
                if desktopDrag {desktop?.iconProtection.finderDrop()}
                desktopPress=false;desktopDrag=false
            }
        }
        // Ignore all drag and up traffic unless a desktop press owns a gesture.
        guard event.type == .leftMouseDown || (gesture != nil && gesture?.panel == nil) else { return }
        guard let desk = available, !desk.arranging, !desk.panels.isEmpty else { return }
        let cg = event.cgEvent
        let point: CGPoint
        if let p = cg?.location, let top = NSScreen.screens.first?.frame.maxY {
            point = CGPoint(x: p.x, y: top-p.y)
        } else {
            point = event.locationInWindow
        }
        if event.type == .leftMouseDown {
            cancel()
            guard !event.modifierFlags.contains(.control),
                  let screen = NSScreen.screens.first(where: { $0.visibleFrame.contains(point) }),
                  hitsFinderDesktop(cg, at: point) else { return }
            desktopPress=true
            // Dragging a desktop file must stay a Finder gesture.
            guard !desk.iconProtection.finderRects.contains(where: { $0.contains(point) }) else {
                desk.selectWidgets([])
                return
            }
            begin(desk, point, event.modifierFlags, area: screen.visibleFrame, panel: nil)
        } else {
            update(desk, point, finished: event.type == .leftMouseUp)
        }
    }

    fileprivate func receive(_ event: NSEvent, from panel: MarqueePanel) {
        guard let desk = available, desk.arranging, panel.owner === self else { return }
        let point = panel.convertPoint(toScreen: event.locationInWindow)
        if event.type == .leftMouseDown {
            cancel()
            begin(desk, point, event.modifierFlags, area: panel.frame, panel: panel)
        } else if gesture?.panel === panel {
            update(desk, point, finished: event.type == .leftMouseUp)
        }
    }

    fileprivate func escape() { desktop?.finishEditing(cancel: true) }

    private func begin(_ desk: Desktop, _ point: CGPoint, _ flags: NSEvent.ModifierFlags,
                       area: CGRect, panel: MarqueePanel?) {
        gesture = Gesture(panel: panel, area: area, start: point, initial: desk.selectedWidgets,
                          extending: !flags.intersection([.command, .shift]).isEmpty)
    }

    private func update(_ desk: Desktop, _ point: CGPoint, finished: Bool) {
        guard let current = gesture else { return }
        defer {
            if finished {
                current.panel?.drawBox(nil)
                gesture = nil
            }
        }
        let dx = point.x-current.start.x, dy = point.y-current.start.y
        guard current.box != nil || dx*dx+dy*dy >= 9 else {
            if finished && !current.extending { desk.selectWidgets([]) }
            return
        }
        let box = CGRect(x: min(current.start.x, point.x), y: min(current.start.y, point.y),
                         width: max(1,abs(dx)), height: max(1,abs(dy))).intersection(current.area)
        guard box != current.box || finished else { return }
        gesture?.box = box
        if !finished { current.panel?.drawBox(box) }
        var ids = Set<UUID>()
        for (id, widget) in desk.panels where widget.canFit && widget.isVisible && !widget.positionLocked {
            let frame = widget.frame
            guard current.area.contains(CGPoint(x:frame.midX,y:frame.midY)) else { continue }
            if !frame.intersection(box).isEmpty || (current.extending && current.initial.contains(id)) { ids.insert(id) }
        }
        if ids != desk.selectedWidgets { desk.selectWidgets(ids) }
    }
}

/// Temporary nonactivating surface. The rubber band is a single composited
/// layer. Moving it never redraws the entire desktop or rebuilds SwiftUI.
final class MarqueePanel: NSPanel {
    fileprivate weak var owner: DesktopMarquee?
    private let band = CALayer()
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(area: CGRect, owner: DesktopMarquee) {
        self.owner = owner
        super.init(contentRect: area, styleMask: [.borderless,.nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        animationBehavior = .none
        level = DeskPanel.desktopLevel
        collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle]
        backgroundColor = NSColor.black.withAlphaComponent(0.025)
        let surface = NSView(frame: CGRect(origin: .zero, size: area.size))
        surface.wantsLayer = true
        band.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.18).cgColor
        band.borderColor = NSColor.systemBlue.withAlphaComponent(0.93).cgColor
        band.borderWidth = 1
        band.cornerRadius = 3
        band.opacity = 0
        surface.layer?.addSublayer(band)
        contentView = surface
    }

    fileprivate func drawBox(_ rect: CGRect?) {
        let seen = band.opacity > 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        band.opacity = rect == nil ? 0 : 1
        if let rect { band.frame = convertFromScreen(rect) }
        CATransaction.commit()
        // The hand pulls the band, so it is there at once. When the hand lets go, it fades over what is selected.
        if rect != nil { band.removeAnimation(forKey: "opacity") }
        else if seen, CardHand.moves() { CardHand.play(CardHand.change("opacity", .press), on: band, from: 1, to: 0) }
    }

    override func cancelOperation(_ sender: Any?) { owner?.escape() }
    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .leftMouseDragged, .leftMouseUp: owner?.receive(event, from: self)
        case .keyDown where event.keyCode == 53: owner?.escape()
        default: super.sendEvent(event)
        }
    }
}
