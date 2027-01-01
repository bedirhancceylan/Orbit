import AppKit
import SwiftUI

/// A SwiftUI gesture may be backed only by the hosting view. Register the
/// control's live bounds, not a guessed rectangle for a particular widget.
/// The marker never participates in hit testing or captures mouse events.
final class WidgetInputArea:NSView {
    var scrollOnly=false
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override func viewDidMoveToWindow(){
        super.viewDidMoveToWindow()
        (window as? DeskPanel)?.inputAreas.add(self)
    }
    override func viewWillMove(toWindow newWindow:NSWindow?) {
        (window as? DeskPanel)?.inputAreas.remove(self)
        super.viewWillMove(toWindow:newWindow)
    }
    func contains(_ point:CGPoint,scroll:Bool)->Bool {
        guard (scroll || !scrollOnly), !isHiddenOrHasHiddenAncestor, !bounds.isEmpty else{return false}
        return bounds.intersection(visibleRect).contains(convert(point,from:nil))
    }
}
private struct InputMarker:NSViewRepresentable {
    let scrollOnly:Bool
    func makeNSView(context:Context)->WidgetInputArea {WidgetInputArea()}
    func updateNSView(_ view:WidgetInputArea,context:Context){view.scrollOnly=scrollOnly}
}
/// A place that goes on with keys after a click: a chart with arrows, a handle, text that can be copied. The card asks
/// for the keys there. A text field needs no marker, AppKit brings them to it.
final class WidgetKeyArea:NSView {
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override func viewDidMoveToWindow(){
        super.viewDidMoveToWindow()
        (window as? DeskPanel)?.keyAreas.add(self)
    }
    override func viewWillMove(toWindow newWindow:NSWindow?) {
        (window as? DeskPanel)?.keyAreas.remove(self)
        super.viewWillMove(toWindow:newWindow)
    }
    func contains(_ point:CGPoint)->Bool {
        guard !isHiddenOrHasHiddenAncestor,!bounds.isEmpty else{return false}
        return bounds.intersection(visibleRect).contains(convert(point,from:nil))
    }
}
private struct KeyMarker:NSViewRepresentable {
    func makeNSView(context:Context)->WidgetKeyArea {WidgetKeyArea()}
    func updateNSView(_ view:WidgetKeyArea,context:Context){}
}
extension View {
    func widgetInput(scrollOnly:Bool=false)->some View {
        background(InputMarker(scrollOnly:scrollOnly).allowsHitTesting(false).accessibilityHidden(true))
    }
    func takesKeys(_ live:Bool=true)->some View {
        background {if live {KeyMarker().allowsHitTesting(false).accessibilityHidden(true)}}
    }
    /// The arrows go on from a click, with and without keyboard navigation. The card has just got the keys with the same
    /// click and marks nothing then, so the chart takes the focus after that.
    func takesKeys(_ focus:FocusState<Bool>.Binding,_ live:Bool=true)->some View {
        takesKeys(live).simultaneousGesture(TapGesture().onEnded {
            DispatchQueue.main.async {focus.wrappedValue=true}
        },including:live ? .all:.subviews)
    }
}

/// A consistent native control for all desktop sliders. Discrete steps do not
/// need tick marks, and an AppKit mouse-tracking loop must not block the panel.
struct WidgetSlider:NSViewRepresentable {
    @Binding private var value:Double
    private let range:ClosedRange<Double>
    private let step:Double?
    private let editing:(Bool)->Void
    init(value:Binding<Double>,in range:ClosedRange<Double>,step:Double?=nil,
         onEditingChanged:@escaping (Bool)->Void={_ in}){
        _value=value;self.range=range;self.step=step;editing=onEditingChanged
    }
    func makeNSView(context:Context)->WidgetKnob {
        let view=WidgetKnob(frame:NSRect(x:0,y:0,width:104,height:22))
        view.target=view
        view.action = #selector(WidgetKnob.change)
        view.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        return view
    }
    func updateNSView(_ view:WidgetKnob,context:Context){
        view.minValue=range.lowerBound
        view.maxValue=range.upperBound
        view.step=step;view.binding=$value;view.editing=editing
        view.controlSize=context.environment.controlSize == .small ? .small:.regular
        view.isEnabled=context.environment.isEnabled
        if !view.isSliding {view.doubleValue=value}
    }
    static func dismantleNSView(_ view:WidgetKnob,coordinator:()){
        view.endTracking()
        view.binding=nil;view.editing=nil
    }
}

/// SwiftUI can return its hosting view even at the center of a native slider.
/// Use its real, clipped AppKit geometry at mouse-down. The same control owns
/// the entire gesture, including parts that travel outside the window.
class DeskSlider:NSSlider {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        (window as? DeskPanel)?.inputSliders.add(self)
    }
    override func viewWillMove(toWindow newWindow:NSWindow?) {
        (window as? DeskPanel)?.inputSliders.remove(self)
        super.viewWillMove(toWindow:newWindow)
    }
    func covers(_ point:CGPoint)->Bool {
        isEnabled && !isHiddenOrHasHiddenAncestor && bounds.intersection(visibleRect).contains(convert(point,from:nil))
    }
}
final class WidgetKnob:DeskSlider {
    var binding:Binding<Double>?
    var step:Double?
    var editing:((Bool)->Void)?
    private(set) var isSliding=false
    override var acceptsFirstResponder:Bool {isEnabled}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override var mouseDownCanMoveWindow:Bool {false}
    static func normalized(_ value:Double,in range:ClosedRange<Double>,step:Double?)->Double{
        guard value.isFinite else{return range.lowerBound}
        var result=value
        if let step,step>0,step.isFinite {
            result=range.lowerBound+((value-range.lowerBound)/step).rounded()*step
        }
        return min(range.upperBound,max(range.lowerBound,result))
    }
    private func apply(_ raw:Double){
        guard isEnabled else{return}
        let next=Self.normalized(raw,in:minValue...maxValue,step:step)
        doubleValue=next
        if binding?.wrappedValue != next {binding?.wrappedValue=next}
    }
    @objc func change(){ apply(doubleValue) }
    private var grabOffset:CGFloat=0
    private func follow(_ event:NSEvent){
        guard isSliding,isEnabled else{return}
        let x=convert(event.locationInWindow,from:nil).x-grabOffset
        let radius=min(bounds.width/2,knobThickness/2)
        let f=min(1,max(0,(x-bounds.minX-radius)/max(1,bounds.width-radius*2)))
        apply(minValue+f*(maxValue-minValue))
    }
    override func mouseDown(with event:NSEvent){
        guard isEnabled else{return}
        window?.makeFirstResponder(self)
        let knob=(cell as? NSSliderCell)?.knobRect(flipped:isFlipped) ?? .zero
        let p=convert(event.locationInWindow,from:nil)
        grabOffset=knob.contains(p) ? p.x-knob.midX:0
        isSliding=true;editing?(true);follow(event)
    }
    override func mouseDragged(with event:NSEvent){follow(event)}
    override func mouseUp(with event:NSEvent){follow(event);endTracking()}
    func endTracking(){
        guard isSliding else{return}
        isSliding=false;editing?(false)
    }
    override func keyDown(with event:NSEvent){
        let amount=step ?? (maxValue-minValue)/100
        switch event.keyCode {
        case 123,125:apply(doubleValue-amount)
        case 124,126:apply(doubleValue+amount)
        case 115:apply(minValue)
        case 119:apply(maxValue)
        default:super.keyDown(with:event)
        }
    }
    override func scrollWheel(with event:NSEvent){nextResponder?.scrollWheel(with:event)}
}
