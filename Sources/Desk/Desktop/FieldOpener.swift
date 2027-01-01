import AppKit
import SwiftUI

/// Stands behind a field that a press on a card has opened and puts the cursor into it. The same press takes the controls
/// of the card away or switches them off, and the focus that SwiftUI gave the field did not survive that in the reading
/// list: the letters went nowhere. So this looks again until the card has come to rest.
final class FieldOpener:NSView {
    /// A change on a card takes 0.18 s. After half a second nobody is pulled back into the field, also on a busy Mac.
    private var end:TimeInterval?
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window is DeskPanel {DispatchQueue.main.async {[weak self] in self?.look()}}
    }
    private func look() {
        // Without the keys the cursor would only promise something.
        let now=ProcessInfo.processInfo.systemUptime
        guard let window,now<end ?? .infinity else{return}
        end=end ?? now+0.5
        if window.isKeyWindow,let content=window.contentView,
           let field=Self.field(in:content,at:convert(CGPoint(x:bounds.midX,y:bounds.midY),to:nil)),!Self.writes(window.firstResponder,in:field) {
            window.makeFirstResponder(field)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.04) {[weak self] in self?.look()}
    }
    /// The text that lies at this place of the window.
    static func field(in view:NSView,at point:CGPoint)->NSView? {
        if (view as? NSTextField)?.isEditable==true || (view as? NSTextView)?.isEditable==true {
            // The text itself can be smaller than the editor around it.
            let place=view.enclosingScrollView ?? view
            return place.bounds.contains(place.convert(point,from:nil)) ? view:nil
        }
        for part in view.subviews {if let found=field(in:part,at:point) {return found}}
        return nil
    }
    /// A field writes with an editor that the window lends it.
    static func writes(_ responder:NSResponder?,in field:NSView)->Bool {
        responder===field || (responder as? NSTextView)?.delegate===field
    }
}
private struct FieldMarker:NSViewRepresentable {
    func makeNSView(context:Context)->FieldOpener {FieldOpener()}
    func updateNSView(_ view:FieldOpener,context:Context) {}
}
extension View {
    /// Only for a field that a press has opened.
    func takesCursor(_ live:Bool=true)->some View {
        background {if live {FieldMarker().allowsHitTesting(false).accessibilityHidden(true)}}
    }
}
