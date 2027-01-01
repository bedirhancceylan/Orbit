import AppKit
import SwiftUI
import QuartzCore

/// The model and the final window both use AppKit screen coordinates in points.
struct PlacementDisplay {
    let frame, usable: CGRect
    let density: CGFloat
    var key:UInt32?
    init(frame: CGRect, usable: CGRect, density: CGFloat) {
        self.frame=frame;self.usable=usable;self.density=max(1,density)
    }
    @preconcurrency @MainActor init(_ screen:NSScreen) {
        self.init(frame:screen.frame,usable:screen.visibleFrame,density:screen.backingScaleFactor)
        key=screen.displayKey
    }
    /// Preserve absolute positions across Dock/visible-area changes. A missing
    /// display is a temporary projection, never a new saved screen or origin.
    static func restore(origin:CGPoint,spot:ScreenSpot?,size:CGSize,displays:[Self],avoiding boxes:[CGRect])->CGRect? {
        let desired=CGRect(origin:origin,size:size)
        let center=CGPoint(x:desired.midX,y:desired.midY)
        let home=spot.flatMap { saved in displays.firstIndex{$0.key==saved.screen} }
            ?? displays.firstIndex{$0.frame.contains(center)}
        if let home,let rect=displays[home].fitting(origin,size:size,avoiding:boxes) {return rect}
        return displays.indices.filter{$0 != home}.compactMap {
            displays[$0].fitting(origin,size:size,avoiding:boxes)
        }.min { a,b in
            hypot(a.minX-origin.x,a.minY-origin.y)<hypot(b.minX-origin.x,b.minY-origin.y)
        }
    }

    private func fitsExactly(_ target:CGRect,avoiding boxes:[CGRect])->Bool {
        usable.contains(target) && (target.minX*density).rounded()==target.minX*density &&
            (target.minY*density).rounded()==target.minY*density && !target.blocked(by:boxes)
    }

    /// A legacy overlap must not claim a later card's healthy slot. Reserve
    /// exact homes before any nearest-free search, even on the same screen.
    static func reserve(_ rect:CGRect,on key:UInt32?,displays:[Self],occupied:inout [CGRect])->Bool {
        guard displays.contains(where:{ (key==nil || $0.key==key) && $0.fitsExactly(rect,avoiding:occupied) }) else{return false}
        occupied.append(rect)
        return true
    }

    func fitting(_ point:CGPoint,size:CGSize,avoiding boxes:[CGRect])->CGRect? {
        guard size.width<=usable.width,size.height<=usable.height else{return nil}
        let target=CGRect(origin:point,size:size)
        if fitsExactly(target,avoiding:boxes) {return target}
        return FreePlacement(in:usable,size:size,avoiding:boxes,density:density).nearest(to:point)
            .map{CGRect(origin:$0,size:size)}
    }
    func origin(for point:CGPoint,size:CGSize)->CGPoint? {
        guard size.width<=usable.width, size.height<=usable.height else{return nil}
        let center=CGPoint(x:point.x-size.width/2,y:point.y-size.height/2)
        let aligned=CGPoint(x:(center.x*density).rounded()/density,y:(center.y*density).rounded()/density)
        return constrained(aligned,size:size,to:usable)
    }
}

/// Keep the panel hit surface separate from the painted pixels of a Clear card.
/// No desktop-sized input window or system-wide input monitoring is needed.
private final class PlacementSurface:NSView {
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override var mouseDownCanMoveWindow:Bool {false}
    override func hitTest(_ point:NSPoint)->NSView? {bounds.contains(point) ? self:nil}
    override func resetCursorRects(){addCursorRect(bounds,cursor:.crosshair)}
}

/// When a blocked destination snaps away from the pointer, keep accepting
/// the click in the requested area. Never place a full-screen input shield.
private final class PlacementReceiver:NSPanel {
    weak var ownerPanel:PlacementPanel?
    override var canBecomeKey:Bool {false}
    override func sendEvent(_ event:NSEvent) {
        switch event.type {
        case .rightMouseDown:ownerPanel?.end(at:nil)
        case .leftMouseDown:
            if event.modifierFlags.contains(.control) {ownerPanel?.end(at:nil)}
            else {ownerPanel?.accept(convertPoint(toScreen:event.locationInWindow))}
        default:super.sendEvent(event)
        }
    }
}

final class PlacementPanel:NSPanel {
    override var canBecomeKey:Bool {!isCatalogDrag}
    override var canBecomeMain:Bool {false}
    private var finish:((CGPoint?)->Void)?
    private var link:CADisplayLink?
    private var displays:[PlacementDisplay]
    private let obstacles:()->[CGRect]
    private let blocked:()->Void
    private let cards:()->[CGRect]
    private let overlay=AlignmentOverlay()
    private var map:PlacementMap
    private var receiver:PlacementReceiver?
    private let cardSize:CGSize
    private var lastPoint:CGPoint?
    private var target:CGPoint?
    private var pendingDrag:CGPoint?
    private(set) var isCatalogDrag=false
    private var started=false
    /// How clear the picture is or is about to be. A place without room makes it pale.
    private var clearness:CGFloat=1

    init(source:Tile,obstacles:@escaping()->[CGRect]={[]},cards:@escaping()->[CGRect]={[]},blocked:@escaping()->Void={},finish:@escaping(CGPoint?)->Void) {
        self.obstacles=obstacles;self.blocked=blocked;self.cards=cards
        cardSize=CGSize(width:source.scaled.width.rounded(),height:source.scaled.height.rounded())
        displays=NSScreen.screens.map(PlacementDisplay.init)
        map=PlacementMap(size:cardSize,obstacles:obstacles(),displays:displays)
        self.finish=finish
        super.init(contentRect:CGRect(origin:.zero,size:cardSize),
                   styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        isReleasedWhenClosed=false;isOpaque=false;hasShadow=false;hidesOnDeactivate=false
        animationBehavior = .none;isMovable=false;isMovableByWindowBackground=false
        level = .popUpMenu
        collectionBehavior=[.canJoinAllSpaces,.ignoresCycle,.stationary]
        // Nonzero window pixels also cover the gaps between lines of text.
        // Keep window alpha at 1. Very low *window* alpha disables mouse input.
        backgroundColor=source.inkDesign == nil ? NSColor.black.withAlphaComponent(0.025):.clear
        ignoresMouseEvents=false
        let surface=PlacementSurface(frame:CGRect(origin:.zero,size:cardSize))
        let dummy=Tile(source.record,preview:true,example:source.showsExample)
        dummy.covered=source.covered
        let art=ScaledFace(tile:dummy,shadow:false)
            .overlay(RoundedRectangle(cornerRadius:dummy.cardRadius*dummy.scale,style:.continuous)
                .strokeBorder(.white.opacity(0.85),style:StrokeStyle(lineWidth:1.5,dash:[5,4])))
            .frame(width:cardSize.width,height:cardSize.height)
            .allowsHitTesting(false)
        // Snapshot only the local preview, never the desktop or a screen stream.
        // Older NSView-backed cards need a hosting view instead of ImageRenderer.
        let renderer=ImageRenderer(content:art)
        renderer.scale=displays.map(\.density).max() ?? 1
        if source.inkDesign == nil,source.panel != nil,let image=renderer.cgImage {
            surface.wantsLayer=true
            surface.layer?.contents=image
            surface.layer?.contentsGravity = .resize
            surface.layer?.contentsScale=renderer.scale
        } else {
            let view=NSHostingView(rootView:art)
            view.sizingOptions=[];view.frame=surface.bounds
            surface.addSubview(view)
        }
        contentView=surface
    }

    func start(dragAt point:CGPoint?=nil) {
        guard !started,finish != nil else{return}
        started=true;isCatalogDrag=point != nil
        ignoresMouseEvents=isCatalogDrag
        follow(point ?? NSEvent.mouseLocation)
        if isCatalogDrag {orderFrontRegardless()} else {makeKeyAndOrderFront(nil)}
        if CardHand.moves(),let layer=contentView?.layer {
            CardHand.play(CardHand.change("opacity",.press),on:layer,from:0,to:1)
            if !CardHand.reduced() {CardHand.scale(CardHand.change("transform",.arrive),layer,from:CardHand.small)}
        }
        // NSWindow tracks its current display automatically, including mixed refresh rates.
        let display=displayLink(target:self,selector:#selector(paint))
        if ProcessInfo.processInfo.isLowPowerModeEnabled {
            display.preferredFrameRateRange=CAFrameRateRange(minimum:30,maximum:60,preferred:60)
        }
        link=display
        display.add(to:.main,forMode:.common)
    }

    @objc private func paint(){
        if isCatalogDrag {
            if let point=pendingDrag {pendingDrag=nil;follow(point)}
        } else {follow(NSEvent.mouseLocation)}
    }

    func refreshScreens(){
        displays=NSScreen.screens.map(PlacementDisplay.init)
        map=PlacementMap(size:cardSize,obstacles:obstacles(),displays:displays)
        let current=pendingDrag ?? lastPoint ?? NSEvent.mouseLocation
        lastPoint=nil
        follow(current)
    }

    private func routeClicks(at point:CGPoint) {
        guard !isCatalogDrag else{return}
        if frame.contains(point) {
            if receiver?.isVisible==true {receiver?.orderOut(nil)}
            return
        }
        let bounds=CGRect(x:point.x-44,y:point.y-44,width:88,height:88)
        if receiver==nil {
            let panel=PlacementReceiver(contentRect:bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
            panel.ownerPanel=self;panel.isReleasedWhenClosed=false;panel.isOpaque=false
            panel.hidesOnDeactivate=false;panel.isMovable=false;panel.hasShadow=false
            panel.level=level;panel.collectionBehavior=collectionBehavior;panel.animationBehavior = .none
            panel.backgroundColor=NSColor.black.withAlphaComponent(0.022)
            panel.contentView=PlacementSurface(frame:CGRect(origin:.zero,size:bounds.size))
            receiver=panel
        }
        if let receiver {
            if !receiver.frame.insetBy(dx:26,dy:26).contains(point) {receiver.setFrameOrigin(bounds.origin)}
            if !receiver.isVisible {receiver.orderFrontRegardless()}
        }
    }

    func follow(_ point:CGPoint) {
        guard finish != nil, point != lastPoint else{return}
        lastPoint=point
        let grab=CGPoint(x:cardSize.width/2,y:cardSize.height/2)
        let free=NSEvent.modifierFlags.contains(.command)
        let (next,guides,area)=map.destination(cursor:point,grab:grab,beside:free ? []:cards(),free:free)
        overlay.show(next==nil ? []:guides,in:area)
        if target != next || next==nil {
            target=next
            let origin=next ?? CGPoint(x:point.x-grab.x,y:point.y-grab.y)
            if frame.origin != origin {setFrameOrigin(origin)}
            let opacity:CGFloat=next==nil ? 0.38:1
            if clearness != opacity {
                clearness=opacity
                if CardHand.moves() {
                    NSAnimationContext.runAnimationGroup { context in
                        context.duration=CardLook.Pace.press.rawValue
                        animator().alphaValue=opacity
                    }
                } else {alphaValue=opacity}
            }
        }
        routeClicks(at:point)
    }

    fileprivate func accept(_ point:CGPoint) {
        guard finish != nil else{return}
        let current=obstacles()
        if current != map.obstacles {
            map=PlacementMap(size:cardSize,obstacles:current,displays:displays)
            lastPoint=nil
        }
        follow(point)
        if target==nil {blocked()}
        end(at:target)
    }

    func drag(to point:CGPoint,finished:Bool) {
        guard isCatalogDrag,finish != nil else{return}
        if !finished {pendingDrag=point;return}
        pendingDrag=nil
        accept(point)
    }

    func end(at point:CGPoint?) {
        guard let completion=finish else{return}
        finish=nil
        overlay.close()
        link?.invalidate();link=nil;pendingDrag=nil
        receiver?.orderOut(nil);receiver?.close();receiver=nil
        orderOut(nil);contentView=nil;close()
        completion(point)
    }

    override func cancelOperation(_ sender:Any?) {end(at:nil)}
    override func sendEvent(_ event:NSEvent) {
        switch event.type {
        case .keyDown where event.keyCode==53,.rightMouseDown: end(at:nil)
        case .keyDown where event.keyCode==36 || event.keyCode==76:
            accept(NSEvent.mouseLocation)
        case .leftMouseDown:
            if event.modifierFlags.contains(.control) {end(at:nil);return}
            // A click may precede the next display tick. Commit its location, not
            // the previous visual sample or the window's original placement.
            accept(convertPoint(toScreen:event.locationInWindow))
        default: super.sendEvent(event)
        }
    }
}

extension Desktop {
    func beginPlacement(_ tile:Tile) {
        guard canPlace(tile),placement==nil else{return}
        closeCardPanel()
        closeHub()
        let catalog=window
        let restore=catalog?.isVisible==true
        if restore {catalog?.orderOut(nil)}
        NSApp.activate(ignoringOtherApps:true)
        if arranging {finishEditing(cancel:false)}
        selectWidgets([])
        iconProtection.refresh()
        let preview=PlacementPanel(source:tile,obstacles:{[weak self] in self?.occupied(excluding:tile) ?? []},
                                   cards:{[weak self] in self?.alignmentCards(excluding:tile) ?? []},
                                   blocked:{[weak self] in self?.noRoom()}) { [weak self, weak catalog] point in
            guard let self else{return}
            self.placement=nil
            defer {self.resumeReflow()}
            if let point {
                if restore,let catalog=catalog as? CatalogWindow {
                    if catalog.attachedSheet==nil {self.parkCatalog(catalog)}
                    else {self.closeLibrary()}
                }
                self.place(tile,at:point)
            } else if restore,let catalog,self.window===catalog,!self.quitting {
                if self.interruptingPlacement {catalog.orderFront(nil)}
                else {catalog.makeKeyAndOrderFront(nil)}
            }
        }
        placement=preview
        preview.start()
    }

    /// Keep the originating window ordered in for AppKit's entire mouse sequence.
    /// Changing its visibility or key status during tracking loses mouse-up.
    @discardableResult func beginCatalogDrag(_ tile:Tile,at point:CGPoint)->Bool {
        guard canPlace(tile),placement==nil,
              let catalog=window as? CatalogWindow,catalog.isVisible,
              catalog.attachedSheet==nil else{return false}
        let alpha=catalog.alphaValue
        if arranging {finishEditing(cancel:false)}
        selectWidgets([])
        iconProtection.refresh()
        let preview=PlacementPanel(source:tile,obstacles:{[weak self] in self?.occupied(excluding:tile) ?? []},
                                   cards:{[weak self] in self?.alignmentCards(excluding:tile) ?? []},
                                   blocked:{[weak self] in self?.noRoom()}) { [weak self,weak catalog] point in
            guard let self else{return}
            self.placement=nil
            defer {self.resumeReflow()}
            if let monitor=self.catalogDragMonitor {
                NSEvent.removeMonitor(monitor);self.catalogDragMonitor=nil
            }
            if let catalog {
                if point != nil && self.window===catalog {self.parkCatalog(catalog)}
                catalog.alphaValue=alpha
            }
            if let point {self.place(tile,at:point)}
        }
        placement=preview
        catalogDragMonitor=NSEvent.addLocalMonitorForEvents(matching:[.leftMouseDragged,.leftMouseUp,.rightMouseDown,.keyDown]){[weak preview] event in
            guard let preview else{return event}
            switch event.type {
            case .rightMouseDown:preview.end(at:nil);return nil
            case .keyDown:
                if event.keyCode==53 {preview.end(at:nil);return nil}
                return event
            case .leftMouseDragged,.leftMouseUp:
                let point=event.window?.convertPoint(toScreen:event.locationInWindow) ?? event.locationInWindow
                preview.drag(to:point,finished:event.type == .leftMouseUp)
                return nil
            default:return event
            }
        }
        catalog.alphaValue=0
        preview.start(dragAt:point)
        return true
    }

    func alignmentCards(excluding tile:Tile)->[CGRect] {
        guard alignsCards else{return []}
        return panels.filter{$0.key != tile.id && $0.value.canFit}.map(\.value.frame)
    }

    func interruptPlacement() {
        for panel in panels.values where panel.hasDrag {panel.cancelDrag()}
        guard let placement else{return}
        interruptingPlacement=true
        defer {interruptingPlacement=false}
        placement.end(at:nil)
    }

    /// Commit exactly once. In particular, a hidden stack member belongs to the
    /// current profile even though it does not own the stack's visible panel.
    private func place(_ tile:Tile,at point:CGPoint) {
        guard canPlace(tile) else{return}
        rememberLayout()
        if preferences.hidden {
            preferences.hidden=false
            panels.values.forEach{$0.present()}
        }
        if tile.isPreview {
            var row=tile.record
            row.id=UUID();row.origin=point;row.spot=nil
            install(Tile(row),dropped:true)
            tick()
        } else if item(tile.id)===tile {
            if let i=current.stacks.firstIndex(where:{$0.members.contains(tile.id)}),
               current.stacks[i].selected != tile.id {
                board.current.stacks[i].selected=tile.id
                reconcile()
            }
            if let panel=panels[tile.id] {
                guard panel.manualMove(point) else{return}
                syncGroup(tile)
                panel.settle()
            } else {
                tile.origin=point;tile.spot=nil
                install(tile,dropped:true)
            }
        }
        didPlaceWidgets()
        save()
    }
}
