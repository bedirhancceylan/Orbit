import SwiftUI
import AppKit

/// Only these fixed destinations can be opened. No query, card or location
/// is passed through, even when a previously fetched reading stays visible.
enum SourceDestination:String,CaseIterable {
    case league = "https://www.openligadb.de/"
    case license = "https://opendatacommons.org/licenses/odbl/1-0/"
    case rain = "https://www.rainviewer.com/"

    var url:URL {URL(string:rawValue)!}
    var name:String {
        switch self {
        case .league:return "OpenLigaDB"
        case .license:return "ODbL 1.0"
        case .rain:return "RainViewer"
        }
    }
}

enum SourceCredit {
    case football, radar

    init?(_ kind:Kind, preview:Bool) {
        guard !preview else{return nil}
        switch kind {
        case .football:self = .football
        case .radar:self = .radar
        default:return nil
        }
    }

    var destinations:[SourceDestination] {self == .football ? [.league,.license]:[.rain]}
    func caption(english:Bool)->String {
        switch self {
        case .football:return english ? "Match data from":"Maç verileri"
        case .radar:return english ? "Radar data by":"Radar verileri"
        }
    }
    static func failure(english:Bool)->String {
        english ? "Couldn’t open the link.":"Bağlantı açılamadı."
    }
}

struct SourceAttribution:View {
    let credit:SourceCredit
    let hasResult:Bool
    let close:()->Void
    var open:(URL)->Bool = { NSWorkspace.shared.open($0) }
    @State private var failed=false

    var body:some View {
        let english=OrbitLanguage.english
        VStack(alignment:.leading,spacing:2) {
            if failed {
                Text(verbatim:SourceCredit.failure(english:english))
                    .font(.caption).foregroundStyle(WorkInk.gold).fixedSize(horizontal:false,vertical:true)
            }
            CreditRow(credit:credit,english:english,hasResult:hasResult,
                      activate:{ failed = !open($0.url) },close:close)
                .fixedSize(horizontal:false,vertical:true)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

private struct CreditRow:NSViewRepresentable {
    let credit:SourceCredit
    let english:Bool
    let hasResult:Bool
    let activate:(SourceDestination)->Void
    let close:()->Void

    func makeNSView(context:Context)->SourceCreditBar { SourceCreditBar(credit) }
    func updateNSView(_ bar:SourceCreditBar,context:Context) {
        bar.update(english:english,hasResult:hasResult,activate:activate,close:close)
    }
    func sizeThatFits(_ proposal:ProposedViewSize,nsView bar:SourceCreditBar,context:Context)->CGSize? {
        let width=proposal.width.flatMap{$0.isFinite ? $0:nil} ?? bar.idealWidth
        return CGSize(width:width,height:bar.height(for:width))
    }
}

/// Preserve native responders across refreshes. The caption wraps above the
/// links when necessary; the optional Close button owns its own trailing space.
final class SourceCreditBar:NSView {
    private let credit:SourceCredit
    private let prefix=NSTextField(labelWithString:"")
    private let dot=NSTextField(labelWithString:"·")
    private let links:[SourceCreditControl]
    private let dismiss=SourceCreditControl(destination:nil)
    private let line:CGFloat=22
    override var isFlipped:Bool {true}
    init(_ credit:SourceCredit) {
        self.credit=credit
        links=credit.destinations.map{SourceCreditControl(destination:$0)}
        super.init(frame:.zero)
        for label in [prefix,dot] {
            label.font = .systemFont(ofSize:11)
            label.textColor = .secondaryLabelColor
        }
        dot.alignment = .center
        dot.textColor = .labelColor
        dot.font = .systemFont(ofSize:13,weight:.semibold)
        dot.setAccessibilityElement(false)
        addSubview(prefix)
        for (i,link) in links.enumerated() {
            if i>0 {addSubview(dot)}
            addSubview(link)
        }
        addSubview(dismiss)
    }
    required init?(coder:NSCoder){fatalError()}

    func update(english:Bool,hasResult:Bool,activate:@escaping(SourceDestination)->Void,close:@escaping()->Void) {
        prefix.stringValue=credit.caption(english:english)
        for (link,destination) in zip(links,credit.destinations) {
            link.actionHandler={activate(destination)}
        }
        if !hasResult,window?.firstResponder === dismiss {window?.makeFirstResponder(links.last)}
        dismiss.isHidden = !hasResult
        dismiss.configure(english ? "Close":"Kapat")
        dismiss.actionHandler=close
        needsLayout=true
    }
    private var linkWidth:CGFloat {
        links.reduce(0){$0+$1.preferredWidth}+(links.count>1 ? 12:0)
    }
    var idealWidth:CGFloat {
        ceil(prefix.intrinsicContentSize.width)+linkWidth+(dismiss.isHidden ? 0:dismiss.preferredWidth+8)
    }
    func height(for width:CGFloat)->CGFloat {width<idealWidth ? line*2:line}
    override func layout() {
        super.layout()
        let stacked=bounds.width<idealWidth
        // Keep Close visually last so the system key-view loop visits the
        // sources first, even when entering from a native text field.
        let split=stacked && !dismiss.isHidden && links.count==2 && bounds.width<linkWidth+dismiss.preferredWidth+4
        var y=stacked && !split ? line:0
        func label(_ view:NSTextField,x:CGFloat,y:CGFloat)->CGFloat {
            let size=view.intrinsicContentSize
            view.frame=CGRect(x:x,y:y+floor((line-size.height)/2),width:view === dot ? 12:ceil(size.width),height:ceil(size.height))
            return view.frame.maxX
        }
        var x=label(prefix,x:0,y:0)
        if stacked && !split {x=0}
        for (i,link) in links.enumerated() {
            if i>0 {
                if split {x=0;y=line}
                x=label(dot,x:x,y:y)
            }
            link.frame=CGRect(x:x,y:y,width:link.preferredWidth,height:line)
            x=link.frame.maxX
        }
        let w=dismiss.preferredWidth
        dismiss.frame=CGRect(x:bounds.width-w,y:y,width:w,height:line)
    }

    func step(from control:SourceCreditControl,backward:Bool)->Bool {
        let items=links+(dismiss.isHidden ? []:[dismiss])
        guard let i=items.firstIndex(of:control) else{return false}
        let next=i+(backward ? -1:1)
        guard let window else{return false}
        if items.indices.contains(next) {return window.makeFirstResponder(items[next])}
        if backward {window.selectKeyView(preceding:control)}
        else {window.selectKeyView(following:control)}
        return true
    }
}

final class SourceCreditControl:NSButton {
    private let destination:SourceDestination?
    var actionHandler:(()->Void)?
    private var press:CGPoint?
    var preferredWidth:CGFloat {ceil(attributedTitle.size().width)+10}
    override var acceptsFirstResponder:Bool {isEnabled && !isHidden}
    override var canBecomeKeyView:Bool {acceptsFirstResponder && !isHiddenOrHasHiddenAncestor}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}

    init(destination:SourceDestination?) {
        self.destination=destination
        super.init(frame:.zero)
        focusRingType = .none
        isBordered=false
        setAccessibilityRole(destination==nil ? .button:.link)
        if let destination {
            configure(destination.name)
            setAccessibilityURL(destination.url)
        }
    }
    required init?(coder:NSCoder){fatalError()}

    func configure(_ text:String) {
        var attributes:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:11,weight:.medium),
                                                      .foregroundColor:NSColor.labelColor]
        if destination != nil {attributes[.underlineStyle]=NSUnderlineStyle.single.rawValue}
        attributedTitle=NSAttributedString(string:text,attributes:attributes)
        setAccessibilityLabel(text)
    }
    override func resetCursorRects() {addCursorRect(bounds,cursor:.pointingHand)}
    override func draw(_ dirtyRect:NSRect) {
        if window?.firstResponder === self {
            let ring=NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:5,yRadius:5)
            NSColor.keyboardFocusIndicatorColor.setStroke()
            ring.lineWidth=2
            ring.stroke()
        }
        let size=attributedTitle.size()
        attributedTitle.draw(at:CGPoint(x:floor((bounds.width-size.width)/2),y:floor((bounds.height-size.height)/2)))
    }
    override func becomeFirstResponder()->Bool {needsDisplay=true;return true}
    override func resignFirstResponder()->Bool {press=nil;needsDisplay=true;return true}

    private func activate() {
        guard isEnabled,!isHiddenOrHasHiddenAncestor else{return}
        // A link on a card that was only clicked is not marked.
        if (window as? DeskPanel)?.isKeyWindow != false {window?.makeFirstResponder(self)}
        actionHandler?()
    }
    override func accessibilityPerformPress()->Bool {
        guard isEnabled,!isHiddenOrHasHiddenAncestor else{return false}
        activate()
        return true
    }
    override func keyDown(with event:NSEvent) {
        if event.modifierFlags.intersection([.command,.option,.control]).isEmpty {
            switch event.keyCode {
            case 48:
                if let bar=superview as? SourceCreditBar,
                   bar.step(from:self,backward:event.modifierFlags.contains(.shift)){return}
            case 36,76,49:
                if !event.isARepeat {activate()}
                return
            case 53 where press != nil:press=nil;return
            default:break
            }
        }
        super.keyDown(with:event)
    }
    override func mouseDown(with event:NSEvent) {press=event.locationInWindow}
    override func mouseDragged(with event:NSEvent) {
        if let press,hypot(press.x-event.locationInWindow.x,press.y-event.locationInWindow.y)>=4 {self.press=nil}
    }
    override func mouseUp(with event:NSEvent) {
        defer {press=nil}
        guard let press,hypot(press.x-event.locationInWindow.x,press.y-event.locationInWindow.y)<4,
              bounds.contains(convert(event.locationInWindow,from:nil)) else{return}
        activate()
    }
}
