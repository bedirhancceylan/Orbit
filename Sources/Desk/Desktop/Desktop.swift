import AppKit
import WebKit
import QuartzCore
import SwiftUI
import Combine
import Engine
import UserNotifications

func constrained(_ point: CGPoint, size: CGSize, to frame: CGRect) -> CGPoint {
    CGPoint(x: max(frame.minX, min(frame.maxX - size.width, point.x)),
            y: max(frame.minY, min(frame.maxY - size.height, point.y)))
}

final class CommandItem: NSMenuItem {
    let run: () -> Void
    init(_ name: String, key: String = "", action: @escaping () -> Void) {
        run = action
        super.init(title: name, action: #selector(performCommand), keyEquivalent: key)
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc func performCommand() { run() }
}

extension NSMenu {
    @discardableResult func command(_ title:String, checked:Bool = false, symbol:String?=nil, action:@escaping () -> Void) -> CommandItem {
        let entry = CommandItem(title,action:action)
        entry.state = checked ? .on : .off
        if let symbol {entry.image=NSImage(systemSymbolName:symbol,accessibilityDescription:nil)}
        addItem(entry)
        return entry
    }
    func child(_ title:String) -> NSMenu {
        let item = addItem(withTitle:title,action:nil,keyEquivalent:"")
        let m = NSMenu(title:title); item.submenu = m; return m
    }
}

private final class DesktopHost:NSHostingView<DesktopFace> {
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override var mouseDownCanMoveWindow:Bool {false}
    override var isOpaque:Bool {false}
    func applyBoundary(_ tile:Tile) {
        wantsLayer=true
        guard let layer else{return}
        // NSVisualEffectView has its own layer. Keep that layer, the
        // SwiftUI content and the separate shadow on a single contour.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.isOpaque=false
        layer.backgroundColor=NSColor.clear.cgColor
        layer.cornerCurve = .continuous
        layer.cornerRadius=tile.cardRadius*tile.scale
        layer.masksToBounds=true
        CATransaction.commit()
    }
}

final class DeskPanel: NSPanel {
    let tile: Tile
    let chrome=PanelChrome()
    weak var desk: Desktop?
    let inputSliders=NSHashTable<DeskSlider>.weakObjects()
    private weak var trackingSlider:DeskSlider?
    private var ownsSliderGesture=false
    private func slider(at point:CGPoint)->DeskSlider? {
        tile.covered ? nil:inputSliders.allObjects.first{$0.window === self && $0.covers(point)}
    }
    let inputAreas=NSHashTable<WidgetInputArea>.weakObjects()
    let commandAreas=NSHashTable<WorkCommandArea>.weakObjects()
    let keyAreas=NSHashTable<WidgetKeyArea>.weakObjects()
    private var press:NSEvent?
    private var grab=CGPoint.zero
    private var motion:CADisplayLink?
    private var groupMove:GroupMove?
    var partOfDrag=false
    private var pendingCursor:CGPoint?
    private var discardRelease=false
    var hasDrag:Bool {press != nil}
    var positionLocked:Bool {desk?.positionLocked(tile) ?? tile.locked}
    private var moving = false
    private var originalPoint = CGPoint.zero
    private var lastSwipe = Date.distantPast
    // The Tile owns the user's position. layoutFrame fits it to the current
    // displays. NSPanel.frame may additionally avoid a confirmed Finder icon.
    private(set) var layoutFrame = CGRect.zero
    private var lastOrigin:CGPoint?
    private var lastSize:CGSize?
    private var iconOffsetFrame:CGRect?
    var hasIconOffset:Bool {iconOffsetFrame != nil}
    var canFit = true
    private var shade: NSPanel?
    private var shadeKey = ""
    /// While the card is held or comes down.
    var lift: LiftShadow?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    /// Keyboard navigation of macOS. A test sets its own.
    static var navigation:@MainActor ()->Bool = {NSApp.isFullKeyboardAccessEnabled}
    /// The app in front, and the way to hand the keys to it. Orbit counts as active while one of its cards has the keys,
    /// so the other app gets them as soon as Orbit is not active any more. A test sets its own.
    static var front:@MainActor ()->Int32? = {NSWorkspace.shared.frontmostApplication?.processIdentifier}
    static var release:@MainActor ()->Void = {NSApp.deactivate()}
    /// Brings another app forward again. A test sets its own.
    static var back:@MainActor (Int32)->Void = {DeskQuestion.giveBack(to:$0)}
    /// The app that was in front when somebody pressed a card or a card got the keys. The window of a question can bring
    /// Orbit itself forward. Then no other app is in front that could take the keys, and only this one tells the way back.
    private var former:Int32?
    private func remember(press:Bool=false) {
        former=DeskKeys.former(press ? nil:former,front:Self.front(),own:ProcessInfo.processInfo.processIdentifier,window:press && DeskQuestion.windowsOpen)
    }
    /// A switch to a third application cancels pending returns, including those on other cards.
    static func anotherAppCame() {
        guard let app=front(),DeskKeys.returns(front:app,own:ProcessInfo.processInfo.processIdentifier) else{return}
        for case let panel as DeskPanel in NSApp.windows where panel.former != app {
            panel.former=nil
        }
    }
    @discardableResult static func returnKeys(to former:Int32?=nil)->Bool {
        let own=ProcessInfo.processInfo.processIdentifier
        guard let current=front() else{return false}
        if current != own {
            guard former==nil || current==former else{return false}
            release()
            return true
        }
        guard let former,DeskKeys.returns(front:former,own:own) else{return false}
        back(former)
        return true
    }
    /// A drag takes the keys, so Esc can end it. Afterwards they go back to where they were.
    private var borrowed=false
    private weak var lender:NSWindow?
    /// The keys came only for what opened on this card. They go back when that closes.
    private var lent=false
    /// Something on the card itself has asked for them, a line to type in or a list with arrows.
    private var claimed=false
    /// Counts what opens on the card. Whoever still waits for the one before to close stops.
    private var openings=0
    /// The popover of the card that is open.
    private weak var popover:NSPopover?
    /// Somebody has clicked this card or brought the keys to it since it came on the screen.
    private var visited=false
    /// The card that was pressed or got the keys last. What opens there asks for the keys through it.
    private static weak var pressed:DeskPanel? {didSet {pressedAt=ProcessInfo.processInfo.systemUptime}}
    private static var pressedAt=0.0
    /// Seconds since a key of this Mac was pressed, in any app. A test sets its own.
    static var sinceKey:@MainActor ()->Double = {CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.keyDown)}

    init(_ tile: Tile, desk: Desktop, show: Bool = true, avoiding:[CGRect]?=nil) {
        self.tile = tile
        self.desk = desk
        super.init(contentRect: CGRect(origin: tile.origin, size: tile.scaled),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        hasShadow = false
        isMovable = false
        isMovableByWindowBackground = false
        ignoresMouseEvents = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        becomesKeyOnlyIfNeeded = !Self.navigation()
        // Orbit is hardly ever the active app, and a hint is there for everybody who points at something.
        allowsToolTipsWhenApplicationIsInactive = !tile.covered
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        level = Self.desktopLevel
        let center=NotificationCenter.default
        center.addObserver(self,selector:#selector(keysMoved),name:NSWindow.didResignKeyNotification,object:nil)
        center.addObserver(self,selector:#selector(questionOpens),name:NSWindow.willBeginSheetNotification,object:self)
        center.addObserver(self,selector:#selector(openedClosed),name:NSWindow.didEndSheetNotification,object:self)
        center.addObserver(self,selector:#selector(popoverOpened),name:NSPopover.didShowNotification,object:nil)
        center.addObserver(self,selector:#selector(popoverClosed),name:NSPopover.didCloseNotification,object:nil)
        chrome.refresh(desk,tile.id)
        let host = DesktopHost(rootView: DesktopFace(tile:tile,desk:desk,chrome:chrome))
        host.sizingOptions = []
        host.applyBoundary(tile)
        contentView = host
        if let avoiding {arrange(restore:true,avoiding:avoiding)}
        else {manualMove(tile.origin)}
        if show { present() }
    }
    static var desktopLevel: NSWindow.Level { .init(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1) }

    func present() {
        guard canFit else{return}
        if contentView==nil,let desk {
            let view=DesktopHost(rootView:DesktopFace(tile:tile,desk:desk,chrome:chrome))
            view.sizingOptions=[]
            view.applyBoundary(tile)
            contentView=view
        }
        orderFrontRegardless()
        updateShadow()
        if !visited,!isKeyWindow,Self.navigation() {makeFirstResponder(nil)}
    }
    func conceal() {
        visited=false
        tile.cardArrival.conceal()
        desk?.closeCardPanel(for:tile.id)
        cancelDrag()
        orderOut(nil)
        shade?.orderOut(nil)
        contentView=nil
    }
    func dispose() {
        tile.cardArrival.conceal()
        desk?.closeCardPanel(for:tile.id)
        cancelDrag()
        orderOut(nil)
        if let shade { removeChildWindow(shade); shade.orderOut(nil); shade.contentView=nil; shade.close(); self.shade = nil }
        contentView = nil
        close()
    }
    /// Popovers and questions of a card are windows of their own. They stay open
    /// but out of sight, so a text that is half written there is not lost.
    private let coveredWindows=NSHashTable<NSWindow>.weakObjects()
    func refreshCover() {
        allowsToolTipsWhenApplicationIsInactive = !tile.covered
        if tile.covered {
            if Self.pressed===self {Self.pressed=nil}
            func own(_ window:NSWindow)->[NSWindow] {
                ((window.childWindows ?? [])+window.sheets).filter{$0 !== shade}.flatMap{[$0]+own($0)}
            }
            let open=own(self)
            // What is typed from now on must not land in one of them.
            if open.contains(where:\.isKeyWindow) {makeKey()}
            open.forEach {coveredWindows.add($0)}
        }
        for window in coveredWindows.allObjects {
            window.alphaValue=tile.covered ? 0:1
            window.ignoresMouseEvents=tile.covered
            window.setAccessibilityHidden(tile.covered)
        }
        if !tile.covered {coveredWindows.removeAllObjects()}
    }
    // Use a non-interactive child only for the feathered pixels outside the hit box.
    private func updateShadow() {
        (contentView as? DesktopHost)?.applyBoundary(tile)
        if tile.inkDesign != nil {
            // Ink renders its own edge and has no shadow window. Do not leave
            // its window behind a newly selected Ink face, even when hidden.
            if let shade {
                removeChildWindow(shade)
                shade.orderOut(nil)
                shade.contentView=nil
                shade.close()
                self.shade=nil
                shadeKey=""
            }
            return
        }
        guard isVisible else { return }
        let style = tile.finish.surface
        if style == .clear { shade?.orderOut(nil); return }
        let padding = ceil(28 * tile.scale)
        let rect = frame.insetBy(dx:-padding,dy:-padding)
        let key = "\(style.rawValue) \(frame.size) \(tile.scale)"
        let panel: NSPanel
        if let shade { panel = shade }
        else {
            panel = NSPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            panel.isReleasedWhenClosed = false; panel.backgroundColor = .clear
            panel.hasShadow = false; panel.isOpaque = false; panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = false; panel.collectionBehavior = collectionBehavior
            panel.level = level
            shade = panel
        }
        if key != shadeKey {
            let shadow = NSHostingView(rootView:SurfaceShadow(size:tile.size,style:style)
                .scaleEffect(tile.scale).frame(width:rect.width,height:rect.height))
            shadow.sizingOptions = []; panel.contentView = shadow
            shadeKey = key
        }
        if panel.frame != rect { panel.setFrame(rect,display:true) }
        if panel.parent == nil { addChildWindow(panel,ordered:.below) }
        if !panel.isVisible { panel.order(.below,relativeTo: windowNumber) }
    }

    var needsLayoutUpdate:Bool {
        lastOrigin != tile.origin || lastSize != tile.windowSize ||
            lastFinish != tile.finish || lastScale != tile.scale || lastInk != (tile.inkDesign != nil)
    }
    private var lastFinish:Finish?
    private var lastScale:Double?
    private var lastInk=false

    // A style change or a timer edit must never commit a temporary displacement.
    func arrange(restore:Bool=false,avoiding:[CGRect]?=nil) {
        guard !hasDrag,!partOfDrag else{return}
        lastInk=tile.inkDesign != nil
        let size=tile.windowSize
        if !restore,canFit,lastOrigin==tile.origin,layoutFrame.size==size {
            lastFinish=tile.finish;lastScale=tile.scale
            updateShadow()
            return
        }
        let boxes=avoiding ?? desk?.widgetObstacles(excluding:tile) ?? []
        let displays=NSScreen.screens.map(PlacementDisplay.init)
        let target=PlacementDisplay.restore(origin:tile.origin,spot:tile.spot,size:size,
                                             displays:displays,avoiding:boxes)
        applyLayout(target)
    }

    /// Only a new placement or a completed user gesture writes origin and spot.
    @discardableResult func manualMove(_ point:CGPoint,validated:Bool=false)->Bool {
        guard layoutFrame.isEmpty || !positionLocked else{return false}
        let size=tile.windowSize
        let center=CGPoint(x:point.x+size.width/2,y:point.y+size.height/2)
        guard let screen=NSScreen.screens.first(where:{$0.frame.contains(center)}) ?? NSScreen.main else{return false}
        let display=PlacementDisplay(screen)
        let boxes=validated ? [] : desk?.occupied(excluding:tile) ?? []
        guard let rect=display.fitting(point,size:size,avoiding:boxes) else{
            if layoutFrame.isEmpty {applyLayout(nil)}
            desk?.noRoom()
            return false
        }
        if tile.origin != rect.origin {tile.origin=rect.origin}
        tile.spot=ScreenSpot(screen:screen.displayKey,bounds:display.usable,rect:rect)
        iconOffsetFrame=nil
        applyLayout(rect)
        return true
    }

    private func applyLayout(_ rect:CGRect?) {
        lastInk=tile.inkDesign != nil
        lastOrigin=tile.origin;lastSize=tile.windowSize;lastFinish=tile.finish;lastScale=tile.scale
        guard let rect else {
            iconOffsetFrame=nil
            canFit=false
            if isVisible {conceal()}
            return
        }
        let appeared = !canFit
        canFit=true
        if layoutFrame != rect {iconOffsetFrame=nil}
        layoutFrame=rect
        displayFrame(iconOffsetFrame ?? rect)
        if appeared && desk?.preferences.hidden==false {present()}
    }

    func displayFrame(_ target:CGRect) {
        guard canFit,!hasDrag,!partOfDrag else{return}
        iconOffsetFrame=target==layoutFrame ? nil:target
        #if ORBIT_BENCH
        let rect=CGRect(origin:CGPoint(x:(NSScreen.screens.map{$0.frame.minX}.min() ?? 0)-4096-target.width,y:target.minY),size:target.size)
        #else
        let rect=target
        #endif
        let before=frame
        if before != rect {setFrame(rect,display:true)}
        updateShadow()
        if before.size != rect.size {grow(from:before)}
    }
    func dragLevel(_ value:NSWindow.Level) {
        level=value
        shade?.level=value
        lift?.level(value)
    }
    func refreshDragMap() {groupMove?.refresh(reproject:true)}
    private func resetDrag(commit:Bool=false) {
        motion?.invalidate();motion=nil
        pendingCursor=nil
        let group=groupMove
        groupMove=nil;press=nil;moving=false
        group?.finish(commit:commit)
        desk?.resumeReflow()
        guard borrowed else{return}
        borrowed=false
        if let lender,lender.isVisible {lender.makeKey()} else if isKeyWindow {Self.returnKeys()}
    }

    func cancelDrag() {
        guard hasDrag else{return}
        resetDrag()
        discardRelease=true
    }

    /// A drag across an ordinary button moves the card. Native controls whose
    /// value itself is dragged must receive their mouse-down immediately.
    private func tracksContent(_ event:NSEvent)->Bool {
        if tile.covered {return false}
        let scroll=event.type == .scrollWheel
        // These modifiers are explicit instructions to move/select the widget.
        // A previous selection on its own must never steal input from a control.
        if !scroll && (!event.modifierFlags.intersection([.command,.shift,.option]).isEmpty || chrome.arranging) {return false}
        let point=event.locationInWindow
        if scroll && slider(at:point) != nil {return true}
        var node=contentView?.hitTest(point)
        while let view=node {
            if view is NSSlider || view is NSScroller || view is NSText || view is NSTextField ||
               view is NSStepper || view is NSComboBox || view is WKWebView {return true}
            node=view.superview
        }
        return inputAreas.allObjects.contains{$0.window === self && $0.contains(point,scroll:scroll)}
    }

    /// A click brings the keys along where they are needed. Orbit stays behind the app in front. No control is marked
    /// before Tab, so a Space that was meant for the other app presses nothing.
    private func takeKeys(at point:CGPoint) {
        visited=true
        let asked=slider(at:point) != nil || keyAreas.allObjects.contains{$0.window === self && $0.contains(point)}
        // A press on a chart or a text wants to keep them.
        if asked {lent=false}
        let came=bringKeys(asked:asked)
        desk?.arrive(active:isKeyWindow)
        if came,Self.navigation(),!(firstResponder is NSText) {makeFirstResponder(nil)}
    }
    @discardableResult private func bringKeys(asked:Bool)->Bool {
        guard DeskKeys.take(navigation:Self.navigation(),asked:asked,key:isKeyWindow,covered:tile.covered,arranging:chrome.arranging) else{return false}
        remember()
        makeKey()
        return true
    }
    /// A press on a card has opened a text or a preview, and the press itself may have left the keys in
    /// the app in front. The catalog and a popover have keys of their own.
    static func askForKeys() {
        guard NSApp.keyWindow==nil || NSApp.keyWindow is DeskPanel else{return}
        guard let panel=pressed else{return}
        if panel.opens() || panel.isKeyWindow {panel.claimed=true}
    }
    /// Something opens on this card. VoiceOver presses without a click, and its own keys are keys of the Mac too. A
    /// question waits for an answer, so it always gets the keys.
    @discardableResult private func opens(question:Bool=false)->Bool {
        openings += 1
        DeskQuestion.lookAway()
        if NSWorkspace.shared.isVoiceOverEnabled {return bringKeys(asked:true)}
        let press=Self.pressed===self ? ProcessInfo.processInfo.systemUptime-Self.pressedAt:.infinity
        if !isKeyWindow {lent=false;claimed=false}
        guard question || !DeskKeys.late(press:press,key:Self.sinceKey()) else{return false}
        // AppKit can make the panel key before attaching a SwiftUI popover.
        // In that case bringKeys is a no-op, but an unclaimed loan still has to end.
        if isKeyWindow {
            if !typing && !claimed && !Self.navigation() && former != nil {lent=true}
            return true
        }
        guard bringKeys(asked:true) else{return false}
        lent=true
        return true
    }
    /// The card is the key window again once what lay above it has closed. What a choice there opened next, like a text,
    /// has its turn first.
    @objc private func openedClosed() {look(openings,until:ProcessInfo.processInfo.systemUptime+2)}
    /// AppKit tells that something has closed while its window still leaves, and nothing may tell when it has gone. So
    /// this looks again until then.
    private func look(_ opening:Int,until end:Double, retry:Bool=false) {
        guard lent,!Self.navigation() else{return}
        // Return on the first main-loop turn after dismissal. Only poll if AppKit is still closing the window.
        DispatchQueue.main.asyncAfter(deadline:.now() + (retry ? 0.05 : 0)) {[weak self] in
            guard let self,lent,opening==openings,!NSWorkspace.shared.isVoiceOverEnabled else{return}
            // SwiftUI gives a chart the focus by itself, and later than the card got the keys. Nobody has asked for that.
            // An editor can keep the same responder across the question, or a field can still be coming up.
            let focused=typing || claimed
            // Without any key window of Orbit the letters would go nowhere.
            let key=isKeyWindow || NSApp.keyWindow==nil && NSApp.isActive
            if DeskKeys.spare(navigation:Self.navigation(),key:key,open:holdsOpen || NSApp.modalWindow != nil,
                              focused:focused,dragging:hasDrag) {
                lent=false
                if let owner=former {former=nil;Self.returnKeys(to:owner)}
            } else if !focused,ProcessInfo.processInfo.systemUptime<end {look(opening,until:end,retry:true)}
        }
    }
    private var holdsOpen:Bool {
        attachedSheet != nil || popover?.isShown==true || (childWindows ?? []).contains{$0 !== shade && $0.isVisible && $0.canBecomeKey}
    }
    /// A modal question may finish giving the keys back after a card has started using them.
    var needsKeys:Bool {typing || claimed || holdsOpen || hasDrag || NSWorkspace.shared.isVoiceOverEnabled}

    /// A popover and a question open only after a press. There is something to type or to choose in them, and Esc closes
    /// them, so the card has the keys before they come.
    override func addChildWindow(_ child:NSWindow,ordered place:NSWindow.OrderingMode) {
        if child !== shade,child.canBecomeKey,!child.ignoresMouseEvents {opens()}
        super.addChildWindow(child,ordered:place)
    }
    override func removeChildWindow(_ child:NSWindow) {
        super.removeChildWindow(child)
        if child !== shade && lent {openedClosed()}
    }
    @objc private func questionOpens() {opens(question:true)}
    @objc private func popoverOpened(_ note:Notification) {
        guard let opened=note.object as? NSPopover,let child=opened.contentViewController?.view.window,child.parent===self else{return}
        popover=opened
        guard !child.isKeyWindow else{return}
        if !isKeyWindow {opens()}
        if isKeyWindow,Self.types(in:child.contentView) {child.makeKey()}
    }
    @objc private func popoverClosed(_ note:Notification) {
        guard let closed=note.object as? NSPopover,closed===popover else{return}
        popover=nil
        openedClosed()
    }
    /// Whether there is a field to type in.
    private static func types(in view:NSView?)->Bool {
        guard let view else{return false}
        if let field=view as? NSTextField,field.isEditable {return true}
        if let text=view as? NSTextView,text.isEditable {return true}
        return view.subviews.contains{types(in:$0)}
    }

    override func becomeKey() {
        visited=true
        Self.pressed=self
        super.becomeKey()
        openedClosed()
    }
    /// AppKit offers the first control of a new window the focus. On a desk of cards that marked one on every card,
    /// although Space would not have pressed any of them.
    @discardableResult override func makeFirstResponder(_ responder:NSResponder?)->Bool {
        if responder != nil,DeskKeys.refuse(navigation:Self.navigation(),visited:visited) {return false}
        return super.makeFirstResponder(responder)
    }
    /// The next key window is known only after this one has let go.
    @objc private func keysMoved() {
        DispatchQueue.main.async {[weak self] in self?.unmark()}
    }
    /// The keys went to another app, another card or the catalog, so no control of this one is marked any more. A
    /// popover, a menu or a question of the card takes them only for a while. A text that is half written stays open.
    private func unmark() {
        guard !isKeyWindow,firstResponder !== self,!(firstResponder is NSText) else{return}
        let other=NSApp.keyWindow
        if other==nil || other is DeskPanel || other===desk?.window {makeFirstResponder(nil)}
    }

    /// Native menus can start a nested tracking loop on mouse-down. Keep the
    /// original up available to that loop. If it wasn't consumed, forward it
    /// to the same SwiftUI view immediately, exactly once.
    private func click(_ down:NSEvent,_ up:NSEvent) {
        takeKeys(at:down.locationInWindow)
        NSApp.postEvent(up,atStart:true)
        super.sendEvent(down)
        // AppKit copies posted events and rounds their timestamps to nanoseconds.
        if let pending=NSApp.nextEvent(matching:.leftMouseUp,until:.distantPast,inMode:.default,dequeue:false),
           pending.windowNumber==up.windowNumber,pending.eventNumber==up.eventNumber,
           abs(pending.timestamp-up.timestamp)<0.000001 {
            _=NSApp.nextEvent(matching:.leftMouseUp,until:.distantPast,inMode:.default,dequeue:true)
            super.sendEvent(up)
        }
    }

    @objc private func moveFrame() {
        guard let cursor=pendingCursor else{return}
        pendingCursor=nil
        groupMove?.update(cursor)
    }

    private func trackPress(_ down:NSEvent,_ event:NSEvent) {
        guard !positionLocked else{cancelDrag();return}
        let cursor=convertPoint(toScreen:event.locationInWindow)
        let up=event.type == .leftMouseUp
        let dx=cursor.x-grab.x-originalPoint.x,dy=cursor.y-grab.y-originalPoint.y
        if !moving && dx*dx+dy*dy<16 {
            if up {
                resetDrag()
                if !down.modifierFlags.intersection([.command,.shift]).isEmpty {
                    desk?.toggleSelection(self)
                } else if chrome.arranging || chrome.highlighted {
                    desk?.selectWidgets(chrome.arranging ? [tile.id]:[])
                } else if !down.modifierFlags.contains(.option) {click(down,event)}
            }
            return
        }
        pendingCursor=cursor
        if !moving {
            moving=true
            desk?.iconProtection.refresh()
            groupMove=GroupMove(source:self,grab:grab)
            if !isKeyWindow {
                lender=NSApp.keyWindow
                borrowed=true
                makeKey()
            }
            moveFrame()
            if !up {
                let link=displayLink(target:self,selector:#selector(moveFrame))
                motion=link
                link.add(to:.main,forMode:.common)
            }
        } else if !occlusionState.contains(.visible) {moveFrame()}
        if up {
            // Revalidate even if the release preceded the next display tick.
            groupMove?.refresh()
            pendingCursor=cursor
            moveFrame()
            resetDrag(commit:true)
        }
    }

    /// Space and Return belong to a text and to a web page for as long as they are held.
    private var typing:Bool {
        if firstResponder is NSText {return true}
        var view=firstResponder as? NSView
        while let here=view {
            if here is WKWebView {return true}
            view=here.superview
        }
        return false
    }
    override func sendEvent(_ event: NSEvent) {
        // Arrows in a chart after dismissal belong to the chart. Esc itself may still be closing the popover.
        if event.type == .keyDown, event.keyCode != 53, !holdsOpen, NSApp.modalWindow == nil {
            // A letter arriving while AppKit dismisses a panel is not a request to keep the keys.
            // Explicit chart navigation, shortcuts and real editors still take precedence.
            let navigationKey = [36, 48, 49, 76, 115, 116, 119, 121, 123, 124, 125, 126].contains(Int(event.keyCode))
            if needsKeys || navigationKey || Self.navigation() ||
                !event.modifierFlags.intersection([.command, .control]).isEmpty {
                lent=false
                DeskQuestion.lookAway()
            }
        }
        switch event.type {
        case .keyDown where event.keyCode==53 && (hasDrag || chrome.highlighted || desk?.arranging==true):
            if hasDrag {cancelDrag()} else if chrome.highlighted {desk?.selectWidgets([])} else {desk?.finishEditing(cancel:true)}
            return
        // A field below the cover may still have the focus.
        case .keyDown where tile.covered:return
        case .keyDown where DeskKeys.ignores(repeated:event.isARepeat,code:event.keyCode,typing:typing):return
        case .scrollWheel where abs(event.scrollingDeltaX)>abs(event.scrollingDeltaY)*2 &&
            abs(event.scrollingDeltaX)>3 && tile.panel != .audio && event.momentumPhase.isEmpty &&
            desk?.stack(for:tile.id) != nil && !tracksContent(event):
            if Date.now.timeIntervalSince(lastSwipe)>0.42 {lastSwipe=Date();desk?.rotate(tile.id,by:event.scrollingDeltaX<0 ? 1 : -1)}
            return
        case .leftMouseDragged,.leftMouseUp:
            if ownsSliderGesture {
                let control=trackingSlider
                if event.type == .leftMouseUp {
                    trackingSlider=nil;ownsSliderGesture=false
                    if control?.window === self {control?.mouseUp(with:event)}
                } else if control?.window === self {control?.mouseDragged(with:event)}
                return
            }
            if discardRelease {
                if event.type == .leftMouseUp {discardRelease=false}
                return
            }
            if let press {trackPress(press,event);return}
        case .leftMouseDown,.rightMouseDown,.otherMouseDown:
            DeskQuestion.lookAway()
            if Self.pressed !== self {Self.pressed?.lent=false}
            Self.pressed=self
            remember(press:true)
            // Without keyboard navigation the keys stay in the app in front, unless the click is on a text or a place
            // that asks for them. The setting of macOS can change while Orbit runs.
            becomesKeyOnlyIfNeeded = !Self.navigation()
            if hasDrag {
                cancelDrag()
                if event.type == .rightMouseDown {return}
            }
            if event.type == .leftMouseDown {
                discardRelease=false
                trackingSlider=nil;ownsSliderGesture=false
                if !chrome.highlighted && event.modifierFlags.intersection([.command,.shift]).isEmpty {desk?.selectWidgets([])}
            }
            if tile.timer.ringing {
                tile.acknowledge()
                discardRelease=event.type == .leftMouseDown
                return
            }
            if event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) {
                if let contentView {NSMenu.popUpContextMenu(context(at:event.locationInWindow),with:event,for:contentView)}
                return
            }
            if event.type == .leftMouseDown && !chrome.arranging &&
               event.modifierFlags.intersection([.command,.shift,.option]).isEmpty,
               let slider=slider(at:event.locationInWindow) {
                trackingSlider=slider;ownsSliderGesture=true
                takeKeys(at:event.locationInWindow)
                slider.mouseDown(with:event)
                return
            }
            if event.type == .leftMouseDown && positionLocked && !event.modifierFlags.intersection([.command,.shift]).isEmpty {return}
            if event.type == .leftMouseDown && !positionLocked && desk?.writable != false && !tracksContent(event) {
                press=event
                originalPoint=frame.origin
                grab=event.locationInWindow
                return
            }
            if event.type == .leftMouseDown {takeKeys(at:event.locationInWindow)}
        default: break
        }
        super.sendEvent(event)
    }

    /// What is open on the card has had the key by now. A card never closes with it.
    override func cancelOperation(_ sender:Any?) {
        // Without keyboard navigation AppKit gives a popover the keys only for a text. Any other one leaves them here,
        // and nobody else closes it with Esc.
        if attachedSheet==nil,let popover,popover.isShown {
            popover.performClose(sender)
            return
        }
        let way=DeskKeys.escape(open:holdsOpen,typing:firstResponder is NSText,navigation:Self.navigation())
        guard way != .stays else{return}
        if firstResponder is NSText {makeFirstResponder(nil)}
        // A question may have brought Orbit forward. An open window of Orbit is a reason of its own to be there.
        if way == .goesBack {
            Self.returnKeys(to:DeskQuestion.windowsOpen ? nil:former)
            former=nil
        }
    }

    /// The menu of the card. What can be done with the item under the pointer stands above it.
    func context(at point:CGPoint? = nil) -> NSMenu {
        let m = NSMenu()
        if tile.covered {
            m.command(orbitText("Kişisel kartları geri getir","Show private cards"),symbol:"rectangle.on.rectangle") { [weak self] in self?.desk?.setCovering(false) }
            addCoverChoice(m)
            m.addItem(.separator())
            m.command(orbitText("Dosyalara erişmek için tümünü gizle","Hide all to access desktop files")) { [weak self] in self?.desk?.toggleVisibility() }
            return m
        }
        if let point,desk?.writable != false,
           let area=commandAreas.allObjects.filter({$0.window === self && $0.contains(point)}).min(by:{$0.bounds.height*$0.bounds.width<$1.bounds.height*$1.bounds.width}) {
            m.autoenablesItems=false
            m.add(area.commands)
            m.addItem(.separator())
        }
        m.command(orbitText("Kart ayarları…","Card settings…"),symbol:"slider.horizontal.3") { [weak self] in self?.edit() }
        if !positionLocked {
            m.command(chrome.highlighted ? orbitText("Seçimden çıkar","Deselect"):orbitText("Seçime ekle","Add to selection")) { [weak self] in
                if let self {desk?.toggleSelection(self)}
            }
        }
        m.command(orbitText("Toplu seç…","Select widgets…")) { [weak self] in
            if let desk=self?.desk,!desk.arranging {desk.toggleEditing()}
        }

        if tile.isStudyMode || tile.panel == .friends {
            m.command(orbitText("Günlük çalışma","Study history")) { [weak self] in self?.desk?.showFocusHistory() }
        }
        if let desk,desk.iconProtection.stableRects != nil,desk.iconConflicts.contains(tile.id),!desk.positionLocked(tile) {
            m.command(orbitText("Çakışmayı gider","Move clear of icon")) { [weak self] in
                guard let self else{return}
                self.desk?.resolveIconConflict(self)
            }
        }
        m.command(orbitText("Dosyalara erişmek için tümünü gizle","Hide all to access desktop files")) { [weak self] in
            self?.desk?.toggleVisibility()
        }
        if !positionLocked {m.command(orbitText("Konum seç…","Choose position…")) { [weak self] in self?.moveTile() }}
        m.command(orbitText("Konumu kilitle","Lock position"),checked:tile.locked) { [weak self] in
            guard let self else{return}
            desk?.setPositionLocked(tile,!tile.locked)
        }
        addCoverChoice(m)
        if let (mode,title)=tile.availableMode {
            let modes=m.child(orbitText("Mod","Mode"))
            modes.autoenablesItems=false
            for (key,name) in [("",tile.panel?.name ?? tile.title),(mode,title)] {
                let button=modes.command(name,checked:tile.mode==key){[weak tile] in tile?.setMode(key)}
                button.isEnabled = !tile.timer.running && !tile.timer.paused && !tile.timer.ringing
            }
        }
        if tile.canPauseMotion && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            m.command(orbitText("Hareketi durdur","Pause motion"),checked:tile.motionPaused) { [weak tile] in
                tile?.motionPaused.toggle()
            }
        }
        if let desk {desk.addStackMenu(m,tile)}
        if tile.kind == .timer && !tile.isStudyMode {
            let presets = m.child(orbitText("Süre","Duration"))
            presets.autoenablesItems = false
            for value in Countdown.presets + [90] {
                let button = presets.command(OrbitFormat.current.minutes(value),checked:tile.timer.duration == value*60) { [weak tile] in tile?.choosePreset(value) }
                button.isEnabled = !tile.timerPresetsLocked
            }
            presets.command(orbitText("Süreyi yaz…","Enter duration…")) { [weak self] in
                guard let self else{return}
                desk?.openStoredCard(tile,duration:true)
            }
        }
        if tile.kind.isTimer || tile.kind == .pomodoro {
            let sounds = m.child(orbitText("Alarm sesi","Alarm sound"))
            for tone in Tone.allCases {
                let selected = tile.kind == .pomodoro ? tile.phaseTone == tone : tile.timer.tone == tone
                sounds.command(tone.menuLabel,checked:selected) { [weak tile] in
                    guard let tile else { return }
                    if tile.kind == .pomodoro {
                        tile.options["phaseTone"] = tone.rawValue; tile.options["sound"] = tone == .silent ? "0" : "1"
                    } else { tile.timer.tone = tone }
                    tile.previewTone(tone)
                }
            }
            m.command(orbitText("Sıfırla","Reset")) { [weak tile] in
                guard let tile else { return }
                if tile.kind == .pomodoro { ClockRun.reset(&tile.options) }
                // An ended Nova keeps its topic for the next session, like its own button.
                else if tile.desktop?.resetGap(tile) != true { tile.reset() }
            }
        }
        let styles = m.child(orbitText("Görünüm","Appearance"))
        styles.command(orbitText("Genel","Default"),checked:tile.followsStyle) { [weak self] in
            guard let self, let desk else { return }
            tile.followsStyle = true; tile.finish = desk.defaultStyle
        }
        for f in Finish.surfaces {
            styles.command(f.surfaceName,checked:!tile.followsStyle && tile.finish.surface == f) { [weak tile] in tile?.followsStyle = false; tile?.finish = f }
        }
        m.addItem(.separator())
        m.command(orbitText("Kopya oluştur","Duplicate")) { [weak self] in if let self { desk?.duplicate(tile) } }
        m.command(orbitText("Bu profilden kaldır","Remove from this profile")) {[weak self] in if let self {desk?.detach(tile)}}
        m.command(orbitText("Her yerden sil…","Delete from all profiles…")) { [weak self] in if let self { desk?.remove(tile) } }
        return m
    }
    private func addCoverChoice(_ menu:NSMenu) {
        guard !tile.isPreview else{return}
        menu.command(orbitText("Sunumda ört","Cover while presenting"),checked:tile.coversWhilePresenting) { [weak self] in
            guard let self else{return}
            desk?.setCovers(tile,!tile.coversWhilePresenting)
        }
    }
    func edit() { desk?.show(tile) }
    func moveTile() { desk?.beginPlacement(tile) }
}

final class Desktop: NSObject, ObservableObject, NSApplicationDelegate, NSMenuDelegate {
    @Published var preferences = Preferences()
    @Published var board=OrbitBoard()
    @Published var arranging=false {
        didSet { for (id,p) in panels {p.chrome.refresh(self,id)} }
    }
    let iconProtection=IconProtection()
    let marquee=DesktopMarquee()
    var pendingReflow=false
    @Published var iconConflicts=Set<UUID>()
    var protectDesktopColumns=false
    var selectedWidgets=Set<UUID>()
    var isDesktopIdle:Bool {sleeping || screenLocked || sessionHidden}
    @Published var tab:OrbitTab = .all
    @Published var inkCollection=true
    @Published var firstRun=false
    @Published var message:String? {didSet {noticeSucceeded=false}}
    private(set) var noticeSucceeded=false
    func confirmAction(_ text:String) {message=text;noticeSucceeded=true}
    @Published var catalogPlan:CatalogPlan?
    @Published var hiddenCardID:UUID?
    @Published var durationRequest:UUID?
    @Published var query=""
    @Published var searchRequest=0
    @Published var settingsVisible=false
    @Published var connectionsVisible=false
    @Published var socialVisible=false
    @MainActor private var community:Community? {
        didSet {
            oldValue?.circle.resampleCounters=nil
            community?.hidesNames={ [weak self] in self?.isCovering == true }
            community?.circle.resampleCounters={ [weak self] in
                guard let self,!self.quitting,!self.isDesktopIdle else{return}
                // Read the tracked set once, including hidden stopwatches. Do
                // not drive alarms or install the countdown ticker on reconnect.
                self.community?.updateCounters(self.timed.values,at:self.focus.now())
            }
        }
    }
    @MainActor var social:Community {
        get {
            if let community {return community}
            let model=Community(focus:focus)
            community=model
            return model
        }
        set {community=newValue}
    }
    @Published private var sessionHidden=false
    @Published private var screenLocked=false
    @Published private var sleeping=false
    let focus=FocusStore()
    var historyWindow:NSPanel?
    var settingsPanel:CardPanel?
    var cardPanel:CardPanel? {
        didSet {
            if let previous=oldValue?.cardID {panels[previous]?.chrome.inspected=false}
            if let active=cardPanel?.cardID {panels[active]?.chrome.inspected=true}
            if cardPanel==nil {durationRequest=nil}
        }
    }
    var hub:OrbitHubPanel?
    var hubIsVisible:Bool {hub?.isVisible==true}
    var prior:NSRunningApplication?
    let hotkeys=OrbitKeys()
    let coverKeys=OrbitKeys(0x4F524243)
    var itemsByID=[UUID:Tile]()
    var timed=[UUID:Tile]()
    var editStart:OrbitProfile?
    var controlWindow:NSWindow?
    var displayRetry:DispatchWorkItem?
    var releaseTimer:Timer?
    var releaseCheckID:UUID?
    var releasePolled=Date.distantPast
    var releaseNoticePanel:NSPanel?
    var releaseNewsBefore:String?
    /// Share of the running download, for the catalog and the menu.
    @Published var releaseProgress:Double?
    @Published var releaseState:ReleaseMenuState? {
        didSet { if status != nil && hasStarted && !quitting { configureMainMenu() } }
    }
    var hasStarted=false
    /// The widgets in the gallery of macOS, if this build has them.
    var widgets:WidgetBridge?
    /// A click on a widget that came before the desktop was ready.
    var widgetRequest:(link:URL,moment:Date)?
    var sequence=0
    private var writerTicket:Int?
    private var nextTry:DispatchWorkItem?
    var retryPause=20.0
    @Published private(set) var saveIssue:LayoutFile.Problem?
    @Published private(set) var retryingSave=false
    var gapSaveSettled:Bool {
        hasStarted && pending==nil && writerTicket==nil && saveIssue==nil && !retryingSave
    }
    private(set) var discardOnQuit=false
    var quitting=false
    var recoveredCount=0
    var escapeMonitor:Any?
    var wasElsewhere=false
    var isReadOnly:Bool {!writable}
    @Published var items: [Tile] = []
    @Published var editing: Tile?
    @Published var failure: String?
    var panels: [UUID: DeskPanel] = [:]
    var changes: [UUID: AnyCancellable] = [:]
    @Published var placement: PlacementPanel?
    var interruptingPlacement=false
    var catalogDragMonitor:Any?
    var admissionWindow: NSWindow?
    var window: NSWindow?
    private(set) var catalogInMenuBar = false
    @Published private(set) var opening:UUID?
    var status: NSStatusItem?
    #if ORBIT_BENCH
    var benchTicker:Bool {ticker?.isValid == true}
    var benchPending:Bool {pending != nil}
    #endif
    private var ticker: Timer?
    private var pace = 0.0
    private var pending: DispatchWorkItem?
    var writable = true
    private var activity: NSObjectProtocol?
    let file: LayoutFile
    init(file: LayoutFile = LayoutFile(url: URL.applicationSupportDirectory.appendingPathComponent("KiyiDesktop/layout.json"))) {
        self.file = file
        super.init()
        focus.onChange = { [weak self] in self?.scheduleSave() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        if Bundle.main.bundleIdentifier=="local.kiyi.desktop" {
            UNUserNotificationCenter.current().delegate=self
        }
        OrbitLanguage.snapshot=OrbitFormat(choice:file.initialLanguage())
        social.adoptSession()
        // The event that says who opened Orbit is only there right now. The desk
        // follows in the next moment, so macOS counts Orbit as open at once. The
        // updaters up to build 115 bring the old version back after 15 seconds.
        let quiet=Self.backgroundLaunch(NSAppleEventManager.shared().currentAppleEvent)
        DispatchQueue.main.async {[weak self] in
            MainActor.assumeIsolated {
                guard let self,!self.quitting,!self.hasStarted,self.admissionWindow==nil else{return}
                self.reportStanding()
                if self.requireFirstLogin() {return}
                self.finishLaunching(quiet:quiet)
            }
        }
    }
    @MainActor func finishLaunching(resumeFriends:Bool=true,quiet:Bool=false) {
        guard !hasStarted,!quitting else{return}
        protectDesktopColumns=true
        restore()
        if StudyAlerts.available {social.circle.start()}
        if resumeFriends && StudyAlerts.available && !social.authenticated {social.resume()}
        configureMenus()
        startReleaseChecks()
        let ordered=widgetRequest.flatMap{WidgetOrder(link:$0.link)} != nil
        startWidgets()
        iconProtection.start(self)
        marquee.start(self)
        let workspace=NSWorkspace.shared.notificationCenter
        workspace.addObserver(self,selector:#selector(sessionStatus(_:)),name:NSWorkspace.sessionDidResignActiveNotification,object:nil)
        workspace.addObserver(self,selector:#selector(sessionStatus(_:)),name:NSWorkspace.sessionDidBecomeActiveNotification,object:nil)
        for name in ["com.apple.screenIsLocked","com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(self,selector:#selector(sessionStatus(_:)),name:.init(name),object:nil)
        }
        workspace.addObserver(self,selector:#selector(anotherAppCame),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector:#selector(resumeCommunity),name:NSWorkspace.didWakeNotification,object:nil)
        registerShortcuts()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector:#selector(sleepNow),name:NSWorkspace.willSleepNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(displays),name:NSWorkspace.didWakeNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(displays),name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        escapeMonitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            guard let self else{return event}
            if event.keyCode==53,let placement {
                placement.end(at:nil);return nil
            }
            if event.keyCode==53,let active=panels.values.first(where:{$0.hasDrag}) {
                active.cancelDrag();return nil
            }
            if event.keyCode==53,!selectedWidgets.isEmpty {
                marquee.cancel();selectWidgets([]);return nil
            }
            if event.keyCode==53, arranging, editing==nil && !hubIsVisible {
                finishEditing(cancel:true);return nil
            }
            return event
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(tick), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(displays), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        tick()
        if !quiet && !ordered {
            show(animateLaunch:!firstRun)
        }
    }

    // The preference to start at login is independent of how this particular
    // process was launched. Respect the launch event, not the saved preference.
    static func backgroundLaunch(_ event:NSAppleEventDescriptor?) -> Bool {
        guard let event,event.eventID == AEEventID(kAEOpenApplication) else{return false}
        let reason=event.paramDescriptor(forKeyword:AEKeyword(keyAEPropData))?.enumCodeValue
        return [keyAELaunchedAsLogInItem,keyAELaunchedAsServiceItem].contains { key in
            event.paramDescriptor(forKeyword:AEKeyword(key)) != nil || reason==key
        }
    }
    func searchCatalog(){dismissOpening();searchRequest &+= 1}
    @objc func sessionStatus(_ note:Notification) {
        let name=note.name
        DispatchQueue.main.async { [weak self] in
            guard let self,!self.quitting else{return}
            switch name {
            case NSWorkspace.sessionDidResignActiveNotification:self.sessionHidden=true
            case NSWorkspace.sessionDidBecomeActiveNotification:self.sessionHidden=false
            case .init("com.apple.screenIsLocked"):self.screenLocked=true
            case .init("com.apple.screenIsUnlocked"):self.screenLocked=false
            default:return
            }
            if self.sessionHidden || self.screenLocked {
                self.clearSessionNotes()
                self.interruptPlacement()
                self.iconProtection.resetStability()
                self.closeCardPanel()
                self.social.sleep()
                self.focus.sleep(self.items)
                self.flush()
            } else if !self.sleeping {self.social.wake();self.tick();self.iconProtection.refresh(force:true)}
        }
    }
    @MainActor @objc func resumeCommunity(){
        sleeping=false
        if !sessionHidden && !screenLocked {social.wake();tick()}
    }
    @MainActor func clearSessionNotes() {
        for card in items where card.panel == .three {card.studySession.clearResumeNotes()}
    }
    @objc func sleepNow() {
        MainActor.assumeIsolated {clearSessionNotes()}
        interruptPlacement()
        sleeping=true
        refreshBreaks()
        closeCardPanel()
        iconProtection.resetStability()
        MainActor.assumeIsolated {social.sleep()}
        focus.sleep(items)
        flush()
    }
    func restore() {
        guard saveIssue==nil else {return}
        do {
            if let archive=try file.load() {
                let leftOut=file.leftOut,newer=file.savedByNewerBuild
                // Verify migration before display-dependent placement, clock reconciliation or
                // reading an old timer could change a single field in the recovered records.
                if archive.version == 1 && archive.quarantine == nil {
                    do {try file.commit(archive)}
                    catch {
                        loadArchive(archive,readingOnly:true)
                        failure=orbitText("Dönüşüm kaydedilemedi. ","Migration could not be saved. ")+error.localizedDescription
                        return
                    }
                }
                loadArchive(archive)
                if writable && !leftOut.isEmpty {
                    message=orbitText("Bu Orbit düzenin bazı parçalarını okuyamadı ve ayırdı: \(LayoutPart.list(leftOut)). Geri kalan her şey açıldı. Özgün dosya aynı klasörde, adı layout.json.unread ile başlayan bir kopyada kalır.",
                                      "This Orbit could not read some parts of the layout and set them aside: \(LayoutPart.list(leftOut)). Everything else is open. The original file stays in the same folder as a copy whose name starts with layout.json.unread.")
                }
                else if writable && newer {
                    message=orbitText("Bu düzeni daha yeni bir Orbit kaydetti. Bu sürümün tanımadığı ayarlar yeni kayıtlarda yer almaz. Özgün dosya aynı klasörde, adı layout.json.newer ile başlayan bir kopyada kalır.",
                                      "A newer Orbit saved this layout. Settings that this version does not know will be missing from new saves. The original file stays in the same folder as a copy whose name starts with layout.json.newer.")
                }
                if writable && (!timed.isEmpty || !leftOut.isEmpty) {scheduleSave()}
            } else {
                // A vanished source is not permission to replace unreadable data.
                guard failure==nil else {return}
                board.languageChoice = .system
                OrbitLanguage.snapshot=OrbitFormat(choice:.system)
                writable=true;firstRun=true
                hasStarted=true
            }
        } catch {
            writable=false
            failure=(error as? LayoutFile.Problem)?.errorDescription ?? orbitText("Kayıt açılamadı.","Cannot read the layout.")
        }
    }
    func loadArchive(_ archive:LayoutFile.Archive,readingOnly:Bool=false) {
        guard saveIssue==nil else {return}
        writerTicket=nil
        closeCardPanel()
        historyWindow?.close()
        interruptPlacement()
        hasStarted=false
        pending?.cancel();pending=nil
        changes.removeAll()
        panels.values.forEach{$0.dispose()};panels.removeAll()
        items.removeAll();itemsByID.removeAll();timed.removeAll()
        // A legacy archive without preferences inherited glass at creation.
        // Only genuinely new boards use the new dark default.
        let covering=isCovering
        preferences=archive.preferences ?? Preferences(style:.liquid)
        // Reading the file again is no command to show what is covered.
        if covering {preferences.coverPrivate=true}
        if protectDesktopColumns && preferences.avoidDesktopIcons == false {
            iconProtection.configureColumns(preferences.reserveColumns != false,displays:NSScreen.screens.map(\.visibleFrame))
        }
        board=archive.board ?? OrbitBoard(archive.items)
        OrbitLanguage.snapshot=OrbitFormat(choice:board.languageChoice)
        focus.restore(archive.focus ?? FocusArchive())
        recoveredCount=archive.quarantine?.count ?? 0
        writable = !readingOnly && recoveredCount==0
        failure=writable ? nil : orbitText("Okunamayan kart sayısı: \(recoveredCount). Dosya olduğu gibi duruyor ve değişiklikler kaydedilmiyor. Orbit’i güncellemek yardımcı olabilir.",
                                             "Cards that cannot be read: \(recoveredCount). The file stays as it is and changes are not saved. Updating Orbit may help.")
        let restoredAt=focus.now()
        let running=archive.items.filter { row in
            if row.kind.isTimer {return row.timer.running && (row.timer.remaining(at:restoredAt)>0 || row.options["orbitMode"]=="focus")}
            return row.kind.isSessionCounter && ClockRun(row.options).running
        }
        for row in archive.items {track(Tile(row,preview:!writable && row.kind.isSessionCounter),restoring:true)}
        restoreCounterExclusivity(hadParallelSessions:running.count>1)
        if !board.orphans.isEmpty { message=orbitText("Eksik kayda ait konum sayısı · ","Positions without a card · ") + String(board.orphans.count) }
        applyProfile()
        MainActor.assumeIsolated { social.updateCounters(timed.values,at:focus.now(),restoring:true,stored:archive.counterDay) }
        firstRun=items.isEmpty && writable
        hasStarted=true
    }
    func applicationDidResignActive(_ notification:Notification) {
        if placement?.isCatalogDrag == true {interruptPlacement()}
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let admissionWindow {admissionWindow.makeKeyAndOrderFront(nil)} else {bringBackCatalog()}
        return true
    }
    func application(_ application:NSApplication,open urls:[URL]) {
        if let link=urls.first {MainActor.assumeIsolated {answer(link)}}
    }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        guard canTerminateForUpdate() else{return .terminateCancel}
        // Ask before winding down sharing, the focus session or the editor.
        guard approveExit(discard:confirmDiscardOnExit) else{return .terminateCancel}
        guard social.sharing || social.circle.needsFinish else{return .terminateNow}
        var replied=false
        let done: @MainActor ()->Void = {
            guard !replied else{return}
            replied=true;sender.reply(toApplicationShouldTerminate:self.canTerminateForUpdate())
        }
        Task{@MainActor in await self.social.finish();done()}
        DispatchQueue.main.asyncAfter(deadline:.now()+1.5){done()}
        return .terminateLater
    }
    func applicationWillTerminate(_ notification: Notification) {
        quitting=true
        releaseTimer?.invalidate()
        MainActor.assumeIsolated {clearSessionNotes()}
        iconProtection.stop();marquee.stop()
        closeCardPanel()
        historyWindow?.close()
        interruptPlacement()
        if let escapeMonitor {NSEvent.removeMonitor(escapeMonitor)}
        DistributedNotificationCenter.default().removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        hotkeys.stop();coverKeys.stop()
        displayRetry?.cancel();ticker?.invalidate()
        MainActor.assumeIsolated {social.sleep()}
        focus.sleep(items)
        if !discardOnQuit {flush()}
        MainActor.assumeIsolated {closeWidgets()}
        MainActor.assumeIsolated {closeSessions()}
        closeHub()
        panels.values.forEach{$0.dispose()}
        if let activity {ProcessInfo.processInfo.endActivity(activity)}
        if let status {NSStatusBar.system.removeStatusItem(status)}
    }
    @MainActor private func closeSessions() {
        for tile in items {
            if tile.panel == .currency || tile.panel == .stock {tile.market.stop()}
            tile.stopSound()
            if tile.panel == .three {tile.studySession.shutdown()}
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func selectLanguage(_ choice:OrbitLanguageChoice) {
        guard writable,!quitting,board.languageChoice != choice else{return}
        let next=OrbitFormat(choice:choice)
        OrbitLanguage.snapshot=next
        board.languageChoice=choice
        if status != nil {
            configureMainMenu()
            setParked(catalogInMenuBar)
        }
        save()
    }

    private func configureMenus() {
        let bar = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        bar.button?.image = OrbitMark.template
        bar.button?.setAccessibilityLabel("Orbit")
        bar.button?.toolTip = orbitText("Orbit · Hızlı erişim","Orbit · Quick access")
        bar.button?.target=self
        bar.button?.action=#selector(statusAction)
        bar.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        status = bar
        configureMainMenu()
    }
    private func configureMainMenu() {
        let main = NSMenu()
        let app = main.addItem(withTitle: "Orbit", action: nil, keyEquivalent: "")
        app.submenu = NSMenu()
        app.submenu?.addItem(CommandItem(orbitText("Orbit Hakkında","About Orbit")){[weak self] in self?.about()})
        app.submenu?.addItem(CommandItem(orbitText("Kart ara…","Search cards…"),key:"f"){[weak self] in
            guard let self else{return}
            if self.hubIsVisible {self.searchCatalog();return}
            if self.window?.isVisible != true {self.show()}
            self.searchCatalog()
        })
        app.submenu?.addItem(CommandItem(orbitText("Ayarlar…","Settings…"),key:","){[weak self] in self?.settings()})
        if let menu=app.submenu {addReleaseCommand(to:menu)}
        app.submenu?.addItem(CommandItem(orbitText("Orbit Yardımı","Orbit Help")){[weak self] in self?.help()})
        app.submenu?.addItem(CommandItem(orbitText("Orbit’ten Çık","Quit Orbit"), key: "q") { NSApp.terminate(nil) })
        let edit = main.addItem(withTitle: orbitText("Düzen","Edit"), action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: orbitText("Düzen","Edit"))
        edit.submenu = editMenu
        for (title,key,action) in [(orbitText("Geri Al","Undo"),"z","undo:"),(orbitText("Kes","Cut"),"x","cut:"),(orbitText("Kopyala","Copy"),"c","copy:"),(orbitText("Yapıştır","Paste"),"v","paste:"),(orbitText("Tümünü Seç","Select All"),"a","selectAll:"),(orbitText("Kapat","Close"),"w","performClose:")] {
            editMenu.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        let windows = main.addItem(withTitle:orbitText("Pencere","Window"), action:nil, keyEquivalent:"")
        let windowMenu = NSMenu(title:windows.title)
        windows.submenu = windowMenu
        windowMenu.addItem(CommandItem(orbitText("Menü çubuğuna küçült","Minimize to menu bar"),key:"m") { [weak self] in
            self?.window?.performMiniaturize(nil)
        })
        windowMenu.addItem(.separator())
        windowMenu.command(orbitText("Orbit kataloğu","Orbit catalog")) { [weak self] in self?.bringBackCatalog() }
        let cover=windowMenu.command(orbitText("Kişisel kartları ört veya geri getir","Cover or show private cards")) { [weak self] in self?.toggleCovering() }
        cover.keyEquivalent="p"
        cover.keyEquivalentModifierMask=[.command,.shift]
        windowMenu.command(orbitText("Açılışı yeniden oynat","Replay introduction")) { [weak self] in
            self?.show(preserveSelection:true,animateLaunch:true)
        }
        NSApp.mainMenu = main
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        addReleaseCommand(to:menu)
        menu.command(catalogInMenuBar ? orbitText("Pencereyi geri getir","Restore window"):orbitText("Kart ekle…","Add a card…"),symbol:"plus") { [weak self] in self?.bringBackCatalog() }
        menu.command(orbitText("Hızlı erişim","Quick access"),symbol:"square.grid.2x2") { [weak self] in self?.toggleHub() }
        menu.command(orbitText("Yakınlar ve hesap…","Close friends and account…"),symbol:"person.2"){[weak self] in self?.showPeersPanel()}
        menu.command(orbitText("Günlük çalışma","Study history"),symbol:"chart.bar.xaxis") { [weak self] in self?.showFocusHistory() }
        let add=menu.child(orbitText("Hızlı ekle","Quick add"))
        for design in [InkDesign.timer,.study,.gap,.shelf,.lens,.overlap] {
            add.command(design.name,symbol:CatalogEntry.ink(design).symbol){[weak self] in
                guard let self else{return}
                self.show(design.draft(self))
            }
        }
        add.command("Pomodoro…") { [weak self] in
            guard let self else { return }
            show(CatalogEntry.tool(.pomodoro).draft(in:self))
        }
        add.addItem(.separator())
        add.command(orbitText("Başlangıç düzeni ekle","Add starter layout")) { [weak self] in
            guard let self else{return}
            show(preserveSelection:true)
            catalogPlan=CatalogPlan(profile:board.active,study:false)
        }
        menu.addItem(.separator())
        let profiles=menu.child(orbitText("Profil","Profile"))
        for p in board.profiles {profiles.command(p.title,checked:p.id==board.active) {[weak self] in self?.selectProfile(p.id)}}
        if !items.isEmpty {
            let list=menu.child(orbitText("Kart ayarları","Card settings"))
            list.autoenablesItems=false
            for item in items {
                let suffix=item.kind.isTimer ? "   "+item.timer.display(at:.now):""
                list.command(item.shownTitle+suffix,symbol:item.kind.icon){[weak self] in self?.show(item)}.isEnabled = !item.covered
            }
        }
        menu.command(arranging ? orbitText("Bitti","Done"):orbitText("Masaüstünü düzenle","Edit desktop"),symbol:"rectangle.dashed") { [weak self] in self?.toggleEditing() }
        if board.undo != nil {menu.command(orbitText("Son düzeni geri al","Undo layout")) { [weak self] in self?.undoLayout() }}
        menu.command(preferences.hidden ? orbitText("Kartları göster","Show cards"):orbitText("Kartları gizle","Hide cards"),symbol:preferences.hidden ? "eye":"eye.slash"){ [weak self] in self?.toggleVisibility() }
        addCoverCommands(to:menu)
        let appearance=menu.child(orbitText("Görünüm","Appearance"))
        let style = appearance.child(orbitText("Varsayılan stil","Default style"))
        for value in Finish.surfaces {
            style.command(value.surfaceName,checked:preferences.style == value) { [weak self] in
                guard let self else { return }
                changeDefaults { self.preferences.style = value }
            }
        }
        let scale = appearance.child(orbitText("Genel ölçek","Scale"))
        for value in Metrics.scales {
            scale.command(OrbitFormat.current.percent(value*100),checked:preferences.scale == value) { [weak self] in
                guard let self else { return }
                changeDefaults { self.preferences.scale = value }
            }
        }
        menu.addItem(.separator())
        menu.command(orbitText("Bağlantılar…","Connections…"),symbol:"link") { [weak self] in self?.showConnections() }
        if items.contains(where: { $0.timer.ringing }) {
            menu.command(orbitText("Alarmları sustur","Silence alarms")) { [weak self] in self?.items.filter { $0.timer.ringing }.forEach { $0.acknowledge() } }
        }
        if placement != nil { menu.command(orbitText("Yerleştirmeyi iptal et","Cancel placement")) { [weak self] in self?.placement?.end(at:nil) } }
        menu.addItem(.separator())
        menu.command(orbitText("Orbit Hakkında","About Orbit")){[weak self] in self?.about()}
        menu.command(orbitText("Ayarlar…","Settings…"),symbol:"gearshape"){[weak self] in self?.settings()}
        menu.command(orbitText("Orbit Yardımı","Orbit Help")){[weak self] in self?.help()}
        menu.addItem(CommandItem(orbitText("Orbit’ten Çık","Quit Orbit"),key:"q") { NSApp.terminate(nil) })
    }

    private func updateDock(visible:Bool) {
        guard !quitting, let app=NSApp, app.activationPolicy() != .prohibited else {return}
        let policy:NSApplication.ActivationPolicy = visible ? .regular : .accessory
        if app.activationPolicy() != policy { _ = app.setActivationPolicy(policy) }
    }
    private func setParked(_ parked:Bool) {
        catalogInMenuBar=parked
        let description = parked ? orbitText("Orbit • Pencereyi geri getir","Orbit • Restore window") : orbitText("Orbit • Hızlı erişim","Orbit • Quick access")
        status?.button?.toolTip=description
        status?.button?.setAccessibilityLabel(description)
    }
    func parkCatalog(_ catalog:CatalogWindow) {
        guard catalog===window, !catalogInMenuBar, !quitting, catalog.attachedSheet==nil else{return}
        if catalog.styleMask.contains(.fullScreen) {
            guard !catalog.parkAfterFullScreen else{return}
            catalog.parkAfterFullScreen=true
            catalog.toggleFullScreen(nil)
            return
        }
        // Never hide the app as a whole. Keep both the inspector and any
        // in-progress edits in the same window, without a second tile in Dock.
        dismissOpening()
        closeHub()
        setParked(true)
        catalog.orderOut(nil)
        updateDock(visible:false)
    }
    func bringBackCatalog(){
        guard !quitting else{return}
        show(preserveSelection:true)
    }
    func dismissOpening(_ id:UUID?=nil) {
        guard let current=opening, id == nil || id==current else {return}
        opening=nil
    }
    func show(_ tile:Tile?=nil,activate:Bool=true,preserveSelection:Bool=false,animateLaunch:Bool=false) {
        guard !quitting else {return}
        interruptPlacement()
        closeHub()
        if arranging {finishEditing(cancel:false)}
        if let tile,!tile.isPreview {
            openStoredCard(tile)
            return
        }
        closeCardPanel()
        if !preserveSelection {
            dismissOpening()
            editing=tile
            settingsVisible=false;connectionsVisible=false;socialVisible=false
        }
        setParked(false)
        updateDock(visible:true)
        if animateLaunch && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && window?.attachedSheet==nil {
            opening=UUID()
        }
        let win:NSWindow
        if let window {win=window}
        else {
            let available=NSScreen.main?.visibleFrame ?? CGRect(x:0,y:0,width:1100,height:800)
            let frame=CGRect(x:0,y:0,width:min(952,available.width-24),height:min(696,available.height-24))
            let catalog=CatalogWindow(contentRect:frame,styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
            catalog.owner=self;win=catalog
            win.title="Orbit";win.titleVisibility = .hidden;win.titlebarAppearsTransparent=true
            win.contentMinSize=CGSize(width:540,height:400)
            win.isReleasedWhenClosed=false
            win.isMovableByWindowBackground=true
            win.delegate=self
            // Keep titlebar, keyboard and menu on the same action.
            if let yellow=catalog.standardWindowButton(.miniaturizeButton) {
                yellow.target=catalog
                yellow.action=#selector(NSWindow.performMiniaturize(_:))
            }
            win.center();window=win
        }
        if win.isMiniaturized {win.deminiaturize(nil)}
        if win.contentView as? NSHostingView<Library> == nil {
            let host=NSHostingView(rootView:Library(desk:self));host.sizingOptions=[]
            win.contentView=host
        }
        if activate {
            DeskQuestion.stays()
            NSApp.activate(ignoringOtherApps:true)
            win.makeKeyAndOrderFront(nil)
        }
        else {win.orderFrontRegardless()}
    }
    func closeLibrary() {
        if placement != nil {interruptPlacement()}
        let closing=window
        closing?.delegate=nil
        closing?.orderOut(nil)
        closing?.contentView=nil
        closing?.close()
        clearCatalog()
    }
    private func clearCatalog() {
        dismissOpening()
        window=nil;editing=nil;catalogPlan=nil;hiddenCardID=nil;settingsVisible=false;connectionsVisible=false;socialVisible=false
        setParked(false)
        updateDock(visible:false)
    }
    func toggleVisibility() {
        if arranging {finishEditing(cancel:false)}
        preferences.hidden.toggle()
        selectWidgets([]);marquee.displaysChanged()
        iconProtection.resetStability()
        if !preferences.hidden {iconProtection.refresh(force:true)}
        for p in panels.values { if preferences.hidden { p.conceal() } else { p.present() } }
        save()
    }
    func useDefaults(_ tile:Tile) {
        tile.followsStyle = true; tile.followsScale = true
        tile.finish = defaultStyle; tile.scale = defaultScale
    }
    func duplicate(_ tile:Tile) {
        guard writable,!tile.isPreview,item(tile.id)===tile else{return}
        beginPlacement(Tile(tile.duplicateRecord(),preview:true))
    }
    /// Pack into unused space, never moving a previously placed window.
    static func sampleLayout(in bounds: CGRect, scale: Double, occupied: [CGRect], ids:[PanelID]=[.weather,.timer,.clock,.batteries,.system]) -> [(PanelID,CGRect,Double)] {
        for s in [scale,min(scale,1.0),min(scale,0.85),0.75,0.65] {
            var taken = occupied
            var result: [(PanelID,CGRect,Double)] = []
            let spacing = round(16*s)
            let available = bounds.insetBy(dx:spacing,dy:spacing)
            for id in ids {
                let size = CGSize(width:id.size.width*s,height:id.size.height*s)
                var points = [CGPoint(x:available.minX,y:available.maxY)]
                for rect in taken {
                    points += [CGPoint(x:rect.maxX+spacing,y:rect.maxY),CGPoint(x:rect.minX,y:rect.minY-spacing),
                               CGPoint(x:available.minX,y:rect.minY-spacing),CGPoint(x:rect.maxX+spacing,y:available.maxY)]
                }
                let boxes = points.map { CGRect(x:$0.x,y:$0.y-size.height,width:size.width,height:size.height) }
                let fits = boxes.filter { r in available.contains(r) && !taken.contains(where:{ $0.insetBy(dx:-spacing+0.1,dy:-spacing+0.1).intersects(r) }) }
                if let best = fits.min(by: { a,b in a.minX == b.minX ? a.maxY>b.maxY : a.minX<b.minX }) {
                    taken.append(best); result.append((id,best,s))
                }
            }
            if result.count == ids.count { return result }
        }
        return []
    }
    func addExamples() {
        guard writable,!quitting,!arranging,placement==nil,let screen = NSScreen.main else { return }
        let layout = Self.sampleLayout(in:screen.visibleFrame,scale:defaultScale,occupied:reservedPlaces+panels.values.filter(\.canFit).flatMap(\.footprints))
        if layout.isEmpty {noRoom();return}
        rememberLayout()
        firstRun=false
        if preferences.hidden { toggleVisibility() }
        for (index,(id,rect,s)) in layout.enumerated() {
            var record = id.record(style:defaultStyle,scale:s)
            record.origin = rect.origin
            install(Tile(record)).arrive(after:CardLook.wave(index,of:layout.count))
        }
        save()
    }

    func track(_ tile:Tile,restoring:Bool) {
        if !restoring { applyConnectionDefaults(tile) }
        tile.desktop=self
        // Before its window exists, so not even the first picture shows it.
        tile.covered=mustCover(tile)
        itemsByID[tile.id]=tile
        if tile.kind.isSessionCounter {timed[tile.id]=tile}
        items.append(tile)
        if tile.kind.isTimer {focus.update(tile,at:focus.now(),restoring:restoring)}
        var lastLocked=tile.locked
        changes[tile.id]=tile.objectWillChange.debounce(for:.milliseconds(3),scheduler:DispatchQueue.main).sink { [weak self,weak tile] _ in
            guard let self,let tile,hasStarted,!quitting,item(tile.id) === tile else{return}
            // Another view of the card can be a private one.
            refreshCover(tile)
            let lockChanged=lastLocked != tile.locked
            lastLocked=tile.locked
            if let panel=panels[tile.id],panel.needsLayoutUpdate,!panel.partOfDrag,!panel.hasDrag {
                panel.arrange()
                reflowDesktop()
            } else if lockChanged {
                reflowDesktop()
            }
            if lockChanged && tile.locked && !selectedWidgets.isEmpty {selectWidgets(selectedWidgets)}
            if let stack=stack(for:tile.id),stack.members.contains(where:{ self.item($0)?.scaled != tile.scaled }){
                board.current.unstack(tile.id)
                reconcile()
            }
            if tile.kind.isTimer {focus.update(tile,at:.now);tick()}
            if tile.kind == .pomodoro || tile.kind == .stopwatch || tile.kind == .breaks {tick()}
            scheduleSave()
        }
    }
    /// A card that a hand has dropped was seen at its place before. Every other one arrives there.
    @discardableResult func install(_ tile: Tile,dropped:Bool=false) -> DeskPanel {
        if let panel=panels[tile.id] {return panel}
        if item(tile.id)==nil {track(tile,restoring:false)}
        let panel=DeskPanel(tile,desk:self,show:!preferences.hidden)
        if preferences.hidden {panel.conceal()}
        else if dropped {panel.settle()} else {panel.arrive()}
        panels[tile.id]=panel
        board.current.put(OrbitLocation(tile.record))
        firstRun=false
        return panel
    }
    @objc func displays() {
        // Reject mouse-up from the old screen coordinates immediately. Waiting
        // for the debounced projection could otherwise commit a fallback move.
        iconProtection.displayChanged()
        interruptPlacement()
        selectWidgets([])
        marquee.displaysChanged()
        displayRetry?.cancel()
        let retry=DispatchWorkItem { [weak self] in
            guard let self else{return}
            if NSScreen.screens.isEmpty {displays();return}
            reconcile()
        }
        displayRetry=retry
        DispatchQueue.main.asyncAfter(deadline:.now()+0.35,execute:retry)
    }
    @objc func tick() { refreshCounters(periodic:false) }
    func refreshCounters(periodic:Bool) {
        let now = focus.now()
        var active = false
        for tile in timed.values where tile.kind.isTimer && (tile.timer.running || tile.timer.ringing) {
            focus.update(tile,at:now)
            active = active || tile.timer.running || tile.timer.ringing
        }
        for tile in timed.values where !tile.isPreview && tile.kind == .pomodoro {
            if let tone = tile.phaseAlarm(at: now) { tile.previewTone(tone) }
            active = active || ClockRun(tile.options).running
        }
        MainActor.assumeIsolated {social.updateCounters(timed.values,at:now,periodic:periodic)}
        // Break sessions run all day, and one look in a second is enough for them.
        let next = active ? 0.2 : 1
        active = refreshBreaks(at: now) || active
        if active && (ticker == nil || pace != next) {
            ticker?.invalidate()
            let timer = Timer(timeInterval: next, repeats: true) { [weak self] _ in self?.refreshCounters(periodic:true) }
            timer.tolerance = next / 4
            RunLoop.main.add(timer, forMode: .common)
            (ticker, pace) = (timer, next)
        } else if !active {
            ticker?.invalidate()
            ticker = nil
        }
        if active && activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Zamanlayıcı alarmı")
        } else if !active, let value = activity {
            ProcessInfo.processInfo.endActivity(value); activity = nil
        }
    }
    /// Reminds on every break card whose interval ended, also on a hidden one. True while one of them counts.
    @discardableResult func refreshBreaks(at date: Date? = nil) -> Bool {
        let now = date ?? focus.now(), idle = isDesktopIdle || !writable
        var counts = false
        for tile in items where !tile.isPreview && tile.kind == .breaks {
            if let tone = tile.breakAlarm(at: now, idle: idle, studyBreak: focus.hasRunningStudyBreak) { tile.previewTone(tone) }
            counts = counts || !idle && ClockRun(tile.options).running
        }
        return counts
    }
    func scheduleSave() {
        guard writable && hasStarted && !quitting,saveIssue==nil || retryingSave else{return}
        if writerTicket != nil {sequence &+= 1;return}
        if pending != nil {return}
        let work=DispatchWorkItem {[weak self] in self?.save()}
        pending=work
        DispatchQueue.main.asyncAfter(deadline:.now()+0.16,execute:work)
    }
    func snapshot(at date:Date?=nil) -> LayoutFile.Archive {
        capture()
        var saved=board
        if let start=editStart,arranging {saved.current=start}
        let rows=items.map(\.record)
        saved.normalize(rows)
        // Closing the previous counter day updates the ledger in focus.archive.
        let counterDay=MainActor.assumeIsolated {social.counterSnapshot(at:date ?? focus.now())}
        return .init(items:rows,preferences:preferences,board:saved,focus:focus.archive,counterDay:counterDay)
    }
    // Keep edits in the live model while a write is pending. Only one
    // complete archive can be queued from here. When it finishes, serialize
    // the latest state once, never replay intermediate edits after a failure.
    func save() {
        pending?.cancel();pending=nil
        guard writable && hasStarted && !quitting,saveIssue==nil || retryingSave else{return}
        sequence &+= 1
        guard writerTicket==nil else{return}
        let current=sequence
        writerTicket=current
        file.enqueue(snapshot()){[weak self] issue in
            guard let self,writerTicket==current else{return}
            writerTicket=nil
            if let issue {finishWrite(issue)}
            else if sequence != current {save()}
            else {finishWrite(nil)}
        }
    }
    func retrySave() {
        guard writable,hasStarted,!quitting,!retryingSave,writerTicket==nil,saveIssue?.canRetry==true else{return}
        retryingSave=true
        save()
    }
    /// No change is saved while a problem stands. Access and free space come back without
    /// a word, so what piled up must not wait for somebody to press a button.
    private func tryAgainLater() {
        nextTry?.cancel()
        let work=DispatchWorkItem {[weak self] in self?.nextTry=nil;self?.retrySave()}
        nextTry=work
        DispatchQueue.main.asyncAfter(deadline:.now()+retryPause,execute:work)
    }
    private var mayChoose:Bool {writable && hasStarted && !quitting && !discardOnQuit && writerTicket==nil && saveIssue == .conflict}
    /// After a conflict only the person knows which desk is the right one.
    /// This one keeps the desk on screen, the changed file stays as a copy.
    func keepScreen() {
        guard mayChoose else{return}
        do {try file.overrule(snapshot());finishWrite(nil)}
        catch {finishWrite(error as? LayoutFile.Problem ?? .temporary)}
    }
    /// The other choice. The desk on screen is written as a copy before the
    /// changed file takes its place. Without that copy nothing happens.
    func openChangedFile()->LayoutFile.Problem? {
        guard mayChoose else{return nil}
        finishEditing(cancel:false)
        do {try file.keepBeside(snapshot())}
        catch {return error as? LayoutFile.Problem ?? .temporary}
        MainActor.assumeIsolated {closeSessions()}
        editing=nil
        saveIssue=nil;failure=nil
        openAgain()
        return nil
    }
    /// Reads the file once more while Orbit runs. The menu bar, the shortcuts and the
    /// alarms were made for the desk before, and the new one can have others.
    func openAgain() {
        guard !quitting,saveIssue==nil else{return}
        restore()
        if status != nil {
            configureMainMenu()
            setParked(catalogInMenuBar)
        }
        hotkeys.stop();coverKeys.stop()
        registerShortcuts()
        tick()
    }
    /// Only offered while the layout cannot be opened for editing.
    func useBackup(_ backup:LayoutFile.Backup)->LayoutFile.Problem? {
        guard isReadOnly,!quitting,saveIssue==nil else{return nil}
        do {try file.adopt(backup)}
        catch {return error as? LayoutFile.Problem ?? .temporary}
        MainActor.assumeIsolated {closeSessions()}
        failure=nil
        openAgain()
        return nil
    }
    private func finishWrite(_ issue:LayoutFile.Problem?) {
        // A completed focus card must see the last writer finish even when
        // there was no preceding error or retry to publish a change.
        if issue==nil && !retryingSave && saveIssue==nil && failure==nil &&
            timed.values.contains(where:{$0.inkDesign == .gap && $0.timer.phase == .finished}) {
            objectWillChange.send()
        }
        if retryingSave {retryingSave=false}
        if saveIssue != issue {saveIssue=issue}
        if let issue {
            message=nil
            failure=issue.saveMessage
            if issue.canRetry {tryAgainLater()}
        } else {
            nextTry?.cancel();nextTry=nil
            if failure != nil {failure=nil}
            MainActor.assumeIsolated {refreshWidgets()}
        }
    }
    @discardableResult func commitLayout(_ archive:LayoutFile.Archive)->Bool {
        guard writable,hasStarted,!discardOnQuit,saveIssue?.canRetry != false else{return false}
        pending?.cancel();pending=nil
        sequence &+= 1
        writerTicket=nil
        do {try file.commit(archive);finishWrite(nil);return true}
        catch {finishWrite(error as? LayoutFile.Problem ?? .temporary);return false}
    }
    func flush() {
        guard writable,hasStarted,!discardOnQuit,saveIssue?.canRetry != false else{return}
        commitLayout(snapshot())
    }

    func approveExit(discard:()->Bool)->Bool {
        guard writable,hasStarted else{return true}
        // The reason of an earlier failure may be gone. Try before asking.
        flush()
        guard saveIssue != nil else{return true}
        guard discard() else{return false}
        discardOnQuit=true
        return true
    }

    @MainActor private func confirmDiscardOnExit()->Bool {
        let alert=NSAlert(),undecided=saveIssue == .conflict
        alert.alertStyle = .warning
        alert.messageText=orbitText("Değişiklikler kaydedilemedi","Changes not saved")
        alert.informativeText=undecided
            ? orbitText("Düzen dosyası başka bir yerde değişti. Hangi düzenin kalacağını seçmek için geri dön. Şimdi çıkarsan ekrandaki değişiklikler kaybolacak.",
                        "The layout file changed elsewhere. Go back to choose which desk stays. If you quit now, the changes on screen will be lost.")
            : orbitText("Çıkarsan son kayıttan sonraki değişiklikler kaybolacak.",
                        "If you quit, changes since the last save will be lost.")
        let cancel=alert.addButton(withTitle:orbitText("Geri dön","Go back"))
        cancel.keyEquivalent="\r"
        let discard=alert.addButton(withTitle:orbitText("Kaydetmeden çık","Quit without saving"))
        discard.hasDestructiveAction=true
        discard.keyEquivalent=""
        if alert.runInFront() == .alertSecondButtonReturn {return true}
        // The choice is in the catalog, which may be closed.
        if undecided {bringBackCatalog()}
        return false
    }
}

extension Desktop:NSWindowDelegate {
    func windowDidExitFullScreen(_ notification:Notification) {
        guard let catalog=notification.object as? CatalogWindow,catalog.parkAfterFullScreen else{return}
        catalog.parkAfterFullScreen=false
        parkCatalog(catalog)
    }
    func windowDidFailToExitFullScreen(_ window:NSWindow) {
        (window as? CatalogWindow)?.parkAfterFullScreen=false
    }
    func windowWillClose(_ notification:Notification){
        guard let closing=notification.object as? NSWindow else{return}
        if closing===settingsPanel || closing===cardPanel {
            if closing===settingsPanel {settingsPanel=nil} else {cardPanel=nil}
            closing.contentView=nil
            // Esc and Command W come here. The panel still has the keys until it is gone.
            DispatchQueue.main.async {(closing as? CardPanel)?.restoreCaller()}
            return
        }
        if closing===historyWindow {historyWindow=nil;closing.contentView=nil;return}
        guard closing===window else{return}
        if placement != nil {interruptPlacement()}
        closing.contentView=nil
        clearCatalog()
    }
}
