import AppKit
import SwiftUI

/// SwiftUI keeps the native button for keyboard and VoiceOver. The AppKit
/// overlay owns just the pointer sequence, including drags outside the window.
struct CatalogButton<Content:View>:View {
    let desk:Desktop
    let key:String
    let source:()->Tile
    @ViewBuilder let label:()->Content

    var body:some View {
        Button {desk.openCatalogEntry(source())} label:{label()}
            .overlay {
                CatalogDrag(desk:desk,key:key,source:source).accessibilityHidden(true)
            }
    }
}

private struct CatalogDrag:NSViewRepresentable {
    let desk:Desktop
    let key:String
    let source:()->Tile

    func makeNSView(context:Context)->CatalogDragHandle {
        let handle=CatalogDragHandle()
        handle.setAccessibilityElement(false)
        return handle
    }
    func updateNSView(_ view:CatalogDragHandle,context:Context) {
        view.identifier=NSUserInterfaceItemIdentifier("orbit."+key)
        view.desk=desk
        view.source=source
    }
    static func dismantleNSView(_ view:CatalogDragHandle,coordinator:()) {
        view.source=nil
        view.desk=nil
    }
}

final class CatalogDragHandle:NSView {
    weak var desk:Desktop?
    var source:(()->Tile)?
    private var start:CGPoint?
    private weak var active:PlacementPanel?
    override var mouseDownCanMoveWindow:Bool {false}
    override func resetCursorRects() {
        super.resetCursorRects()
        if desk?.writable==true {addCursorRect(bounds,cursor:.openHand)}
    }
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}

    override func mouseDown(with event:NSEvent) {
        active=nil
        start=window?.convertPoint(toScreen:event.locationInWindow)
    }
    override func mouseDragged(with event:NSEvent) {
        guard let desk,let window else{return}
        let point=window.convertPoint(toScreen:event.locationInWindow)
        if let active,desk.placement===active {
            active.drag(to:point,finished:false)
            return
        }
        guard let start,hypot(point.x-start.x,point.y-start.y)>=4 else{return}
        // Consume the press even if dragging was rejected or cancelled.
        // A late mouse-up must not open the inspector or begin another drag.
        self.start=nil
        guard desk.writable,let tile=source?(),tile.isPreview || !tile.locked else{return}
        if desk.beginCatalogDrag(tile,at:point) {active=desk.placement}
    }
    override func mouseUp(with event:NSEvent) {
        defer {start=nil;active=nil}
        guard let desk,let window else{return}
        if let active,desk.placement===active {
            active.drag(to:window.convertPoint(toScreen:event.locationInWindow),finished:true)
        } else if start != nil,visibleRect.contains(convert(event.locationInWindow,from:nil)),let source {
            desk.openCatalogEntry(source())
        }
    }
}
